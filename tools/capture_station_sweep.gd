extends SceneTree
## Four pictures of each station for a visual check of its surroundings: from the air on
## both sides of the line, and from about 20 m up beyond each end looking along it.
## Saves .local/world/sweep/<tag>-<code>-<view>.png.
##   godot --path . --windowed --resolution 1440x900 --script res://tools/capture_station_sweep.gd -- --codes=TIR,PTB [--tag=x] [--views=air_a,air_b,end_a,end_b]
var game
var tag:="sweep"
var codes:=["TIR"]
var views:=["air_a","air_b","end_a","end_b"]
func _initialize() -> void:
	set_meta("route","kerala_coast");set_meta("traffic_seed",0)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tag="):tag=arg.trim_prefix("--tag=")
		if arg.begins_with("--codes="):codes=Array(arg.trim_prefix("--codes=").split(","))
		if arg.begins_with("--views="):views=Array(arg.trim_prefix("--views=").split(","))
	call_deferred("run")
func settle(code: String) -> void:
	var started:=Time.get_ticks_msec()
	for i in 8:await process_frame
	while (game.wv.loading or not game.wv.loaded.has("station:"+code) or game.wv.has_pending_work()) and Time.get_ticks_msec()-started<120000:await process_frame
	for i in 25:await process_frame
func run() -> void:
	Engine.max_fps=30;root.size=Vector2i(1440,900)
	DirAccess.make_dir_recursive_absolute("res://.local/world/sweep")
	change_scene_to_file("res://game/main.tscn")
	await process_frame;await process_frame
	game=current_scene;game.set_physics_process(false)
	await settle("ERS")
	game._set_paused(true);game.hud.show_modal("");game.hud.hide()
	for code: String in codes:
		var found: Array=game.world.stations.filter(func(s):return s.code==code)
		if found.is_empty():continue
		var station: Dictionary=found[0]
		game._visit_station(game.world.stations.find(station));await settle(code)
		# The station's middle and its line direction, from its first platform road.
		var road: String=station.platform_tracks[0]
		var length: float=game.world.graph.edges[road].length
		var p: Vector3=game.world.graph.position_relative(road,length*.5,game.wv.coordinate_origin)
		var f: Vector3=game.world.graph.tangent(road,length*.5,1);f.y=0;f=f.normalized()
		var r: Vector3=f.cross(Vector3.UP)
		var half:=maxf(160.0,length*.5)
		for view in views:
			var eye: Vector3;var target: Vector3
			match view:
				"air_a":eye=p-r*150+Vector3.UP*55;target=p-r*10
				"air_b":eye=p+r*150+Vector3.UP*55;target=p+r*10
				"end_a":eye=p-f*(half+60)-r*25+Vector3.UP*20;target=p
				"end_b":eye=p+f*(half+60)+r*25+Vector3.UP*20;target=p
			eye.y=maxf(eye.y,game.wv.terrain_height(eye.x,eye.z)+12.0)
			game.cam.enter_free(eye,(target-eye).normalized());game._set_cab_visuals(false);game.hud.hide()
			await settle(code)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://.local/world/sweep/%s-%s-%s.png" % [tag,code.to_lower(),view])
			print("SWEEP ",code," ",view)
	print("DONE")
	OS.kill(OS.get_process_id())
