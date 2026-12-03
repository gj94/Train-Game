extends RefCounted
## Services that start on the map come out of a depot (Job C Stage 2, rule
## `depot_starts`). Before departure the empty rake is put on a depot road behind
## its departure direction, one with an exit signal, and runs from there to the
## highest-numbered free passenger platform as an empty move of the lowest
## priority. It is the service's own train: its call 0 moves to that platform and
## the train runs to it like any call (index 0, not yet at the stop), so the
## booked departure, the saved state and the audit stay as they are.
##
## When: LEAD before departure, which leaves several minutes in hand for a move of
## about two kilometres; EARLY_LEAD when the station keeps SPARE_PLATFORMS other
## platforms free anyway. With no depot road or platform by PREPARATION before
## departure (service_lifecycle), the service appears at its booked platform as
## before. Kottayam and Aluva have no depot and portal entries come in from beyond
## the map: both are left as they are.
const Berth := preload("res://sim/berth_clearance.gd")
const Policy := preload("res://sim/priority_dispatch.gd")
const LEAD := 720.0
const EARLY_LEAD := 1200.0
## A depot whose way out crosses a single line (Thiruvananthapuram Central's south
## depot, Alappuzha's): the rake waits there for a gap in the line's traffic at
## the lowest priority, so it comes out earlier (2 Dec 2026: S030's rake waited 30
## minutes for the Nemom line and left 26 minutes late).
const SINGLE_LINE_LEAD := 1200.0
const SINGLE_LINE_EARLY_LEAD := 1800.0

## [lead, early lead] for a rake coming out of one of oads.
static func leads(w, roads: Array) -> Array:
	if not w.scenery.has("depot_exit_single"):w.scenery.depot_exit_single = {}
	var known: Dictionary = w.scenery.depot_exit_single
	for road: String in roads:
		if not known.has(road):
			known[road] = w.route_options(road + "-X").any(func(option): return option.edges.any(func(e): return w.single_line_sections.has(e.edge)))
		if known[road]:return [SINGLE_LINE_LEAD, SINGLE_LINE_EARLY_LEAD]
	return [LEAD, EARLY_LEAD]
const SPARE_PLATFORMS := 2
## The lowest priority on the map, as the empty workings into a depot.
const EMPTY_PRIORITY := 15

static func positioning(t: Train) -> bool:
	return t.depot.get("phase", "") == "positioning"

static func enabled(w) -> bool:
	return w.dispatcher().rules.get("depot_starts", false)

## Depot roads at `code` with an exit signal, for a train leaving in `dir`: the
## depot lies behind it, so its trains go in towards the buffer the other way.
static func exits(w, code: String, dir: int) -> Array:
	var result: Array = []
	for road: String in w.depots:
		var entry: Dictionary = w.depots[road]
		if entry.station == code and int(entry.direction) == -dir and w.signals.has(road + "-X"): result.append(road)
	return result

## Stations with a depot, for the terminal platform choice.
static func depot_station(w, code: String) -> bool:
	if not w.scenery.has("depot_stations"):
		var codes := {}
		for road: String in w.depots: codes[w.depots[road].station] = true
		w.scenery.depot_stations = codes
	return w.scenery.depot_stations.has(code)

## Puts a service whose departure is near on a depot road, if it can start from
## one now. Returns true when it did.
static func try_start(w, t: Train, seen = null) -> bool:
	if seen == null: seen = {}
	if not enabled(w) or t.timetable == null: return false
	var origin: Dictionary = t.timetable.stops[0]
	if origin.has("boundary"): return false
	var st: Dictionary = Policy.station(w, origin.block)
	if st.is_empty() or st.get("through_halt", false): return false
	var roads := exits(w, st.code, int(origin.direction))
	if roads.is_empty(): return false
	var lead := leads(w, roads)
	if w.clock_seconds() < t.timetable.departure - float(lead[1]): return false
	var early: bool = w.clock_seconds() < t.timetable.departure - float(lead[0])
	var plan := _plan(w, t, st, roads, int(origin.direction), early, seen)
	if plan.is_empty(): return false
	_start(w, t, plan)
	return true

## A platform road nobody is using or about to use, and the free platform roads.
## What it reads of the railway comes from `seen` (service_lifecycle.gd). Fewer
## than `needed` free roads are as good as none to the caller, so the locked
## routes are looked at only once that many roads pass every other test (perf:
## each test is the one made before, and when the list is made it is the same).
static func _free_platforms(w, st: Dictionary, t: Train, seen: Dictionary, needed: int = 1) -> Array:
	var Life := preload("res://sim/service_lifecycle.gd")
	var occupied: Dictionary = Life.seen_occupancy(w, seen)
	var calling: Dictionary = Life.seen_calling(w, seen)
	var future = w.dispatcher().future_clearances
	var unlocked: Array = []
	for road: String in st.platform_tracks:
		if st.platform_details.get(road, {}).get("platform_width", 0) <= 0: continue
		if occupied.has(road) or _called(calling, road, t): continue
		if not future.owner(road).is_empty(): continue
		unlocked.append(road)
	if unlocked.size() < needed: return []
	var reserved: Dictionary = Life.seen_reserved(w, seen)
	var free: Array = []
	for road: String in unlocked:
		if not reserved.has(road): free.append(road)
	return free

## Whether an active service other than t calls next at `road`.
static func _called(calling: Dictionary, road: String, t: Train) -> bool:
	for other: Train in calling.get(road, []):
		if other != t: return true
	return false

static func _number(road: String) -> int:
	return int(road.get_slice("_P", 1))

static func _plan(w, t: Train, st: Dictionary, roads: Array, dir: int, early: bool, seen: Dictionary) -> Dictionary:
	var free := _free_platforms(w, st, t, seen, SPARE_PLATFORMS + 1 if early else 1)
	if free.is_empty() or (early and free.size() < SPARE_PLATFORMS + 1): return {}
	# This train's own side first (the lane of its departure direction, also towards
	# a single line: crossing the station to leave cost M021 38.7 min at
	# Thiruvananthapuram Central, 2 Dec 2026), then the highest-numbered;
	# so that it does not cross the other main to leave.
	var own_lane: String = "D" if dir == 1 else "U"
	var double := true
	free.sort_custom(func(a, b):
		var sa: bool = not double or str(st.platform_details[a].get("lane", own_lane)) == own_lane
		var sb: bool = not double or str(st.platform_details[b].get("lane", own_lane)) == own_lane
		return sa if sa != sb else _number(a) > _number(b))
	var Life := preload("res://sim/service_lifecycle.gd")
	var occupied: Dictionary = Life.seen_occupancy(w, seen)
	var future = w.dispatcher().future_clearances
	var depots: Array = []
	for road: String in roads:
		if occupied.has(road) or w.depot_reservations.has(road) or not future.owner(road).is_empty(): continue
		if Berth.capacity(w, road, false) < t.length: continue
		# In a locked route (was: any routed signal's route has it).
		if Life.seen_reserved(w, seen).has(road): continue
		depots.append(road)
	if depots.is_empty(): return {}
	var following: Dictionary = t.timetable.stops[1]
	for platform: String in free:
		var s: float = Berth.marker(w, t, platform, dir)
		if not Berth.fits(w, t, platform, s, dir): continue
		var best := {}
		for road: String in depots:
			for option in w.route_options(road + "-X"):
				var last: Dictionary = option.edges[-1]
				if last.edge != platform or last.dir != dir: continue
				if best.is_empty() or option.cost < best.cost: best = {depot = road, platform = platform, s = s, cost = option.cost}
		if best.is_empty(): continue
		if is_inf(w._stop_distance(platform, dir, w.graph.entry_s(platform, dir), following, [])): continue
		best.early = early
		return best
	return {}

static func _start(w, t: Train, plan: Dictionary) -> void:
	var tt = t.timetable
	var origin: Dictionary = tt.stops[0]
	var booked: String = origin.block
	var booked_s: float = origin.s
	origin.block = plan.platform
	origin.s = plan.s
	var sig: Dictionary = w.signals[plan.depot + "-X"]
	w.place_train(t, plan.depot, sig.s - sig.dir * Berth.SIGNAL_MARGIN, int(sig.dir))
	tt.index = 0
	tt.at_stop = false
	tt.missed_stop = false
	t.speed = 0.0
	t.controller = -1.0
	t.eta_calls = {}
	t.forecast_calls = {}
	t.depot = {phase = "positioning", road = plan.depot, booked = booked, booked_s = booked_s, priority = t.dispatch_priority, since = w.clock_seconds()}
	t.dispatch_priority = EMPTY_PRIORITY
	t.lifecycle = "active"
	t.status = "Empty stock from " + str(w.depots[plan.depot].name) + " to " + plan.platform

## The rake has stopped at its platform: it is the service again.
static func update(w, t: Train) -> void:
	if not positioning(t) or t.timetable == null or not t.timetable.at_stop: return
	t.dispatch_priority = int(t.depot.priority)
	t.depot.clear()
	t.status = "Preparing for booked departure"

## A service standing at its origin platform more than PREPARATION before its
## departure. Before Stage 2 it would not have been on the map yet: the hold
## policy and the forecast leave it out until then, as they did, and only its
## platform counts as taken (cost of the dispatcher step, 2 Dec 2026).
static func standing_start(w, t: Train) -> bool:
	var tt = t.timetable
	return tt != null and tt.index == 0 and tt.at_stop and tt.release_time() - w.clock_seconds() > preload("res://sim/service_lifecycle.gd").PREPARATION
