extends RefCounted
## Terminal unloading and signalled empty-stock workings. No teleport/removal.
const Berth := preload("res://sim/berth_clearance.gd")
const Timetable := preload("res://sim/timetable.gd")
const UNLOAD_SECONDS := 90.0
## Pause between searches for a stabling road when none can be reached.
const RETRY_SECONDS := 30.0

static func terminal_road_compatible(w, station: Dictionary, road: String, direction: int, via: Array = []) -> bool:
	if w.depots.is_empty() or not w.scenery.get("geographic",false):return true
	if preload("res://sim/line_frames.gd").tracks_beyond(w,station,direction)<2:return true
	# A train that comes in through a junction at the station's fan (Shoranur's
	# Palakkad junction, `anchor: "fan"`) can reach only that lane's roads; it
	# leaves again through the crossovers at the far end. `via`: its route, or
	# the edge it approaches on (on the other line's axis).
	if station.has("fan_leads") and not via.is_empty():
		const Frames := preload("res://sim/line_frames.gd")
		for part in via:
			if str(part.edge) in station.fan_leads:return true
			if Frames.slot(float(w.graph.edges[part.edge].get("chainage_start",0.0)))!=Frames.slot(float(station.s)):return true
	# A terminal still needs its forward empty-stock exit. Putting a northbound
	# arrival on the D side at TVC traps it against an approaching southbound
	# train on the same lead. Preserve the outgoing lane on a double line;
	# single-line loops and route-boundary terminal alternatives remain usable.
	var lane: String=station.get("platform_details",{}).get(road,{}).get("lane","")
	return lane not in ["D","U"] or lane==("D" if direction>0 else "U")

static func active(t: Train) -> bool:
	return t.depot.get("phase", "") == "working"

static func finished(w, t: Train) -> bool:
	if t.lifecycle=="exited":return preload("res://sim/boundary_services.gd").cleared(w,t)
	return t.service_complete and (w.depots.is_empty() or t.depot.get("phase", "") == "stabled")

static func update(w, t: Train) -> void:
	if t.depot.get("phase","")=="positioning":
		preload("res://sim/depot_starts.gd").update(w,t)
		return
	if preload("res://sim/boundary_services.gd").has_exit(t):return
	if w.depots.is_empty() or t.timetable == null: return
	if active(t):
		if not t.timetable.complete(): return
		var road: String=t.depot.road
		# The entire rake must be beyond the fouling point; a head arrival alone
		# cannot release the main line or mark a service as safely stabled.
		if t.path.size()!=1 or t.path[0].edge!=road or not Berth.fits(w,t,road,t.head_s,t.path[0].dir,false):return
		t.depot.phase="stabled";t.depot.stabled_at=w.clock_seconds()
		t.status="Stabled in "+t.depot.name;t.controller=-1.0
		return
	if not t.service_complete or t.depot.get("phase", "")=="stabled":return
	if t.depot.is_empty():
		t.completed_timetable=t.timetable
		t.depot={phase="unloading",release=w.clock_seconds()+UNLOAD_SECONDS}
		t.controller=-1.0
	if w.clock_seconds()<t.depot.release:
		t.status="Service complete · waiting for a reachable depot berth" if t.depot.get("waiting",false) else "Service complete · unloading before depot"
		return
	if preload("res://sim/passenger_service.gd").departure_blocked(t):return
	if preload("res://sim/passenger_service.gd").awaiting_doors(w,t):
		t.status="Service complete · open the doors to unload";return
	# A terminus whose rakes stand on its own roads until their next working
	# (`stable_in_place`, Guruvayur: nothing to stable on beyond the buffer stops,
	# docs/guruvayur-line.md): stabled where it stands.
	var here: Dictionary=preload("res://sim/priority_dispatch.gd").station(w,t.path[0].edge)
	if here.get("stable_in_place",false) and t.path.size()==1 and t.path[0].edge in here.get("platform_tracks",[]):
		t.depot.merge({phase="stabled",stabled_at=w.clock_seconds(),road=t.path[0].edge,name=str(here.name)},true)
		t.status="Stabled at "+str(here.name);t.controller=-1.0
		return
	var choice:=choose(w,t)
	# A station's mapped yard behind the rake: change ends first (sim/yard_turn.gd).
	var turn:=preload("res://sim/yard_turn.gd").offer(w,t,choice)
	if not turn.is_empty():
		preload("res://sim/yard_turn.gd").start(w,t,turn);return
	if choice.is_empty():
		# Look again in half a minute, not on every step: the search measures
		# the way to every stabling road on the map (the 30 Nov 2026 Shoranur
		# slowdown, where no depot could be reached at all).
		t.depot.waiting=true;t.depot.release=w.clock_seconds()+RETRY_SECONDS
		t.status="Service complete · waiting for a reachable depot berth"
		return
	# Reserve the final berth before departure. Other empty-stock workings may
	# queue at signals but can never claim the same eventual stabling road.
	w.depot_reservations[choice.road]=t.id
	var tt:=Timetable.new()
	tt.departure=w.clock_seconds()
	var dir: int=t.path[0].dir
	tt.stops=[{block=t.path[0].edge,name="Terminal unloading",direction=dir,s=t.head_s,minutes_from_origin=0.0,dwell_minutes=0.0},
		{block=choice.road,name=choice.name,direction=choice.direction,s=choice.s,minutes_from_origin=choice.distance/600.0+2.0,dwell_minutes=0.0}]
	tt.actual_arrivals.assign([w.clock_seconds(),-1.0]);tt.actual_departures.assign([-1.0,-1.0])
	t.timetable=tt;t.depot.merge(choice,true);t.depot.phase="working"
	t.depot.was_automatic=t.automatic;t.automatic=true;t.dispatch_priority=15
	t.status="Empty stock to "+choice.name
	w.dispatch_holds.erase(t.id)
	w.dispatcher().platform_preferences.erase(t.id)

static func choose(w, t: Train) -> Dictionary:
	var selected:={};var shortest:=INF
	var occ: Dictionary=w.occupancy()
	# The nearest road is at the train's own station whenever one there can be
	# reached, so those are measured first; the whole map only if none can.
	# Measuring the way to every stabling road cost half a second a train on
	# the map continued to Kozhikode.
	var here: String=preload("res://sim/priority_dispatch.gd").station(w,t.path[0].edge).get("code","")
	for local in [true,false]:
		for road: String in w.depots:
			if w.depot_reservations.has(road) or occ.has(road):continue
			var entry: Dictionary=w.depots[road]
			if (entry.get("station","")==here and not here.is_empty())!=local:continue
			if Berth.capacity(w,road,false)<t.length:continue
			var stop:={block=road,direction=entry.direction,s=Berth.marker(w,t,road,entry.direction,false)}
			var distance: float=w._stop_distance(t.path[0].edge,t.path[0].dir,t.head_s,stop,[])
			if distance<shortest:
				shortest=distance;selected={road=road,name=entry.name,direction=entry.direction,s=stop.s,distance=distance}
		if not selected.is_empty():break
	return selected
