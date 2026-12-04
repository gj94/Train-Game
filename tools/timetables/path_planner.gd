extends RefCounted
## Offline train-path planner for an authored operating day (26 Nov 2026).
## Trains are inserted in precedence order. A later (lower-ranked) train never
## disturbs an earlier one: it is given booked holds at its own calls so that
## it is overtaken in a loop, crosses opposing trains at crossing stations and
## keeps a headway behind the train ahead. The result is a booked plan only;
## the live dispatcher still decides every route.
##
## Station model (from the railway): roads per direction that can hold the
## train, and whether each inter-station segment is single line. Runs of
## single-line segments between stations with at least two roads are single
## blocks, which hold one train at a time.

const HEADWAY := 180.0       # seconds between same-direction trains at a station
## A Vande Bharat gets a clear road: a lower-ranked train must be this far
## ahead of it at every station, or stand in a loop while it passes (Nov 2026).
const VB_CLEAR := 330.0
const LONG_STAND := 2700.0   # seconds; single booked waits beyond this cost extra
const BLOCK_MARGIN := 60.0   # seconds a single-line block stays protected after clearing
const MAX_ITERATIONS := 400

var stations: Array = []     # {code, s, roads={1:n,-1:n}, total}
var single: Array = []       # single[i] true when station i..i+1 is single line
var speeds: Array = []       # m/s allowance for segment i at its full line speed
var lines: Array = []        # m/s line speed of segment i
## Speed restrictions by running direction: {1: [[from, to, limit m/s]], -1: [...]}.
var restrictions := {1: [], -1: []}
var direction := 1           # running direction of the train being timed
var accel := .3              # m/s² of the train being timed, for restriction losses
var planned: Array = []      # fixed train plans
var axis_limit := INF        # chainages from here on belong to the second line
var unresolved: Array = []
var log: Array = []      # every resolved conflict, for authoring reports
## Terminal platforms (Round the Clock, 4 Dec 2026). Off (empty) for every other
## day. At the stations listed (station index -> most trains present at once),
## a train that starts there holds a platform from `terminal_lead` seconds before
## it leaves (its rake comes out of the depot to board), and a train that ends
## there holds one for `terminal_clear` seconds after it arrives (unloading and
## clearing to the depot); both count in the station's capacity like standing
## trains, and the limit there is never more than the listed number. Without it
## the planner saw a terminal as empty, so departures and arrivals bunched at
## Thiruvananthapuram Central and Ernakulam and their rakes waited for platforms.
var terminal_capacity := {}
var terminal_lead := 720.0
var terminal_clear := 480.0
## Count trains booked to stop against the platform faces (Round the Clock,
## 4 Dec 2026): the dispatcher receives a train with a booked stop, a technical
## one to cross or be overtaken included, only on a road with a platform
## (sim/receiving_berths.gd); a loop without one takes only a passing train.
## Off: every usable road counts, as before. Kumbalam has three roads and one
## face: a mail booked to cross a local standing there waited outside, up to
## 31 minutes.
var face_limits := false
## Several lines (the new day, 5 Dec 2026). Only trains with `general` (built from
## a route over any lines, kerala_overtakes.gd route rows) use these; with none
## planned, the planner is unchanged.
## A general train's nodes are given (`gnodes`), each with `dir`, its running
## direction on its own line's axis; across a junction a node carries `leg_m` and
## `leg_mps` (the run from the node before, timed at that speed and `leg_share`).
## Same-direction rules apply where two trains' nodes run the same way, single
## line blocks by the station pairs they cover, whichever way each train runs.
## Single-line junction sections (station index pair "a|b", a < b) that are not
## neighbours in the station list.
var pair_single := {}
## Time-of-day limits by running direction: [from, to, day m/s, night m/s, length
## factor] (the Walayar ghat: night from 18:00 to 06:00; line B is longer).
var timed := {1: [], -1: []}
var clock := 0.0
## Terminal platforms counted only when a general train is planned (code index ->
## most trains at once), as terminal_capacity.
var general_terminals := {}

func _init(station_rows: Array, single_segments: Array, segment_speeds: Array, line_speeds: Array = []) -> void:
	stations = station_rows
	single = single_segments
	speeds = segment_speeds
	lines = line_speeds

## Departure slots tried around the authored time, nearest first (minutes).
const SLOTS := [0, 5, -5, 10, -10, 15, -15, 20, -20, 30, -30, 45, -45, 60, -60, 75, -75, 90, -90]
## Booked-wait budget per train by precedence (minutes), as the dispatcher's.
static func budget(priority: int) -> float:
	return 10.0 if priority >= 90 else (20.0 if priority >= 70 else (40.0 if priority >= 50 else 60.0))

## train: {id, direction, priority, departure (s), calls: [{station (index or -1), s, dwell, boundary}],
##   accel_s, decel_s}. Returns the plan stored for the train.
func add(train: Dictionary) -> Dictionary:
	var limit := budget(train.get("priority", 0)) * 60.0
	var best := {}
	for slot in train.get("slots", SLOTS.slice(0, 9) if train.get("fixed", false) else SLOTS):
		var moved: float = float(train.departure) + slot * 60.0
		# An attached leg (explicit slots) may start after midnight, following
		# the service it continues.
		if moved < 0.0 or (moved >= 86400.0 and not train.has("slots")):continue
		var attempt := _attempt(train, slot * 60.0, limit * 3.0)
		if attempt.is_empty():continue
		# Overtake-led day: being passed in a loop is the point, so each planned
		# pass earns fifteen minutes, while waits beyond the budget cost double.
		attempt.passes = _passes_general(train, attempt.nodes, attempt.plan) if train.get("general", false) else _passes(train.direction, attempt.nodes, attempt.plan)
		# One very long stand (over 45 min) is penalised on top: a booked
		# sidelining should feel like a wait for a train, not an abandonment.
		var long_stand := 0.0
		for h in attempt.holds.values():long_stand += maxf(0.0, h - LONG_STAND)
		attempt.cost = attempt.waited + 4.0 * maxf(0.0, attempt.waited - limit) + 4.0 * long_stand + absf(slot) * 60.0 * .5 - 900.0 * attempt.passes + (0.0 if attempt.resolved else 1e9)
		# A train keeping its departure (`keep`, the new day's own trains): a move
		# costs two minutes of waiting a minute and earns nothing for passes.
		if train.get("keep", false):attempt.cost += absf(slot) * 60.0 * 1.5 + 900.0 * attempt.passes
		if best.is_empty() or attempt.cost < best.cost:best = attempt
	if not best.resolved:unresolved.append({train=train.id, conflict=best.conflict})
	log.append_array(best.log)
	var plan: Dictionary = best.plan
	plan.id = train.id
	plan.direction = train.direction
	plan.priority = train.get("priority", 0)
	plan.holds = best.holds
	plan.start_shift = best.shift
	plan.slot = best.slot
	plan.nodes = best.nodes
	if train.get("general", false):plan.general = true
	plan.index = {}
	for i in best.nodes.size():
		if best.nodes[i].station >= 0:plan.index[best.nodes[i].station] = i
	planned.append(plan)
	return plan

## Planned trains that pass this attempt (order change at a shared station).
func _passes(direction: int, nodes: Array, plan: Dictionary) -> int:
	var n := 0
	for other in planned:
		if other.direction != direction:continue
		for i in nodes.size():
			if nodes[i].station < 0:continue
			var j: int = other.index.get(nodes[i].station, -1)
			if j < 0:continue
			if (plan.arr[i] < other.arr[j]) != (plan.dep[i] < other.dep[j]):
				n += 1
				break
	return n

## _passes for a general train: order changes at shared stations run the same way.
func _passes_general(train: Dictionary, nodes: Array, plan: Dictionary) -> int:
	var n := 0
	for other in planned:
		for i in nodes.size():
			if nodes[i].station < 0:continue
			var j: int = other.index.get(nodes[i].station, -1)
			if j < 0 or _dir(train, nodes[i]) != int(other.nodes[j].get("dir", other.direction)):continue
			if (plan.arr[i] < other.arr[j]) != (plan.dep[i] < other.dep[j]):
				n += 1
				break
	return n

## A node's running direction on its own axis (a general train's), else the train's.
static func _dir(train: Dictionary, node: Dictionary) -> int:
	return int(node.get("dir", train.direction))

func _attempt(train: Dictionary, slot: float, give_up: float) -> Dictionary:
	var nodes := _nodes(train)
	var holds := {}
	var shift := slot
	var plan := {}
	var tried := {}
	var entries := []
	var waited := 0.0
	var conflict := {}
	for _i in MAX_ITERATIONS:
		plan = _times(train, nodes, holds, shift)
		conflict = _first_conflict(train, nodes, plan)
		if conflict.is_empty():break
		var key := "%s|%d|%d" % [conflict.kind, conflict.node, int(conflict.delay)]
		var at := _hold_node(train, nodes, plan, conflict)
		if at < 0 or tried.get(key, 0) > 6:break
		tried[key] = tried.get(key, 0) + 1
		var delay: float = ceilf(maxf(conflict.delay, 60.0) / 60.0) * 60.0
		entries.append({train=train.id, kind=conflict.kind, at=_code(nodes[at].station), where=_code(nodes[conflict.node].station), other=conflict.other, delay=delay / 60.0})
		if at == 0 and nodes[0].call:shift += delay
		else:holds[at] = holds.get(at, 0.0) + delay
		waited += delay
		if waited > give_up:break
	return {plan=plan, holds=holds, shift=shift, slot=slot, nodes=nodes, waited=waited, resolved=conflict.is_empty(), conflict=conflict, log=entries}
# Every station passed between the first and last call, in running order.
func _nodes(train: Dictionary) -> Array:
	if train.has("gnodes"):return train.gnodes.duplicate(true)
	var calls: Array = train.calls
	if train.has("path"):
		# A train via the second line names every station it passes, in order.
		var called := {}
		for c in calls:
			if c.station >= 0:called[c.station] = c
		var listed := []
		for p: Dictionary in train.path:
			var c = called.get(p.station)
			var end: bool = p.station == train.path[0].station or p.station == train.path[-1].station
			var node := {station=p.station, s=p.s, call=c != null, dwell=0.0 if c == null or end else float(c.dwell), boundary=""}
			if p.has("s_k"):node.s_k = p.s_k
			if p.get("apart", false):node.apart = true
			listed.append(node)
		return listed
	var first: float = calls[0].s
	var last: float = calls[-1].s
	var low := minf(first, last); var high := maxf(first, last)
	var by_station := {}
	for c in calls:
		if c.station >= 0:by_station[c.station] = c
	var nodes := []
	nodes.append({station=calls[0].station, s=first, call=true, dwell=0.0, boundary=calls[0].get("boundary", "")})
	var order := range(stations.size())
	if train.direction < 0:order.reverse()
	for i in order:
		if i == calls[0].station or i == calls[-1].station:continue
		var st: Dictionary = stations[i]
		if st.s <= low or st.s >= high:continue
		var c = by_station.get(i)
		nodes.append({station=i, s=st.s, call=c != null, dwell=float(c.dwell) if c != null else 0.0, boundary=""})
	nodes.append({station=calls[-1].station, s=last, call=true, dwell=0.0, boundary=calls[-1].get("boundary", "")})
	return nodes

func _segment_seconds(a: float, b: float) -> float:
	var low := minf(a, b); var high := maxf(a, b); var seconds := 0.0; var covered := 0.0
	for i in stations.size() - 1:
		# The last coast station and the second line's first are not neighbours:
		# that entry is the junction section, on the second line's axis only.
		var from: float = stations[i].s
		if from < axis_limit and stations[i + 1].s >= axis_limit:from = axis_limit
		var metres := maxf(0.0, minf(high, stations[i + 1].s) - maxf(low, from))
		covered += metres
		# A train capped below the line speed runs proportionally slower.
		var factor := 1.0 if lines.is_empty() else minf(1.0, cap / lines[i])
		seconds += metres / (speeds[i] * factor)
	# Beyond the last listed station: the second line's final section when
	# the layout has one, otherwise a portal approach at 70 km/h.
	if speeds.size() >= stations.size() and low >= axis_limit:
		seconds += maxf(0.0, high - low - covered) / (speeds[-1] * (1.0 if lines.is_empty() else minf(1.0, cap / lines[-1])))
	else:
		seconds += maxf(0.0, high - low - covered) / (70.0 / 3.6)
	# Curves and work sites: slower running through them, plus the time lost
	# braking down to the limit and accelerating away again.
	for r: Array in restrictions.get(direction, []):
		var overlap := minf(high, r[1]) - maxf(low, r[0])
		if overlap <= 0.0:continue
		var i := _segment_at((maxf(low, r[0]) + minf(high, r[1])) * .5)
		var share: float = speeds[i] / lines[i] if not lines.is_empty() else 1.0
		var top := minf(cap, lines[i] if not lines.is_empty() else cap)
		if r[2] >= top:continue
		seconds += overlap / (share * r[2]) - overlap / (share * top)
		seconds += (top - r[2]) * (top - r[2]) / (2.0 * top) * (1.0 / accel + 1.0 / .6)
	for r: Array in timed.get(direction, []):
		var overlap := minf(high, r[1]) - maxf(low, r[0])
		if overlap <= 0.0:continue
		var night: bool = fposmod(clock, 86400.0) >= 64800.0 or fposmod(clock, 86400.0) < 21600.0
		var limit: float = r[3] if night else r[2]
		var i := _segment_at((maxf(low, r[0]) + minf(high, r[1])) * .5)
		var share: float = speeds[i] / lines[i] if not lines.is_empty() else 1.0
		var top := minf(cap, lines[i] if not lines.is_empty() else cap)
		if limit >= top:continue
		seconds += overlap * float(r[4]) / (share * limit) - overlap / (share * top)
		seconds += (top - limit) * (top - limit) / (2.0 * top) * (1.0 / accel + 1.0 / .6)
	return seconds * pace

func _segment_at(s: float) -> int:
	for i in stations.size() - 1:
		if s <= stations[i + 1].s:
			# Beyond the coast's last station (its south portal approach), not the
			# second line's junction section.
			return i - 1 if s < axis_limit and stations[i + 1].s >= axis_limit else i
	return stations.size() - 2

## Running-time factor for the train being timed (VBs run nearer line speed).
var pace := 1.0
## Speed cap (m/s) of the train being timed.
var cap := INF

## Gap a lower-ranked train must keep ahead of a planned one.
static func clearance(mine: int, theirs: int) -> float:
	return VB_CLEAR if theirs >= 90 and mine < 90 else HEADWAY

func _times(train: Dictionary, nodes: Array, holds: Dictionary, shift: float) -> Dictionary:
	var arr := []; var dep := []
	var t: float = float(train.departure) + shift
	pace = float(train.get("pace", 1.0))
	cap = float(train.get("cap", INF))
	direction = int(train.direction)
	accel = float(train.get("accel", .3))
	for i in nodes.size():
		var n: Dictionary = nodes[i]
		if i > 0 and n.has("leg_m"):
			# A general train across a junction (or to a portal): the leg as given.
			t += float(n.leg_m) / (minf(cap, float(n.leg_mps)) * float(n.get("leg_share", .856))) * pace
			if nodes[i - 1].call and nodes[i - 1].boundary.is_empty():t += train.accel_s
			if n.call and n.boundary.is_empty():t += train.decel_s
		elif i > 0:
			# Across a junction both ends are measured on the second line's axis.
			var a: float = nodes[i - 1].s; var b: float = n.s
			if (a >= axis_limit) != (b >= axis_limit):
				if a < axis_limit:a = nodes[i - 1].get("s_k", a)
				else:b = n.get("s_k", b)
			if n.has("dir"):direction = int(n.dir)
			clock = t
			t += _segment_seconds(a, b)
			if nodes[i - 1].call and nodes[i - 1].boundary.is_empty():t += train.accel_s
			if n.call and n.boundary.is_empty():t += train.decel_s
		arr.append(t)
		if n.call and i > 0 and i < nodes.size() - 1:t += n.dwell + holds.get(i, 0.0)
		elif i == 0:t += holds.get(0, 0.0)
		dep.append(t)
	return {arr=arr, dep=dep}

func _code(station: int) -> String:
	return "portal" if station < 0 else stations[station].code

func _index_of(nodes: Array, station: int) -> int:
	for i in nodes.size():
		if nodes[i].station == station:return i
	return -1

func _roads(station: int, direction: int) -> int:
	if station < 0:return 99
	var st: Dictionary = stations[station]
	return st.total if _is_single_station(station) else st.roads[direction]

## A train can wait here: a second road to pass it and a platform face.
func _holdable(station: int, direction: int) -> bool:
	if station < 0:return false
	return _roads(station, direction) >= 2 and stations[station].loops[direction] >= 1

## A train can stand here while nobody needs to pass it in its own direction:
## crossing an opposing train or keeping its distance behind the train ahead.
func _can_wait(station: int, direction: int) -> bool:
	if station < 0:return false
	return stations[station].faces[direction] >= 1 and stations[station].total >= 2

func _is_single_station(station: int) -> bool:
	return (station > 0 and single[station - 1]) or (station < single.size() and single[station])

## Single-line blocks this train crosses: runs of single-line segments
## between stations that have at least two roads.
func _seg_single(nodes: Array, i: int) -> bool:
	var a: int = nodes[i].station; var b: int = nodes[i + 1].station
	if a < 0 or b < 0:return false
	# Stations that are not neighbours are joined through a junction (double),
	# unless it is a further line's single junction section.
	if absi(a - b) != 1:return bool(pair_single.get("%d|%d" % [mini(a, b), maxi(a, b)], false))
	return single[mini(a, b)]

func _blocks(nodes: Array, plan: Dictionary) -> Array:
	var out := []
	var entry := -1
	var keys := []
	for i in nodes.size() - 1:
		if not _seg_single(nodes, i):continue
		if entry < 0:
			entry = i; keys = []
		keys.append("%d|%d" % [mini(nodes[i].station, nodes[i + 1].station), maxi(nodes[i].station, nodes[i + 1].station)])
		var b: int = nodes[i + 1].station
		if i + 1 == nodes.size() - 1 or stations[b].total >= 2 or not _seg_single(nodes, i + 1):
			var x: int = nodes[entry].station; var y: int = b
			out.append({entry=entry, exit=i + 1, lo=mini(x, y), hi=maxi(x, y), start=plan.dep[entry], end=plan.arr[i + 1], keys=keys})
			entry = -1
	return out
func _first_conflict(train: Dictionary, nodes: Array, plan: Dictionary) -> Dictionary:
	var best := {}
	var my_blocks := _blocks(nodes, plan)
	# `ignore` names the other half of the same physical train (a leg attached
	# to an already planned service).
	var others: Array = planned.filter(func(o):return o.id not in train.get("ignore", []))
	for other in others:
		var c := _conflict_with(train, nodes, plan, my_blocks, other)
		if not c.is_empty() and (best.is_empty() or c.time < best.time):best = c
	# Station capacity: standing trains at each call (and, at the terminals
	# listed in terminal_capacity, at this train's first and last calls too).
	for i in range(0 if not terminal_capacity.is_empty() else 1, nodes.size() if not terminal_capacity.is_empty() else nodes.size() - 1):
		var n: Dictionary = nodes[i]
		if n.station < 0:continue
		var terminal: bool = terminal_capacity.has(n.station) or (train.get("general", false) and general_terminals.has(n.station))
		var mydir := _dir(train, n)
		if (i == 0 or i == nodes.size() - 1) and not (terminal and n.call):continue
		# Shared roads: a single-line station, or a double-line one whose
		# crossovers let both directions use every road.
		var single_station: bool = _is_single_station(n.station) or bool(stations[n.station].get("shared", false))
		var a: float = plan.arr[i]; var d: float = plan.dep[i] if n.call else plan.arr[i] + 30.0
		if terminal:
			var mine := _occupied(nodes, plan, i)
			a = mine[0]; d = mine[1]
		var present := []
		for other in others:
			var j: int = other.index.get(n.station, -1)
			if j < 0:continue
			var odir := int(other.nodes[j].get("dir", other.direction))
			if not single_station and odir != mydir:continue
			var oa: float = other.arr[j]; var od: float = other.dep[j]
			if not other.nodes[j].call:od = oa + 30.0
			if terminal:
				var theirs := _occupied(other.nodes, other, j)
				oa = theirs[0]; od = theirs[1]
			if oa < d and od > a:present.append([maxf(oa, a), od, odir == mydir, other.nodes[j].call])
		if present.is_empty():continue
		# Most other trains present at once while we are here: same-direction
		# trains share the roads reachable in our direction, and at a
		# single-line station everybody shares the station's roads.
		var limits := [[true, stations[n.station].roads[mydir], false]]
		if single_station:limits.append([false, stations[n.station].total, false])
		if terminal:
			for limit in limits:limit[1] = mini(limit[1], int(terminal_capacity.get(n.station, general_terminals.get(n.station, 99))))
		if face_limits and n.call and not terminal:
			# A train booked to stop needs a platform face, even for a technical
			# stop to cross or be overtaken (receiving_berths.gd): at a
			# single-line station the faces are one pool for both directions.
			var faces: Dictionary = stations[n.station].faces
			var f: int = maxi(faces[1], faces[-1]) if single_station else int(faces[mydir])
			if f < (stations[n.station].total if single_station else stations[n.station].roads[mydir]):limits.append([not single_station, f, true])
		for limit in limits:
			var subset := present.filter(func(p):return (p[2] or not limit[0]) and (p[3] or not limit[2]))
			var events := []
			for p in subset:
				events.append([p[0], 1]); events.append([p[1], -1])
			events.sort_custom(func(x, y):return x[0] < y[0] or (x[0] == y[0] and x[1] < y[1]))
			var count := 0
			for ev in events:
				count += ev[1]
				if ev[1] > 0 and count + 1 > limit[1]:
					var leaving := INF
					for p in subset:
						if p[0] <= ev[0] and p[1] > ev[0]:leaving = minf(leaving, p[1])
					var c := {kind="capacity", node=i, time=ev[0], delay=leaving + BLOCK_MARGIN - a, other=""}
					if best.is_empty() or c.time < best.time:best = c
					break
	return best

## When a train holds a platform at node j of its plan: from its rake's arrival
## before it starts, until it clears after it ends, or while it stands there.
func _occupied(nodes: Array, plan: Dictionary, j: int) -> Array:
	var a: float = plan.arr[j]; var d: float = plan.dep[j]
	if not nodes[j].call:return [a, a + 30.0]
	if j == 0 and nodes[j].station >= 0:return [d - terminal_lead, d]
	if j == nodes.size() - 1 and nodes[j].station >= 0:return [a, a + terminal_clear]
	return [a, d]

func _conflict_with(train: Dictionary, nodes: Array, plan: Dictionary, my_blocks: Array, other: Dictionary) -> Dictionary:
	if train.get("general", false) or other.get("general", false):return _conflict_general(train, nodes, plan, my_blocks, other)
	if other.direction == train.direction:
		var previous := 0
		var last_i := -1; var last_j := -1
		for i in nodes.size():
			var j: int = other.index.get(nodes[i].station, -1) if nodes[i].station >= 0 else -1
			if j < 0:
				if nodes[i].station < 0 and i in [0, nodes.size() - 1]:
					# Shared portal: same timing point when both use it.
					var oi: int = 0 if i == 0 else other.nodes.size() - 1
					if other.nodes[oi].station == -1 and absf(other.nodes[oi].s - nodes[i].s) < 50.0:j = oi
				if j < 0:continue
			# A train of the second line uses the other end of this station: the
			# two never follow each other through it.
			if nodes[i].get("apart", false) != other.nodes[j].get("apart", false):continue
			var ma: float = plan.arr[i]; var md: float = plan.dep[i]
			var oa: float = other.arr[j]; var od: float = other.dep[j]
			# The two ran by different lines since their last shared station:
			# their order there says nothing about this one.
			if last_i >= 0 and (i - last_i != 1 or absi(j - last_j) != 1):previous = 0
			last_i = i; last_j = j
			# Order is judged by arrival; a stopped train may be passed.
			var order_arr := 1 if ma > oa else -1   # 1: we are behind
			var order_dep := 1 if md > od else -1
			if previous != 0 and order_arr != previous:
				# Order changed between stations: we caught (or were caught by) it.
				if order_arr < 0:
					return {kind="catch", node=i - 1, time=plan.dep[i - 1], delay=oa + HEADWAY - ma, other=other.id}
				return {kind="caught", node=i - 1, time=plan.dep[i - 1], delay=0.0, other=other.id, other_node=j}
			if absf(ma - oa) < HEADWAY and order_arr > 0:
				return {kind="headway", node=i, time=ma, delay=oa + HEADWAY - ma, other=other.id}
			if absf(md - od) < HEADWAY and order_dep > 0 and i < nodes.size() - 1:
				return {kind="headway", node=i, time=md, delay=od + HEADWAY - md, other=other.id}
			# Running just ahead of a planned train: it would be checked by our
			# signals. Stand aside earlier (a faster train) or keep the gap.
			var gap := clearance(int(train.get("priority", 0)), int(other.get("priority", 0)))
			if order_arr < 0 and order_dep < 0 and i > 0 and (oa - ma < gap or (i < nodes.size() - 1 and od - md < gap)):
				return {kind="caught", node=i, time=ma, delay=0.0, other=other.id, need=gap}
			if order_arr != order_dep:
				# Passed here: we must be standing in a loop at a call.
				if order_arr < 0 and not (nodes[i].call and _holdable(nodes[i].station, train.direction)):
					return {kind="caught", node=i, time=ma, delay=0.0, other=other.id}
				if order_arr > 0:
					# We would overtake a planned train: not allowed for a later train.
					return {kind="overtake_earlier", node=i, time=md, delay=od + HEADWAY - md, other=other.id}
			previous = order_dep
		return {}
	# Opposing: exclusive single-line blocks.
	var their := _blocks(other.nodes, other)
	for b in my_blocks:
		for o in their:
			if o.lo >= b.hi or b.lo >= o.hi:continue
			if b.start < o.end + BLOCK_MARGIN and o.start < b.end + BLOCK_MARGIN:
				return {kind="block", node=b.entry, time=b.start, delay=o.end + BLOCK_MARGIN - b.start, other=other.id}
	return {}

## _conflict_with when either train is general: the same-direction rules over the
## stations both pass running the same way, then every single-line block both
## use (by station pairs), whichever way each runs.
func _conflict_general(train: Dictionary, nodes: Array, plan: Dictionary, my_blocks: Array, other: Dictionary) -> Dictionary:
	var previous := 0
	var last_i := -1; var last_j := -1
	for i in nodes.size():
		var j: int = other.index.get(nodes[i].station, -1) if nodes[i].station >= 0 else -1
		if j < 0:
			if nodes[i].station < 0 and i in [0, nodes.size() - 1]:
				var oi: int = 0 if i == 0 else other.nodes.size() - 1
				if other.nodes[oi].station == -1 and absf(other.nodes[oi].s - nodes[i].s) < 50.0:j = oi
			if j < 0:continue
		if _dir(train, nodes[i]) != int(other.nodes[j].get("dir", other.direction)):
			previous = 0; last_i = -1
			continue
		if nodes[i].get("apart", false) != other.nodes[j].get("apart", false):continue
		var ma: float = plan.arr[i]; var md: float = plan.dep[i]
		var oa: float = other.arr[j]; var od: float = other.dep[j]
		if last_i >= 0 and (i - last_i != 1 or absi(j - last_j) != 1):previous = 0
		last_i = i; last_j = j
		var order_arr := 1 if ma > oa else -1
		var order_dep := 1 if md > od else -1
		if previous != 0 and order_arr != previous:
			if order_arr < 0:
				return {kind="catch", node=i - 1, time=plan.dep[i - 1], delay=oa + HEADWAY - ma, other=other.id}
			return {kind="caught", node=i - 1, time=plan.dep[i - 1], delay=0.0, other=other.id, other_node=j}
		if absf(ma - oa) < HEADWAY and order_arr > 0:
			return {kind="headway", node=i, time=ma, delay=oa + HEADWAY - ma, other=other.id}
		if absf(md - od) < HEADWAY and order_dep > 0 and i < nodes.size() - 1:
			return {kind="headway", node=i, time=md, delay=od + HEADWAY - md, other=other.id}
		var gap := clearance(int(train.get("priority", 0)), int(other.get("priority", 0)))
		if order_arr < 0 and order_dep < 0 and i > 0 and (oa - ma < gap or (i < nodes.size() - 1 and od - md < gap)):
			return {kind="caught", node=i, time=ma, delay=0.0, other=other.id, need=gap}
		if order_arr != order_dep:
			if order_arr < 0 and not (nodes[i].call and _holdable(nodes[i].station, _dir(train, nodes[i]))):
				return {kind="caught", node=i, time=ma, delay=0.0, other=other.id}
			if order_arr > 0:
				return {kind="overtake_earlier", node=i, time=md, delay=od + HEADWAY - md, other=other.id}
		previous = order_dep
	var their := _blocks(other.nodes, other)
	for b in my_blocks:
		for o in their:
			if not b.keys.any(func(k):return k in o.keys):continue
			if b.start < o.end + BLOCK_MARGIN and o.start < b.end + BLOCK_MARGIN:
				return {kind="block", node=b.entry, time=b.start, delay=o.end + BLOCK_MARGIN - b.start, other=other.id}
	return {}

# Latest call at or before the conflict where this train can wait.
func _hold_node(train: Dictionary, nodes: Array, plan: Dictionary, conflict: Dictionary) -> int:
	var limit: int = conflict.node
	if conflict.kind == "caught":
		# A faster planned train catches us in the section after node: wait at
		# the latest loop call it reaches after we do, so it passes us there.
		var other: Dictionary = {}
		for p in planned:
			if p.id == conflict.other:other = p
		for i in range(limit, -1, -1):
			var n: Dictionary = nodes[i]
			if n.station < 0 or i == nodes.size() - 1:continue
			if i == 0 and not n.call:continue
			if i > 0 and not _holdable(n.station, _dir(train, n)):continue
			var j: int = other.index.get(n.station, -1)
			if j < 0:continue
			var need: float = other.dep[j] + clearance(int(train.get("priority", 0)), int(other.get("priority", 0))) - plan.dep[i]
			if need > 0:
				conflict.delay = need
				if not n.call:
					n.call = true; n.technical = true; n.dwell = 0.0
				return i
		return -1
	# A full terminal at the first call: start later (the departure moves).
	if conflict.kind == "capacity" and limit == 0:return 0 if nodes[0].call else -1
	if conflict.kind == "capacity":limit -= 1
	# Prefer a call with a loop, so a waiting train never blocks the main line.
	var fallback := -1
	for i in range(limit, -1, -1):
		var n: Dictionary = nodes[i]
		if i == 0:return 0 if n.call else -1
		if n.station < 0 or i >= nodes.size() - 1:continue
		if _can_wait(n.station, _dir(train, n)):
			# Technical halt for a crossing or headway, as on Indian single lines.
			if not n.call:
				n.call = true; n.technical = true; n.dwell = 0.0
			return i
		if n.call and fallback < 0:fallback = i
	return fallback

## Same-direction order changes between planned trains: who passed whom where.
func overtakes() -> Array:
	var out := []
	for a in planned.size():
		for b in range(a + 1, planned.size()):
			var x: Dictionary = planned[a]; var y: Dictionary = planned[b]
			if x.direction != y.direction and not (x.get("general", false) or y.get("general", false)):continue
			for i in x.nodes.size():
				var station: int = x.nodes[i].station
				if station < 0:continue
				var j: int = y.index.get(station, -1)
				if j < 0:continue
				if int(x.nodes[i].get("dir", x.direction)) != int(y.nodes[j].get("dir", y.direction)):continue
				var arr_order: bool = x.arr[i] < y.arr[j]
				var dep_order: bool = x.dep[i] < y.dep[j]
				if arr_order != dep_order:
					var passer: Dictionary = x if dep_order else y
					var passed: Dictionary = y if dep_order else x
					out.append({passer=passer.id, passed=passed.id, station=stations[station].code,
						time=minf(x.dep[i], y.dep[j])})
	out.sort_custom(func(p, q):return p.time < q.time)
	return out
