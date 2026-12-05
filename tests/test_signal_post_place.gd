extends RefCounted
## A signal's post never stands in another track (game/signal_post_place.gd).
const Place := preload("res://game/signal_post_place.gd")

## Parallel straight tracks along -Z, each `x` metres east of the first.
func _yard(offsets: Array) -> TrackGraph:
	var g := TrackGraph.new()
	for i in offsets.size():
		g.add_node("a%d" % i, Vector3(offsets[i], 0, 0))
		g.add_node("b%d" % i, Vector3(offsets[i], 0, -600))
		g.add_edge("t%d" % i, "a%d" % i, "b%d" % i)
	return g

func test_a_clear_left_side_keeps_the_plain_place():
	var g := _yard([0.0, 5.3])
	var idx := Place.index(g)
	# Running north (-Z) on the western track: its left is the open side.
	var sig := {edge = "t0", s = 300.0, dir = 1}
	return true if is_equal_approx(Place.lateral(g, idx, sig), Place.SIDE) else "moved a post that was clear: %s" % Place.lateral(g, idx, sig)

func test_a_post_is_never_put_in_the_neighbouring_track():
	# A road with a neighbour 3.6 m to its left and another 4.2 m to its right.
	var g := _yard([0.0, 3.6, 7.8])
	var idx := Place.index(g)
	var sig := {edge = "t1", s = 300.0, dir = -1}   # running south: left is east, towards t2... and t0 is on its right
	var plain: float = Place.nearest_other(g, idx, sig, Place.plain(g, sig))
	var placed: Dictionary = Place.place(g, idx, sig)
	var after: float = Place.nearest_other(g, idx, sig, placed.position)
	if plain >= Place.CLEAR: return "the test yard does not foul the plain place (%.2f m)" % plain
	if after < Place.CLEAR: return "the post still stands %.2f m from another track" % after
	return true if absf(placed.lateral) >= Place.SIDE else "the post came nearer its own track than the plain rule"

func test_every_signal_of_the_shipped_railway_is_clear_of_other_tracks():
	preload("res://sim/layouts/kerala_coast.gd").todays_railway(false)
	var Times := preload("res://persistence/railway_times.gd")
	var catalogue := Times.catalogue()
	if not catalogue.ok: return str(catalogue.reason)
	var w: RailWorld = Times.load_state(catalogue.data.states[0]).world
	var idx := Place.index(w.graph)
	var fouled := 0
	for sid: String in w.signals:
		var sig: Dictionary = w.signals[sid]
		if Place.nearest_other(w.graph, idx, sig, Place.place(w.graph, idx, sig).position) < 1.9: return "%s stands in or beside another track" % sid
		if Place.nearest_other(w.graph, idx, sig, Place.plain(w.graph, sig)) < 1.9: fouled += 1
	return true if fouled > 0 else "the plain rule fouls nothing: the survey this test came from found 32"
