extends RefCounted
## The voice of the track heard from outside a train (a platform, the free camera),
## matched to a recording of an ICF train passing a rail joint at 90 km/h, 2 m away
## (the user's clip, 1 December 2026; docs/enhanced-audio.md). The approved impact
## bank and rolling loops are unchanged: this shapes them on the shared RailImpacts
## and RailRolling buses, and only while the listener is outside, so every onboard
## perspective sounds as before.
##
## Against that recording the game's clack was a short, dull thump: 10 to 16 dB too
## little above 6 kHz, too much below 300 Hz, and a 10 dB fall in 10 ms where the real
## clack rings for 34 ms. Its rolling lacked the hiss above 8 kHz.

## EQ21 bands (Hz): 22 32 44 63 90 125 175 250 350 500 700 1k 1.4k 2k 2.8k 4k 5.6k 8k 11k 16k 22k
const IMPACT_EQ := [-6.0, -6.0, -6.0, -6.0, -6.0, -7.0, -12.0, -15.0, -9.0, -3.0, -1.5, 0.0, 0.5, 2.0, 4.5, 7.5, 9.5, 12.0, 19.0, 21.0, 0.0]
const ROLLING_EQ := [-10.0, -10.0, -10.0, -10.0, -10.0, -10.0, -10.0, -10.0, -7.0, -4.0, -1.5, 0.0, -1.0, -2.0, -4.0, -7.0, -6.0, -1.0, 7.0, 20.0, 0.0]
## The real clack is less of a spike than the bank's: its peak stands 7.5 dB over its
## first 40 ms, where the bank's stood 11. A fast compressor takes the spike off.
const SOFTEN := {threshold = -20.0, ratio = 4.0, attack_us = 300.0, release_ms = 40.0, gain = 3.0}
## A short diffuse ring after each clack: rail and wheel steel, without a single note.
const RING := {room = .2, damping = .05, spread = .9, hipass = .25, wet = 1.0}
const TAG := "outside_track_voice"
static var _outside := -1

## Switches the outside voicing on or off; cheap when nothing changes.
static func apply(outside: bool) -> void:
	var want := 1 if outside else 0
	if want == _outside and _ready():return
	_outside = want
	_bus("RailImpacts", IMPACT_EQ, true, outside)
	_bus("RailRolling", ROLLING_EQ, false, outside)

static func _ready() -> bool:
	for name in ["RailImpacts", "RailRolling"]:
		var index := AudioServer.get_bus_index(name)
		if index >= 0 and _find(index, "eq") < 0:return false
	return true

static func _find(index: int, kind: String) -> int:
	for i in AudioServer.get_bus_effect_count(index):
		var effect := AudioServer.get_bus_effect(index, i)
		if effect.resource_name == TAG + ":" + kind:return i
	return -1

static func _bus(name: String, gains: Array, ring: bool, on: bool) -> void:
	var index := AudioServer.get_bus_index(name)
	if index < 0:return
	var eq := _find(index, "eq")
	if eq < 0:
		var effect := AudioEffectEQ21.new();effect.resource_name = TAG + ":eq"
		for band in gains.size():effect.set_band_gain_db(band, gains[band])
		AudioServer.add_bus_effect(index, effect);eq = AudioServer.get_bus_effect_count(index) - 1
	AudioServer.set_bus_effect_enabled(index, eq, on)
	if not ring:return
	var soft := _find(index, "soften")
	if soft < 0:
		var effect := AudioEffectCompressor.new();effect.resource_name = TAG + ":soften"
		effect.threshold = SOFTEN.threshold;effect.ratio = SOFTEN.ratio;effect.attack_us = SOFTEN.attack_us
		effect.release_ms = SOFTEN.release_ms;effect.gain = SOFTEN.gain
		AudioServer.add_bus_effect(index, effect);soft = AudioServer.get_bus_effect_count(index) - 1
	AudioServer.set_bus_effect_enabled(index, soft, on)
	var verb := _find(index, "ring")
	if verb < 0:
		var effect := AudioEffectReverb.new();effect.resource_name = TAG + ":ring"
		effect.room_size = RING.room;effect.damping = RING.damping;effect.spread = RING.spread;effect.hipass = RING.hipass
		effect.wet = RING.wet;effect.dry = 1.0;effect.predelay_msec = 4.0;effect.predelay_feedback = 0.0
		AudioServer.add_bus_effect(index, effect);verb = AudioServer.get_bus_effect_count(index) - 1
	AudioServer.set_bus_effect_enabled(index, verb, on)
