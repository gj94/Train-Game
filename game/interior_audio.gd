extends Node
## Listener-local movement, ventilation and door/brake cues. A single bounded pool.
const Layers := preload("res://game/audio_layers.gd")
var game
var vent: AudioStreamPlayer
var cues: AudioStreamPlayer
var playback: AudioStreamPlaybackPolyphonic
var bus := {}
var cue_players := {}
var cue_buses := {}
const CUE_CHANNELS := {"steps":"TrainFootsteps","door":"TrainDoors","brake-air":"TrainBrakeAir"}
var _position := Vector2.ZERO
var _walk_key := ""
var _steps := 0.0
var _door_phase := ""
var _brake := 0.0
var _cooldown := 0.0
var _car := -1
# Gangway: footplate/bellows clatter (coach rattle PCM) and a slipstream draught.
const Space := preload("res://game/listening_space.gd")
const CLATTER := {"icf":1.0,"lhb":.6,"vb":.22,"ab2":.6,"ir":.6}
var clatter: AudioStreamPlayer
var draught: AudioStreamPlayer
var gangway_bus := {}
var draught_bus := {}
var _clatter_wait := 0.0
var _last_jolt := 0.0
var _rng := RandomNumberGenerator.new()
static var _rattles: Array[AudioStreamWAV] = []
func _ready() -> void:
	bus=Layers.filtered_bus(self,"inside","TrainAmbience")
	var room:=AudioEffectReverb.new();room.room_size=.28;room.wet=.06;room.damping=.8
	AudioServer.add_bus_effect(AudioServer.get_bus_index(bus.name),room)
	vent=AudioStreamPlayer.new();vent.stream=Layers.wave("vent",true);vent.bus=bus.name;vent.volume_db=-80
	add_child(vent);vent.play()
	# A player per destination: native polyphonic substream bus parameters are
	# ignored on desktop. Keep the same bounded total of six cue voices.
	for channel in CUE_CHANNELS:
		var route:=Layers.filtered_bus(self,channel,CUE_CHANNELS[channel])
		var cue_room:=AudioEffectReverb.new();cue_room.room_size=.28;cue_room.wet=.06;cue_room.damping=.8
		AudioServer.add_bus_effect(AudioServer.get_bus_index(route.name),cue_room)
		cue_buses[channel]=route
		var player:=AudioStreamPlayer.new();var poly:=AudioStreamPolyphonic.new();poly.polyphony=2;player.stream=poly;player.bus=route.name
		add_child(player);player.play();cue_players[channel]=player
	cues=cue_players.door;playback=cues.get_stream_playback()
	if _rattles.is_empty():
		for i in 8:_rattles.append(load("res://assets/sounds/coach_rattle/rattle-%d.wav"%i))
	gangway_bus=Layers.filtered_bus(self,"gangway","CoachRattles")
	clatter=AudioStreamPlayer.new();var poly:=AudioStreamPolyphonic.new();poly.polyphony=3;clatter.stream=poly;clatter.bus=gangway_bus.name
	add_child(clatter);clatter.play()
	draught_bus=Layers.filtered_bus(self,"draught","TrainWind")
	draught=AudioStreamPlayer.new();draught.stream=Layers.wave("rush",true);draught.bus=draught_bus.name;draught.volume_db=-80
	add_child(draught);draught.play()
	_rng.seed=7177
func play(name: String, gain: float=.5, pitch: float=1) -> void:
	if game.paused or game.audio_options.reference or game.audio.reference_mode:return
	var channel: String="steps" if name.begins_with("step-") else name
	cue_players[channel].get_stream_playback().play_stream(Layers.wave(name),0,linear_to_db(gain),pitch)
func _process(delta: float) -> void:
	if game==null or game.audio==null:return
	var quiet: bool=game.paused or game.audio_options.reference or game.audio.reference_mode or game.audio._paused
	vent.stream_paused=quiet
	clatter.stream_paused=quiet;draught.stream_paused=quiet
	for player in cue_players.values():player.stream_paused=quiet
	if quiet:return
	var space: Dictionary=game.audio_space
	var inside: bool=space.get("inside",false)
	var model: String=space.get("model","")
	var ac: bool=model.begins_with("vb_") or model.begins_with("lhb_") or model.begins_with("icf_ac")
	vent.volume_db=lerpf(vent.volume_db,-22.0 if inside and ac else -80.0,1-exp(-delta*4))
	bus.filter.cutoff_hz=6500 if inside else 18000
	for route in cue_buses.values():route.filter.cutoff_hz=bus.filter.cutoff_hz
	var walk=game.walker
	# Coach ownership changes halfway through continuous walking. A train-local
	# distance counter keeps footsteps through the bridge without a door cue.
	var key:="%s/%s" % [game.train.id,walk.platform.outside]
	var position: Vector2=walk.platform.position if walk.platform.outside else Vector2(walk.walked_metres,0)
	if walk.active and key==_walk_key:
		var distance:=position.distance_to(_position)
		if distance<.6:
			_steps+=distance
			if _steps>.68:
				_steps=fmod(_steps,.68);play("step-platform" if walk.platform.outside else "step-floor",.65,1+sin(float(Time.get_ticks_msec()))*.06)
	elif walk.active and not _walk_key.is_empty():play("door",.45)
	_walk_key=key if walk.active else "";_position=position
	var phase: String=game.train.passengers.get("phase","")
	if not _door_phase.is_empty() and phase!=_door_phase and phase in ["opening","closing"] and inside:play("door",.35)
	_door_phase=phase
	var brake: float=maxf(0,-game.train.controller)
	if inside and _cooldown<=0 and _brake-brake>.2:
		play("brake-air",.18);_cooldown=1.5;_brake=brake
	_brake=maxf(_brake,brake) if inside else brake
	_cooldown=maxf(0,_cooldown-delta)
	_gangway(space,delta)

## Standing in an inter-car gangway: loose footplates and bellows frames clatter
## with speed and body jolts; ICF bellows gaps let the slipstream in.
func _gangway(space: Dictionary, delta: float) -> void:
	var g: float=space.get("gangway",0.0) if space.get("inside",false) else 0.0
	var family:=Space.gangway_family(str(space.get("model","")))
	var speed: float=absf(game.train.speed)
	var movement:=smoothstep(1.0,14.0,speed)
	var leak: float=Space.GANGWAY.get(family,[0,0,0.0])[2]
	var air: float=g*leak*smoothstep(4.0,32.0,speed)*.55
	draught.volume_db=lerpf(draught.volume_db,linear_to_db(maxf(.0001,air)),1-exp(-delta*6))
	draught_bus.filter.cutoff_hz=lerpf(1800,7000,smoothstep(8,35,speed))
	draught.pitch_scale=lerpf(.85,1.15,smoothstep(5,35,speed))
	var jolt:=0.0
	var view=game.tv
	if view!=null and "ride" in view and view.ride!=null and space.has("car") and int(space.car)<view.ride.bodies.size():
		jolt=view.ride.bodies[int(space.car)].velocity.length()
	var knock: bool=jolt>.05 and _last_jolt<=.05
	_last_jolt=jolt
	_clatter_wait-=delta
	if g<.05 or movement<=0:return
	if _clatter_wait>0 and not knock:return
	# Faster running: more frequent, harder footplate strikes.
	_clatter_wait=lerpf(1.2,.22,smoothstep(3,33,speed))*_rng.randf_range(.55,1.45)
	var gain: float=.30*g*movement*float(CLATTER.get(family,0.0))*_rng.randf_range(.6,1.15)*(1.0+clampf(jolt*6,0,.8))
	if gain<.003:return
	clatter.get_stream_playback().play_stream(_rattles[_rng.randi_range(0,7)],0,linear_to_db(gain),_rng.randf_range(.92,1.18))
func _exit_tree() -> void:
	if vent!=null:vent.stop()
	if clatter!=null:clatter.stop()
	if draught!=null:draught.stop()
	for player in cue_players.values():player.stop()
	for route in cue_buses.values():Layers.remove_bus(route)
	Layers.remove_bus(bus)
	Layers.remove_bus(gangway_bus);Layers.remove_bus(draught_bus)
