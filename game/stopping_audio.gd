extends Node3D
## The one stopping sound kept: the hiss of the brakes being released before a train
## moves off, each coach's valve exhausting in turn (synthesised, tools/audio-source).
## The coupler slack clanks, the brake-application air and the brake-block grind were
## removed on 2 December 2026 at the user's word: the mix is traction, rolling, clacks,
## curve screech, wind, brake hiss and horn, nothing else.
const Layers := preload("res://game/audio_layers.gd")
const Space := preload("res://game/listening_space.gd")
const ROOT := "res://assets/sounds/stopping/"
const VOICES := 6
const STOPPED := .03
const AIR_DB := -9.0
static var _release: AudioStreamWAV
var game
var view
var track
var air_bus := {}
var voices: Array[AudioStreamPlayer3D] = []
var couplings: Array = []        # metres behind the head of each coupling
var queue: Array = []            # pending {at: time, where, gain}
var _time := 0.0
var _speed := 0.0
var _stopped_for := 0.0
var _released := false
var _phase := ""
var events := {release=0}        # counter for checks
var dormant := false             # out of the listening range (platform_audio.gd)

func setup(owner,train_view,track_sound) -> void:
	game=owner;view=train_view;track=track_sound
	if _release==null:_release=load(ROOT+"brake-release.wav")
	air_bus=Layers.filtered_bus(self,"brakeair","TrainBrakeAir")
	for i in VOICES:
		var player:=AudioStreamPlayer3D.new();player.area_mask=0;player.unit_size=5.0;player.max_distance=420
		player.doppler_tracking=AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED;player.max_db=6
		player.stream=_release;player.bus=air_bus.name
		add_child(player);voices.append(player)
	_build_couplings()
	_speed=absf(view.train.speed)

func _build_couplings() -> void:
	couplings.clear()
	var formation=view.get("formation")
	if formation is Array and formation.size()>1:
		for i in formation.size()-1:
			var entry: Dictionary=formation[i]
			var d: float=float(entry.center)+float(entry.pitch)*.5
			if view.train.cab_end==2:d=view.train.length-d
			couplings.append(d)
	else:
		var count:=maxi(0,roundi(view.train.length/23.0)-1)
		for i in count:couplings.append((i+1)*view.train.length/(count+1))
	couplings.sort()

func set_dormant(value: bool) -> void:
	if dormant==value:return
	dormant=value
	Layers.bypass(air_bus.name,value)
	if value:
		for voice in voices:voice.stop()
		queue.clear()

func _point(at: float) -> Vector3:
	return view.motion.point(clampf(at,0,view.train.length))+Vector3.UP*.4

func _process(delta: float) -> void:
	# Marked and timed for the stall recorder (game/hang_watchdog.gd).
	const Watch:=preload("res://game/hang_watchdog.gd")
	var where: String="sound: stopping "+(view.train.id if view!=null else "?")
	Watch.mark(where);var began:=Time.get_ticks_usec()
	_update(delta)
	Watch.slow(where,(Time.get_ticks_usec()-began)*.001);Watch.mark("idle")

func _update(delta: float) -> void:
	if game==null or view==null or view.motion==null:return
	var quiet: bool=track._paused or track.reference_mode or game.audio_options.reference
	for voice in voices:voice.stream_paused=quiet
	if quiet or dormant or view.train.lifecycle!="active":return
	var step: float=delta*track.simulation_rate
	_time+=step
	var speed: float=absf(view.train.speed)
	if speed<=STOPPED:_stopped_for+=step
	# Brake release before moving off: each coach's valve exhausts in turn.
	# Doors closing is the cue that the guard/driver is about to release.
	var phase: String=str(view.train.passengers.get("phase","")) if view.train.passengers is Dictionary else ""
	var traction: bool=view.train.controller>.02 or (phase=="closing" and _phase!="closing")
	_phase=phase
	if speed<=STOPPED and _stopped_for>2.0 and traction and not _released:
		_released=true;events.release+=1
		for i in couplings.size()+1:
			if i>0 and randf()<.35:continue
			queue.append({at=_time+i*.22+randf()*.1,where=_car_centre(i),gain=.8 if i==0 else .6})
	# Pulling away without a release heard first (a short stop): one hiss at the front.
	if speed>STOPPED and _speed<=STOPPED and _stopped_for>2.0 and not _released:
		_released=true;events.release+=1
		queue.append({at=_time,where=_car_centre(0),gain=.7})
	if speed>STOPPED:_stopped_for=0.0;_released=false if speed>3.0 else _released
	_speed=speed
	_update_filter(delta)
	for i in range(queue.size()-1,-1,-1):
		if queue[i].at<=_time:
			_play(queue[i]);queue.remove_at(i)

func _car_centre(index: int) -> float:
	var ends:=[0.0]
	ends.append_array(couplings)
	ends.append(view.train.length)
	return (ends[mini(index,ends.size()-2)]+ends[mini(index+1,ends.size()-1)])*.5

func _play(item: Dictionary) -> void:
	for player in voices:
		if player.playing:continue
		player.global_position=_point(item.where)
		player.volume_db=linear_to_db(maxf(.0001,item.gain*_listener_gain()))+AIR_DB
		player.pitch_scale=randf_range(.95,1.05)
		player.play()
		return

## Riding in the train, the underfloor air is heard through the floor.
func _listener_gain() -> float:
	var aboard: bool=game.train==view.train and game.cam.mode in [1,2,4] and not game.cam.get_meta("on_platform",false)
	return .6 if aboard else 1.0

func _update_filter(delta: float) -> void:
	var aboard: bool=game.train==view.train
	var response:=Space.response(game.audio_space,aboard,"wind")
	var inside: bool=game.audio_space.get("inside",false)
	var cut: float=3200.0 if inside else response.y
	air_bus.filter.cutoff_hz=lerpf(air_bus.filter.cutoff_hz,cut,1-exp(-delta*8))

func _exit_tree() -> void:
	for voice in voices:voice.stop()
	Layers.remove_bus(air_bus)
