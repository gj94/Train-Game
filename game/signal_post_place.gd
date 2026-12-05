extends RefCounted
## Where a signal's post stands beside its track (the user, 6 Dec 2026: at Madukkarai a
## signal stood right on a track). The plain rule is SIDE metres to the left of the
## signal's own track, the cess side on a line worked on the left. Where another track
## runs there (a narrow six-foot between station roads, roads converging at points) the
## post would stand in it. `lateral` gives the nearest place that is clear: the plain one
## when it is, else the other side, else further out, left before right at each distance.
const SIDE := 2.8      # the plain rule (game/world_view.gd SIGNAL_SIDE)
const CLEAR := 2.2     # a post's centre is kept this far from any other track's centre line
const REACH := 12.0    # how far out a clear place is looked for
const STEP := .5
const CELL := 8.0
const SPACING := 2.0

## Every track's centre line sampled each SPACING metres, in CELL squares, for
## `nearest_other`. Built once for a railway (about 300,000 samples for Kerala).
static func index(graph) -> Dictionary:
	var xs := PackedFloat32Array(); var zs := PackedFloat32Array(); var owner := PackedInt32Array()
	var names := []
	var cells := {}
	for id: String in graph.edges:
		var edge: Dictionary = graph.edges[id]
		var number := names.size(); names.append(id)
		var length: float = edge.length
		var count := maxi(1, ceili(length / SPACING))
		for i in count + 1:
			var p: Vector3 = graph.position(id, length * i / count)
			var cell := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
			if not cells.has(cell): cells[cell] = PackedInt32Array()
			cells[cell].append(xs.size())
			xs.append(p.x); zs.append(p.z); owner.append(number)
	var number_of := {}
	for i in names.size(): number_of[names[i]] = i
	return {xs = xs, zs = zs, owner = owner, cells = cells, number_of = number_of}

## The place by the plain rule.
static func plain(graph, sig: Dictionary) -> Vector3:
	return at(graph, sig, SIDE)

## The post's place `lateral` metres to the left of the signal's track (negative: right).
static func at(graph, sig: Dictionary, lateral: float) -> Vector3:
	var forward: Vector3 = graph.tangent(sig.edge, sig.s, sig.dir)
	return graph.position(sig.edge, sig.s) + Vector3.UP.cross(forward).normalized() * lateral

## Metres from `point` to the nearest centre line of a track other than the signal's own
## (INF when none is within about a cell).
static func nearest_other(_graph, idx: Dictionary, sig: Dictionary, point: Vector3) -> float:
	var own: int = idx.number_of.get(sig.edge, -1)
	var xs: PackedFloat32Array = idx.xs; var zs: PackedFloat32Array = idx.zs; var owner: PackedInt32Array = idx.owner
	var cell := Vector2i(floori(point.x / CELL), floori(point.z / CELL))
	var best := INF
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var found = idx.cells.get(cell + Vector2i(dx, dz))
			if found == null: continue
			for i: int in found:
				if owner[i] == own: continue
				var d := (xs[i] - point.x) * (xs[i] - point.x) + (zs[i] - point.z) * (zs[i] - point.z)
				if d < best: best = d
	return sqrt(best)

## Metres to the left of its track (negative: right) at which the signal's post stands.
static func lateral(graph, idx: Dictionary, sig: Dictionary) -> float:
	var distance := SIDE
	while distance <= REACH + .001:
		for side: float in [1.0, -1.0]:
			if nearest_other(graph, idx, sig, at(graph, sig, side * distance)) >= CLEAR: return side * distance
		distance += STEP
	return SIDE

static func place(graph, idx: Dictionary, sig: Dictionary) -> Dictionary:
	var offset := lateral(graph, idx, sig)
	return {lateral = offset, position = at(graph, sig, offset)}
