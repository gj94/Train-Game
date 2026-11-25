extends RefCounted
## Offline path planner for the Coastal Overtakes day (tools/timetables).
const Planner := preload("res://tools/timetables/path_planner.gd")

# Five stations 10 km apart; B and D have a loop (two roads each way).
func _line(single: bool) -> Planner:
	var stations := []
	for i in 5:
		var loop := i in [1, 3] or i in [0, 4]
		var n := 2 if loop else 1
		stations.append({code="ABCDE"[i], s=i * 10000.0, roads={1:n, -1:n}, faces={1:1, -1:1}, loops={1:n - 1, -1:n - 1}, total=n})
	return Planner.new(stations, [single, single, single, single], [20.0, 20.0, 20.0, 20.0])

func _train(id: String, direction: int, departure: float, stopping: bool, priority: int) -> Dictionary:
	var calls := []
	var order := [0, 1, 2, 3, 4] if direction > 0 else [4, 3, 2, 1, 0]
	for i in order:
		if stopping or i in [0, 4]:calls.append({station=i, s=i * 10000.0, dwell=60.0, boundary=""})
	return {id=id, direction=direction, priority=priority, departure=departure, fixed=true, calls=calls, accel_s=30.0, decel_s=30.0}

func test_slower_train_is_booked_into_a_loop_for_a_faster_follower():
	var p := _line(false)
	p.add(_train("EXP", 1, 900.0, false, 75))
	var local := p.add(_train("LOC", 1, 600.0, true, 30))
	if not p.unresolved.is_empty():return "Unresolved: " + str(p.unresolved)
	var passes := p.overtakes()
	if passes.size() != 1 or passes[0].passer != "EXP" or passes[0].passed != "LOC":return "Expected one EXP>LOC pass, got " + str(passes)
	if not passes[0].station in ["B", "D"]:return "Pass must be at a loop, not " + passes[0].station
	var held := 0.0
	for k in local.holds:held += local.holds[k]
	return held > 0.0

func test_opposing_trains_cross_only_at_a_crossing_station():
	var p := _line(true)
	var a := p.add(_train("UP", 1, 600.0, false, 75))
	var b := p.add(_train("DN", -1, 600.0, true, 30))
	if not p.unresolved.is_empty():return "Unresolved: " + str(p.unresolved)
	# Their single-line block occupations must not overlap.
	var mine: Array = p._blocks(b.nodes, b)
	var theirs: Array = p._blocks(a.nodes, a)
	for x in mine:
		for y in theirs:
			if x.lo < y.hi and y.lo < x.hi and x.start < y.end and y.start < x.end:return "Overlapping single-line blocks"
	return not b.holds.is_empty() or b.start_shift > 0.0

func test_an_earlier_planned_train_is_never_moved():
	var p := _line(false)
	var first := p.add(_train("EXP", 1, 900.0, false, 75))
	var before: Array = first.dep.duplicate()
	p.add(_train("LOC", 1, 600.0, true, 30))
	return first.dep == before and first.holds.is_empty()
