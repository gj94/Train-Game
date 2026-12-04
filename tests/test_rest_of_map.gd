extends RefCounted
## The rest of the map, M1 and M2 (docs/rest-of-map.md): the Palakkad line with the
## Walayar ghat's split legs, the Nilambur branch, the Shoranur chord and the real
## Shoranur yard, behind Kerala.palakkad_line / nilambur_line / shoranur_chord.
## Every combination `requires` allows builds and runs; the switches stay off.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Frames := preload("res://sim/line_frames.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const Trial := preload("res://sim/trial_services.gd")
const COMBINATIONS := {P = ["palakkad_line"], N = ["nilambur_line"], PC = ["palakkad_line", "shoranur_chord"],
	PNC = ["palakkad_line", "nilambur_line", "shoranur_chord"]}
const ALL_ON_SIGNATURE := "489f383ca535e0be30331a52807ddaa0ef2843eb3ec8450cb821a5124569fb91"
static var _worlds := {}
static var _errors := {}

class Errors extends Logger:
	var count := 0
	var first := ""
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING: return
		count += 1
		if first.is_empty(): first = "%s %s:%d %s" % [rationale if not rationale.is_empty() else code, file, line, function]
	func _log_message(_message: String, _error: bool) -> void:
		pass

static func switches(names: Array) -> void:
	Kerala.palakkad_line = "palakkad_line" in names
	Kerala.nilambur_line = "nilambur_line" in names
	Kerala.shoranur_chord = "shoranur_chord" in names

## The railway of a combination (boundary portals or buffers), built once; the
## switches are off again afterwards.
static func world(key: String, boundary: bool = true) -> RailWorld:
	var id := key + ("/portal" if boundary else "")
	if not _worlds.has(id):
		var errors := Errors.new()
		OS.add_logger(errors)
		switches(COMBINATIONS[key])
		_worlds[id] = Kerala.build(boundary)
		switches([])
		OS.remove_logger(errors)
		_errors[id] = "" if errors.count == 0 else "%d errors, first: %s" % [errors.count, errors.first]
	return _worlds[id]

static func _line(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(Kerala.LINE_ROOT + path + ".json"))

func test_switches_are_off_by_default():
	for name in ["palakkad_line", "nilambur_line", "shoranur_chord"]:
		if Kerala.switch_on(name): return name + " is on"
	return true

func test_every_combination_builds_with_its_stations_and_roads():
	var expect := {P = ["kottayam", "palakkad"], N = ["kottayam", "nilambur"], PC = ["kottayam", "palakkad", "shoranur_chord"],
		PNC = ["kottayam", "palakkad", "nilambur", "shoranur_chord"]}
	for key in COMBINATIONS:
		var w := world(key)
		if not _errors[key + "/portal"].is_empty(): return key + ": " + _errors[key + "/portal"]
		var ids: Array = w.scenery.lines.map(func(l): return l.id)
		if ids != expect[key]: return "%s lines %s" % [key, ids]
		for file in ["palakkad", "nilambur"]:
			if not file in ids: continue
			var data := _line(file)
			for i in data.stations.size():
				var st := Frames.by_code(w, data.stations[i].code)
				if st.is_empty() or st.get("line", "") != file: return "%s: %s missing" % [key, data.stations[i].code]
				var roads: int = data.operations.stations[i].roads.size()
				if st.platform_tracks.size() != roads: return "%s: %s has %d roads, data %d" % [key, st.code, st.platform_tracks.size(), roads]
				for road: String in st.platform_tracks:
					if not w.graph.edges.has(road): return "%s: road %s not built" % [key, road]
		# The real Shoranur yard (station_overrides/SRR.json) with any of the three.
		var srr := Frames.by_code(w, "SRR")
		if srr.platform_tracks.size() != 10 or srr.platform_details.SRR_P8.get("platform_numbers", []).map(func(v): return int(v)) != [1, 2]: return key + ": SRR is not the real yard"
		if "shoranur_chord" in ids:
			for code in ["SRRA", "SRRB"]:
				var cabin := Frames.by_code(w, code)
				if cabin.is_empty() or cabin.passenger_open or cabin.platform_tracks.size() != 2: return key + ": cabin " + code
	# The Nilambur branch keeps its halts as halts; the Palakkad line runs at 110.
	var n := world("N")
	if Frames.by_code(n, "VDKS").platform_tracks.size() != 1: return "Nilambur halt gained a loop"
	if absf(n.graph.edges.VDKS_P1.speed_limit * 3.6 - 85.0) > .01: return "Nilambur line speed %.1f" % (n.graph.edges.VDKS_P1.speed_limit * 3.6)
	if absf(world("P").graph.edges.MNY_P2.speed_limit * 3.6 - 110.0) > .01: return "Palakkad line speed"
	# Mapped OSM maxspeed: 50 km/h Melattur to Nilambur Road.
	if n.graph.edges.TUV_TDPM_M0.speed_limit * 3.6 > 50.01: return "Nilambur speed zone not applied"
	# Depot changes at Shoranur: RD stabling with the Palakkad line, not with the chord.
	if not world("P").graph.edges.has("SRR_DEPOT_RD_ROAD1") or world("PC").graph.edges.has("SRR_DEPOT_RD_ROAD1"): return "SRR RD stabling"
	if not world("PC").signals.has("SRR_DEPOT_RU_ROAD1-X"): return "SRR exits with the chord are not LU and RU"
	# Nilambur Road is the branch's terminus, with buffers and stabling.
	if not n.graph.edges.has("NIL_END_D") or not n.graph.edges.has("NIL_DEPOT_RD_ROAD1"): return "Nilambur Road terminus"
	return true

## Stations of the further lines carry what the station buildings and boards read.
func test_stations_carry_class_state_and_names():
	var w := world("PNC")
	for code in ["PGT", "WRA", "ETMD", "CBE", "VDKS", "AAM", "NIL"]:
		var st := Frames.by_code(w, code)
		if not st.get("class", "") in ["halt", "roadside", "large", "heritage"] or str(st.get("state", "")) == "" or str(st.get("local_name", "")) == "": return code + " lacks class/state/local name"
	if Frames.by_code(w, "PGT")["class"] != "large" or Frames.by_code(w, "ETMD").state != "TN": return "PGT/ETMD"
	if preload("res://game/kerala_station_building.gd").style(Frames.by_code(w, "VDKS")) != "halt": return "Nilambur halt building"
	return true

func _route(w: RailWorld, a: Array, b: Array) -> Array:
	return Trial.route(w, a[0], a[1], b[0], b[1])

func test_routes_across_shoranur_and_the_ghat():
	var w := world("PNC")
	var road := func(code: String, lane: String) -> String: return Trial.road(w, code, lane)
	var cases := {
		# Thrissur side by the chord to Palakkad and the Coimbatore portal, and back.
		"TCR-chord-CBE": [[road.call("TCR", "U"), -1], ["CBE_PORTAL_D", 1], "SRRB_SRRA_M0"],
		"CBE-chord-TCR": [["CBE_PORTAL_U", -1], [road.call("TCR", "D"), 1], "SRRB_SRRA_M0"],
		# Kozhikode side through Shoranur to Palakkad, and back.
		"CLT-SRR-PGT": [[road.call("CLT", "D"), 1], [road.call("PGT", "D"), 1], "SRR_PLEAD"],
		"PGT-SRR-CLT": [[road.call("PGT", "U"), -1], [road.call("CLT", "U"), -1], "SRR_PLEAD"],
		# Shoranur to Nilambur Road (out of the west throat) and back.
		"SRR-NIL": [["SRR_P8", -1], ["NIL_P1", 1], "SRR_NLEAD"],
		"NIL-SRR": [["NIL_P1", -1], ["SRR_P8", 1], "SRR_NLEAD"]}
	for name in cases:
		var c: Array = cases[name]
		var path := _route(w, c[0], c[1])
		if path.is_empty(): return "No route " + name
		if not path.any(func(p): return p.edge == c[2]): return "%s does not run over %s" % [name, c[2]]
	# Kozhikode to Nilambur reverses at Shoranur, as the real trains do: SRR road 8
	# is reached from the north and leaves again for the branch.
	if _route(w, [road.call("CLT", "D"), 1], ["SRR_P8", 1]).is_empty() or _route(w, ["SRR_P8", -1], ["NIL_P1", 1]).is_empty(): return "No Kozhikode-Nilambur reversal at SRR"
	# Each ghat leg is used in its own direction only: eastbound on line B (the
	# split axes), westbound on line A (the main axis).
	var east := _route(w, [road.call("PGT", "D"), 1], [road.call("CBE", "D"), 1])
	var west := _route(w, [road.call("CBE", "U"), -1], [road.call("PGT", "U"), -1])
	for slot in [7, 8, 9]:
		if not east.any(func(p): return Frames.slot(float(w.graph.edges[p.edge].get("chainage_start", 0.0))) == slot): return "Eastbound does not use split %d" % slot
		if west.any(func(p): return Frames.slot(float(w.graph.edges[p.edge].get("chainage_start", 0.0))) == slot): return "Westbound uses split %d" % slot
	for id: String in w.graph.edges:
		var e: Dictionary = w.graph.edges[id]
		if Frames.slot(float(e.get("chainage_start", 0.0))) in [7, 8, 9] and e.allowed_dir != 1: return "Split edge %s is not one way" % id
	return true

func test_frames_agree_across_the_new_axes():
	if not preload("res://sim/native_core.gd").available(): return "The native core is not built"
	var w := world("PNC")
	var frames: Array = Frames.of(w)
	var slots: Array = frames.map(func(f): return int(f.slot))
	if slots != [1, 2, 3, 5, 7, 8, 9]: return "Frame slots " + str(slots)
	var rng := RandomNumberGenerator.new(); rng.seed = 2026
	var sample := func(k: int) -> float:
		if k == 0: return rng.randf_range(-190000.0, 277000.0)
		var f := Frames.frame_of_slot(frames, k)
		return float(f.base) + rng.randf_range(0.0, float(f.length))
	var all := [0, 1, 2, 3, 5, 7, 8, 9]
	for i in 4000:
		var x: float = sample.call(all[rng.randi_range(0, all.size() - 1)]); var from: float = sample.call(all[rng.randi_range(0, all.size() - 1)])
		for d in [1, -1]:
			if Frames.sense(frames, from, x, Frames.sense(frames, x, from, d)) != d: return "sense round trip %f %f" % [x, from]
	# GDScript and native agree.
	var track = ClassDB.instantiate("RailTrack")
	var xs := PackedFloat64Array(); var rows := PackedFloat64Array(); var offsets := PackedInt32Array([0])
	for i in 400:
		var x: float = sample.call(all[rng.randi_range(0, all.size() - 1)])
		xs.append(x); rows.append_array(PackedFloat64Array([x, x, 1.0, 200.0, 0.0, 30.0, .5, -1.0])); offsets.append(0)
	track.set_arrivals(rows, offsets, PackedFloat64Array(), PackedFloat64Array(), Frames.packed(frames))
	for j in 60:
		var from: float = sample.call(all[rng.randi_range(0, all.size() - 1)])
		var out: PackedFloat64Array = track.arrivals(from, from)
		for i in xs.size():
			if out[xs.size() + i] != Frames.seen(frames, xs[i], from): return "native %f against %f (x %f from %f)" % [out[xs.size() + i], Frames.seen(frames, xs[i], from), xs[i], from]
	# Seen from Shoranur, Palakkad Jn is ahead to the east (the Palakkad line runs on
	# from the R throat), Nilambur Road ahead to the west (the branch leaves the L
	# throat), and Coimbatore beyond Palakkad. A split leg's position lies between
	# its two stations seen from either.
	var srr: float = Frames.by_code(w, "SRR").s
	var pgt: float = Frames.seen(frames, Frames.by_code(w, "PGT").s, srr)
	var nil: float = Frames.seen(frames, Frames.by_code(w, "NIL").s, srr)
	var cbe: float = Frames.seen(frames, Frames.by_code(w, "CBE").s, srr)
	if not (pgt > srr + 40000.0 and cbe > pgt and nil < srr - 60000.0): return "Seen from SRR: PGT %.0f CBE %.0f NIL %.0f" % [pgt - srr, cbe - srr, nil - srr]
	var kjkd: float = Frames.by_code(w, "KJKD").s; var wra: float = Frames.by_code(w, "WRA").s
	var leg: float = Frames.seen(frames, Frames.frame_of_slot(frames, 7).base + 5000.0, kjkd)
	if not (leg > kjkd and leg < Frames.seen(frames, wra, kjkd) + 3000.0): return "Split 7 seen from KJKD at %.0f" % (leg - kjkd)
	return true

## Tracks that should not touch: the chord, the Palakkad link, the Nilambur
## branch and Shoranur's stabling fans keep apart (centres at least 4 m) except
## where they are joined.
func test_no_tracks_overlap_around_shoranur():
	var w := world("PNC")
	var srr: Vector3 = w.graph.position("SRR_P1", w.graph.edges.SRR_P1.length * .5)
	var cell := 8.0
	var bins := {}
	var pieces := []
	for id: String in w.graph.edges:
		var e: Dictionary = w.graph.edges[id]
		var pts: PackedVector3Array = e.points
		if Vector2(pts[0].x - srr.x, pts[0].z - srr.z).length() > 6000.0 and Vector2(pts[-1].x - srr.x, pts[-1].z - srr.z).length() > 6000.0: continue
		for k in pts.size():
			var key := Vector2i(floori(pts[k].x / cell), floori(pts[k].z / cell))
			if not bins.has(key): bins[key] = []
			bins[key].append([id, pts[k]])
	var near := {}
	var worst := {}
	for key: Vector2i in bins:
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				var other: Vector2i = key + Vector2i(dx, dz)
				if not bins.has(other): continue
				for a in bins[key]:
					for b in bins[other]:
						if a[0] >= b[0]: continue
						var d := Vector2(a[1].x - b[1].x, a[1].z - b[1].z).length()
						if d >= 4.0: continue
						var pair: String = a[0] + "|" + b[0]
						if near.has(pair): continue
						if _joined(w, a[0], b[0], 2): near[pair] = true; continue
						worst[pair] = minf(worst.get(pair, INF), d)
	if not worst.is_empty():
		var keys: Array = worst.keys(); keys.sort_custom(func(p, q): return worst[p] < worst[q])
		return "%d pairs closer than 4 m, e.g. %s" % [worst.size(), ", ".join(keys.slice(0, 4).map(func(p): return "%s %.1f m" % [p, worst[p]]))]
	return true

## Two edges joined through at most `hops` nodes (turnouts and crossovers come together there).
func _joined(w: RailWorld, a: String, b: String, hops: int) -> bool:
	var frontier := {a: true}
	for i in hops:
		var next := {}
		for e: String in frontier:
			for n in [w.graph.edges[e].a, w.graph.edges[e].b]:
				for other: String in w.graph.nodes[n].edges:
					if other == b: return true
					next[other] = true
		frontier = next
	return false

func _services(w: RailWorld, clock: String) -> void:
	w.clock_start = float(clock.split(":")[0]) * 3600.0 + float(clock.split(":")[1]) * 60.0
	var specs := [["P1", [["PGT", 1], ["WRA", 1], ["CBE", 1]]], ["P2", [["CBE", -1], ["ETMD", -1], ["PGT", -1]]],
		["N1", [["SRR", -1], ["AAM", 1], ["NIL", 1]]], ["N2", [["NIL", -1], ["SRR", 1]]],
		["C1", [["TCR", -1], ["MNUR", 1]]], ["C2", [["OTP", -1], ["TCR", 1]]]]
	for s in specs:
		assert(Trial.service(w, s[0], "vb8", s[1], clock) != null, "No service " + s[0])

func _run(clock: String) -> Dictionary:
	switches(COMBINATIONS.PNC)
	var w := Kerala.build(false)
	switches([])
	_services(w, clock)
	return Trial.audit(w, 3.0 * 3600.0, .5)

func _check_run(r: Dictionary, variant: String, limit: float):
	if not r.events.is_empty(): return "Events: " + str(r.events.slice(0, 3))
	if r.finished.size() != r.trains: return "Finished %s of %d by %s; longest waits %s" % [r.finished, r.trains, r.clock, r.longest]
	if not r.overspeed.is_empty(): return "Overspeed: " + str(r.overspeed.slice(0, 3))
	for zone in ["elephant-A", "elephant-B-KJKD-WRA", "elephant-B-WRA-ETMD", "elephant-B-ETMD-MDKI"]:
		var top: float = r.top_speed.get(zone + ":" + variant, -1.0)
		if top < 0.0: return "No train ran through %s by %s" % [zone, variant]
		if top > limit + .3: return "%s %.1f km/h by %s (limit %.0f)" % [zone, top, variant, limit]
	return true

func test_trains_run_through_the_ghat_at_night_at_45():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var r := _run("22:00")
	var result = _check_run(r, "night", 45.0)
	if result is String: return result
	# Run through the chord, the junctions and both ghat lines.
	var must := {P1 = "KJKD_WRA_D1", P2 = "KJKD_WRA_U1", N1 = "SRR_NLEAD", N2 = "SRR_NLEAD", C1 = "SRRB_SRRA_M0", C2 = "SRRB_SRRA_M0"}
	for id in must:
		if not r.edges[id].has(must[id]): return "%s never ran over %s" % [id, must[id]]
	return true

func test_trains_run_through_the_ghat_by_day_at_65():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var r := _run("09:00")
	var result = _check_run(r, "day", 65.0)
	if result is String: return result
	# By day the limit is 65, not the night's 45: trains run faster than 45 there.
	if float(r.top_speed.get("elephant-A:day", 0.0)) < 55.0: return "By day the ghat ran at %.1f km/h only" % float(r.top_speed.get("elephant-A:day", 0.0))
	return true

func test_the_limit_changes_with_the_clock():
	var w := world("P", false)
	var zone: Dictionary = w.timed_limits[0]
	var edge: String = zone.edges[0]
	for c in [[5.9, 45.0, "night"], [6.0, 65.0, "day"], [17.99, 65.0, "day"], [18.0, 45.0, "night"], [23.5, 45.0, "night"]]:
		w.clock_start = c[0] * 3600.0; w.time = 0.0
		w.apply_timed_limits()
		if w.timed_variant(zone.id) != c[2] or absf(w.graph.edges[edge].speed_limit * 3.6 - minf(c[1], w.graph.edges[edge].base_limit * 3.6)) > .01: return "At %.2f h: %s %.1f km/h" % [c[0], w.timed_variant(zone.id), w.graph.edges[edge].speed_limit * 3.6]
	# The layout signature does not move with the clock.
	var signature := Snapshot.signature(w)
	w.clock_start = 12.0 * 3600.0; w.apply_timed_limits()
	if Snapshot.signature(w) != signature: return "Signature follows the clock"
	return true

## Heights of the scenery roots under every new axis: no holes (every 500 m).
func test_terrain_under_the_new_axes_has_no_holes():
	var w := world("PNC")
	switches(COMBINATIONS.PNC)
	var data = preload("res://game/geographic_data.gd").new(w.scenery.route)
	switches([])
	var roots: Array = data.scenery_roots
	if roots.find("res://data/routes/kerala_nilambur/") < roots.find("res://data/routes/kerala_palakkad/") or roots.find("res://data/routes/kerala_palakkad/") < roots.find("res://data/routes/kerala_north/"): return "Root order " + str(roots)
	var report := terrain_report(w, data)
	for axis in report:
		if report[axis].holes > 0: return "%s: %d holes" % [axis, report[axis].holes]
		if report[axis].worst > 60.0: return "%s: terrain %.0f m from the rail at %.0f" % [axis, report[axis].worst, report[axis].at]
	return true

## Every 500 m along each further axis: the terrain under the alignment against
## the rail height. {axis: {samples, holes, worst, at, mean}}.
static func terrain_report(w: RailWorld, data) -> Dictionary:
	var route: Dictionary = w.scenery.route
	var out := {}
	for k in range(route.axis_starts.size()):
		var slot: int = int(route.axis_starts[k][0])
		if slot < 2: continue
		var first: int = int(route.axis_starts[k][1])
		var last: int = (int(route.axis_starts[k + 1][1]) if k + 1 < route.axis_starts.size() else route.chainage.size()) - 1
		var r := {samples = 0, holes = 0, worst = 0.0, at = 0.0, mean = 0.0}
		var next := float(route.chainage[first])
		for i in range(first, last + 1):
			if float(route.chainage[i]) < next: continue
			next += 500.0
			var p: Array = route.alignment[i]
			var h: float = data.height_at(float(p[0]), float(p[2]))
			r.samples += 1
			if h == 0.0: r.holes += 1; continue
			var d := absf(h - float(p[1]))
			r.mean += d
			if d > r.worst: r.worst = d; r.at = float(route.chainage[i]) - Frames.SLOT_BASE * slot
		if r.samples > r.holes: r.mean /= r.samples - r.holes
		out["slot %d" % slot] = r
	return out

func test_the_all_on_railway_signature_is_pinned():
	var signature := Snapshot.signature(world("PNC"))
	if signature != ALL_ON_SIGNATURE: return "All-on railway signature " + signature
	return true
