extends RefCounted
## Route alternatives and downstream admission. Topology is cached, occupation isn't.
const Policy := preload("res://sim/priority_dispatch.gd")
const Resources := preload("res://sim/dispatch_resources.gd")
const Precedence := preload("res://sim/precedence.gd")
const Frames := preload("res://sim/line_frames.gd")
const Reversal := preload("res://sim/reversal.gd")
const MAX_EXIT_LOOKAHEAD := 8
## How far ahead (s) a higher-category opposing train is protected on a single line.
const HIGHER_HORIZON := 900.0
## A train standing this long for a road across a single line is "blocked" for
## the unblocker rule below (seconds).
const UNBLOCK_AFTER := 300.0
## mutual_lock: a far-station train leaving within this many seconds ends the lock.
const LOCK_CLEARS_WITHIN := 180.0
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
	# The booked call's station code, read once (perf, exact: the walk below asked
	# Policy.station for it again for every option; `stop` is not written in it).
	var booked_code = booked_station.get("code", "")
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
		var stopping: bool = not st.is_empty() and last.edge in st.get("platform_tracks", []) and booked_code == st.code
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
		# An empty rake out of a depot takes only the platform chosen for it.
		if stopping and reason.is_empty() and t.depot.get("phase","")=="positioning" and (preferred.is_empty() or preferred.option.destination!=option.destination):
			reason="Empty rake from the depot waits for a free platform"
		var distance: float = w._stop_distance(last.edge, last.dir, w.graph.entry_s(last.edge, last.dir), goal, [])
		# A plain loop, not a lambda per road (perf; the same test, stopping at the
		# same first match).
		for r in option.edges:
			if r.edge == goal.block and r.dir == goal.direction:
				distance = 0.0
				break
		if is_inf(distance): reason = "Cannot reach next call: " + stop.name
		var following_index: int=t.timetable.index+(1 if t.timetable.at_stop else 0)+1
		if stopping and following_index>=t.timetable.stops.size() and not preload("res://sim/depot_workings.gd").terminal_road_compatible(w,st,last.edge,last.dir,option.edges):
			reason="Terminal platform must preserve the outgoing running line for depot clearance"
		if stopping and following_index<t.timetable.stops.size():
			var following: Dictionary=t.timetable.stops[following_index]
			# A reversing call: the following call is reached the other way, from where
			# the train's new head will stand (sim/reversal.gd).
			if Reversal.is_reversal(stop):
				if not Reversal.serves(w,t,last.edge,last.dir,following):reason="Road cannot reverse towards following call: "+following.name
			elif is_inf(w._stop_distance(last.edge,last.dir,w.graph.entry_s(last.edge,last.dir),following,[])):
				reason="Road cannot reach following call: "+following.name
		# A call booked on the real platforms (`platforms`): another road only when
		# none of them can be had soon (each holds a train standing there).
		if stopping and reason.is_empty() and stop.has("platforms") and not Policy.real_platform(st,last.edge,stop.platforms) and _booked_platform_ahead(w,t,st,stop,options):
			reason="Waiting for a booked platform (PF %s)" % ", ".join(stop.platforms.map(func(n):return str(n)))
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

## A road of the call's booked platforms that one of these routes leads to and
## that will be free soon: it fits the train, a reversing call can turn back on
## it, and no train stands on it (one still moving in or out of it clears it).
func _booked_platform_ahead(w, t: Train, st: Dictionary, stop: Dictionary, options: Array) -> bool:
	var occupancy: Dictionary = w.occupancy()
	var following_index: int = t.timetable.index + (1 if t.timetable.at_stop else 0) + 1
	for option in options:
		var last: Dictionary = option.edges[-1]
		if last.edge not in st.get("platform_tracks", []) or not Policy.real_platform(st, last.edge, stop.platforms): continue
		if preload("res://sim/berth_clearance.gd").capacity(w, last.edge) < t.length: continue
		if Reversal.is_reversal(stop) and following_index < t.timetable.stops.size() and not Reversal.serves(w, t, last.edge, last.dir, t.timetable.stops[following_index]): continue
		var holder: String = occupancy.get(last.edge, "")
		if not holder.is_empty() and holder != t.id and w.trains[holder].speed < .1: continue
		if not w.dispatcher().future_clearances.owner(last.edge) in ["", t.id]: continue
		return true
	return false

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
				# Unless receiving this train is the only thing that can free a
				# berth here (R72: the Turavur standstill of 30 Nov 2026).
				if _frees_a_standing_train(w,t,arrival,claims,last.edge):return {}
				return {reason="Preserve a compatible receiving road at "+arrival.name+" for admitted services",
					blockers=claims.map(func(c):return {train=c.id,kind="receiving_capacity",resource=arrival.code})}
			var protected_exits:=_preserve_arrival_exits(w,t,arrival,[last.edge])
			if not protected_exits.is_empty():return protected_exits
		var exit_check:=_escape_capacity(w,t,arrival,Reversal.out_direction(t,arrival,last.dir),[last.edge])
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
		var occupancy: Dictionary = w.occupancy()
		var blocked: Array = []
		var available: Array = []
		var approaches := {}
		var arrive: int = _arrival_dir(w, float(w.graph.edges[entry.edge].get("chainage_start", 0.0)), destination, entry.dir)
		# Only tested with has(): the route index answers per road (Job D).
		for road: String in destination.platform_tracks:
			var holder: String = w.route_holder(road)
			if not holder.is_empty(): approaches[road] = holder
		for road: String in destination.platform_tracks:
			if not future.owner(road).is_empty() and future.owner(road)!=t.id:continue
			if not w.graph.allows(road, arrive) or preload("res://sim/berth_clearance.gd").capacity(w,road,false)<t.length: continue
			var goal := {block=road, direction=arrive, s=preload("res://sim/berth_clearance.gd").marker(w,t,road,arrive,false)}
			if is_inf(w._stop_distance(entry.edge, entry.dir, w.graph.entry_s(entry.edge, entry.dir), goal, [])): continue
			if occupancy.has(road) and occupancy[road] != t.id:
				blocked.append({train=occupancy[road], kind="receiving_road", resource=road})
			elif not approaches.has(road): available.append(road)
		var own_roads:=_receiving_roads(w,t,destination,entry.edge,entry.dir,available,arrive)
		var exit_check:=_escape_capacity(w,t,destination,Reversal.out_direction(t,destination,arrive),own_roads)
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
		if w.dispatcher().rules.get("unblocker",true):
			var unblocker:=_yield_to_unblocker(w,t,section,entry,destination,available,own_roads)
			if not unblocker.is_empty():return unblocker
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
				var roads:=_receiving_roads(w,other,destination,segment.edge,segment.dir,available,_arrival_dir(w,float(w.graph.edges[segment.edge].get("chainage_start",0.0)),destination,segment.dir))
				claims.append({id=other.id,roads=roads})
				blocked.append({train=other.id,kind="receiving_capacity",resource=destination.code})
				break
		if not _can_berth(claims):
			return {reason="Expect a wait before %s: the remaining platforms are reserved for approaching services" % destination.name, blockers=blocked}
		if w.dispatcher().rules.get("mutual_lock",false):
			var lock:=_fills_both_ends(w,t,destination,entry.edge,entry.dir,available.size()-claims.size())
			if not lock.is_empty():return lock
	return {}

## Job C (1 Dec 2026): two stations joined by a single line are not both filled
## with trains waiting for each other. Entering a single line is refused when the
## train would take the receiving station's last road while the next station on,
## across the following single line, has no road free and holds a train waiting
## to come the other way, and every train at the receiving station is heading on
## towards it. Neither station could then move until a train leaves one of them
## in the other direction (Cherthala and Vayalar, 15:36 to 15:58 on the K1 +10 min
## day: 22 minutes for four trains). The train waits where it is instead.
## Trains other than t inside a single line whose far end, in the sense along, is st.
func _heading_into(w,t: Train,st: Dictionary,along: int) -> int:
	var count:=0
	for o: Train in w.active_trains():
		if o==t or o.path.is_empty() or o.path[0].edge in st.platform_tracks:continue
		for seg in o.path:
			var section: String=w.single_line_sections.get(seg.edge,"")
			if section.is_empty():continue
			var sense:=_chainage_sense(w,seg.edge,seg.dir)
			if sense==along and _exit_station(w,section,sense).get("code","")==st.code:count+=1
			break
	return count

## +1 or -1: the way along the station order a movement on this road runs; 0 when
## the road has no chainage extent to tell.
static func _chainage_sense(w,edge: String,dir: int) -> int:
	var e: Dictionary=w.graph.edges[edge]
	var d: float=float(e.get("chainage_end",0.0))-float(e.get("chainage_start",0.0))
	if absf(d)<1.0:return 0
	return dir if d>0 else -dir

func _fills_both_ends(w,t: Train,destination: Dictionary,edge: String,dir: int,free_after: int) -> Dictionary:
	if free_after>0 or t.timetable==null:return {}
	if str(t.timetable.stops[-1].block).get_slice("_P",0)==destination.code:return {}
	# Station order runs with chainage; a road's own direction need not.
	var along:=_chainage_sense(w,edge,dir)
	if along==0:return {}
	if Frames.tracks_beyond(w,destination,along)!=1:return {}
	var beyond: Dictionary=Frames.neighbour(w,destination,along)
	while not beyond.is_empty() and beyond.get("through_halt",false):beyond=Frames.neighbour(w,beyond,along)
	if beyond.is_empty():return {}
	var occ: Dictionary=w.occupancy()
	for road: String in destination.platform_tracks:
		var id: String=occ.get(road,"")
		if id.is_empty() or id==t.id:continue
		var o: Train=w.trains[id]
		if _chainage_sense(w,o.path[0].edge,o.path[0].dir)!=along or o.service_complete or o.timetable==null:return {}
		if str(o.timetable.stops[-1].block).get_slice("_P",0)==destination.code:return {}
	var future=w.dispatcher().future_clearances
	var routed:={}
	for road: String in beyond.platform_tracks:
		if not w.route_holder(road).is_empty():routed[road]=true
	# Trains already in the single line towards beyond will take a road there.
	var free:=-_heading_into(w,t,beyond,along)
	var waiting:=[]
	for road: String in beyond.platform_tracks:
		var id: String=occ.get(road,"")
		if id.is_empty():
			if not routed.has(road) and future.owner(road).is_empty():free+=1
			continue
		var o: Train=w.trains[id]
		# A train at beyond heading on, away from destination, that leaves within
		# a few minutes frees a road there: no standstill, only a short wait.
		if _chainage_sense(w,o.path[0].edge,o.path[0].dir)==along and (o.timetable==null or not o.timetable.at_stop or Policy.dwell_left(w,o,beyond)<=LOCK_CLEARS_WITHIN):return {}
		if _chainage_sense(w,o.path[0].edge,o.path[0].dir)==-along and not o.service_complete and o.timetable!=null and str(o.timetable.stops[-1].block).get_slice("_P",0)!=beyond.code:waiting.append(o)
	if waiting.is_empty() or free>0:return {}
	return {reason="Expect a wait before %s: %s and %s would both be full with trains waiting for each other" % [destination.name,destination.name,beyond.name],
		blockers=waiting.map(func(o):return {train=o.id,kind="receiving_capacity",resource=destination.code})}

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
		var at: float=preload("res://sim/line_frames.gd").seen(w.scenery.get("frames",[]),Policy.chainage(w,o),destination.s)
		# At the far station (anywhere in its yard) or beyond it.
		if (at-destination.s)*dir<-float(destination.get("yard_half",50.0)):continue
		# It must actually continue through this section toward origin.
		var last: Dictionary=o.timetable.stops[-1]
		var e: Dictionary=w.graph.edges[last.block]
		var last_s: float=preload("res://sim/line_frames.gd").seen(w.scenery.get("frames",[]),lerpf(e.get("chainage_start",0),e.get("chainage_end",0),last.s/e.length),origin.s)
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

## The Cherthala-Vayalar wait (delayed day, 1 Dec 2026). A train s stands at the
## far station waiting for a road at this one; every road it could use here is
## occupied, one of them by u, which itself waits to cross to the far station.
## A road frees there and both t and u could take it, but not both. If t takes
## it (it usually outranks u), u stays, s stays, and the far station fills
## again: s waited 63 minutes. So t waits here and u goes first: u's leaving
## frees s, t's does not. Bounded by t's own category hold budget.
func _yield_to_unblocker(w,t: Train,section: String,entry: Dictionary,destination: Dictionary,available: Array,own_roads: Array) -> Dictionary:
	if t.timetable==null or not t.automatic:return {}
	var dir: int=entry.dir
	var origin:=_exit_station(w,section,-dir)
	if origin.is_empty():return {}
	if w.dispatcher().waited_seconds(w,t)>=Precedence.hold_budget(t.dispatch_priority):return {}
	var occ: Dictionary=w.occupancy()
	for s: Train in w.active_trains():
		if s==t or s.timetable==null or s.service_complete or absf(s.speed)>.1:continue
		if s.path[0].edge not in destination.platform_tracks or s.path[0].dir!=-dir:continue
		if _outbound_single(w,destination,-dir)!=section:continue
		if w.dispatcher().waited_seconds(w,s)<UNBLOCK_AFTER:continue
		# Its journey goes on through this section.
		if str(s.timetable.stops[-1].block).get_slice("_P",0)==destination.code:continue
		var suitable:=_receiving_roads(w,s,origin,s.path[0].edge,-dir,origin.platform_tracks)
		if suitable.is_empty() or suitable.any(func(r):return not occ.has(r)):continue
		# This train's own departure frees one of them: nothing to yield for.
		if suitable.any(func(r):return occ[r]==t.id):continue
		for road: String in suitable:
			var u: Train=w.trains.get(occ[road])
			if u==null or u==t or u.timetable==null or u.service_complete or absf(u.speed)>.1 or u.path[0].dir!=dir:continue
			if str(u.timetable.stops[-1].block).get_slice("_P",0)==origin.code:continue
			var for_u:=_receiving_roads(w,u,destination,entry.edge,dir,available)
			if for_u.is_empty():continue
			# Room for both: no choice to make.
			if _can_berth([{id=t.id,roads=own_roads},{id=u.id,roads=for_u}]):continue
			return {reason="Wait at %s: %s (%s) goes first, to free %s (%s) at %s" % [origin.name,u.service_name,u.id,s.service_name,s.id,destination.name],
				blockers=[{train=u.id,kind="unblocker",resource=section},{train=s.id,kind="standing",resource=destination.code}]}
	return {}

func _traps_follower(w,t: Train,origin: Dictionary,dir: int,free: Array,for_o: Array,o_eta: float) -> bool:
	var at:=Policy.chainage(w,t)
	var followers:=[]
	for f: Train in w.active_trains():
		if f==t or f.service_complete or f.timetable==null or f.path[0].dir!=dir:continue
		if f.dispatch_priority<=t.dispatch_priority:continue
		var f_at: float=preload("res://sim/line_frames.gd").seen(w.scenery.get("frames",[]),Policy.chainage(w,f),at)
		if (at-f_at)*dir<=0:continue # not behind this train
		if (preload("res://sim/line_frames.gd").seen(w.scenery.get("frames",[]),origin.s,at)-f_at)*dir<-50:continue # already past origin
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

func _receiving_roads(w,t: Train,st: Dictionary,edge: String,direction: int,free: Array,arrive: int=0) -> Array:
	return preload("res://sim/receiving_berths.gd").roads(w,t,st,edge,direction,free,arrive)

## The direction on a single line's far station's roads for a movement in
## `direction` along the line: the same, except where a further line joins that
## station with its sense reversed (LineFrames.sense; several lines only).
static func _arrival_dir(w, section_end: float, destination: Dictionary, direction: int) -> int:
	var frames: Array = w.scenery.get("frames", [])
	if frames.is_empty() or not frames[0].has("net") or Frames.slot(section_end) == Frames.slot(destination.s): return direction
	return Frames.sense(frames, section_end, destination.s, direction)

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
	# With several lines (a frame network), a station on another axis is placed
	# where it is seen from the section (a single line leaving a junction ends at
	# the junction station); the coast and Kottayam lines alone are as before.
	var frames: Array = w.scenery.get("frames", [])
	var network: bool = not frames.is_empty() and frames[0].has("net")
	# A station on the section's own axis first: unfolded through a junction, a
	# station on another line can seem nearer than the one the track reaches
	# (Shoranur's two single legs both leave its east end).
	for own in ([true, false] if network else [false]):
		for st in w.stations:
			# A halt where a junction on plain line is (Punkunnam, the Guruvayur branch's)
			# receives the single line's trains: beyond it they run on the double line.
			if st.get("through_halt", false) and not st.get("plain_junction", false): continue
			var at: float = st.s
			if own and Frames.slot(at) != Frames.slot(lo): continue
			if network and Frames.slot(at) != Frames.slot(lo): at = Frames.seen(frames, at, lo if direction == -1 else hi)
			var d: float = at-hi if direction == 1 else lo-at
			if d >= -10 and d < distance: best = st; distance = d
		if not best.is_empty(): break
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

## The mirror's approach chain of t ([signal index, distance, ...]) when
## approach_signals(w, t) would make its list from exactly this chain and keep
## nothing (mirror live, no operator signal hold, not verifying, no evaluation in
## progress); null otherwise (perf: a caller that reads only a few entries need not
## have the list made, see DispatchEngine._prepare_approach).
func approach_chain(w,t: Train):
	if _evaluating or RailWorld.verify_native or not w.native_live() or not w.dispatcher().inhibited_signals.is_empty():return null
	return w._core.approach_signals(t.path[0].edge,t.path[0].dir,t.head_s,25000.0 if w._native_geographic else 5000.0,t.id)

## approach_signals' list made from a chain approach_chain gave.
func chain_list(w,chain: PackedFloat64Array) -> Array:
	var ahead: Array=[]
	for i in range(0,chain.size(),2):ahead.append({id=w._native_signal_ids[int(chain[i])],distance=chain[i+1]})
	return ahead

func approach_signals(w,t: Train) -> Array:
	if _evaluating and _approach_cache.has(t.id):return _approach_cache[t.id]
	# Native: the same chain from the track mirror (RailTrack.approach_signals).
	# An operator signal hold is not in the mirror, so that case stays script.
	if w.native_live() and w.dispatcher().inhibited_signals.is_empty():
		var chain: PackedFloat64Array=w._core.approach_signals(t.path[0].edge,t.path[0].dir,t.head_s,25000.0 if w._native_geographic else 5000.0,t.id)
		var ahead: Array=[]
		for i in range(0,chain.size(),2):ahead.append({id=w._native_signal_ids[int(chain[i])],distance=chain[i+1]})
		if RailWorld.verify_native:
			w._native_live=false
			var held: bool=_evaluating;_evaluating=false
			if approach_signals(w,t)!=ahead:w._native_mismatch("approach_signals "+t.id)
			_evaluating=held
			w._native_live=true
		if _evaluating:_approach_cache[t.id]=ahead
		return ahead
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
		if not w.is_automatic(next.id):break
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

## A train stands at this station and its only way out is the single line this
## train is already on, coming towards it. Holding this train outside to keep a
## road for someone else then stops all three for good: the standing train
## cannot leave until this one is inside. So it is received, the standing
## train departs behind it, and its road frees for the other arrival.
func _frees_a_standing_train(w,t: Train,st: Dictionary,claims: Array,road: String) -> bool:
	if t.path.is_empty():return false
	var held:=""
	for segment in t.path:
		var section: String=w.single_line_sections.get(segment.edge,"")
		if not section.is_empty() and _exit_station(w,section,segment.dir).get("code","")==st.code:held=section;break
	if held.is_empty():return false
	for claim in claims:
		var other: Train=w.trains.get(claim.id)
		if other==null or other.path.is_empty() or absf(other.speed)>.1:continue
		if other.path[0].edge not in st.platform_tracks or other.path[0].dir==t.path[0].dir:continue
		# It has more of its journey to run, out through that section.
		if other.timetable==null or str(other.timetable.stops[-1].block).get_slice("_P",0)==st.code:continue
		if _outbound_single(w,st,other.path[0].dir)!=held:continue
		var rest: Array=claims.filter(func(c):return c.id!=claim.id)
		if _can_berth(rest+[{id=t.id,roads=[road]}]):return true
	return false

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
		var check:=_escape_capacity(w,other,st,Reversal.out_direction(other,st,other.path[0].dir),claim.roads,proposed)
		if check.is_empty():continue
		# An admitted approach already consumes a compatible receiving berth.
		# Do not strand it outside the home for an onward restriction that
		# exists with its current flexible claim too: stopping here can itself
		# block the opponent's departure. Still reject a road choice that
		# creates a new restriction, and check this arrival's own exit below.
		if admitted and not _escape_capacity(w,other,st,Reversal.out_direction(other,st,other.path[0].dir),claim.roads).is_empty():continue
		return {reason="Preserve the onward crossing route for "+other.id+" at "+st.name,
			blockers=[{train=other.id,kind="onward_capacity",resource=st.code}]+check.get("blockers",[])}
	return {}

## Trains standing at st, running against `direction`, that can go to the
## station t is leaving. t frees a berth there by departing: either it stands
## at that station now, or it has already left it into the single line towards
## st. The judgement must be the same in both states, or t could be admitted
## into the section and then refused at st's home signal, locking the line.
func _vacating(w,t: Train,st: Dictionary,direction: int,here: Array) -> Dictionary:
	var result:={}
	var section:=_outbound_single(w,st,-direction)
	if section.is_empty():return result
	var behind:=_exit_station(w,section,-direction)
	if behind.is_empty():return result
	var at_behind: bool=t.timetable!=null and t.timetable.at_stop and t.path[0].edge in behind.platform_tracks
	var in_section: bool=t.path.all(func(p):return w.single_line_sections.get(p.edge,"")==section or p.edge in behind.platform_tracks or p.edge in st.platform_tracks or not w.single_line_sections.has(p.edge))
	in_section=in_section and t.path.any(func(p):return w.single_line_sections.get(p.edge,"")==section)
	if not at_behind and not in_section:return result
	var occ: Dictionary=w.occupancy()
	var behind_claims:=_station_claims(w,behind).filter(func(c):return c.id!=t.id)
	for claim in here:
		var h: Train=w.trains.get(claim.id)
		if h==null or h==t or h.path[0].dir!=-direction:continue
		if h.path[0].edge not in st.platform_tracks:continue # standing here, not approaching
		var free: Array=behind.platform_tracks.filter(func(r):return not occ.has(r) or occ[r]==t.id)
		var roads:=_receiving_roads(w,h,behind,h.path[0].edge,-direction,free)
		if roads.is_empty():continue
		if _can_berth(behind_claims.filter(func(c):return c.id!=h.id)+[{id=h.id,roads=roads}]):result[h.id]=true
	return result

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
		# Exchange (R62): a train standing at st in the opponent's direction is
		# bound for the station t is leaving, where t's departure frees a berth
		# for it. Once t arrives it leaves, so it does not hold st indefinitely.
		var leaving:=_vacating(w,t,st,direction,here)
		if not leaving.is_empty() and _can_berth(here.filter(func(c):return not leaving.has(c.id))+[{id=other.id,roads=escape}]):return {}
		blockers.append({train=other.id,kind="exit_capacity",resource=next.code})
	if blockers.is_empty():
		if blocked_away.is_empty():return {} # no proved opposing cycle
		for id in blocked_away:
			blockers.append({train=id,kind="downstream_exit_capacity",resource=next.code})
			blockers.append_array(blocked_away[id])
		return {reason="Expect a wait before "+st.name+": preserve downstream crossing capacity beyond "+next.name,blockers=blockers}
	return {reason="Expect a wait before %s: preserve a crossing platform for opposing services at %s" % [st.name,next.name],blockers=blockers}

## Signals whose locked route can hold `road` (perf; topology only): every
## signal from which a route can run onto `road`, in either direction. A route is
## a walk from its signal (RailWorld._walk_routes: set_route copies one of the
## walks route_options keeps, a release only cuts it short), and a walk enters
## no further edge after one with a signal facing its way. So walking back from
## `road` through the edges that meet at each node, past those with no signal
## facing the way of travel, reaches every such signal; the switch blades and
## one-way roads that a walk must also respect are not checked, so the list may
## name more signals than can hold `road`, never fewer (none for a road that is
## not an edge: no walk runs onto one). Kept per road while the layout is the same
## size (edges, nodes, switches, signals).
var _road_signals := {}
var _road_signals_key: Array = []
func road_signals(w, road: String) -> Array:
	var key: Array=[w.graph.edges.size(),w.graph.nodes.size(),w.graph.switches.size(),w.signals.size()]
	if key!=_road_signals_key:
		_road_signals={};_road_signals_key=key
	var known=_road_signals.get(road)
	if known!=null:return known
	if not w.graph.edges.has(road):return []
	var found:={}
	var seen:={}
	var queue:=[[road,1],[road,-1]]
	while not queue.is_empty():
		var state: Array=queue.pop_back()
		var edge: String=state[0];var dir: int=state[1]
		if seen.has(edge+"|"+str(dir)):continue
		seen[edge+"|"+str(dir)]=true
		var node: String=w.graph.entry_node(edge,dir)
		for other: String in w.graph.nodes[node].edges:
			if other==edge:continue
			for along: int in [1,-1]:
				if w.graph.exit_node(other,along)!=node:continue
				var here: Array=w._signals_on.get(w._key(other,along),[])
				if here.is_empty():queue.append([other,along])
				else:
					for sid: String in here:found[sid]=true
	var result: Array=found.keys()
	_road_signals[road]=result
	return result
