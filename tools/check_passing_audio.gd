extends SceneTree
## Native pass-by sound check in the rendered game: replays a recorded state in
## which other trains overtake and meet the player's K1, from a passenger seat
## (default) or the cab (--view=cab), and logs every bow pulse and tail
## suction with closing speed and level, plus the PassingAir bus level.
## Usage (windowed or headless with --audio-driver Dummy):
##   <godot> --path . --script res://tools/check_passing_audio.gd -- [--view=cab] [--seconds=240]
##     [--snapshot=res://data/timetables/intensive_v2/times/T042600.bin] [--output=res://.local/passing-audio]
const Snapshot:=preload("res://sim/world_snapshot.gd")
var source:="res://data/timetables/intensive_v2/times/T042600.bin"
var folder:="res://.local/passing-audio"
var duration:=240.0
var view_mode:="passenger"
var preset:=-1        # 0/1/2 = first/middle/last passenger coach
var head_out:=0       # -1 left, 1 right: passenger head-out from that coach
var probe:="B002"
var report:={events=[],bins=[],failures=[]}
var air_capture: AudioEffectCapture
const METERED:=["RailImpacts","RailRolling","TrainWind","PassingAir","CoachBody","Master"]
var meter:={}

func _initialize() -> void:call_deferred("run")
func frames(count: int=5) -> void:
	for i in count:await process_frame

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--snapshot="):source=arg.trim_prefix("--snapshot=")
		elif arg.begins_with("--output="):folder=arg.trim_prefix("--output=")
		elif arg.begins_with("--seconds="):duration=float(arg.trim_prefix("--seconds="))
		elif arg.begins_with("--view="):view_mode=arg.trim_prefix("--view=")
		elif arg.begins_with("--preset="):preset=int(arg.trim_prefix("--preset="))
		elif arg.begins_with("--head-out="):head_out=int(arg.trim_prefix("--head-out="))
		elif arg.begins_with("--probe="):probe=arg.trim_prefix("--probe=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var file:=FileAccess.open_compressed(source,FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
	if file==null:printerr("Missing snapshot");quit(1);return
	var restored:=Snapshot.restore(file.get_var());file.close()
	if not restored.ok:printerr(restored.reason);quit(1);return
	var w: RailWorld=restored.world
	set_meta("benchmark",true)
	set_meta("prepared_start",{world=w,service="K1",mode="ride",timetable_id="intensive_v2",passenger_start=view_mode!="cab"})
	root.size=Vector2i(1280,720);Engine.max_fps=60
	change_scene_to_file("res://game/main.tscn");await frames()
	var game=current_scene
	var began:=Time.get_ticks_msec()
	while game.wv.loading and Time.get_ticks_msec()-began<150000:await process_frame
	if game.wv.loading:printerr("Scene did not finish loading");quit(1);return
	game.audio_options.reference=false;game.audio_options.apply()
	if view_mode=="cab":game.cam.set_mode(1)
	if preset>=0:game._passenger_preset(preset);await frames()
	if head_out!=0:game._head_out_camera(head_out,false);await frames()
	game.hud.show_modal("");game._set_paused(false)
	var index:=AudioServer.get_bus_index("PassingAir")
	if index>=0:
		air_capture=AudioEffectCapture.new();air_capture.buffer_length=2
		AudioServer.add_bus_effect(index,air_capture)
	var seen:={}
	var start_clock:=w.clock_seconds();began=Time.get_ticks_msec()
	var next_bin:=0.0
	while w.clock_seconds()-start_clock<duration and Time.get_ticks_msec()-began<900000:
		await process_frame
		for node in game.find_children("PassingAudio","Node3D",true,false):
			var key: String=node.view.train.id
			var last: Dictionary=seen.get(key,{pulses=0,sucks=0})
			if node.pulses>last.pulses or node.sucks>last.sucks:
				var listener: Vector3=game.cam.global_position
				var cars:={}
				var sound=game.train_audio.get(key)
				if sound!=null and node.sucks>last.sucks:
					# Wheel impacts of the passing train during its pass, per vehicle.
					var span: float=node.view.train.length/maxf(1.0,absf(node.last_closing))+3.0
					for e in sound.debug_events:
						if sound._time-e.arrival>span:continue
						var car:=str(sound._identities[e.axle].vehicle)
						var c: Dictionary=cars.get(car,{heard=0,virtual=0})
						c["virtual" if e.virtual else "heard"]+=1;cars[car]=c
				report.events.append({clock=w.clock_text(),train=key,kind="pulse" if node.pulses>last.pulses else "suck",
					pulse_db=node.last_pulse_db,other_speed_kmh=absf(node.view.train.speed)*3.6,own_speed_kmh=absf(game.train.speed)*3.6,
					distance=node.view.motion.point(0).distance_to(listener),view=game.cam.mode,
					lateral=node.last_lateral,closing_kmh=node.last_closing*3.6,inside_response=node.last_response,peak_hiss_db=node.peak_hiss_db,impacts_by_car=cars})
				print("PASSING ",JSON.stringify(report.events[-1]))
			seen[key]={pulses=node.pulses,sucks=node.sucks}
		for name in METERED:
			var bus_index:=AudioServer.get_bus_index(name)
			if bus_index<0:continue
			var peak:=maxf(AudioServer.get_bus_peak_volume_left_db(bus_index,0),AudioServer.get_bus_peak_volume_right_db(bus_index,0))
			meter[name]=maxf(meter.get(name,-200.0),peak)
		var wall:=(Time.get_ticks_msec()-began)*.001
		if wall<next_bin:continue
		next_bin=wall+.25
		var rms:=0.0
		if air_capture!=null:
			var pcm: PackedVector2Array=air_capture.get_buffer(air_capture.get_frames_available())
			var total:=0.0
			for sample in pcm:total+=sample.length_squared()*.5
			rms=sqrt(total/maxi(1,pcm.size()))
		report.bins.append({clock=w.clock_seconds(),air_rms=rms,own_speed_kmh=absf(game.train.speed)*3.6,peak_db=meter.duplicate(),rolling=_rolling_probe(game)})
		meter.clear()
	if report.events.is_empty():report.failures.append("No pass-by cue fired in "+str(duration)+" s")
	for id in game.train_audio:
		var sound=game.train_audio[id]
		var dead:=0
		for b in sound._bogies:if -1 in b.ids:dead+=1
		if dead>0:report.failures.append("%s: %d of %d bogies have no rolling voice"%[id,dead,sound._bogies.size()])
	FileAccess.open(folder+"/report-"+view_mode+("-p%d"%preset if preset>=0 else "")+("-h%d"%head_out if head_out!=0 else "")+".json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	print("PASSING_END events=",report.events.size()," failures=",report.failures)
	quit(0 if report.failures.is_empty() else 1)

func _rolling_probe(game) -> Dictionary:
	var sound=game.train_audio.get(probe)
	if sound==null or sound._bogies.is_empty():return {}
	var dead:=0;var near:=-1;var best:=INF
	for i in sound._bogies.size():
		var b: Dictionary=sound._bogies[i]
		if -1 in b.ids:dead+=1
		var d: float=b.get("position",Vector3.INF).distance_to(sound._ear.get("position",Vector3.ZERO))
		if d<best:best=d;near=i
	return {bogies=sound._bogies.size(),dead=dead,nearest=near,distance=best,roll_gain=sound._roll_gain,received=sound.received().x,car=sound._bogies[near].car}
