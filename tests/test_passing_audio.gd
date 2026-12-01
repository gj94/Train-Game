extends RefCounted
## Pass-by cue levels (game/passing_audio.gd) and relative slipstream.
const Passing:=preload("res://game/passing_audio.gd")

func test_bow_pulse_grows_with_closing_speed_and_nearness():
	var slow:=Passing.pulse_strength(8.0,5.0)      # gentle overtake on the next track
	var meet:=Passing.pulse_strength(50.0,5.0)     # two expresses meeting
	var far:=Passing.pulse_strength(50.0,13.0)     # several tracks away
	if not (meet>slow*10.0):return "meeting %.3f should dwarf a slow overtake %.3f" % [meet,slow]
	if not (far<meet*.4):return "distance did not soften the pulse"
	if Passing.pulse_strength(50.0,20.0)!=0.0:return "no pulse beyond the lateral limit"
	if Passing.pulse_strength(-50.0,5.0)!=meet:return "direction of closing must not matter"
	return true

func test_adjacent_track_pass_is_near_full_strength():
	var adjacent:=Passing.pulse_strength(25.0,5.0)
	return true if adjacent>.75 and adjacent<1.01 else "adjacent 90 km/h pass gave %.3f" % adjacent

func test_closed_shells_pass_low_frequency_pressure():
	var cab:=Passing.shell_transmission(.09)
	if not (cab>.3 and cab<.4):return "cab transmission %.3f" % cab
	return true if Passing.shell_transmission(1.0)==1.0 and Passing.shell_transmission(0.0)==0.0 else "endpoints"

func test_rail_hiss_builds_on_approach_and_hands_over():
	var far:=Passing.hiss_level(30.0,700.0,4.0)
	var near:=Passing.hiss_level(30.0,80.0,4.0)
	var arriving:=Passing.hiss_level(30.0,2.0,4.0)
	if not (near>far*5.0):return "hiss should rise as the train nears"
	if arriving!=0.0:return "hiss must hand over to wheel noise at the nose"
	if Passing.hiss_level(30.0,80.0,15.0)!=0.0:return "no rail hiss far from the track"
	if Passing.hiss_level(30.0,-10.0,4.0)!=0.0:return "no hiss once the nose has passed"
	return true if Passing.hiss_level(5.0,80.0,4.0)<near*.1 else "a slow train barely sings"
