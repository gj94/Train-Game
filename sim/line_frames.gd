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

static func on_line(frames: Array, x: float) -> bool:
	return not frames.is_empty() and x >= float(frames[0].base) - 20000.0

static func seen(frames: Array, x: float, from: float) -> float:
	if frames.is_empty(): return x
	var f: Dictionary = frames[0]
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
	var limit: float = float(f.base) - 20000.0
	var x_on: bool = x >= limit
	if x_on == (from >= limit): return direction
	var coast: float = from if x_on else x
	return direction if coast >= float(f.south) else -direction

static func of(w) -> Array:
	return w.scenery.get("frames", [])

## Tracks of the section beyond a station in a direction along its own line
## (1 single, 2 double); 0 where the line ends or another line begins.
static func tracks_beyond(w, station: Dictionary, direction: int) -> int:
	if station.has("adjacent_tracks"): return station.adjacent_tracks.R if direction > 0 else station.adjacent_tracks.L
	var sections: Array = w.scenery.route.sections
	if sections.is_empty() or not sections[0].has("a"):
		# Layouts that only list sections in station order.
		var index: int = w.stations.find(station) + (0 if direction > 0 else -1)
		return int(sections[index].tracks) if index >= 0 and index < sections.size() else 0
	for section: Dictionary in sections:
		if section.has("line") != station.has("line"): continue
		if (section.a if direction > 0 else section.b) == station.code: return int(section.tracks)
	return 0

## Next station along the same line, or {} at its end.
static func neighbour(w, station: Dictionary, direction: int) -> Dictionary:
	var index: int = w.stations.find(station) + direction
	if index < 0 or index >= w.stations.size(): return {}
	var next: Dictionary = w.stations[index]
	return next if next.has("line") == station.has("line") else {}

## Kilometres from Ernakulam Junction along the position's own line.
static func km(scenery: Dictionary, x: float) -> float:
	for line: Dictionary in scenery.get("lines", []):
		if x >= float(line.base) - 20000.0: return (x - float(line.base) + float(line.get("km_offset", 0.0))) / 1000.0
	var stations: Array = scenery.get("route", {}).get("stations", [])
	# Measured from the first station of the original coast line (Ernakulam);
	# the continuation north of it counts outwards from the same point.
	for station: Dictionary in stations:
		if not station.get("north", false): return absf(x - float(station.s)) / 1000.0 if x < float(station.s) and stations[0].get("north", false) else (x - float(station.s)) / 1000.0
	return x / 1000.0

## A single strip for schematic maps: the second line follows the coast line
## after a short gap, instead of 120 km of empty chainage.
static func strip(frames: Array, coast_end: float, x: float) -> float:
	if frames.is_empty() or x < float(frames[0].base) - 20000.0: return x
	return x - float(frames[0].base) + coast_end + STRIP_GAP
const STRIP_GAP := 6000.0
