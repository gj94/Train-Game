extends Node3D
## Stopping and starting sounds for one train: slack running in along the
## couplings as it brakes to a stand, the rebound as it settles, the brake
## blocks grinding at walking pace, brake application/release air, and the
## slack running out coupling by coupling as it pulls away.
## Clanks are real buffer/coupler recordings (BBC Sound Effects, see
## docs/assets.md); the air and grind are synthesised (tools/audio-source).
const Layers := preload("res://game/audio_layers.gd")
const Space := preload("res://game/listening_space.gd")
const ROOT := "res://assets/sounds/stopping/"
const VOICES := 8
const RUN_IN_SPEED := 2.2        # m/s: slack runs in during the last few metres
const STOPPED := .03
const CLANK_DB := -4.0
const AIR_DB := -9.0
const GRIND_DB := -16.0
static var _clanks: Array[AudioStreamWAV] = []
static var _air := {}
var game
var view
var track
var clank_bus := {}
var air_bus := {}
var voices: Array[AudioStreamPlayer3D] = []
var grind: AudioStreamPlayer3D
var couplings: Array = []        # [{at: metres behind the head, slack: 0..1}]
var queue: Array = []            # pending {at: time, kind, coupling|car, gain}
var _time := 0.0
var _speed := 0.0
var _stopped_for := 0.0
var _ran_in := false
var _released := false
var _brake := 0.0
var _applied := false
var _phase := ""
var events := {run_in=0,settle=0,run_out=0,release=0,apply=0}   # counters for checks
var grind_level := 0.0

## Slack per coupling between two vehicles of these models: screw couplings
## and side buffers (ICF and locomotives) give the familiar bang; centre buffer
## couplers (LHB) knock less; multiple units are close-coupled.
static func slack(front: String,back: String) -> float:
	var value:=1.0
	for model in [front,back]:
		if model.begins_with("vb") or model.contains("memu") or model.contains("emu"):value=minf(value,.22)
		elif model.begins_with("lhb"):value=minf(value,.55)
	return value

## Clank times for a cascade along n couplings (seconds after it starts).
static func cascade(n: int,spacing: Vector2,reverse: bool,seed: int) -> Array:
	var rng:=RandomNumberGenerator.new();rng.seed=seed
	var result:=[];var t:=0.0
	for i in n:
		result.append({coupling=(n-1-i) if reverse else i,at=t})
		t+=rng.randf_range(spacing.x,spacing.y)
	return result

func setup(owner,train_view,track_sound) -> void:
	game=owner;view=train_view;track=track_sound
	if _clanks.is_empty():
		for i in 10:_clanks.append(load(ROOT+"clank-%d.wav"%i))
		for name in ["brake-release","brake-apply"]:_air[name]=load(ROOT+name+".wav")
		var loop: AudioStreamWAV=load(ROOT+"brake-grind.wav").duplicate()
		loop.loop_mode=AudioStreamWAV.LOOP_FORWARD;loop.loop_begin=0;loop.loop_end=loop.data.size()/2
		_air["brake-grind"]=loop
	clank_bus=Layers.filtered_bus(self,"slack","CoachRattles")
	air_bus=Layers.filtered_bus(self,"brakeair","TrainBrakeAir")
	for i in VOICES:
		var player:=AudioStreamPlayer3D.new();player.unit_size=5.0;player.max_distance=420
		player.doppler_tracking=AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED;player.max_db=6
		add_child(player);voices.append(player)
	grind=AudioStreamPlayer3D.new();grind.stream=_air["brake-grind"];grind.bus=air_bus.name
	grind.unit_size=4.0;grind.max_distance=200;grind.volume_db=-80
	add_child(grind);grind.play()
	_build_couplings()
	_speed=absf(view.train.speed);_ran_in=_speed<RUN_IN_SPEED

func _build_couplings() -> void:
	couplings.clear()
	var formation=view.get("formation")
	if formation is Array and formation.size()>1:
		for i in formation.size()-1:
			var entry: Dictionary=formation[i]
			var d: float=float(entry.center)+float(entry.pitch)*.5
			if view.train.cab_end==2:d=view.train.length-d
			couplings.append({at=d,slack=slack(str(entry.model),str(formation[i+1].model))})
	else:
		var count:=maxi(0,roundi(view.train.length/23.0)-1)
		for i in count:couplings.append({at=(i+1)*view.train.length/(count+1),slack=.6})
	couplings.sort_custom(func(a,b):return a.at<b.at)

func _point(at: float) -> Vector3:
	return view.motion.point(clampf(at,0,view.train.length))+Vector3.UP*.9

func _process(delta: float) -> void:
	if game==null or view==null or view.motion==null:return
	var quiet: bool=track._paused or track.reference_mode or game.audio_options.reference
	grind.stream_paused=quiet
	if quiet or view.train.lifecycle!="active":
		grind.volume_db=-80;return
	var step: float=delta*track.simulation_rate
	_time+=step
	var speed: float=absf(view.train.speed)
	var accel: float=(speed-_speed)/maxf(step,.0001)
	var brake: float=maxf(0,-view.train.controller)
	# Brake application: the pipe vents at the front as the handle goes on.
	# Latched, because automatic drivers ramp the brake in gradually.
	if brake>.15 and not _applied and speed>.5:
		_applied=true;_queue_air("brake-apply",0.0,.55,_time);events.apply+=1
	elif brake<.03:_applied=false
	# Slack runs in as the brakes take the last few metres off.
	if not _ran_in and speed<RUN_IN_SPEED and speed>STOPPED and accel<-.05:
		_ran_in=true;events.run_in+=1
		for item in cascade(couplings.size(),Vector2(.07,.16),false,hash(view.train.id)+int(_time)):
			var c: Dictionary=couplings[item.coupling]
			_queue_clank(item.coupling,_time+item.at,lerpf(.55,1.0,randf())*c.slack,true)
	if speed>RUN_IN_SPEED+1.5:_ran_in=false
	# Come to a stand: the bunched rake rebounds rear to front, softly.
	if speed<=STOPPED and _speed>STOPPED and _speed<RUN_IN_SPEED+1:
		events.settle+=1
		for item in cascade(couplings.size(),Vector2(.1,.24),true,hash(view.train.id)+7+int(_time)):
			if randf()<.4:continue
			var c: Dictionary=couplings[item.coupling]
			_queue_clank(item.coupling,_time+.18+item.at,lerpf(.25,.5,randf())*c.slack,false)
	if speed<=STOPPED:_stopped_for+=step
	# Brake release before moving off: each coach's valve exhausts in turn.
	# Doors closing is the cue that the guard/driver is about to release.
	var phase: String=str(view.train.passengers.get("phase","")) if view.train.passengers is Dictionary else ""
	var traction: bool=view.train.controller>.02 or (phase=="closing" and _phase!="closing")
	_phase=phase
	if speed<=STOPPED and _stopped_for>2.0 and traction and not _released:
		_released=true;events.release+=1
		var cars:=couplings.size()+1
		for i in cars:
			if i>0 and randf()<.35:continue
			_queue_air("brake-release",_car_centre(i),(.8 if i==0 else .6),_time+i*.22+randf()*.1)
	# Pulling away: slack runs out front to rear, the classic bang-bang-bang.
	if speed>STOPPED and _speed<=STOPPED and _stopped_for>2.0:
		events.run_out+=1
		if not _released:
			_released=true;events.release+=1
			_queue_air("brake-release",_car_centre(0),.7,_time)
		for item in cascade(couplings.size(),Vector2(.22,.42),false,hash(view.train.id)+13+int(_time)):
			var c: Dictionary=couplings[item.coupling]
			_queue_clank(item.coupling,_time+.25+item.at,lerpf(.65,1.0,randf())*c.slack,true)
	if speed>STOPPED:_stopped_for=0.0;_released=false if speed>3.0 else _released
	_speed=speed;_brake=brake
	_update_grind(speed,brake,accel,delta)
	_update_filters(delta)
	for i in range(queue.size()-1,-1,-1):
		if queue[i].at<=_time:
			_play(queue[i]);queue.remove_at(i)

func _car_centre(index: int) -> float:
	var ends:=[0.0]
	for c in couplings:ends.append(c.at)
	ends.append(view.train.length)
	return (ends[mini(index,ends.size()-2)]+ends[mini(index+1,ends.size()-1)])*.5

func _queue_clank(coupling: int,at: float,gain: float,heavy: bool) -> void:
	if gain<.03 or queue.size()>64:return
	var variant: int=randi_range(0,6) if heavy else randi_range(4,9)
	queue.append({at=at,kind="clank",where=couplings[coupling].at,gain=gain,variant=variant})

func _queue_air(name: String,where: float,gain: float,at: float) -> void:
	queue.append({at=at,kind=name,where=where,gain=gain})

func _play(item: Dictionary) -> void:
	var player: AudioStreamPlayer3D=null
	for voice in voices:
		if not voice.playing:player=voice;break
	if player==null:return
	var clank: bool=item.kind=="clank"
	player.stream=_clanks[item.variant] if clank else _air[item.kind]
	player.bus=clank_bus.name if clank else air_bus.name
	player.global_position=_point(item.where)-(Vector3.UP*.5 if not clank else Vector3.ZERO)
	player.volume_db=linear_to_db(maxf(.0001,item.gain*_listener_gain(clank)))+(CLANK_DB if clank else AIR_DB)
	player.pitch_scale=randf_range(.92,1.06) if clank else randf_range(.95,1.05)
	player.play()

## Riding in the train: clanks arrive through the structure undiminished,
## the underfloor air is heard through the floor. Elsewhere, distance does it.
func _listener_gain(clank: bool) -> float:
	var aboard: bool=game.train==view.train and game.cam.mode in [1,2,4] and not game.cam.get_meta("on_platform",false)
	if not aboard:return 1.0
	return 1.0 if clank else .6

func _update_grind(speed: float,brake: float,accel: float,delta: float) -> void:
	var braking: bool=brake>.05 or accel<-.15
	var target:=0.0
	if braking and speed>STOPPED and speed<4.0:
		target=smoothstep(4.0,1.2,speed)*clampf(maxf(brake,-accel*.8),.2,1.0)
	grind_level=lerpf(grind_level,target,1-exp(-delta*(8.0 if target>grind_level else 3.0)))
	grind.volume_db=linear_to_db(maxf(.0001,grind_level))+GRIND_DB
	grind.pitch_scale=clampf(.75+speed*.12,.75,1.2)
	# Heard from the nearest part of the train.
	var listener: Vector3=game.cam.global_position
	var best:=0.0;var distance:=INF
	for at in [0.0,view.train.length*.25,view.train.length*.5,view.train.length*.75,view.train.length]:
		var d:=_point(at).distance_to(listener)
		if d<distance:distance=d;best=at
	grind.global_position=_point(best)-Vector3.UP*.4

func _update_filters(delta: float) -> void:
	var aboard: bool=game.train==view.train
	var response:=Space.response(game.audio_space,aboard,"wind")
	var inside: bool=game.audio_space.get("inside",false)
	# Air and block noise come up through a closed floor muffled; clanks are
	# structure-borne and keep their weight.
	var air_cut: float=3200.0 if inside else response.y
	var clank_cut: float=6500.0 if inside and aboard else (response.y if inside else 18000.0)
	air_bus.filter.cutoff_hz=lerpf(air_bus.filter.cutoff_hz,air_cut,1-exp(-delta*8))
	clank_bus.filter.cutoff_hz=lerpf(clank_bus.filter.cutoff_hz,clank_cut,1-exp(-delta*8))

func _exit_tree() -> void:
	for voice in voices:voice.stop()
	if grind!=null:grind.stop()
	Layers.remove_bus(clank_bus);Layers.remove_bus(air_bus)
