extends Node3D
## Pass-by cues for one nearby train, heard by a listener who is not aboard it:
## the bow pressure pulse as its nose passes, wake suction as its tail clears,
## and the rails 'singing' ahead of it while it approaches on a nearby track.
## Levels follow relative speed and closest distance, so a slow overtake is a
## soft push while two expresses meeting give a hard bang. Routed through the
## listening-space filter, so closed coaches and cabs muffle the highs.
const Layers := preload("res://game/audio_layers.gd")
const Space := preload("res://game/listening_space.gd")
const LATERAL_LIMIT := 14.0     # metres beside the passing train's path
const HISS_LATERAL := 9.0
const PULSE_TRIM_DB := 9.0       # R55 playtest: the nose boom was far too loud
var game
var view
var track
var bus := {}
var pulse: AudioStreamPlayer3D
var suck: AudioStreamPlayer3D
var hiss: AudioStreamPlayer3D
var _nose_ahead := NAN           # listener's along-track offset from the nose last frame
var _tail_ahead := NAN
var pulses := 0                  # counters for checks
var sucks := 0
var last_pulse_db := -80.0
var last_lateral := 0.0
var last_closing := 0.0
var last_response := 1.0
var peak_hiss_db := -80.0

## Bow-wave strength (0..~2.6) from closing speed (m/s) and closest lateral distance (m).
static func pulse_strength(relative_speed: float, lateral: float) -> float:
	if lateral>LATERAL_LIMIT:return 0.0
	# Referenced to 90 km/h; an adjacent track (about 5 m between centres) is
	# the normal case and gets nearly full strength.
	var speed:=pow(clampf(absf(relative_speed)/25.0,0.0,1.6),2.0)
	var near:=1.0/(1.0+pow(maxf(0.0,lateral-2.0)/6.0,2.0))
	return speed*near

## A pressure pulse is mostly low frequency: closed coaches and cabs block far
## less of it than of high-pitched wind hiss (`wind` response 0..1).
static func shell_transmission(wind_response: float) -> float:
	return pow(clampf(wind_response,0.0,1.0),.45)

## Rail hiss ahead of an approaching train (0..~1.6).
static func hiss_level(speed: float, ahead: float, lateral: float) -> float:
	if ahead<=0.0 or lateral>HISS_LATERAL or ahead>900.0:return 0.0
	var loud:=pow(clampf(absf(speed)/30.0,0.0,1.6),1.6)
	# Builds as the train nears; hands over to wheel noise in the last metres.
	return loud*exp(-ahead/260.0)*smoothstep(4.0,30.0,ahead)

func setup(owner,train_view,track_sound) -> void:
	game=owner;view=train_view;track=track_sound
	bus=Layers.filtered_bus(self,"passing","PassingAir")
	pulse=_voice(Layers.wave("pass-pulse"),false)
	suck=_voice(Layers.wave("pass-suck"),false)
	hiss=_voice(Layers.wave("rail-hiss",true),true)

func _voice(stream: AudioStream,loop: bool) -> AudioStreamPlayer3D:
	var player:=AudioStreamPlayer3D.new();player.stream=stream;player.bus=bus.name
	# Levels are computed here; keep 3D panning but not a second distance law.
	player.attenuation_model=AudioStreamPlayer3D.ATTENUATION_DISABLED
	player.max_db=6;player.volume_db=-80;player.doppler_tracking=AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	add_child(player)
	if loop:player.play()
	return player

func _process(delta: float) -> void:
	if game==null or view==null:return
	var quiet: bool=track._paused or track.reference_mode or game.audio_options.reference
	hiss.stream_paused=quiet
	if quiet:return
	if game.train==view.train or view.train.lifecycle!="active":
		hiss.volume_db=-80;_nose_ahead=NAN;_tail_ahead=NAN;return
	var listener: Vector3=game.cam.global_position
	var listener_velocity: Vector3=game.audio_space.get("velocity",Vector3.ZERO)
	var nose_loc: Dictionary=view.motion.locate(0)
	var forward: Vector3=game.world.graph.tangent(nose_loc.edge,nose_loc.s,nose_loc.dir)
	if view.train.speed<0:forward=-forward
	var velocity: Vector3=forward*absf(view.train.speed)
	# The leading end follows the direction of travel (a reversing rake leads tail-first).
	var nose: Vector3=view.motion.point(0)
	var tail: Vector3=view.motion.point(view.train.length)
	if view.train.speed<0:
		var swap:=nose;nose=tail;tail=swap
	var response:=Space.response(game.audio_space,false,"wind")
	bus.filter.cutoff_hz=lerpf(bus.filter.cutoff_hz,response.y,1-exp(-delta*10))
	var closing: float=(velocity-listener_velocity).dot(forward)
	# Nose passes the listener: bow pressure pulse.
	var rel:=listener-nose
	var ahead: float=rel.dot(forward)
	var lateral: float=Vector2(rel.x-forward.x*ahead,rel.z-forward.z*ahead).length()
	var level_up: bool=absf(rel.y)<7.0
	if not is_nan(_nose_ahead) and _nose_ahead>0.0 and ahead<=0.0 and level_up:
		var strength:=pulse_strength(closing,lateral)*shell_transmission(response.x)
		if strength>.02:
			pulse.global_position=nose+Vector3.UP*1.5
			pulse.volume_db=linear_to_db(strength)-PULSE_TRIM_DB
			last_lateral=lateral;last_closing=closing;last_response=response.x
			pulse.pitch_scale=clampf(.85+absf(closing)/120.0,.85,1.25)
			pulse.play();pulses+=1;last_pulse_db=pulse.volume_db
	_nose_ahead=ahead
	# Tail clears the listener: softer wake suction behind it.
	var tail_rel:=listener-tail
	var tail_ahead: float=tail_rel.dot(forward)
	var tail_lateral: float=Vector2(tail_rel.x-forward.x*tail_ahead,tail_rel.z-forward.z*tail_ahead).length()
	if not is_nan(_tail_ahead) and _tail_ahead>0.0 and tail_ahead<=0.0 and absf(tail_rel.y)<7.0:
		var strength:=pulse_strength(closing,tail_lateral)*.55*shell_transmission(response.x)
		if strength>.02:
			suck.global_position=tail+Vector3.UP*1.5
			suck.volume_db=linear_to_db(strength)-3.0
			suck.play();sucks+=1
	_tail_ahead=tail_ahead
	if pulse.playing:pulse.global_position=nose+Vector3.UP*1.5
	if suck.playing:suck.global_position=tail+Vector3.UP*1.5
	# Rails singing ahead of an approaching train, heard where the listener stands.
	var hiss_target:=hiss_level(view.train.speed,ahead,lateral)*response.x*(1.0 if level_up else 0.0)
	hiss.global_position=nose+forward*maxf(ahead,0.0)+Vector3.UP*.3
	hiss.pitch_scale=clampf(.9+absf(view.train.speed)/250.0,.9,1.2)
	hiss.volume_db=lerpf(hiss.volume_db,linear_to_db(maxf(.0001,hiss_target))-8.0,1-exp(-delta*6))
	peak_hiss_db=maxf(peak_hiss_db,hiss.volume_db)

func _exit_tree() -> void:
	for player in [pulse,suck,hiss]:if player!=null:player.stop()
	Layers.remove_bus(bus)
