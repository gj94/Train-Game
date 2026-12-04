extends SceneTree
## Headless trial of the new lines (docs/rest-of-map.md): builds the railway with
## the Palakkad line, the Nilambur branch and the Shoranur chord switched on (or
## the switches named), spawns N test services over them from the given clock time
## and runs the dispatcher, then prints an audit: finished services, events (SPAD,
## safety, warnings), the longest waits outside a call, the top speed seen in each
## time-of-day zone and any overspeed. No snapshots, nothing written.
##
##   TRAIN_GAME_NATIVE_CORE=1 <godot> --headless --path . --script res://tools/trial_new_lines.gd -- \
##       [--clock=22:00] [--trains=8] [--hours=3] [--every=10] [--on=palakkad_line,nilambur_line,shoranur_chord] \
##       (also guruvayur_line, ernakulam_chord: their patterns run when they are on) \
##       [--stock=vb8] [--terrain] [--clearances]
##
## --every: minutes between departures of successive services (each pattern runs
## in turn). --terrain: terrain heights under each new axis every 500 m.
## --clearances: closest approach of the new tracks around Shoranur.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Trial := preload("res://sim/trial_services.gd")
const Frames := preload("res://sim/line_frames.gd")
## Call patterns over the new lines ([code, direction]); only those whose lines are on run.
const PATTERNS := [
	["palakkad_line", [["PGT", 1], ["KJKD", 1], ["WRA", 1], ["ETMD", 1], ["MDKI", 1], ["PTJ", 1], ["CBE", 1]]],
	["palakkad_line", [["CBE", -1], ["PTJ", -1], ["MDKI", -1], ["ETMD", -1], ["WRA", -1], ["KJKD", -1], ["PGT", -1]]],
	["nilambur_line", [["SRR", -1], ["VPZ", 1], ["AAM", 1], ["MLTR", 1], ["VNB", 1], ["NIL", 1]]],
	["nilambur_line", [["NIL", -1], ["VNB", -1], ["MLTR", -1], ["AAM", -1], ["SRR", 1]]],
	["shoranur_chord", [["TCR", -1], ["OTP", 1], ["PGT", 1]]],
	["shoranur_chord", [["PGT", -1], ["OTP", -1], ["TCR", 1]]],
	["palakkad_line", [["SRR", 1], ["OTP", 1], ["LDY", 1], ["PGT", 1]]],
	["palakkad_line", [["PGT", -1], ["PLL", -1], ["OTP", -1], ["SRR", -1]]],
	["palakkad_line", [["PGT", 1], ["WRA", 1], ["CBE", 1]]],
	["palakkad_line", [["CBE", -1], ["ETMD", -1], ["PGT", -1]]],
	# Into Shoranur and out over the Thrissur leg and B cabin (the real single legs).
	["palakkad_line", [["TCR", -1], ["SRR", -1]]],
	["palakkad_line", [["SRR", 1], ["TCR", 1]]],
	# The Guruvayur branch (docs/guruvayur-line.md): from Thrissur and from Ernakulam, and back.
	["guruvayur_line", [["TCR", -1], ["PNQ", -1], ["AMLR", 1], ["GUV", 1]]],
	["guruvayur_line", [["GUV", -1], ["AMLR", -1], ["PNQ", 1], ["TCR", 1]]],
	["guruvayur_line", [["ERS", -1], ["ERN", -1], ["TCR", -1], ["GUV", 1]]],
	["guruvayur_line", [["GUV", -1], ["TCR", 1], ["ERN", 1], ["ERS", 1]]],
	# The Ernakulam chord (docs/ernakulam-chord.md): the north to Kottayam without Ernakulam Jn, and back.
	["ernakulam_chord", [["AWY", 1], ["ERN", 1], ["TRTR", 1], ["KTYM", 1]]],
	["ernakulam_chord", [["KTYM", -1], ["TRTR", -1], ["ERN", -1], ["AWY", -1]]],
	["ernakulam_chord", [["ERS", -1], ["TRTR", 1], ["KTYM", 1]]],
	["ernakulam_chord", [["KTYM", -1], ["TRTR", -1], ["ERS", 1]]]]
## Services that reverse at a call (docs/reversing.md), [code, direction, "R"]:
## the direction is the arrival's; the train leaves the other way. With --reversing
## they run as well, with --reversing-only alone.
const REVERSING := [
	["nilambur_line", [["CLT", 1], ["TIR", 1], ["SRR", 1, "R", [1, 2, 3]], ["VPZ", 1], ["AAM", 1], ["NIL", 1]]],
	["nilambur_line", [["NIL", -1], ["VPZ", -1], ["SRR", 1, "R", [1, 2, 3]], ["TIR", -1], ["CLT", -1]]],
	["palakkad_line", [["TCR", -1], ["SRR", -1, "R", [4, 5, 6, 7]], ["OTP", 1], ["PGT", 1]]],
	["palakkad_line", [["PGT", -1], ["OTP", -1], ["SRR", -1, "R", [4, 5, 6, 7]], ["TCR", 1]]],
	["", [["TCR", 1], ["ERS", 1, "R"], ["TRTR", 1], ["KTYM", 1]]],
	["", [["KTYM", -1], ["TRTR", -1], ["ERS", 1, "R"], ["TCR", -1]]]]

func _init() -> void:
	var options := {clock = "22:00", trains = "8", hours = "3", every = "10", on = "palakkad_line,nilambur_line,shoranur_chord", stock = "vb8"}
	var flags := []
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a: options[a.substr(2, a.find("=") - 2)] = a.get_slice("=", 1)
		elif a.begins_with("--"): flags.append(a.substr(2))
	var on: Array = Array(options.on.split(",", false))
	Kerala.palakkad_line = "palakkad_line" in on
	Kerala.nilambur_line = "nilambur_line" in on
	Kerala.shoranur_chord = "shoranur_chord" in on
	Kerala.guruvayur_line = "guruvayur_line" in on
	Kerala.ernakulam_chord = "ernakulam_chord" in on
	var w := Kerala.build(false)
	print("TRIAL railway: lines %s, %d stations, %d edges; native core %s" % [w.scenery.get("lines", []).map(func(l): return l.id), w.stations.size(), w.graph.edges.size(), RailWorld.native_core])
	if "terrain" in flags: _terrain(w)
	if "clearances" in flags: _clearances(w)
	var start: float = float(options.clock.get_slice(":", 0)) * 60.0 + float(options.clock.get_slice(":", 1))
	w.clock_start = start * 60.0
	var patterns := [] if "reversing-only" in flags else PATTERNS.filter(func(p): return p[0] in on)
	if "reversing" in flags or "reversing-only" in flags:
		patterns.append_array(REVERSING.filter(func(p): return p[0] == "" or p[0] in on))
	var count := int(options.trains)
	for i in count:
		if patterns.is_empty(): break
		var p: Array = patterns[i % patterns.size()]
		var minute := fposmod(start + float(options.every) * i, 1440.0)
		var departure := "%02d:%02d" % [int(minute / 60.0), int(minute) % 60]
		var t := Trial.service(w, "T%02d" % (i + 1), options.stock, p[1], departure, 60.0, i > 0)
		print("TRIAL service T%02d %s %s: %s" % [i + 1, departure, " ".join(p[1].map(func(c): return "%s%s%s" % [c[0], "+" if c[1] > 0 else "-", " R" if c.size() > 2 else ""])), "not bookable" if t == null else "booked"])
	var wall := Time.get_ticks_msec()
	var r: Dictionary = Trial.audit(w, float(options.hours) * 3600.0, .5)
	print("TRIAL ran %.0f simulated s to %s in %.1f s" % [r.elapsed, r.clock, (Time.get_ticks_msec() - wall) / 1000.0])
	print("TRIAL finished %d of %d: %s" % [r.finished.size(), r.trains, ", ".join(r.finished)])
	print("TRIAL stabled or off the map %d of %d: %s" % [r.stabled.size(), r.trains, ", ".join(r.stabled)])
	print("TRIAL events %d%s" % [r.events.size(), "" if r.events.is_empty() else ": " + "; ".join(r.events.slice(0, 10))])
	var waits: Array = r.longest.keys()
	waits.sort_custom(func(a, b): return r.longest[a].seconds > r.longest[b].seconds)
	for id in waits.slice(0, 5):
		print("TRIAL longest wait %s %.0f s at %s (%s)" % [id, r.longest[id].seconds, r.longest[id].at, r.longest[id].clock])
	var zones: Array = r.top_speed.keys(); zones.sort()
	for z in zones: print("TRIAL top speed %s %.1f km/h" % [z, r.top_speed[z]])
	print("TRIAL overspeed %d%s" % [r.overspeed.size(), "" if r.overspeed.is_empty() else ": " + "; ".join(r.overspeed.slice(0, 5))])
	for t: Train in w.trains.values():
		if not preload("res://sim/depot_workings.gd").finished(w, t):
			print("TRIAL unfinished %s (%s) at %s: %s%s" % [t.id, t.lifecycle, t.path[0].edge if not t.path.is_empty() else "-", t.status,
				"" if w.dispatch_notices.get(t.id, "") == "" else " · " + str(w.dispatch_notices[t.id])])
	var reversals := Trial.reversal_audit(w)
	for row: Dictionary in reversals:
		print("TRIAL reversal %s at %s road %s (PF %s): in %s at %s, out %s at %s, stood %.1f min (needs %.1f), cab %s, %s" % [row.train, row.station, row.road, row.platforms,
			"%+d" % row.arrive_direction, row.arrived, "%+d" % row.depart_direction, row.departed, row.stood_minutes, row.minutes, row.cab, "OK" if row.ok else row.problem])
	var bad_reversals := reversals.filter(func(row): return not row.ok).size()
	var unfinished: int = int(r.trains) - r.finished.size()
	print("TRIAL RESULT %s" % ("OK" if unfinished == 0 and r.events.is_empty() and r.overspeed.is_empty() and bad_reversals == 0 else "PROBLEMS"))
	quit(0 if unfinished == 0 and r.events.is_empty() and bad_reversals == 0 else 1)

func _terrain(w: RailWorld) -> void:
	var data = preload("res://game/geographic_data.gd").new(w.scenery.route)
	var report: Dictionary = preload("res://tests/test_rest_of_map.gd").terrain_report(w, data)
	for axis in report:
		var r: Dictionary = report[axis]
		print("TRIAL terrain %s: %d samples, %d holes, mean |terrain - rail| %.1f m, worst %.1f m at %.0f m" % [axis, r.samples, r.holes, r.mean, r.worst, r.at])

## Closest approach between tracks of different groups that are not joined.
func _clearances(w: RailWorld) -> void:
	var groups := {}
	for id: String in w.graph.edges:
		var e: Dictionary = w.graph.edges[id]
		var slot := Frames.slot(float(e.get("chainage_start", 0.0)))
		var group := ""
		if slot == 5: group = "chord"
		elif id.begins_with("SRRB_") or id.begins_with("SRRA_"): group = "cabins"
		elif id.begins_with("SRR_P") and ("LEAD" in id or "STEM" in id): group = "palakkad leg"
		elif slot == 2 and float(e.chainage_start) < Frames.SLOT_BASE * 2 + 2500.0: group = "palakkad leg"
		elif id.begins_with("SRR_N") or (slot == 3 and float(e.chainage_start) < Frames.SLOT_BASE * 3 + 4000.0): group = "nilambur"
		elif id.begins_with("SRR_DEPOT_"): group = "SRR " + id.substr(10, 2) + " fan"
		elif slot == 0 and float(e.chainage_start) > -108500.0 and float(e.chainage_end) < -103000.0: group = "coast"
		if group.is_empty(): continue
		if not groups.has(group): groups[group] = []
		groups[group].append(id)
	var boxes := {}
	for g: String in groups:
		for id: String in groups[g]:
			var r := Rect2(); var first := true
			for p: Vector3 in w.graph.edges[id].points:
				if first: r = Rect2(p.x, p.z, 0, 0); first = false
				else: r = r.expand(Vector2(p.x, p.z))
			boxes[id] = r.grow(200.0)
	var names: Array = groups.keys(); names.sort()
	for i in names.size():
		for j in range(i + 1, names.size()):
			var best := INF; var where := ""
			for a: String in groups[names[i]]:
				for b: String in groups[names[j]]:
					if not boxes[a].intersects(boxes[b]): continue
					var ea: Dictionary = w.graph.edges[a]; var eb: Dictionary = w.graph.edges[b]
					if ea.a in [eb.a, eb.b] or ea.b in [eb.a, eb.b]: continue
					var pa: PackedVector3Array = ea.points; var pb: PackedVector3Array = eb.points
					for k in range(0, pa.size(), 2):
						for m in range(0, pb.size(), 2):
							var d := Vector2(pa[k].x - pb[m].x, pa[k].z - pb[m].z).length()
							if d < best: best = d; where = a + " / " + b
			if best < 200.0: print("TRIAL clearance %s - %s: %.1f m (%s)" % [names[i], names[j], best, where])
