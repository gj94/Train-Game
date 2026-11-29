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
