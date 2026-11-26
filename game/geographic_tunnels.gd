extends RefCounted
## Render-only railway tunnels (data/terrain/tunnels.json). Terrain stays at
## hill level over the bore; this file also builds the lined tube and portals.
## The simulation never reads tunnels: trains run on the same track.
const PATH := "res://data/terrain/tunnels.json"
const SETBACK := 3.0      # terrain cover starts this far inside each portal
const COVER := 9.5        # minimum ground over formation above the bore
const HALF_WIDTH := 3.4   # single-line bore, lining face
const SPRING := 4.3       # wall height to the arch springing, above formation
const ROW := 55.0         # overhead-wire hanger spacing, as for masts
const CROWN := SPRING + HALF_WIDTH * .95
const SLAB := 12.0        # portal roof slab hides the terrain opening behind the headwall
static var _cache: Array = []
static var _loaded := false
static var _boxes: Array[Rect2] = [] # absolute xz bounds of each bore, set by build()

static func all() -> Array:
	if not _loaded:
		_loaded = true
		if FileAccess.file_exists(PATH):
			_cache = JSON.parse_string(FileAccess.get_file_as_string(PATH)).get("tunnels", [])
	return _cache

## Tunnel containing chainage s, widened by `margin` at both ends.
static func at(s: float, margin: float = 0.0) -> Dictionary:
	for t in all():
		if s >= t.start - margin and s <= t.end + margin: return t
	return {}

## Ground height over a bore (null-safe: returns `ground` outside tunnels).
static func cover(ground: float, natural: float, formation: float, s: float, distance: float) -> float:
	var t := at(s)
	if t.is_empty() or s < t.start + SETBACK or s > t.end - SETBACK: return ground
	var roof := maxf(natural, formation + COVER)
	return maxf(ground, lerpf(roof, natural, smoothstep(HALF_WIDTH + 4.0, HALF_WIDTH + 20.0, distance)))

## True where a terrain cell would cut through the bore: the cell is left out.
## Only the short ramp up to full cover behind each portal is affected.
static func hole(geo, x: float, z: float, lowest: float) -> bool:
	var inside := false
	for box in _boxes:
		if box.has_point(Vector2(x, z)): inside = true; break
	if not inside: return false
	var rail: Dictionary = geo.nearest_rail(x, z)
	if at(rail.s).is_empty(): return false
	return rail.distance < HALF_WIDTH + 2.5 and lowest < rail.height - .15 + CROWN + .6

## Godot treats clockwise winding (seen from the normal side) as front-facing.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	_tri(st, a, b, c, normal); _tri(st, a, c, d, normal)

static func _tri(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, normal: Vector3, uv := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]) -> void:
	var pts := [p0, p1, p2]; var order := [0, 1, 2]
	if (p1 - p0).cross(p2 - p0).dot(normal) > 0: order = [0, 2, 1]
	for k in order:
		st.set_normal(normal); st.set_uv(uv[k]); st.add_vertex(pts[k])

# --- presentation -------------------------------------------------------------

## Builds every tunnel as Node3D children of `parent`; returns [{node, origin}].
static func build(world, parent: Node3D, coordinate_origin: Vector3, geo = null) -> Array:
	var built := []
	for t in all():
		var samples := _centreline(world, t.start, t.end)
		if samples.size() < 2: continue
		var anchor: Vector3 = samples[0].p
		var box := Rect2(Vector2(anchor.x, anchor.z), Vector2.ZERO)
		for sample in samples: box = box.expand(Vector2(sample.p.x, sample.p.z))
		_boxes.append(box.grow(HALF_WIDTH + 12.0))
		var node := Node3D.new(); node.name = "Tunnel_" + str(t.id)
		node.position = anchor - coordinate_origin
		var lining := StandardMaterial3D.new()
		lining.albedo_color = Color(.42, .40, .37); lining.roughness = .96
		# Reuse the registered CC0 concrete/laterite textures (docs/assets.md).
		lining.albedo_texture = _texture("brushed_concrete", "diff")
		lining.normal_enabled = true; lining.normal_texture = _texture("brushed_concrete", "nor_gl")
		lining.cull_mode = BaseMaterial3D.CULL_DISABLED
		var masonry := StandardMaterial3D.new()
		masonry.albedo_color = Color(.78, .62, .52); masonry.roughness = .93
		masonry.albedo_texture = _texture("red_laterite_soil_stones", "diff")
		masonry.uv1_scale = Vector3(.5, .5, 1)
		masonry.cull_mode = BaseMaterial3D.CULL_DISABLED
		var tube := MeshInstance3D.new(); tube.name = "Bore"
		tube.mesh = _bore(samples, anchor); tube.material_override = lining
		tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		node.add_child(tube)
		for end in [0, samples.size() - 1]:
			var portal := MeshInstance3D.new(); portal.name = "Portal_%d" % end
			var outward: Vector3 = -samples[0].f if end == 0 else samples[-1].f
			# The headwall closes the whole approach cutting: as wide and tall as the cut.
			var p: Vector3 = samples[end].p
			var depth := COVER
			if geo != null: depth = maxf(COVER, geo.height_at(p.x, p.z) - (p.y - .15) + .5)
			const Earthworks := preload("res://game/geographic_earthworks.gd")
			var wide := 14.0 + Earthworks.reach(p.y - .15 + depth, p.y - .15) + 3.0
			portal.mesh = _portal(p - anchor, samples[end].r, outward, wide, depth)
			portal.material_override = masonry
			node.add_child(portal)
		var hangers := MeshInstance3D.new(); hangers.name = "Hangers"
		hangers.mesh = _hangers(samples, anchor, t)
		var metal := StandardMaterial3D.new(); metal.albedo_color = Color(.25, .26, .27); metal.metallic = .6; metal.roughness = .5
		hangers.material_override = metal
		node.add_child(hangers)
		parent.add_child(node)
		built.append({node = node, origin = anchor})
	return built

static func _texture(name: String, map: String) -> Texture2D:
	for ext in ["jpg", "png"]:
		for folder in ["res://assets/polyhaven/%s/" % name, "res://assets/textures/%s/" % name]:
			var path: String = folder + "%s_%s_2k.%s" % [name, map, ext]
			if ResourceLoader.exists(path): return load(path)
			path = folder + "%s_%s_1k.%s" % [name, map, ext]
			if ResourceLoader.exists(path): return load(path)
	return null

static func _centreline(world, start: float, end: float) -> Array:
	var out := []
	var s := start
	while s <= end + .01:
		var id := ""; var lateral := INF
		for eid: String in world.graph.edges:
			if "_DEPOT_" in eid: continue
			var e: Dictionary = world.graph.edges[eid]
			if s < minf(e.chainage_start, e.chainage_end) or s > maxf(e.chainage_start, e.chainage_end): continue
			if absf(e.lateral) < lateral: lateral = absf(e.lateral); id = eid
		if id != "":
			var e: Dictionary = world.graph.edges[id]
			var along: float = (s - e.chainage_start) / (e.chainage_end - e.chainage_start) * e.length
			var p: Vector3 = world.graph.position(id, along)
			var f: Vector3 = world.graph.tangent(id, along, 1 if e.chainage_end > e.chainage_start else -1)
			f.y = 0; f = f.normalized()
			out.append({s = s, p = p, f = f, r = f.cross(Vector3.UP).normalized()})
		s += 4.0
	return out

## Cross-section around the formation (x lateral, y above rail head).
static func _profile() -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.append(Vector2(-HALF_WIDTH, -.7))
	pts.append(Vector2(-HALF_WIDTH, SPRING))
	for i in range(1, 12):
		var a := PI - PI * i / 12.0
		pts.append(Vector2(cos(a) * HALF_WIDTH, SPRING + sin(a) * HALF_WIDTH * .95))
	pts.append(Vector2(HALF_WIDTH, SPRING))
	pts.append(Vector2(HALF_WIDTH, -.7))
	return pts

static func _inward(v: Vector2, right: Vector3) -> Vector3:
	if v.y <= SPRING: return -right * signf(v.x)
	return (-(right * v.x) + Vector3.UP * (SPRING - v.y)).normalized()

## Distance around the lining from the left foot (texture coordinate).
static func _around(profile: PackedVector2Array, j: int) -> float:
	var d := 0.0
	for i in j: d += profile[i].distance_to(profile[i + 1])
	return d

static func _bore(samples: Array, anchor: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile := _profile()
	for i in samples.size() - 1:
		var a: Dictionary = samples[i]; var b: Dictionary = samples[i + 1]
		for j in profile.size() - 1:
			var corners: Array = [a.p + a.r * profile[j].x + Vector3.UP * profile[j].y,
				b.p + b.r * profile[j].x + Vector3.UP * profile[j].y,
				b.p + b.r * profile[j + 1].x + Vector3.UP * profile[j + 1].y,
				a.p + a.r * profile[j + 1].x + Vector3.UP * profile[j + 1].y]
			# Smooth per-vertex normals: walls face across, the arch faces its centre.
			var normals := [_inward(profile[j], a.r), _inward(profile[j], b.r), _inward(profile[j + 1], b.r), _inward(profile[j + 1], a.r)]
			var around := [_around(profile, j), _around(profile, j), _around(profile, j + 1), _around(profile, j + 1)]
			for k in [0, 2, 1, 0, 3, 2]: # clockwise from inside the bore
				st.set_normal(normals[k])
				st.set_uv(Vector2((i + (1 if k in [1, 2] else 0)) * 4.0, around[k]) / 2.5)
				st.add_vertex(corners[k] - anchor)
	return st.commit()

## Laterite-masonry headwall with the bore opening, plus a coping course.
## The opening meets the bottom edge, so the wall is one U-shaped polygon.
static func _portal(at: Vector3, right: Vector3, outward: Vector3, wide: float = 11.0, depth: float = COVER) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile := _profile()
	var top := depth + 1.0
	var outline := PackedVector2Array([Vector2(-wide, -.7), Vector2(-wide, top), Vector2(wide, top), Vector2(wide, -.7)])
	for j in range(profile.size() - 1, -1, -1): outline.append(profile[j])
	var tris := Geometry2D.triangulate_polygon(outline)
	var place := func(v: Vector2, depth: float) -> Vector3: return at + right * v.x + Vector3.UP * v.y - outward * depth
	for face in [0.0, 1.2]:
		var normal := outward if face == 0.0 else -outward
		for i in range(0, tris.size(), 3):
			var tri := [outline[tris[i]], outline[tris[i + 1]], outline[tris[i + 2]]]
			_tri(st, place.call(tri[0], face), place.call(tri[1], face), place.call(tri[2], face), normal, [tri[0] / 2.0, tri[1] / 2.0, tri[2] / 2.0])
	# Coping and a roof slab running back over the bore: it hides the opening
	# left in the terrain where the hill rises to full cover behind the wall.
	var l: Vector3 = place.call(Vector2(-(wide + .4), top), -.35)
	var r: Vector3 = place.call(Vector2(wide + .4, top), -.35)
	var up := Vector3.UP * .6
	_quad(st, l, r, r + up, l + up, outward)
	var sl: Vector3 = place.call(Vector2(-(HALF_WIDTH + 4.0), top + .6), -.35)
	var sr: Vector3 = place.call(Vector2(HALF_WIDTH + 4.0, top + .6), -.35)
	var back := -outward * SLAB
	_quad(st, l + up, r + up, r + up + back * .16, l + up + back * .16, Vector3.UP)
	_quad(st, sl, sr, sr + back, sl + back, Vector3.UP)
	for side in [sl, sr]:
		_quad(st, side, side + back, side + back - Vector3.UP * 2.5, side - Vector3.UP * 2.5, (side - (sl + sr) * .5).normalized())
	return st.commit()

## Drop hangers from the crown to the contact wire, replacing masts.
static func _hangers(samples: Array, anchor: Vector3, t: Dictionary) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(ceili(t.start / ROW), floori(t.end / ROW) + 1):
		var s := k * ROW
		var best: Dictionary = samples[0]
		for sample in samples:
			if absf(sample.s - s) < absf(best.s - s): best = sample
		var top: Vector3 = best.p + Vector3.UP * (SPRING + HALF_WIDTH * .93)
		var foot: Vector3 = best.p + Vector3.UP * 5.6
		for side in [Vector3.RIGHT, Vector3.FORWARD]:
			var w: Vector3 = side * .06
			for q in [[top - w, foot - w, foot + w, top + w]]:
				for idx in [0, 1, 2, 0, 2, 3, 0, 2, 1, 0, 3, 2]:
					st.set_normal(best.f); st.add_vertex(q[idx] - anchor)
	return st.commit()
