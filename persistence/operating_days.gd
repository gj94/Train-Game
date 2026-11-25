extends RefCounted
## Separate immutable baselines. Selecting one never edits another timetable or save.
const DAYS := [
	{id="standard",name="Classic · Standard 100",description="The original hundred-service schedule, with the existing booked departure times.",
		starts="res://data/service_starts",times="res://data/railway_times",count=100,dispatcher="classic"},
	{id="intensive",name="Classic · Intensive 140",description="More limited-stop relief trains and a slower all-stations K1. Extra traffic concentrates on the double-line middle section.",
		starts="res://data/timetables/intensive/starts",times="res://data/timetables/intensive/times",count=140,dispatcher="classic"},
	{id="standard_v2",name="Predictive V2 · Standard 100",description="The standard departures with predictive passing plans based on speed, stop patterns and expected delay.",
		starts="res://data/timetables/standard_v2/starts",times="res://data/timetables/standard_v2/times",count=100,dispatcher="predictive"},
	{id="intensive_v2",name="Predictive V2 · Intensive 140",description="Staggered relief workings and predictive dispatch spread passing opportunities along the route. The actual outcome changes with your driving.",
		starts="res://data/timetables/intensive_v2/starts",times="res://data/timetables/intensive_v2/times",count=140,dispatcher="predictive"},
	{id="network",name="Classic · Coastal Network 208",description="A representative 24-hour railway: locals, long-distance mail/express, superfast and Vande Bharat. Through services enter and leave beyond ERS and NCJ; times and extra workings are authored for the game.",
		starts="res://data/timetables/network/starts",times="res://data/timetables/network/times",count=208,dispatcher="classic"},
	{id="network_v2",name="Predictive V2 · Coastal Network 179 (long waits)",description="179 local, mail/express, superfast and Vande Bharat services across day and night. Long waits can occur: this optional timetable exceeds the usual wait targets. Both full-day tests completed every service without safety events; your driving changes the outcome.",
		starts="res://data/timetables/network_v2/starts",times="res://data/timetables/network_v2/times",count=179,dispatcher="predictive"},
	{id="overtakes_v2",name="Predictive V2 · Coastal Overtakes",description="A busy day built around passing: locals, MEMUs and mails are booked into loops while expresses and Vande Bharats go by. Every Vande Bharat runs the whole line, beyond Ernakulam to beyond Nagercoil, and trains via Kottayam join at Kayamkulam. Long booked waits are part of the timetable; your driving changes the outcome.",
		starts="res://data/timetables/overtakes_v2/starts",times="res://data/timetables/overtakes_v2/times",count=144,dispatcher="predictive"}]

static func index_of(id: String) -> int:
	for i in DAYS.size():
		if DAYS[i].id==id:return i
	return 0

static func definition(id: String) -> Dictionary:
	return DAYS[index_of(id)]

static func available(id: String) -> bool:
	var day:=definition(id)
	var starts:=preload("res://persistence/service_starts.gd").catalogue(day.starts)
	var times:=preload("res://persistence/railway_times.gd").catalogue(day.times)
	return starts.ok and times.ok and starts.data.services.size()==day.count and starts.data.get("dispatcher","classic")==day.dispatcher and times.data.get("dispatcher","classic")==day.dispatcher

static func stage_start(tree: SceneTree,choice: Dictionary) -> void:
	# Capture the selected day before clearing the previous journey's metadata.
	# Departure loaders carry an explicit ID; time-browser entries inherit it.
	choice.timetable_id=definition(str(choice.get("timetable_id",tree.get_meta("timetable_id","standard")))).id
	for key in preload("res://game/save_load.gd").META:
		if tree.has_meta(key):tree.remove_meta(key)
	tree.set_meta("prepared_start",choice)
