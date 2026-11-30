extends RefCounted
## The coast line continued north of Ernakulam to Kozhikode (R73): negative
## coast chainage, 34 stations, the north portal at Kozhikode.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
static var _world: RailWorld

func world() -> RailWorld:
	if _world == null: _world = Kerala.build(true)
	return _world

func _reach(w: RailWorld, from: String, from_dir: int, to: String, to_dir: int) -> float:
	return w._stop_distance(from, from_dir, w.graph.edges[from].length * .5, {block=to, direction=to_dir, s=w.graph.edges[to].length * .5}, [])

func _station(w: RailWorld, code: String) -> Dictionary:
	return w.stations.filter(func(s): return s.code == code)[0]

func test_without_the_continuation_the_railway_is_the_two_line_map():
	Kerala.north_line = false
	var w := Kerala.build(true)
	Kerala.north_line = true
	if w.stations[0].code != "ERS": return "Ernakulam should be the north end"
	if Snapshot.signature(w) != "cf1272d898c07892cdb26b57f3553265bef2783ce2324a8202104ed5c848417d": return "Two-line railway differs from R71/R72"
	return true

func test_stations_run_from_kozhikode_to_ernakulam_on_the_coast_axis():
	var w := world()
	var codes: Array = w.stations.filter(func(s): return s.get("north", false)).map(func(s): return s.code)
	if codes.size() != 34 or codes[0] != "CLT" or codes[-1] != "ERN": return "Stations " + str(codes)
	if w.stations[0].code != "CLT" or w.stations[34].code != "ERS": return "The continuation's stations come first, then Ernakulam"
	var previous := -INF
	for st in w.stations:
		if st.has("line"): break
		if st.s <= previous: return "Chainage not increasing at " + st.code
		previous = st.s
	# Published distances from Ernakulam (India Rail Info), within 600 m.
	var ers: float = _station(w, "ERS").s
	for check in [["ERN", 2.5], ["AWY", 19.5], ["TCR", 74.0], ["SRR", 107.1], ["TIR", 152.1], ["CLT", 193.3]]:
		var km: float = (ers - _station(w, check[0]).s) / 1000.0
		if absf(km - check[1]) > .6: return "%s is %.2f km from Ernakulam, published %.1f" % [check[0], km, check[1]]
	return true

func test_register_platform_counts_are_built():
	var w := world()
	var expected := {ERN=2, AWY=3, AFK=3, CKI=3, TCR=4, MGK=3, VTK=4, SRR=7, TIR=3, TA=3, KUL=2, CLT=4}
	for code: String in expected:
		var st := _station(w, code)
		var faces: int = preload("res://sim/platform_faces.gd").entries(st).size()
		if faces != expected[code]: return "%s has %d platform faces" % [code, faces]
		for road: String in st.platform_tracks:
			if preload("res://sim/berth_clearance.gd").capacity(w, road) < 570: return "A full rake does not fit " + road
	return true

func test_the_existing_straight_north_of_ernakulam_is_unmoved():
	# Ernakulam's throat and stabling stand on this straight: the continuation
	# must lie exactly along it for its first 2.2 km.
	var layout = Kerala.new()
	var route: Dictionary = Kerala.merged().route
	layout.data = route; layout.distance = PackedFloat64Array(route.chainage); layout.line_start = route.line_start
	var a: Array = layout.point(0.0); var b: Array = layout.point(5.6)
	var along := Vector2(b[0] - a[0], b[2] - a[2]).normalized()
	for s in [-10.0, -500.0, -1101.4, -1811.0, -2190.0]:
		var p: Array = layout.point(s)
		var off := Vector2(p[0] - a[0], p[2] - a[2])
		if absf(off.cross(along)) > .05: return "Track at %.0f m is %.2f m off the old straight" % [s, absf(off.cross(along))]
		if absf(off.dot(along) - s) > .05: return "Chainage %.0f m is %.2f m from its place" % [s, off.dot(along) - s]
	return true

func test_each_track_takes_the_stem_in_front_of_it_at_ernakulam():
	var w := world()
	# Southbound (Down) trains arrive on the east track, Ernakulam's Up-side stem;
	# northbound trains leave by the west track, its Down-side stem.
	var down: Dictionary = w.graph.edges["ERN_ERS_D0"]; var up: Dictionary = w.graph.edges["ERN_ERS_U0"]
	if down.b != "ERS_DEPOT_LU_J" or up.b != "ERS_DEPOT_LD_J": return "Stems: %s, %s" % [down.b, up.b]
	if not (w.graph.nodes[down.a].lateral < w.graph.nodes[up.a].lateral and w.graph.nodes[down.b].lateral < w.graph.nodes[up.b].lateral): return "The two tracks cross between Ernakulam Town and Ernakulam"
	if not w.graph.allows("ERN_ERS_D0", 1) or w.graph.allows("ERN_ERS_D0", -1): return "Down line direction"
	# Left-hand running on the whole continuation: Up is west (greater lateral) of Down.
	for section: Dictionary in w.scenery.route.sections:
		if section.get("north", false) and section.up_offset - section.down_offset < 4.2: return "Lines pinched or swapped " + section.a + "–" + section.b
	return true

func test_every_ernakulam_platform_serves_the_line_north():
	var w := world()
	var ers := _station(w, "ERS")
	for road: String in ers.platform_tracks:
		if ers.platform_details[road].get("storage", false): continue
		if not is_finite(_reach(w, "ERN_P1", 1, road, 1)): return road + " cannot be reached from Ernakulam Town"
		if not is_finite(_reach(w, road, -1, "ERN_P2", -1)): return road + " cannot leave for Ernakulam Town"
	# The Kottayam line still needs a reversal at Ernakulam to reach the north.
	if is_finite(_reach(w, "TRTR_P2", -1, "ERN_P2", -1)): return "The Kottayam line reaches Ernakulam Town directly"
	return true

func test_through_run_and_portal_at_kozhikode():
	var w := world()
	var south: float = _reach(w, "CLT_P1", 1, "ERS_P1", 1)
	var north: float = _reach(w, "ERS_P2", -1, "CLT_P2", -1)
	if south < 190000 or south > 195000: return "Kozhikode to Ernakulam %.0f m" % south
	if absf(north - south) > 800: return "Up and Down runs differ: %.0f against %.0f m" % [north, south]
	var portals: Dictionary = w.scenery.network_portals
	if not portals.has("CLT_PORTAL_D") or portals.CLT_PORTAL_D.kind != "entry" or portals.CLT_PORTAL_D.boundary != "north": return "No north entry at Kozhikode"
	if not portals.has("CLT_PORTAL_U") or portals.CLT_PORTAL_U.kind != "exit": return "No north exit at Kozhikode"
	if portals.keys().any(func(k): return str(k).begins_with("ERS_")): return "Ernakulam still has a portal"
	if not is_finite(_reach(w, "CLT_PORTAL_D", 1, "TVC_P1", 1)): return "No through route from the north portal to Thiruvananthapuram"
	return true
