extends RefCounted
## Chainage frames for a railway of several lines joined at junctions.
##
## Every line has its own chainage axis: the coast line 0–280 km, the second
## line from `base` onwards. Positions on different axes cannot be subtracted.
## `seen` re-expresses a position on the axis of an observer, so that
## `(seen(x, from) - from) * direction` is the distance ahead of the observer
## through the junction that joins them. Pure arithmetic: safe on worker threads.
##
## A frame is {base, length, north, south}: the line's axis starts at `base` and
## is `length` long; `north` and `south` are the coast chainages of its two
## junction points. At the north junction the line runs on from the coast line
## in the opposite sense (it leaves Ernakulam northwards); at the south junction
## in the same sense. With no frames every function is the identity.
##
## Several lines (docs/rest-of-map.md, M0). Every line is on its own axis in a
## slot (`slot()`); a frame of a railway with more lines than the coast and
## Kottayam also carries `slot` and `net`, the compiled link network (`network()`)
## that `seen`, `sense` and `side` read, and that the native core reads as the
## same numbers (RailTrack::frame_seen). A position on another axis is seen through
## the fewest junction links between the two axes, unfolded onto the observer's
## axis: beyond a junction the other line continues the observer's axis. A railway
## of the coast and the Kottayam line alone keeps the four-number frame above (the
## network gives the same answers to the bit: tests/test_several_lines.gd).

## The slot of a chainage: 0 for the coast axis (with its continuation north,
## below zero), k >= 1 for the line whose axis starts at 400 km * k.
static func slot(s: float) -> int:
	return 0 if s < 380000.0 else int(floor((s + 20000.0) / 400000.0))

const SLOT_BASE := 400000.0

static func on_line(frames: Array, x: float) -> bool:
	if frames.is_empty(): return false
	if frames[0].has("net"): return x >= 380000.0
	return x >= float(frames[0].base) - 20000.0

static func seen(frames: Array, x: float, from: float) -> float:
	if frames.is_empty(): return x
	var f: Dictionary = frames[0]
	if f.has("net"): return _seen_net(f.net, x, from)
	var limit: float = float(f.base) - 20000.0
	var x_on: bool = x >= limit
	if x_on == (from >= limit): return x
	if not x_on:
		# A coast position seen from the second line.
		if x >= float(f.south): return float(f.base) + float(f.length) + (x - float(f.south))
		return float(f.base) - absf(x - float(f.north))
	# A position on the second line seen from the coast.
	var along: float = x - float(f.base)
	if from >= float(f.south): return float(f.south) - (float(f.length) - along)
	return float(f.north) - along

## Direction of travel along `from`'s axis that corresponds to `direction` on
## x's own axis. Only the north junction reverses the sense.
static func sense(frames: Array, x: float, from: float, direction: int) -> int:
	if frames.is_empty(): return direction
	var f: Dictionary = frames[0]
	if f.has("net"):
		var route := _route(f.net, x, from)
		if route.is_empty(): return direction
		return direction if -f.net[route[0] + 2] * f.net[route[1] + 5] > 0.0 else -direction
	var limit: float = float(f.base) - 20000.0
	var x_on: bool = x >= limit
	if x_on == (from >= limit): return direction
	var coast: float = from if x_on else x
	return direction if coast >= float(f.south) else -direction

## What seen(frames, x, from) reads of `from`, as a key: two positions with the
## same key see every position alike (the dispatcher keeps tables by it).
static func side(frames: Array, from: float) -> int:
	if frames.is_empty(): return 0
	var f: Dictionary = frames[0]
	if not f.has("net"): return (1 if from >= float(f.base) - 20000.0 else 0) + (2 if from >= float(f.south) else 0)
	var n: PackedFloat64Array = f.net
	var o := slot(from)
	var slots := int(n[1])
	if o >= slots: return o * 1024
	var at := int(n[2 + 2 * slots + o])
	var key := 0
	for j in int(n[at]):
		if from >= n[at + 1 + j]: key += 1
	return o * 1024 + key

## The frames as numbers for the native core (RailTrack::set_arrivals): the
## Kottayam frame's four, or the compiled network.
static func packed(frames: Array) -> PackedFloat64Array:
	if frames.is_empty(): return PackedFloat64Array()
	var f: Dictionary = frames[0]
	if f.has("net"): return f.net
	return PackedFloat64Array([float(f.base), float(f.length), float(f.north), float(f.south)])

## The frame of a line by slot, or {}.
static func frame_of_slot(frames: Array, k: int) -> Dictionary:
	for f: Dictionary in frames:
		if int(f.get("slot", slot(float(f.base)))) == k: return f
	return {}

# --- the link network -------------------------------------------------------
# Layout of the packed network (n), shared with RailTrack::frame_seen:
#   n[0] = -1 (marker; a Kottayam frame packs as [base, length, north, south])
#   n[1] = S, the number of slots (0 .. S-1)
#   n[2 + 2k], n[3 + 2k] = base and length of slot k (0, 0 for the coast)
#   n[2 + 2S + k] = offset of slot k's side thresholds: [count, t1, t2, ...]
#   n[2 + 3S + o*S + t] = offset of the route from axis o to axis t, or -1
#   route: [H, hop 0, ..., hop H-1]; hop: [m, decide, m links of 6 numbers]
#   link: near kind, near point, near out, far kind, far point, far out
# A side's kind: 0 a point on that axis (a station throat, or where a split
# lane leaves or rejoins), distance |x - point|; 1 the start of the line on that
# axis, distance x - base; 2 its end, distance length - (x - base). `out` is the
# direction along that axis leading out through the link. A hop with several
# links (a line with both ends on one other line) takes the one whose point on
# the axis they hang on is the last at or below the position there (decide 1:
# the observer's, 2: the target's; on an axis between, fixed when compiled).

## Compiles the link network of a railway's lines:
## lines = [{slot, base, length, links: [{end: "start"|"end", slot, s, out}]}],
## `s` a chainage on the other axis (slot), `out` +1 or -1 along that axis.
static func network(lines: Array) -> PackedFloat64Array:
	var slots := 1
	for l: Dictionary in lines: slots = maxi(slots, int(l.slot) + 1)
	var bases := []; bases.resize(slots); bases.fill(0.0)
	var lengths := []; lengths.resize(slots); lengths.fill(0.0)
	var present := {0: true}
	for l: Dictionary in lines:
		bases[int(l.slot)] = float(l.base); lengths[int(l.slot)] = float(l.length); present[int(l.slot)] = true
	var links := []
	var neighbours := {}
	for k in present: neighbours[k] = []
	for l: Dictionary in lines:
		var k := int(l.slot)
		for link: Dictionary in l.get("links", []):
			var start: bool = str(link.end) == "start"
			var other := int(link.slot)
			if not present.has(other) or other == k: continue
			links.append({a = k, b = other, ak = 1.0 if start else 2.0, ap = float(l.base) if start else float(l.base) + float(l.length),
				ao = -1.0 if start else 1.0, bp = float(link.s), bo = float(link.out)})
			if other not in neighbours[k]: neighbours[k].append(other)
			if k not in neighbours[other]: neighbours[other].append(k)
	for k in neighbours: neighbours[k].sort()
	var routes := {}
	var thresholds := {}
	for o: int in present:
		thresholds[o] = []
		# Fewest links: breadth first, lower slots first.
		var parent := {o: -1}
		var queue := [o]
		while not queue.is_empty():
			var u: int = queue.pop_front()
			for v: int in neighbours[u]:
				if parent.has(v): continue
				parent[v] = u; queue.append(v)
		for t: int in parent:
			if t == o: continue
			var axes := [t]
			while axes[0] != o: axes.push_front(parent[axes[0]])
			var hops := []
			for i in axes.size() - 1:
				var u: int = axes[i]; var v: int = axes[i + 1]
				var set := []
				var decide := 0
				for link: Dictionary in links:
					if link.a == u and link.b == v:
						set.append([link.ak, link.ap, link.ao, 0.0, link.bp, link.bo])
						if set.size() == 1: decide = 2
					elif link.a == v and link.b == u:
						set.append([0.0, link.bp, link.bo, link.ak, link.ap, link.ao])
						if set.size() == 1: decide = 1
				if set.size() == 1: decide = 0
				var at := 1 if decide == 1 else 4
				set.sort_custom(func(p, q): return p[at] < q[at])
				hops.append({links = set, decide = decide})
			# A decision on an axis between two hops is fixed by the neighbouring
			# hop's point on that axis.
			for i in hops.size():
				if hops[i].decide == 1 and i > 0: _fix(hops[i], hops[i - 1].links[0][4], 1)
			for i in range(hops.size() - 1, -1, -1):
				if hops[i].decide == 2 and i < hops.size() - 1: _fix(hops[i], hops[i + 1].links[0][1], 4)
			if hops[0].decide == 1:
				for j in range(1, hops[0].links.size()):
					var value: float = hops[0].links[j][1]
					if value not in thresholds[o]: thresholds[o].append(value)
			routes[o * slots + t] = hops
	var n := PackedFloat64Array([-1.0, float(slots)])
	for k in slots: n.append_array([bases[k], lengths[k]])
	var table := n.size()
	n.resize(table + slots + slots * slots)
	for i in range(table, n.size()): n[i] = -1.0
	for k in slots:
		var list: Array = thresholds.get(k, [])
		list.sort()
		n[table + k] = float(n.size())
		n.append(float(list.size()))
		for value in list: n.append(value)
	for key: int in routes:
		n[table + slots + key] = float(n.size())
		var hops: Array = routes[key]
		n.append(float(hops.size()))
		for hop: Dictionary in hops:
			n.append(float(hop.links.size())); n.append(float(hop.decide))
			for link: Array in hop.links: n.append_array(PackedFloat64Array(link))
	return n

static func _fix(hop: Dictionary, y: float, at: int) -> void:
	var chosen: Array = hop.links[0]
	for link: Array in hop.links:
		if y >= link[at]: chosen = link
	hop.links = [chosen]; hop.decide = 0

## The links a position x is seen through from `from`: [near record, far record,
## distance between them on the axes passed], or [] for the same axis or none.
static func _route(n: PackedFloat64Array, x: float, from: float) -> Array:
	var o := slot(from); var t := slot(x)
	if o == t: return []
	var slots := int(n[1])
	if o >= slots or t >= slots: return []
	var r := int(n[2 + 3 * slots + o * slots + t])
	if r < 0: return []
	var hops := int(n[r])
	var p := r + 1
	var near := -1; var far := -1
	var inner := 0.0
	for h in hops:
		var m := int(n[p]); var record := p + 2
		if m > 1:
			var decide := int(n[p + 1])
			var y: float = from if decide == 1 else x
			var at: int = 1 if decide == 1 else 4
			var chosen := 0
			for j in m:
				if y >= n[record + 6 * j + at]: chosen = j
			record += 6 * chosen
		if h == 0: near = record
		else: inner += absf(n[far + 4] - n[record + 1])
		far = record
		p += 2 + 6 * m
	return [near, far, inner, hops]

static func _seen_net(n: PackedFloat64Array, x: float, from: float) -> float:
	var route := _route(n, x, from)
	if route.is_empty(): return x
	var far: int = route[1]
	var kind := int(n[far + 3])
	var t := slot(x)
	var d: float
	if kind == 0: d = absf(x - n[far + 4])
	elif kind == 1: d = x - n[2 + 2 * t]
	else: d = n[3 + 2 * t] - (x - n[2 + 2 * t])
	var near: int = route[0]
	if int(route[3]) > 1: d = float(route[2]) + d
	return n[near + 1] + n[near + 2] * d

static func of(w) -> Array:
	return w.scenery.get("frames", [])

## Tracks of the section beyond a station in a direction along its own line
## (1 single, 2 double); 0 where the line ends or another line begins.
static func tracks_beyond(w, station: Dictionary, direction: int) -> int:
	if station.has("adjacent_tracks"): return station.adjacent_tracks.R if direction > 0 else station.adjacent_tracks.L
	var sections: Array = w.scenery.route.sections
	if sections.is_empty() or not sections[0].has("a"):
		# Layouts that only list sections in station order.
		var index: int = position(w, station) + (0 if direction > 0 else -1)
		return int(sections[index].tracks) if index >= 0 and index < sections.size() else 0
	for section: Dictionary in sections:
		if section.get("line", "") != station.get("line", ""): continue
		if (section.a if direction > 0 else section.b) == station.code: return int(section.tracks)
	return 0

## Next station along the same line, or {} at its end.
static func neighbour(w, station: Dictionary, direction: int) -> Dictionary:
	var index: int = position(w, station) + direction
	if index < 0 or index >= w.stations.size(): return {}
	var next: Dictionary = w.stations[index]
	return next if next.get("line", "") == station.get("line", "") else {}

## Where the station lists are looked up by code and by platform road (perf: the
## dispatcher asks hundreds of times a simulated second, and each walk compared
## up to all 107 stations). A layout's stations are fixed once it is built, so the
## index is kept while `w.stations` is the same array of the same size. It is
## built and read on the main thread only: other threads (forecast workers, a
## time skip's trial) walk the list, so none reads it while the main thread
## builds one for another world. It is built only for a list whose every station
## has a code and a list of platform roads, where the walks below cannot fail; for
## any other list every lookup walks. Every answer is checked against the list
## itself, and anything not found walks the list as before, so each lookup
## returns exactly what the walk returns.
static var _index := {}

static func station_index(w) -> Dictionary:
	if OS.get_thread_caller_id() != OS.get_main_thread_id(): return {}
	var stations: Array = w.stations
	var index: Dictionary = _index
	if not index.is_empty() and is_same(index.stations, stations) and int(index.size) == stations.size():
		return index if index.usable else {}
	var by_code := {}
	var by_road := {}
	var usable := true
	for i in stations.size():
		var st = stations[i]
		if not st is Dictionary or not st.has("code") or not st.get("platform_tracks") is Array:
			usable = false
			break
		if not by_code.has(st.code): by_code[st.code] = i
		for road in st.platform_tracks:
			if not by_road.has(road): by_road[road] = i
	index = {stations = stations, size = stations.size(), usable = usable, by_code = by_code, by_road = by_road}
	_index = index
	return index if usable else {}

## w.stations.find(station). The first station with its code is the only one
## that can equal it (equal dictionaries have equal codes), so when that is this
## very dictionary it is the answer; otherwise the list is searched.
static func position(w, station: Dictionary) -> int:
	var index := station_index(w)
	if not index.is_empty():
		var i: int = index.by_code.get(station.get("code"), -1)
		if i >= 0 and is_same(w.stations[i], station): return i
	return w.stations.find(station)

## The first station whose code is `code`, as a walk over w.stations finds it,
## or {} when none has it.
static func by_code(w, code: String) -> Dictionary:
	var index := station_index(w)
	if not index.is_empty():
		var i: int = index.by_code.get(code, -1)
		if i >= 0:
			var st: Dictionary = w.stations[i]
			if st.get("code") == code: return st
	for st in w.stations:
		if st.code == code: return st
	return {}

## The first station with `road` among its platform roads, as a walk over
## w.stations finds it, or {} when none has it.
static func platform_station(w, road: String) -> Dictionary:
	var index := station_index(w)
	if not index.is_empty():
		var i: int = index.by_road.get(road, -1)
		if i >= 0:
			var st: Dictionary = w.stations[i]
			if road in st.get("platform_tracks", []): return st
	for st in w.stations:
		if road in st.platform_tracks: return st
	return {}

## Kilometres from Ernakulam Junction along the position's own line.
static func km(scenery: Dictionary, x: float) -> float:
	if x >= 380000.0:
		var k := slot(x)
		for line: Dictionary in scenery.get("lines", []):
			if slot(float(line.base)) == k: return (x - float(line.base) + float(line.get("km_offset", 0.0))) / 1000.0
	var stations: Array = scenery.get("route", {}).get("stations", [])
	# Measured from the first station of the original coast line (Ernakulam);
	# the continuation north of it counts outwards from the same point.
	for station: Dictionary in stations:
		if not station.get("north", false): return absf(x - float(station.s)) / 1000.0 if x < float(station.s) and stations[0].get("north", false) else (x - float(station.s)) / 1000.0
	return x / 1000.0

## A single strip for schematic maps: the second line follows the coast line
## after a short gap, instead of 120 km of empty chainage; each further line
## (in slot order) follows the one before it.
static func strip(frames: Array, coast_end: float, x: float) -> float:
	if frames.is_empty() or x < float(frames[0].base) - 20000.0: return x
	var k := slot(x)
	var before := 0.0
	for f: Dictionary in frames:
		if slot(float(f.base)) == k:
			var at: float = x - float(f.base) + coast_end + STRIP_GAP
			return at + before if before != 0.0 else at
		before += float(f.length) + STRIP_GAP
	return x

## Where a line's strip starts (strip of its base), and the total strip length.
static func strip_start(frames: Array, coast_end: float, k: int) -> float:
	var at := coast_end + STRIP_GAP
	for f: Dictionary in frames:
		if slot(float(f.base)) == k: return at
		at += float(f.length) + STRIP_GAP
	return at

static func strip_end(frames: Array, coast_end: float) -> float:
	if frames.is_empty(): return coast_end
	var at := coast_end
	for f: Dictionary in frames: at += STRIP_GAP + float(f.length)
	return at
const STRIP_GAP := 6000.0
