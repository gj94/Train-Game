extends RefCounted
## game/vehicle_ride.gd moves a rake's sprung bodies with its own copy of
## sim/ride_dynamics.gd advance() (spring terms worked out once per update, not per body).
## The copy must give exactly the same numbers.
const Ride := preload("res://game/vehicle_ride.gd")
const Body := preload("res://sim/ride_dynamics.gd")

class FakeView extends RefCounted:
	var cars := [0, 1]

func test_rake_sway_matches_ride_dynamics_exactly():
	var fake := FakeView.new()
	var ride = Ride.new(fake)
	var rng := RandomNumberGenerator.new()
	rng.seed = 94
	var reference := Body.new()
	var copy := Body.new()
	reference.reset(12.5); copy.reset(12.5)
	var at := 12.5
	for step in 2000:
		var delta: float = [1.0 / 60.0, 1.0 / 144.0, 1.0 / 30.0, .004, .2, 0.0][step % 6] * rng.randf_range(.3, 1.0)
		var speed := rng.randf_range(0.0, 40.0)
		var acceleration := rng.randf_range(-2.0, 2.0)
		var lateral := rng.randf_range(-3.0, 3.0)
		at += speed * delta
		if step % 7 == 0:
			var strength := rng.randf_range(0.0, 1.5)
			reference.contact(speed, strength, .6, -1.0); copy.contact(speed, strength, .6, -1.0)
		reference.advance(delta, at, speed, acceleration, lateral)
		if delta > 0: ride._springs(delta)
		ride._advance_body(copy, delta, at, speed, acceleration, lateral)
		if reference.displacement != copy.displacement or reference.velocity != copy.velocity or reference.angles != copy.angles \
				or reference.angular_velocity != copy.angular_velocity or reference.distance != copy.distance:
			return "differs at step %d: %s / %s" % [step, reference.angles, copy.angles]
	return true
