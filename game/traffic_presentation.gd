extends RefCounted
## Detailed vehicles and pooled sound are local to the observer. All services
## continue in RailWorld regardless of whether their presentation is resident.
const View := preload("res://game/ported_train_view.gd")
const Sound := preload("res://game/platform_audio.gd")
const LOAD_DISTANCE := 3200.0
const UNLOAD_DISTANCE := 4500.0
var game
var roots := {}
var followed_service := ""
# Geometry is immutable for this world; every train keeps its own playback history.
var shared_contacts
var _check_in := 0.0
const HIDDEN_ASSEMBLY_USEC:=8000
var builds:=preload("res://game/train_build_queue.gd").new()

func ensure_view(id: String) -> void:
	if game.train_views.has(id):return
	request_view(id,false)
	while builds.pending.has(id):builds.advance(game,id,true)

func request_view(id: String,audio: bool=true) -> void:
	if game.train_views.has(id) or builds.pending.has(id):return
	var parent:=Node3D.new()
	parent.name="Service_"+id
	game.add_child(parent)
	roots[id]=parent
	builds.request(game,id,parent,audio)

func ensure_audio(id: String) -> void:
	if game.train_audio.has(id): return
	ensure_view(id)
	var sound:=Sound.new()
	sound.game=game
	game.add_child(sound)
	sound.motion=game.train_motions[id]
	if shared_contacts!=null and shared_contacts.graph==game.world.graph:sound.layout=shared_contacts
	sound.setup(game.world.trains[id],game.world,game.geographic_listener if game.geographic_drive else game.cam,game.train_views[id].sound_axles())
	shared_contacts=sound.layout
	sound.simulation_rate=game.time_scale
	sound.set_paused(game.paused or (game.geographic_drive and game.wv.loading))
	sound.listener_owner=game.audio
	sound.joint_hit.connect(func(edge: String,k: int,_cls: int): game.wv.flash_joint(edge,k))
	game.train_audio[id]=sound
	var engine:=preload("res://game/engine_audio.gd").new()
	engine.name="EngineAudio"
	roots[id].add_child(engine)
	engine.setup(game,game.train_views[id],sound)
	sound.engine=engine
	var body:=preload("res://game/coach_rattle_audio.gd").new()
	body.name="CoachRattleAudio"
	roots[id].add_child(body)
	body.setup(game,game.train_views[id],sound)
	var air:=preload("res://game/train_air_audio.gd").new()
	roots[id].add_child(air);air.setup(game,game.train_views[id],sound)
	var passing:=preload("res://game/passing_audio.gd").new()
	passing.name="PassingAudio"
	roots[id].add_child(passing);passing.setup(game,game.train_views[id],sound)
	var stopping:=preload("res://game/stopping_audio.gd").new()
	stopping.name="StoppingAudio"
	roots[id].add_child(stopping);stopping.setup(game,game.train_views[id],sound)

func distance_to(id: String) -> float:
	if game.world.trains[id].lifecycle != "active": return INF
	var motion=game.train_motions[id]
	# Include the tail: long formations must not vanish beside the camera.
	return minf(motion.point(0).distance_to(game.cam.global_position),motion.point(game.world.trains[id].length).distance_to(game.cam.global_position))

func update(delta: float) -> void:
	if not game.geographic_drive: return
	builds.advance(game)
	# Behind the loading screen (a journey starting, a jump, the end of a time
	# skip) nobody needs smooth frames: assemble coaches for several milliseconds
	# a frame, whichever train is ready, and ask for every train in range without
	# the half-second spacing. In play it stays one coach a frame.
	var hidden: bool=game.wv!=null and game.wv.get("loading")==true
	if hidden:
		var began:=Time.get_ticks_usec()
		while Time.get_ticks_usec()-began<HIDDEN_ASSEMBLY_USEC:
			var progressed:=false
			for id: String in builds.pending.keys():
				var before: int=builds.steps
				builds.advance(game,id)
				if builds.steps!=before:
					progressed=true;break
			if not progressed:break
	_check_in-=delta
	if _check_in>0 and not hidden: return
	_check_in=.5
	var candidate:=""
	var nearest:=INF
	for id in game.world.trains:
		if game.world.trains[id].lifecycle != "active":
			if id==followed_service:
				followed_service=""
				game.cam.follow=false
				game.cam.follow_point=Callable()
			if roots.has(id):
				# Keep the selected observer binding valid after its service stores;
				# its hidden view/audio are released on the next service handover.
				if id==game.train.id:
					roots[id].visible=false
					if game.train_audio.has(id):game.train_audio[id].set_paused(true)
				else:release(id)
			continue
		if id==game.train.id or id==followed_service: continue
		var distance:=distance_to(id)
		if roots.has(id):
			if distance>UNLOAD_DISTANCE: release(id)
		elif distance<LOAD_DISTANCE and distance<nearest:
			candidate=id
			nearest=distance
	# Resources load in the background; at most one coach assembles per frame.
	if not candidate.is_empty():request_view(candidate)

func release(id: String) -> void:
	builds.cancel(id)
	if game.train_audio.has(id):
		game.train_audio[id].set_paused(true)
		game.train_audio[id].queue_free()
		game.train_audio.erase(id)
	if roots.has(id):
		roots[id].queue_free()
		roots.erase(id)
	game.train_views.erase(id)
