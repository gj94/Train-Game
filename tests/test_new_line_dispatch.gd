extends RefCounted
## The dispatcher on the new single lines (docs/new-line-dispatch.md): the
## junction onto the Guruvayur branch out on plain line (gates), the Nilambur
## branch's crossing stations, alternation, a non-stop train through a crossing
## station, a rake turning round at a terminus. Short versions of the stress
## trials (tools/trial_new_lines.gd --stress); every new line on. With every
## switch off none of these rules exists (no frame network).
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Trial := preload("res://sim/trial_services.gd")
const Planner := preload("res://sim/dispatch_planner.gd")
const Depot := preload("res://sim/depot_workings.gd")
const ALL := ["palakkad_line", "nilambur_line", "shoranur_chord", "guruvayur_line", "ernakulam_chord"]

static func _switches(names: Array) -> void:
	Kerala.palakkad_line = "palakkad_line" in names
	Kerala.nilambur_line = "nilambur_line" in names
	Kerala.shoranur_chord = "shoranur_chord" in names
	Kerala.guruvayur_line = "guruvayur_line" in names
	Kerala.ernakulam_chord = "ernakulam_chord" in names

## A fresh railway with every new line on (each test books its own services).
static func _world(clock: String = "22:00") -> RailWorld:
	_switches(ALL)
	var w := Kerala.build(false)
	_switches([])
	w.clock_start = (float(clock.get_slice(":", 0)) * 60.0 + float(clock.get_slice(":", 1))) * 60.0
	return w

## Books `count` services each way every `every` minutes from `clock`: up and down
## call lists. Returns the ids booked or a string on failure.
static func _book(w: RailWorld, up: Array, down: Array, count: int, every: int, clock: String = "22:00"):
	var start: float = float(clock.get_slice(":", 0)) * 60.0 + float(clock.get_slice(":", 1))
	var ids := []
	for k in count:
		var minute := start + every * k
		var departure := "%02d:%02d" % [int(fposmod(minute, 1440.0) / 60.0), int(fposmod(minute, 1440.0)) % 60]
		for way in 2:
			var calls: Array = up if way == 0 else down
			if calls.is_empty(): continue
			var id := "%s%02d" % ["U" if way == 0 else "D", k + 1]
			if Trial.service(w, id, "vb8", calls, departure, 60.0, true, 1 + int(minute / 1440.0)) == null: return "%s not bookable" % id
			ids.append(id)
	return ids

## Runs and checks: no event, nobody standing off a station longer than
## `off_limit` s, every train either finished or not standing longer than
## `stand_limit` s at the end. Returns the audit or a failure string.
static func _run(w: RailWorld, hours: float, off_limit: float = 1200.0, stand_limit: float = 3600.0):
	var r: Dictionary = Trial.audit(w, hours * 3600.0, .5)
	if not r.events.is_empty(): return "events: %s" % r.events.slice(0, 3)
	if float(r.off_station.get("seconds", 0.0)) > off_limit: return "stood %.0f s off a station: %s at %s" % [r.off_station.seconds, r.off_station.train, r.off_station.at]
	for t: Train in w.trains.values():
		if t.lifecycle == "active" and not Depot.finished(w, t) and float(r.waits.get(t.id, 0.0)) > stand_limit:
			return "%s stood %.0f s at %s: %s" % [t.id, r.waits[t.id], t.path[0].edge, w.dispatch_notices.get(t.id, t.status)]
	return r

func test_no_gates_without_the_new_lines():
	_switches([])
	var w := Kerala.build(false)
	var planner = w.dispatcher()._planner
	if not planner.gates(w).is_empty(): return "gates on today's railway: %s" % planner.gates(w)
	if Planner._network(w): return "today's railway has a frame network"
	return true

## Punkunnam (the reported jam): the junction home onto the branch stands inside
## the crossover's clearance, so a Guruvayur train waiting there fouled the way
## off the branch while the branch train waited for it. Now the junction route is
## set with Thrissur's starter, or the train waits at Thrissur.
func test_punkunnam_junction_route_is_set_from_thrissur():
	var w := _world()
	var planner = w.dispatcher()._planner
	if planner.gates(w).get("MGK_PNQ_U7-H", "") != "PNQ_single": return "gates %s" % planner.gates(w)
	var ids = _book(w, [["TCR", -1], ["PNQ", -1], ["AMLR", 1], ["GUV", 1]], [["GUV", -1], ["AMLR", -1], ["PNQ", 1], ["TCR", 1]], 2, 20)
	if ids is String: return ids
	var first = _run(w, .6)
	if first is String: return first
	if not w.dispatcher().journal.any(func(j): return j.kind == "junction_route" and j.text.begins_with("Set MGK_PNQ_U7-H")): return "no junction route set ahead"
	var r = _run(w, 1.0)
	if r is String: return r
	for id in ids:
		if id not in r.finished: return "%s did not finish (%s)" % [id, w.trains[id].status]
	return true

## Both ways every 5 minutes for an hour: the branch is worked in turn (both
## directions get trains through), held at Thrissur and Guruvayur, no deadlock.
func test_guruvayur_branch_alternates_at_five_minutes():
	var w := _world("08:00")
	var ids = _book(w, [["TCR", -1], ["GUV", 1]], [["GUV", -1], ["TCR", 1]], 12, 5, "08:00")
	if ids is String: return ids
	var r = _run(w, 2.0)
	if r is String: return r
	var up: int = r.finished.filter(func(id): return id.begins_with("U")).size()
	var down: int = r.finished.filter(func(id): return id.begins_with("D")).size()
	if up < 2 or down < 2: return "finished up %d down %d" % [up, down]
	return true

## The Nilambur branch every 10 minutes both ways (deadlocked before at its
## crossing stations): trains wait at stations with loops, none stalls.
func test_nilambur_ten_minute_headway_does_not_deadlock():
	var w := _world()
	var ids = _book(w, [["SRR", -1], ["VPZ", 1], ["AAM", 1], ["MLTR", 1], ["VNB", 1], ["NIL", 1]], [["NIL", -1], ["VNB", -1], ["MLTR", -1], ["AAM", -1], ["SRR", 1]], 3, 10)
	if ids is String: return ids
	var r = _run(w, 4.0)
	if r is String: return r
	if r.finished.size() < 6: return "finished %d: %s" % [r.finished.size(), r.finished]
	return true

## A train calling at a halt inside a single section and not at the crossing
## station beyond (Vallapuzha, then Nilambur Road) is received there: its way out
## leads on to its next call beyond the station, not back to the halt.
func test_non_stop_train_through_a_crossing_station():
	var w := _world("08:00")
	var t := Trial.service(w, "N1", "vb8", [["SRR", -1], ["VPZ", 1], ["NIL", 1]], "08:00", 60.0, false)
	if t == null: return "not bookable"
	var r = _run(w, 1.6)
	if r is String: return r
	if "N1" not in r.finished: return "N1 did not finish: %s" % w.dispatch_notices.get("N1", t.status)
	return true

## A rake turns round at a terminus and works back (docs/reversing.md): a
## reversing call at Guruvayur.
func test_rake_turns_round_at_guruvayur():
	var w := _world("08:00")
	var t := Trial.service(w, "G1", "vb8", [["TCR", -1], ["PNQ", -1], ["AMLR", 1], ["GUV", 1, "R"], ["AMLR", -1], ["PNQ", 1], ["TCR", 1]], "08:00", 60.0, false)
	if t == null: return "not bookable"
	var r = _run(w, 1.5)
	if r is String: return r
	if "G1" not in r.finished: return "G1 did not finish: %s" % t.status
	var rows := Trial.reversal_audit(w)
	if rows.size() != 1 or not rows[0].ok: return "reversal %s" % [rows]
	return true

## A full-length express (LHB, 548 m) leaves Ernakulam Jn over the single leg into
## D cabin, whose roads have 516 m between both ways' signals but 732 m towards
## each way's own (berth_clearance.room_toward): it was never admitted (5 Dec 2026,
## the new day's first trial: every via-Kottayam express from Ernakulam stood).
func test_full_length_express_over_the_leg_into_d_cabin():
	var w := _world("01:00")
	var room: float = preload("res://sim/berth_clearance.gd").room_toward(w, "ERSD_P1", 1)
	if preload("res://sim/berth_clearance.gd").capacity(w, "ERSD_P1", false) >= 548.0 or room < 548.0: return "D cabin's roads changed: rework this test (room %.0f)" % room
	var t := Trial.service(w, "X1", "lhb", [["ERS", -1], ["TRTR", 1], ["KTYM", 1]], "01:00", 60.0, false)
	if t == null: return "not bookable"
	var r = _run(w, 1.5)
	if r is String: return r
	if "X1" not in r.finished: return "X1 did not reach Kottayam: %s" % w.dispatch_notices.get("X1", w.trains["X1"].status)
	return true

## The coast's own single lines south of Ernakulam keep their rules on the
## railway of several lines (dispatch_planner.old_coast_section); the new single
## lines and Shoranur's legs take the several-lines rules.
func test_coast_single_lines_keep_their_rules():
	var w := _world("08:00")
	var sections := {}
	for e: String in w.single_line_sections: sections[w.single_line_sections[e]] = true
	for name in ["ERS_single", "TVC_single"]:
		if not sections.has(name): return "no section " + name
		if not Planner.old_coast_section(w, name): return name + " should keep the coast's rules"
	for name in ["ERS_ERSD_single", "SRR_single", "SRR_VDKS_single"]:
		if sections.has(name) and Planner.old_coast_section(w, name): return name + " should take the several-lines rules"
	if not Planner.old_coast_station(preload("res://sim/line_frames.gd").by_code(w, "KZK")): return "Kazhakuttam is a coast station"
	if Planner.old_coast_station(preload("res://sim/line_frames.gd").by_code(w, "TRTR")): return "Tripunithura is on the Kottayam line"
	return true
