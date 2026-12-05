extends SceneTree
## Sharp turns in the laid track: a sudden change of direction at one point of an edge or
## where one edge runs on into the next (the user, 6 Dec 2026: "very sharp turns in the
## tracks" between Walayar and Ettimadai, seen on the dispatcher's map).
##   <godot> --headless --path . --script res://tools/survey_track_kinks.gd [-- --degrees=1.0 --radius=180]
## Prints every place where the direction changes by more than `--degrees` at one point
## with a radius under `--radius` metres (turnout roads are listed apart), worst first, and
## a count by stretch.
const Times := preload("res://persistence/railway_times.gd")

func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)

func _turn(a: Vector2, b: Vector2) -> float:
	if a.length() < .01 or b.length() < .01: return 0.0
	return absf(rad_to_deg(a.angle_to(b)))

func _points_road(id: String) -> bool:
	return "_XOVER" in id or "_LADDER" in id or "_KLEAD" in id or "_KTURN" in id or "_DEPOT" in id or "_YARD" in id

func _initialize() -> void:
	var degrees := 1.0; var radius := 180.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--degrees="): degrees = float(arg.get_slice("=", 1))
		if arg.begins_with("--radius="): radius = float(arg.get_slice("=", 1))
	var w: RailWorld = Times.load_state(Times.catalogue().data.states[0]).world
	var g = w.graph
	var found := []
	# Within an edge: the turn at each point against the length of track around it.
	for id: String in g.edges:
		var pts: PackedVector3Array = g.edges[id].points
		for i in range(1, pts.size() - 1):
			var a := _flat(pts[i] - pts[i - 1]); var b := _flat(pts[i + 1] - pts[i])
			var turn := _turn(a, b)
			if turn < degrees: continue
			var r := (a.length() + b.length()) * .5 / deg_to_rad(turn)
			if r < radius: found.append({edge = id, at = pts[i], turn = turn, radius = r, kind = "point", points = _points_road(id)})
	# Where an edge runs on into another: the straightest continuation at each end.
	var ends := {}
	for id: String in g.edges:
		var e: Dictionary = g.edges[id]
		for node in [e.a, e.b]:
			if not ends.has(node): ends[node] = []
			ends[node].append(id)
	for node in ends:
		var ids: Array = ends[node]
		if ids.size() < 2: continue
		for id: String in ids:
			var out := _leaving(g, id, node)
			var best := 999.0; var other := ""
			for next: String in ids:
				if next == id: continue
				var turn := _turn(-out, _leaving(g, next, node))
				if turn < best: best = turn; other = next
			if best >= degrees and best < 90.0 and id < other:
				var pts: PackedVector3Array = g.edges[id].points
				var at: Vector3 = pts[0] if g.edges[id].a == node else pts[pts.size() - 1]
				found.append({edge = id + " -> " + other, at = at, turn = best, radius = 0.0, kind = "joint", points = _points_road(id) or _points_road(other)})
	found.sort_custom(func(a, b): return a.turn > b.turn)
	var plain := found.filter(func(k): return not k.points)
	print("KINKS %d on running lines and platform roads, %d on turnout and depot roads (over %.1f degrees at a point, radius under %.0f m)" % [plain.size(), found.size() - plain.size(), degrees, radius])
	var by := {}
	for k in plain:
		var name: String = str(k.edge).get_slice(" ", 0)
		var parts := name.split("_")
		var stretch := parts[0] + ("_" + parts[1] if parts.size() > 2 and parts[1].length() <= 5 and not parts[1].begins_with("P") else "")
		by[stretch] = int(by.get(stretch, 0)) + 1
	var names := by.keys(); names.sort_custom(func(a, b): return by[a] > by[b])
	for name: String in names.slice(0, 40): print("  %-16s %d" % [name, by[name]])
	for k in plain.slice(0, 120):
		print("KINK %5.1f deg  %-6s %-44s at (%.0f, %.0f)%s" % [k.turn, k.kind, k.edge, k.at.x, k.at.z, ("  radius %.0f m" % k.radius) if k.kind == "point" else ""])
	quit(0)

## The direction an edge leaves a node in.
func _leaving(g, id: String, node) -> Vector2:
	var pts: PackedVector3Array = g.edges[id].points
	if g.edges[id].a == node: return _flat(pts[mini(1, pts.size() - 1)] - pts[0]).normalized()
	return _flat(pts[maxi(0, pts.size() - 2)] - pts[pts.size() - 1]).normalized()
