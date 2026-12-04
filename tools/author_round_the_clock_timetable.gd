extends SceneTree
## Author the Kerala Round the Clock day (356 services, predictive V2) from
## tools/timetables/kerala_round_the_clock.gd, planned from scratch on the whole
## map by kerala_overtakes.gd's path planner in free mode, and print the plan.
## <godot> --headless --path . --script res://tools/author_round_the_clock_timetable.gd [-- --output=res://... --check --log --plan=res://...json]
var PATH := "res://art/timetables/kerala-round-the-clock.json"
func _initialize() -> void:call_deferred("run")
func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):PATH = arg.trim_prefix("--output=")
	var Gen = load("res://tools/timetables/kerala_overtakes.gd")
	Gen.pattern_override = load("res://tools/timetables/kerala_round_the_clock.gd").PATTERN
	Gen.terminals = load("res://tools/timetables/kerala_round_the_clock.gd").TERMINALS
	var slack: Dictionary = load("res://tools/timetables/kerala_round_the_clock.gd").HOLDS_AS_SLACK
	Gen.holds_as_slack = slack.values().has(true)
	Gen.slack_coast_line = slack.get("coast_line", false)
	Gen.slack_nagercoil_line = slack.get("nagercoil_line", false)
	Gen.slack_double_line = slack.get("double_line", false)
	Gen.planner_tuning = load("res://tools/timetables/kerala_round_the_clock.gd").PLANNER
	Gen.pinned = false
	Gen.via_kottayam = true
	Gen.north_services = true
	var w = load("res://sim/layouts/kerala_coast.gd").build(true)
	var began := Time.get_ticks_msec()
	var day: Dictionary = Gen.pack(w, true)
	if not day.ok:printerr(day.reason);quit(1);return
	day.data.name = "Kerala Round the Clock · Predictive V2"
	day.data.provenance.notice = "Not a published Indian Railways timetable. A new authored day of 356 services, busier through the night; portal times are corridor entry or exit times and distant journey names are off-map continuations. Booked waits come from an offline path plan in precedence order."
	var checked: Dictionary = load("res://sim/service_pack.gd").build(day.data)
	if not checked.ok:printerr(checked.reason);quit(1);return
	var places := {}
	for o in day.overtakes:places[o.station] = places.get(o.station, 0) + 1
	var hours := {}
	var night := 0
	for s in day.data.services:
		var h: int = int(s.departure.get_slice(":", 0))
		hours[h] = hours.get(h, 0) + 1
		if h >= 22 or h < 5:night += 1
	var by: Dictionary = {}
	for s in day.data.services:by[s.journey.category] = by.get(s.journey.category, 0) + 1
	print("services=%d by_category=%s departures_22_to_05=%d planned_overtakes=%d locations=%d unresolved=%d dropped=%d planned_in=%.1fs" % [day.data.services.size(), by, night, day.overtakes.size(), places.size(), day.unresolved.size(), day.dropped.size(), (Time.get_ticks_msec() - began) / 1000.0])
	var line := []
	for h in 24:line.append("%02d:%d" % [h, hours.get(h, 0)])
	print("departures by hour: ", " ".join(line))
	for u in day.unresolved:print("UNRESOLVED ", u.train, " ", u.conflict)
	if "--log" in OS.get_cmdline_user_args():
		for l in day.log:print("LOG ", l)
	for arg in OS.get_cmdline_user_args():
		# --plan=<file>: the planner's booked overtakes and resolved conflicts, for reports.
		if arg.begins_with("--plan="):FileAccess.open(arg.trim_prefix("--plan="), FileAccess.WRITE).store_string(JSON.stringify({overtakes=day.overtakes, unresolved=day.unresolved, log=day.log}, " "))
	var text := JSON.stringify(checked.data, "\t") + "\n"
	if "--check" in OS.get_cmdline_user_args():
		if JSON.parse_string(FileAccess.get_file_as_string(PATH)) != JSON.parse_string(JSON.stringify(checked.data)):
			printerr("Authored pack differs from definitions: ", PATH);quit(1);return
		print("REPRODUCED ", PATH);quit();return
	FileAccess.open(PATH, FileAccess.WRITE).store_string(text)
	print("AUTHORED ", PATH, " services=", checked.world.trains.size())
	quit()
