extends RefCounted
## Route alternatives and downstream admission. Topology is cached, occupation isn't.
const Policy := preload("res://sim/priority_dispatch.gd")
const Resources := preload("res://sim/dispatch_resources.gd")
const Precedence := preload("res://sim/precedence.gd")
const MAX_EXIT_LOOKAHEAD := 8
## How far ahead (s) a higher-category opposing train is protected on a single line.
const HIGHER_HORIZON := 900.0
var _section_ends := {}
var _outbound_sections := {}
var _evaluating := false
var _claim_cache := {}
var _approach_cache := {}

func candidates(w, t: Train, signal_id: String, platform: String = "") -> Array:
	var result: Array = []
	if t.timetable == null: return result
	_evaluating=true;_claim_cache.clear();_approach_cache.clear()
	var stop: Dictionary = t.timetable.stop_ahead()
	var booked_station: Dictionary=Policy.station(w,stop.block)
	var flexible_terminal: bool=w.scenery.get("geographic",false) and booked_station.get("platform_details",{}).get(stop.block,{}).get("platform_width",0)>0
	var options: Array = w.route_options(signal_id)
	var preferred: Dictionary = Policy.choose_platform(w, t, options, stop, signal_id)
	for option in options:
		var last: Dictionary = option.edges[-1]
		var st: Dictionary = Policy.station(w, last.edge)
		var goal := stop.duplicate()
		var changes_stop := false
		var reason := ""
		var cost: float = option.cost * .001
		var hold := {}
		var future = w.dispatcher().future_clearances
		var promised: String=future.assigned(t,st.get("code",""))
		var stopping: bool = not st.is_empty() and last.edge in st.get("platform_tracks", []) and Policy.station(w, stop.block).get("code", "") == st.code
		if not st.is_empty() and preload("res://sim/berth_clearance.gd").capacity(w,last.edge,stopping)<t.length:
			reason="Formation is too long to wait clear of signals and points on this road"
		if stopping:
			if st.get("platform_details", {}).get(last.edge, {}).get("platform_width", 1) <= 0: reason = "No passenger platform on this road"
			if preload("res://sim/berth_clearance.gd").capacity(w,last.edge) < t.length: reason = "Formation is too long for this road's clear platform length"
		if stopping and (flexible_terminal or t.timetable.index < t.timetable.stops.size()-1 or platform==last.edge):
			goal.block = last.edge
			goal.s = preload("res://sim/berth_clearance.gd").marker(w,t,last.edge,last.dir)
			changes_stop = true
			if not platform.is_empty() and last.edge != platform: reason = "Operator assigned " + platform
		elif not platform.is_empty() and stopping and last.edge != platform:
			reason = "Operator assigned " + platform
		if stopping and reason.is_empty():reason=preload("res://sim/berth_clearance.gd").reason(w,t,last.edge,goal.s,last.dir)
		var distance: float = w._stop_distance(last.edge, last.dir, w.graph.entry_s(last.edge, last.dir), goal, [])
		if option.edges.any(func(r): return r.edge == goal.block and r.dir == goal.direction): distance = 0.0
		if is_inf(distance): reason = "Cannot reach next call: " + stop.name
		var following_index: int=t.timetable.index+(1 if t.timetable.at_stop else 0)+1
		if stopping and following_index>=t.timetable.stops.size() and not preload("res://sim/depot_workings.gd").terminal_road_compatible(w,st,last.edge,last.dir):
			reason="Terminal platform must preserve the outgoing running line for depot clearance"
		if stopping and following_index<t.timetable.stops.size():
			var following: Dictionary=t.timetable.stops[following_index]
			if is_inf(w._stop_distance(last.edge,last.dir,w.graph.entry_s(last.edge,last.dir),following,[])):
				reason="Road cannot reach following call: "+following.name
		cost += distance * .00001
		if not preferred.is_empty() and preferred.option.destination == option.destination:
			cost -= 1000
			hold = preferred.hold
		var physical: String = w.route_reason(signal_id, option.destination)
		if not promised.is_empty() and last.edge!=promised: reason="Planned crossing platform: "+promised
		var protected: String=future.section_reason(w,t,option)
		if not protected.is_empty():reason=protected
		var blockers: Array = []
		if not physical.is_empty() and reason.is_empty():
			reason = physical
			blockers = Resources.blockers(w, signal_id, option)
		var admission := {}
		if reason.is_empty():
			admission = admission_reason(w, t, option)
			if not admission.is_empty():
				reason = admission.reason
				blockers = admission.get("blockers", [])
		result.append({destination=option.destination, option=option, cost=cost,
			stop=goal if changes_stop else {}, hold=hold, reason=reason, blockers=blockers,
			eligible=not is_inf(distance), available=reason.is_empty()})
	_evaluating=false;_claim_cache.clear();_approach_cache.clear()
	result.sort_custom(func(a,b): return a.cost < b.cost if a.cost != b.cost else a.destination < b.destination)
	return result

func admission_reason(w, t: Train, option: Dictionary) -> Dictionary:
	if not w.scenery.get("geographic", false): return {}
	# A local depot entrance leaves the corridor before its next receiving
	# station. Ordinary interlocking still protects the shared throat/approach.
	if w.depots.has(option.edges[-1].edge):
		if preload("res://sim/depot_workings.gd").active(t) and option.edges[-1].edge==t.depot.road:return {}
		return {reason="Depot road reserved for an assigned empty-stock working",blockers=[]}
	# Recheck the actual platform at the home signal. A choice made here must
	# not consume the escape road protected when entering the approach.
	var last: Dictionary=option.edges[-1]
	var arrival: Dictionary=Policy.station(w,last.edge)
	if not arrival.is_empty() and not arrival.get("through_halt",false):
		# Admission into either approach already reserves compatible capacity.
		# Assigning an individual road must preserve that matching: a through
		# train cannot consume the last passenger face while leaving only a
		# non-platform main for an opponent already inside the single section.
		# An exclusive succession plan already proves an ordered vacancy. Do
		# not count its incoming train and the current vacater as simultaneous
		# occupants of two berths; the opponent must arrive before either moves.
		var future=w.dispatcher().future_clearances
		if future.assigned(t,arrival.code).is_empty():
			var claims:=_station_claims(w,arrival).filter(func(c):return c.id!=t.id)
			if not _can_berth(claims+[{id=t.id,roads=[last.edge]}]):
				return {reason="Preserve a compatible receiving road at "+arrival.name+" for admitted services",
					blockers=claims.map(func(c):return {train=c.id,kind="receiving_capacity",resource=arrival.code})}
			var protected_exits:=_preserve_arrival_exits(w,t,arrival,[last.edge])
			if not protected_exits.is_empty():return protected_exits
		var exit_check:=_escape_capacity(w,t,arrival,last.dir,[last.edge])
		if not exit_check.is_empty():return exit_check
	for entry in option.edges:
		var section: String = w.single_line_sections.get(entry.edge, "")
		if section.is_empty() or t.path.any(func(p): return w.single_line_sections.get(p.edge, "") == section): continue
		var destination := _exit_station(w, section, entry.dir)
		if destination.is_empty(): continue
		var future = w.dispatcher().future_clearances
		if future.admission(t,section):continue
		var precedence:=_yield_single_line(w,t,section,entry,destination) if w.dispatcher().rules.precedence else {}
		if not precedence.is_empty():return precedence
		var turn:=_turn_for_starved_opposer(w,t,section,entry,destination) if w.dispatcher().rules.precedence else {}
		if not turn.is_empty():return turn
		var occupancy: Dictionary = w.occupancy()
		var blocked: Array = []
		var available: Array = []
		var approaches := {}
		for sig in w.routed_signals():
			for r in sig.route:
				if r.edge in destination.platform_tracks: approaches[r.edge] = sig.id
		for road: String in destination.platform_tracks:
			if not future.owner(road).is_empty() and future.owner(road)!=t.id:continue
			if not w.graph.allows(road, entry.dir) or preload("res://sim/berth_clearance.gd").capacity(w,road,false)<t.length: continue
			var goal := {block=road, direction=entry.dir, s=preload("res://sim/berth_clearance.gd").marker(w,t,road,entry.dir,false)}
			if is_inf(w._stop_distance(entry.edge, entry.dir, w.graph.entry_s(entry.edge, entry.dir), goal, [])): continue
			if occupancy.has(road) and occupancy[road] != t.id:
				blocked.append({train=occupancy[road], kind="receiving_road", resource=road})
			elif not approaches.has(road): available.append(road)
		var own_roads:=_receiving_roads(w,t,destination,entry.edge,entry.dir,available)
		var exit_check:=_escape_capacity(w,t,destination,entry.dir,own_roads)
		if not exit_check.is_empty():return exit_check
		var protected_exits:=_preserve_arrival_exits(w,t,destination,own_roads)
		if not protected_exits.is_empty():return protected_exits
		# Capacity means a road this particular service can use. A through main
		# without a passenger face cannot receive a booked station call.
		if own_roads.is_empty():
			return {reason="Expect a wait before %s: no free platform suitable for this service" % destination.name,blockers=blocked}
		# Avoid admitting a train into a single line whose receiving station is
		# full. It would otherwise prevent an opposing occupant from departing.
		if available.is_empty():
			return {reason="Receiving roads at %s are occupied or committed; wait before entering %s" % [destination.code, section], blockers=blocked}
		# Following trains already inside the single section need a berth first.
		var claims: Array=[{id=t.id,roads=own_roads}]
		for other: Train in w.active_trains():
			if other == t: continue
			if not future.assigned(other,destination.code).is_empty():continue # its exclusive berth is already removed from available
			if destination.platform_tracks.any(func(r): return occupancy.get(r, "") == other.id):continue
			var committed: Array=_committed_routes(w,other)
			# An already committed receiving platform is excluded from available,
			# so its owner must not also consume a second berth in this count.
			if committed.any(func(p):return p.edge in destination.platform_tracks):continue
			# Include BOTH approaches to the receiving station. Opposing trains
			# can enter different single sections while competing for one platform.
			for segment in other.path+committed:
				var other_section: String=w.single_line_sections.get(segment.edge,"")
				if other_section.is_empty(): continue
				if _exit_station(w,other_section,segment.dir).get("code","")!=destination.code: continue
				var roads:=_receiving_roads(w,other,destination,segment.edge,segment.dir,available)
				claims.append({id=other.id,roads=roads})
				blocked.append({train=other.id,kind="receiving_capacity",resource=destination.code})
				break
		if not _can_berth(claims):
			return {reason="Expect a wait before %s: the remaining platforms are reserved for approaching services" % destination.name, blockers=blocked}
	return {}

## Vande Bharat precedence on a single line: keep a lower-category train in its
## loop when a VB approaching from the other end would
## otherwise have to wait for it to clear the section. Only advisory: it
## withholds a route request, never clears or overrides protection.
func _yield_single_line(w,t: Train,section: String,entry: Dictionary,destination: Dictionary) -> Dictionary:
	if t.timetable==null or not t.automatic:return {}
	var dir: int=entry.dir
	var origin:=_exit_station(w,section,-dir)
	if origin.is_empty():return {}
	# A train sidelined past its category budget runs on; the higher train
	# then waits at the far loop in the ordinary way.
	# Count any continuous wait here, not only time after a booked call:
	# a non-stopping train held at a signal must also reach its budget.
	var waited:=maxf(Policy.ready_wait(w,t,origin.code),w.dispatcher().waited_seconds(w,t))
	if waited>=Precedence.hold_budget(t.dispatch_priority):return {}
	# When this train would have its whole length clear of the far end.
	var own_clear:=Policy.eta(w,t,destination.s)+t.length/maxf(5.0,t.max_speed*.5)+60.0
	var occ: Dictionary=w.occupancy()
	for o: Train in w.active_trains():
		if o==t or o.service_complete or o.timetable==null or o.emergency:continue
		# Vande Bharat only: on a busy single line, holds for every higher
		# category add up into long chains (full R48 day). Other categories
		# still pass slower trains through the ordinary overtake logic.
		if Precedence.tier(o.dispatch_priority)!="vb" or not Precedence.outranks(o.dispatch_priority,t.dispatch_priority):continue
		if o.path[0].dir!=-dir:continue
		# Already inside or committed to this section: the direction lock rules.
		if (o.path+_committed_routes(w,o)).any(func(p):return w.single_line_sections.get(p.edge,"")==section):continue
		var at:=Policy.chainage(w,o)
		# At the far station (anywhere in its yard) or beyond it.
		if (at-destination.s)*dir<-float(destination.get("yard_half",50.0)):continue
		# It must actually continue through this section toward origin.
		var last: Dictionary=o.timetable.stops[-1]
		var e: Dictionary=w.graph.edges[last.block]
		var last_s: float=lerpf(e.get("chainage_start",0),e.get("chainage_end",0),last.s/e.length)
		if (last_s-origin.s)*-dir<-10:continue
		var o_eta:=Policy.eta(w,o,destination.s)
		if is_inf(o_eta) or o_eta>HIGHER_HORIZON or o_eta>=own_clear:continue
		# Holding is only useful if the higher train can be received here.
		var free: Array=origin.platform_tracks.filter(func(r):return not occ.has(r) and w.dispatcher().future_clearances.owner(r) in ["",o.id])
		var for_o:=_receiving_roads(w,o,origin,entry.edge,-dir,free)
		if for_o.is_empty():continue
		# Only where the station keeps a spare road after receiving o: holding
		# a train at a two-road crossing station fills it completely and, on a
		# busy single line, chains into gridlock (full R48 day, 24 Nov 2026).
		if free.size()<2:continue
		# Don't trap a higher-category train following this one: each such
		# follower due here soon needs its own free road besides one for o.
		if _traps_follower(w,t,origin,dir,free,for_o,o_eta):continue
		return {reason="Wait at %s: %s (%s) has precedence through %s" % [origin.name,o.service_name,o.id,section],
			blockers=[{train=o.id,kind="precedence",resource=section}]}
	return {}

## Lock-extension starvation: following trains keep a single line running one
## way, so an opposing train at the far station may never get a turn (VB V006
## held 45 min at Eraniel by a southbound stream, booked R49 candidate, 25 Nov
## 2026). A following train waits when an opposing train that outranks it, by
## category and aging, has waited there past its own hold budget, provided
## this station can still receive that train. Advisory only, like precedence.
func _turn_for_starved_opposer(w,t: Train,section: String,entry: Dictionary,destination: Dictionary) -> Dictionary:
	if t.timetable==null or not t.automatic:return {}
	var dir: int=entry.dir
	var origin:=_exit_station(w,section,-dir)
	if origin.is_empty():return {}
	var engine=w.dispatcher()
	var own: float=engine._effective_priority(w,t)
	var occ: Dictionary=w.occupancy()
	# Following or entering an empty section alike: when the last train clears,
	# the starved train's exit may be briefly crossed by that arrival.
	for o: Train in w.active_trains():
		if o==t or o.service_complete or o.timetable==null or o.emergency or o.path[0].dir!=-dir:continue
		if (o.path+_committed_routes(w,o)).any(func(p):return w.single_line_sections.get(p.edge,"")==section):continue
		# Standing at the far station, waiting for this section.
		if absf(Policy.chainage(w,o)-destination.s)>float(destination.get("yard_half",50.0)):continue
		if engine.waited_seconds(w,o)<Precedence.hold_budget(o.dispatch_priority):continue
		if engine._effective_priority(w,o)<=own:continue
		var free: Array=origin.platform_tracks.filter(func(r):return not occ.has(r) and engine.future_clearances.owner(r) in ["",o.id])
		if _receiving_roads(w,o,origin,entry.edge,-dir,free).is_empty():continue
		return {reason="Wait at %s: %s (%s) has waited for %s" % [origin.name,o.service_name,o.id,section],
			blockers=[{train=o.id,kind="precedence",resource=section}]}
	return _keep_road_for_starved_opposer(w,t,dir,destination,own)

## The same stream also refills the two-road station between: don't take the
## last road there that a starved opposing train beyond it needs to cross.
func _keep_road_for_starved_opposer(w,t: Train,dir: int,destination: Dictionary,own: float) -> Dictionary:
	var i: int=w.stations.find(destination)
	if i<0:return {}
	var sections: Array=w.scenery.get("route",{}).get("sections",[])
	var j:=i+dir
	while j>=0 and j<w.stations.size() and w.stations[j].get("through_halt",false):j+=dir
	if j<0 or j>=w.stations.size():return {}
	for k in range(mini(i,j),maxi(i,j)):
		if k>=sections.size() or sections[k].tracks!=1:return {}
	var beyond: Dictionary=w.stations[j]
	var engine=w.dispatcher()
	var occ: Dictionary=w.occupancy()
	for o: Train in w.active_trains():
		if o==t or o.service_complete or o.timetable==null or o.emergency or o.path[0].dir!=-dir:continue
		if absf(Policy.chainage(w,o)-beyond.s)>float(beyond.get("yard_half",50.0)):continue
		if engine.waited_seconds(w,o)<Precedence.hold_budget(o.dispatch_priority):continue
		if engine._effective_priority(w,o)<=own:continue
		var free: Array=destination.platform_tracks.filter(func(r):return not occ.has(r) and engine.future_clearances.owner(r) in ["",t.id,o.id])
		var entry_edge: String=o.path[0].edge
		var for_o:=_receiving_roads(w,o,destination,entry_edge,-dir,free)
		if for_o.is_empty():continue # no road for o either way; don't hold t for nothing
		var for_t:=_receiving_roads(w,t,destination,t.path[0].edge,dir,free)
		if _can_berth([{id=t.id,roads=for_t},{id=o.id,roads=for_o}]):continue
		return {reason="Wait: keep a road at %s for %s (%s)" % [destination.name,o.service_name,o.id],
			blockers=[{train=o.id,kind="precedence",resource=destination.code}]}
	return {}

func _traps_follower(w,t: Train,origin: Dictionary,dir: int,free: Array,for_o: Array,o_eta: float) -> bool:
	var at:=Policy.chainage(w,t)
	var followers:=[]
	for f: Train in w.active_trains():
		if f==t or f.service_complete or f.timetable==null or f.path[0].dir!=dir:continue
		if f.dispatch_priority<=t.dispatch_priority:continue
		if (at-Policy.chainage(w,f))*dir<=0:continue # not behind this train
		if (origin.s-Policy.chainage(w,f))*dir<-50:continue # already past origin
		if Policy.eta(w,f,origin.s)>o_eta+600.0:continue # not due while t is held
		followers.append(f)
	if followers.is_empty():return false
	# Need one road for o and distinct roads for every follower.
	for road_o: String in for_o:
		var left: Array=free.filter(func(r):return r!=road_o)
		var ok:=true
		for f: Train in followers:
			var fits:=_receiving_roads(w,f,origin,f.path[0].edge,dir,left)
			if fits.is_empty():ok=false;break
			left.erase(fits[0])
		if ok:return false
	return true

func _receiving_roads(w,t: Train,st: Dictionary,edge: String,direction: int,free: Array) -> Array:
	return preload("res://sim/receiving_berths.gd").roads(w,t,st,edge,direction,free)

static func _can_berth(claims: Array) -> bool:
	# Bipartite matching: don't count a general-purpose road twice or allocate
	# the only suitable platform to a train with other usable choices.
	var assigned:={}
	for i in claims.size():
		if not _assign_berth(i,claims,assigned,{}): return false
	return true

static func _assign_berth(index: int,claims: Array,assigned: Dictionary,seen: Dictionary) -> bool:
	for road in claims[index].roads:
		if seen.has(road): continue
		seen[road]=true
		if not assigned.has(road) or _assign_berth(assigned[road],claims,assigned,seen):
			assigned[road]=index
			return true
	return false

func _exit_station(w, section: String, direction: int) -> Dictionary:
	var key := section + str(direction)
	if _section_ends.has(key): return _section_ends[key]
	var lo := INF; var hi := -INF
	for id in w.single_line_sections:
		if w.single_line_sections[id] != section: continue
		var e: Dictionary = w.graph.edges[id]
		lo = minf(lo, e.chainage_start); hi = maxf(hi, e.chainage_end)
	var best := {}; var distance := INF
	for st in w.stations:
		if st.get("through_halt", false): continue
		var d: float = st.s-hi if direction == 1 else lo-st.s
		if d >= -10 and d < distance: best = st; distance = d
	_section_ends[key] = best
	return best

func _outbound_single(w,st: Dictionary,direction: int) -> String:
	var key: String=st.code+str(direction)
	if _outbound_sections.has(key):return _outbound_sections[key]
	var seen:={}
	for section: String in w.single_line_sections.values():
		if seen.has(section):continue
		seen[section]=true
		if _exit_station(w,section,-direction).get("code","")==st.code:
			_outbound_sections[key]=section
			return section
	_outbound_sections[key]=""
	return ""

func _road_owners(w,st: Dictionary) -> Dictionary:
	var result:={}
	var occupancy: Dictionary=w.occupancy()
	var future=w.dispatcher().future_clearances
	for road in st.platform_tracks:
		if occupancy.has(road):result[road]=occupancy[road]
		elif not future.owner(road).is_empty():result[road]=future.owner(road)
	for sig in w.routed_signals():
		for part in sig.route:
			if part.edge not in st.platform_tracks or result.has(part.edge):continue
			var owner: String=sig.owner
			if owner.is_empty():
				for other: Train in w.active_trains():
					if approach_signals(w,other).any(func(a):return a.id==sig.id):
						owner=other.id;break
			result[part.edge]=owner
	return result

func _committed_routes(w,t: Train) -> Array:
	var committed: Array=[]
	# Attribute a prepared home to the leading train across the whole clear
	# approach, not an anonymous reservation plus a second capacity claim.
	for ahead in approach_signals(w,t):
		var sig: Dictionary=w.signals[ahead.id]
		if sig.owner not in ["",t.id]:break
		committed.append_array(sig.route)
	return committed

func approach_signals(w,t: Train) -> Array:
	if _evaluating and _approach_cache.has(t.id):return _approach_cache[t.id]
	var result: Array=[]
	var next: Dictionary=w.next_signal(t)
	var seen:={}
	var occ: Dictionary=w.occupancy()
	for _i in 64:
		if next.is_empty() or seen.has(next.id):break
		seen[next.id]=true
		var sig: Dictionary=w.signals[next.id]
		if sig.owner not in ["",t.id]:break
		result.append(next)
		if next.id not in w.automatic_signals:break
		if w.dispatcher().inhibited_signals.has(next.id):break
		if not sig.cleared or sig.route.is_empty() or not sig.owner.is_empty():break
		if sig.route.any(func(p):return occ.has(p.edge) or (p.switch!="" and w.graph.switches[p.switch].reversed!=p.reversed)):break
		if not w.signals.has(sig.destination):break
		var destination: Dictionary=w.signals[sig.destination]
		# Signals sit before edge ends. Include that remaining distance too.
		var distance: float=next.distance+absf(w.graph.exit_s(sig.edge,sig.dir)-sig.s)
		if destination.edge==sig.edge:
			distance=next.distance+(destination.s-sig.s)*sig.dir
		else:
			for entry in sig.route:
				distance+=absf((destination.s if entry.edge==destination.edge else w.graph.exit_s(entry.edge,entry.dir))-w.graph.entry_s(entry.edge,entry.dir))
				if entry.edge==destination.edge:break
		if distance<=next.distance:break
		next={id=sig.destination,distance=distance}
	if _evaluating:_approach_cache[t.id]=result
	return result

func _station_claims(w,st: Dictionary) -> Array:
	# Alternatives are read-only. Never retain occupation across candidate calls
	# because the dispatcher may grant a route to another service between them.
	if _evaluating and _claim_cache.has(st.code):return _claim_cache[st.code]
	var owners:=_road_owners(w,st)
	var claims:=[]
	var known:={}
	for road in owners:
		var id: String=owners[road] if not str(owners[road]).is_empty() else "reserved:"+road
		if known.has(id):continue
		known[id]=true
		claims.append({id=id,roads=[road]})
	for other: Train in w.active_trains():
		if known.has(other.id):continue
		var committed: Array=_committed_routes(w,other)
		# A train already admitted into either approach owns capacity even before
		# a particular platform has been selected at its home signal.
		for segment in other.path+committed:
			var section: String=w.single_line_sections.get(segment.edge,"")
			if section.is_empty() or _exit_station(w,section,segment.dir).get("code","")!=st.code:continue
			claims.append({id=other.id,roads=_receiving_roads(w,other,st,segment.edge,segment.dir,st.platform_tracks)})
			known[other.id]=true
			break
	if _evaluating:_claim_cache[st.code]=claims
	return claims

func _preserve_arrival_exits(w,t: Train,st: Dictionary,roads: Array) -> Dictionary:
	# A new berth must not remove the crossing space an already admitted
	# service needs at its next station. Check its escape with this candidate's
	# actual road, replacing (rather than duplicating) any flexible old claim.
	if roads.is_empty():return {}
	var proposed:={id=t.id,roads=roads}
	var claims:=_station_claims(w,st)
	var admitted:=claims.any(func(c):return c.id==t.id)
	for claim in claims:
		if claim.id==t.id:continue
		var other: Train=w.trains.get(claim.id)
		if other==null or other.path.is_empty():continue
		var check:=_escape_capacity(w,other,st,other.path[0].dir,claim.roads,proposed)
		if check.is_empty():continue
		# An admitted approach already consumes a compatible receiving berth.
		# Do not strand it outside the home for an onward restriction that
		# exists with its current flexible claim too: stopping here can itself
		# block the opponent's departure. Still reject a road choice that
		# creates a new restriction, and check this arrival's own exit below.
		if admitted and not _escape_capacity(w,other,st,other.path[0].dir,claim.roads).is_empty():continue
		return {reason="Preserve the onward crossing route for "+other.id+" at "+st.name,
			blockers=[{train=other.id,kind="onward_capacity",resource=st.code}]+check.get("blockers",[])}
	return {}

func _escape_capacity(w,t: Train,st: Dictionary,direction: int,own_roads: Array,proposed: Dictionary={},depth: int=0) -> Dictionary:
	if own_roads.is_empty() or preload("res://sim/depot_workings.gd").active(t):return {}
	var future=w.dispatcher().future_clearances
	if not future.assigned(t,st.code).is_empty():return {} # exclusive, checked escape transaction
	# A terminating service clears to its local depot, not the next station.
	if t.timetable==null or str(t.timetable.stops[-1].block).get_slice("_P",0)==st.code:return {}
	var section:=_outbound_single(w,st,direction)
	if section.is_empty():return {}
	var next:=_exit_station(w,section,direction)
	if next.is_empty():return {}
	# A proposed arrival may itself be leaving the next station. Its departure
	# releases that old berth; physical routes still protect the move and tail.
	var proposed_id: String=proposed.get("id","")
	var claims:=_station_claims(w,next).filter(func(c):return c.id!=t.id and c.id!=proposed_id)
	if claims.is_empty():return {}
	var next_roads:=_receiving_roads(w,t,next,own_roads[0],direction,next.platform_tracks)
	if next_roads.is_empty():return {} # route compatibility is handled by candidates
	var onward:={id=t.id,roads=next_roads}
	if _can_berth(claims+[onward]):return {}
	# Same-direction traffic can normally leave away from our receiving
	# station. It cannot do so while an admitted opponent occupies that single
	# approach: assuming its berth will clear would create a four-train cycle.
	var away_section:=_outbound_single(w,next,direction)
	var away_blocked:=false
	if not away_section.is_empty():
		for claim in claims:
			var arriving: Train=w.trains.get(claim.id)
			if arriving==null or arriving.path[0].dir==direction:continue
			if (arriving.path+_committed_routes(w,arriving)).any(func(p):return w.single_line_sections.get(p.edge,"")==away_section):
				away_blocked=true;break
	# A same-direction occupant is not an assured vacancy when the next yard
	# already blocks its onward crossing. Follow this queue monotonically in
	# its running direction; bounded uncertainty must not invent an exit.
	var blocked_away:={}
	if not away_blocked:
		for claim in claims:
			var other: Train=w.trains.get(claim.id)
			if other==null or other.path[0].dir!=direction:continue
			if depth>=MAX_EXIT_LOOKAHEAD:
				blocked_away[other.id]=[{train=other.id,kind="exit_lookahead",resource=next.code}]
				continue
			var onward_check:=_escape_capacity(w,other,next,direction,claim.roads,{},depth+1)
			if not onward_check.is_empty():blocked_away[other.id]=onward_check.get("blockers",[])
	var opposing:=claims.filter(func(c):return away_blocked or blocked_away.has(c.id) or not w.trains.has(c.id) or w.trains[c.id].path[0].dir!=direction)
	if _can_berth(opposing+[onward]):return {}
	var here:=_station_claims(w,st).filter(func(c):return c.id!=t.id and c.id!=proposed_id)
	here.append({id=t.id,roads=own_roads})
	if not proposed.is_empty():here.append(proposed)
	var blockers: Array=[]
	for claim in opposing:
		var other: Train=w.trains.get(claim.id)
		if other==null or other.path[0].dir==direction:continue
		var remaining:=opposing.filter(func(c):return c.id!=other.id)
		if not _can_berth(remaining+[onward]):continue
		var escape:=_receiving_roads(w,other,st,other.path[0].edge,-direction,st.platform_tracks)
		if _can_berth(here+[{id=other.id,roads=escape}]):return {}
		blockers.append({train=other.id,kind="exit_capacity",resource=next.code})
	if blockers.is_empty():
		if blocked_away.is_empty():return {} # no proved opposing cycle
		for id in blocked_away:
			blockers.append({train=id,kind="downstream_exit_capacity",resource=next.code})
			blockers.append_array(blocked_away[id])
		return {reason="Expect a wait before "+st.name+": preserve downstream crossing capacity beyond "+next.name,blockers=blockers}
	return {reason="Expect a wait before %s: preserve a crossing platform for opposing services at %s" % [st.name,next.name],blockers=blockers}
