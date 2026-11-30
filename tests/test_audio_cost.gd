extends RefCounted
## The train sound's main-thread savings (R75) must not change what is heard:
## looking ahead finds the same contacts as a sweep, squeal is skipped only where
## its level is exactly zero, and only other trains at a distance are controlled
## less often.
const Sweep := preload("res://game/contact_sweep.gd")
const Contacts := preload("res://game/track_contacts.gd")
const Acoustics := preload("res://game/platform_acoustics.gd")
const Sound := preload("res://game/platform_audio.gd")

class Options extends RefCounted:
	var reference := true
	var headphones := false

class Game extends RefCounted:
	var train
	var audio_space := {}
	var audio_options := Options.new()

func _graph() -> TrackGraph:
	var g := TrackGraph.new()
	for i in 4: g.add_node(str(i), Vector3(i * 400, 0, 0))
	for i in 3: g.add_edge("E" + str(i), str(i), str(i + 1))
	return g

func test_looking_ahead_finds_the_same_contacts_as_a_sweep():
	var g := _graph()
	var layout := Contacts.new(g)
	var cases := [
		[{edge="E0", s=10.0, dir=1}, {edge="E0", s=31.5, dir=1}],     # within one edge
		[{edge="E0", s=392.0, dir=1}, {edge="E1", s=9.0, dir=1}],     # across a node
		[{edge="E1", s=30.0, dir=-1}, {edge="E1", s=4.0, dir=-1}],    # the other way
		[{edge="E0", s=10.0, dir=1}, {edge="E0", s=10.0, dir=1}],     # standing
		[{edge="E0", s=10.0, dir=1}, {edge="E2", s=10.0, dir=1}]]     # a jump: nothing
	for pair: Array in cases:
		var sweep := Sweep.new()
		sweep.previous = [pair[0]]
		var expected: Array = sweep.advance([pair[1]], layout, .2)
		var found: Array = Sweep.between(pair[0], pair[1], layout, .2, 0)
		if found.size() != expected.size(): return "%s -> %s: %d contacts, a sweep finds %d" % [pair[0], pair[1], found.size(), expected.size()]
		for i in found.size():
			if found[i].contact.key != expected[i].contact.key or not is_equal_approx(found[i].relative, expected[i].relative): return "Contact %d differs between look-ahead and sweep" % i
	return true

func test_squeal_is_exactly_zero_below_the_curvature_the_gate_uses():
	# platform_audio.gd skips a bogie whose axles have all stayed at or below
	# |curvature| * wheelbase / 2 = 0.0004 for the whole history.
	for wheelbase: float in [2.4, 2.56, 2.896, 4.2]:
		var limit: float = .0004 * 2.0 / wheelbase
		for speed: float in [1.0, 15.0, 36.0]:
			if Acoustics.squeal_demand(speed, limit, wheelbase) != 0.0: return "Squeal demand is not zero at the gate's limit (wheelbase %.2f)" % wheelbase
			if Acoustics.squeal_demand(speed, -limit, wheelbase) != 0.0: return "Squeal demand is not zero at the gate's limit on the other hand"
			if Acoustics.squeal_demand(speed, limit * 3.0, wheelbase) <= 0.0: return "No squeal above the limit: the test no longer covers the gate"
	return true

func test_only_other_trains_at_a_distance_are_controlled_less_often():
	var sound := Sound.new()
	var own := Train.new("OWN", 100.0)
	var other := Train.new("OTHER", 100.0)
	var game := Game.new()
	game.train = own
	sound.train = other
	sound.nearest_distance = 1500.0
	# Tools and tests have no game: every frame.
	if sound.update_interval() != 1:
		sound.free(); return "Without a game the sound must be controlled every frame"
	sound.game = game
	var far: int = sound.update_interval()
	sound.nearest_distance = 400.0
	var middle: int = sound.update_interval()
	sound.nearest_distance = 120.0
	var near: int = sound.update_interval()
	sound.nearest_distance = 1500.0
	sound.train = own
	var mine: int = sound.update_interval()
	sound.train = other
	sound.listener_owner = sound
	var followed: int = sound.update_interval()
	sound.free()
	if mine != 1: return "The player's own train must be controlled every frame"
	if followed != 1: return "The train the microphone follows must be controlled every frame"
	if near != 1: return "A train within 200 m must be controlled every frame"
	if middle != 2 or far != 3: return "Expected every 2nd frame within 700 m and every 3rd beyond, got %d and %d" % [middle, far]
	return true
