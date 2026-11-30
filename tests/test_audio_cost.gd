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

func test_only_other_trains_at_a_distance_are_controlled_less_often_or_silenced():
	var sound := Sound.new()
	var own := Train.new("OWN", 100.0)
	var other := Train.new("OTHER", 100.0)
	var game := Game.new()
	game.train = own
	sound.train = other
	sound.nearest_distance = 1500.0
	# Tools and tests have no game: every frame, full level.
	if sound.update_interval() != 1 or sound.track_fade() != 1.0:
		sound.free(); return "Without a game the sound must be controlled every frame at full level"
	sound.game = game
	var readings := {}
	for distance: float in [50.0, 199.0, 250.0, 300.0, 350.0, 400.0, 1500.0]:
		sound.nearest_distance = distance
		readings[distance] = [sound.update_interval(), sound.track_fade()]
	sound.nearest_distance = 1500.0
	sound.train = own
	var mine := [sound.update_interval(), sound.track_fade(), sound.is_own()]
	sound.train = other
	sound.listener_owner = sound
	var followed := [sound.update_interval(), sound.track_fade()]
	sound.free()
	if mine != [1, 1.0, true]: return "The listener's own train must be controlled every frame at full level, however far its other end is"
	if followed != [1, 1.0]: return "The train the microphone follows must be controlled every frame at full level"
	if readings[50.0] != [1, 1.0] or readings[199.0] != [1, 1.0]: return "A train within 200 m must be controlled every frame at full level"
	if readings[250.0] != [2, 1.0] or readings[300.0] != [2, 1.0]: return "Between 200 and 300 m: every second frame, still at full level"
	if readings[350.0][1] <= 0.0 or readings[350.0][1] >= 1.0: return "Track sound should be fading at 350 m"
	if readings[400.0][1] != 0.0 or readings[1500.0][1] != 0.0: return "Track sound of another train must be silent from 400 m"
	if Sound.WAKE_DISTANCE >= Sound.SILENT_DISTANCE or Sound.WAKE_DISTANCE <= Sound.FADE_DISTANCE: return "A dormant train must wake inside the silent distance, while it is still fading in"
	return true

class Ear extends Node3D:
	var mode := 0
	var pivot := Vector3.ZERO

func test_a_passing_train_wakes_sounds_its_joints_and_goes_quiet_again():
	var world := RailWorld.new()
	world.graph.add_node("a", Vector3.ZERO)
	world.graph.add_node("b", Vector3(4000, 0, 0))
	world.graph.add_edge("main", "a", "b")
	var passing := Train.new("PASS", 100.0)
	preload("res://sim/stock/ported_stock.gd").configure(passing, "memu3")
	world.place_train(passing, "main", 300, 1)
	passing.automatic = false; passing.controller = 0.0; passing.speed = 30.0
	var tree_root: Node = (Engine.get_main_loop() as SceneTree).root
	var ear := Ear.new()
	tree_root.add_child(ear)
	ear.position = Vector3(1700, 3, 6); ear.pivot = ear.position
	var sound := Sound.new()
	tree_root.add_child(sound)
	var game := Game.new()
	game.train = Train.new("MINE", 100.0) # the listener rides another train
	sound.setup(passing, world, ear, preload("res://sim/stock/ported_stock.gd").sound_axles("memu3"))
	sound.set_process(false)
	sound.game = game
	var asleep_at_start := false; var woke_at := -1.0; var heard_joints := false; var slept_again_at := -1.0
	var nearest_awake := INF
	for frame in 60 * 110:
		world.step(1.0 / 60.0)
		passing.speed = 30.0 # keep it rolling past
		sound._process(1.0 / 60.0)
		var distance: float = sound.distance_to_listener()
		if frame == 30: asleep_at_start = sound._asleep
		if not sound._asleep and frame > 30:
			if woke_at < 0: woke_at = distance
			nearest_awake = minf(nearest_awake, distance)
			if sound._events.size() > 0 and distance < 60.0: heard_joints = true
		if sound._asleep and woke_at >= 0 and slept_again_at < 0 and frame > 60 * 50: slept_again_at = distance
		if passing.head_s > 3800.0: break
	sound.free(); ear.free()
	if not asleep_at_start: return "A train 1.4 km from the listener was not dormant"
	if woke_at < 0: return "The train never woke as it approached"
	if woke_at > Sound.SILENT_DISTANCE or woke_at < 300.0: return "It woke %.0f m away, not just inside %.0f m" % [woke_at, Sound.SILENT_DISTANCE]
	if nearest_awake > 20.0: return "The train never came close (nearest %.0f m): the test is not exercising a pass" % nearest_awake
	if not heard_joints: return "No rail joints were scheduled as the train passed the listener"
	if slept_again_at < 0: return "The train did not go dormant again after it had gone"
	# Going dormant is judged from the nearest bogie; this test measures at five points along the train.
	if slept_again_at < Sound.SILENT_DISTANCE - 15.0: return "It went dormant only %.0f m away" % slept_again_at
	return true
