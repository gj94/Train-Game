extends RefCounted
## Separate immutable baselines. Selecting one never edits another timetable or save.
## Only the latest timetable ships (Nov 2026): Coastal Overtakes on the
## Predictive V2 dispatcher. Older days were retired with the station crossovers;
## their data and authoring tools remain in git history.
const DAYS := [
	{id="overtakes_v2",name="Kerala Overtakes 256",description="A busy day from Kozhikode to Nagercoil and through Kottayam, built around passing: locals, MEMUs and mails are booked into loops while expresses and Vande Bharats go by. Sixty-five trains use the Kottayam line: expresses from Ernakulam through Kottayam to Kayamkulam and on south, four Amrit Bharat expresses between Ernakulam and Kayamkulam, and the line's own MEMUs and DEMUs. Tejas, Humsafar, Garib Rath, Antyodaya and Double Decker rakes run among the expresses, behind seven classes of electric and diesel locomotive. Six Vande Bharat pairs run the whole main line, from beyond Kozhikode to beyond Nagercoil, on a clear road. North of Ernakulam the line to Thrissur, Shoranur and Kozhikode has its own MEMUs and intercities. Long booked waits are part of the timetable; your driving changes the outcome.",
		starts="res://data/timetables/overtakes_v2/starts",times="res://data/timetables/overtakes_v2/times",count=256,dispatcher="predictive"}]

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
	choice.timetable_id=definition(str(choice.get("timetable_id",tree.get_meta("timetable_id","overtakes_v2")))).id
	for key in preload("res://game/save_load.gd").META:
		if tree.has_meta(key):tree.remove_meta(key)
	tree.set_meta("prepared_start",choice)
