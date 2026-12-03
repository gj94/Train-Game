extends RefCounted
## Level-crossing gates (game/level_crossing_view.gd, data/terrain/level_crossings.json):
## the shipped sites are well formed, and the barriers close for a train coming along the
## crossing's own track and stay up for one far off or on a line alongside.
const Gates := preload("res://game/level_crossing_view.gd")

func _world() -> RailWorld:
	var w:=RailWorld.new();var g:=w.graph
	g.add_node("a",Vector3.ZERO);g.add_node("b",Vector3(3000,0,0))
	g.add_node("c",Vector3(0,0,60));g.add_node("d",Vector3(3000,0,60))
	g.add_edge("L","a","b");g.add_edge("P","c","d")
	return w

func _crossing(at: float) -> Dictionary:
	var assembly:=Node3D.new()
	var job:={span=0.0,width=5.5,lodge=[4.0,7.0]}
	var batch:=preload("res://game/geographic_mesh.gd").new()
	var pivots:=Gates.build(assembly,batch,job)
	return {node=assembly,entry={pivots=pivots,point=Vector2(at,0),track=Vector2(1,0)}}

func _train(w: RailWorld, edge: String, s: float, speed: float) -> Train:
	var t:=Train.new("T%d" % w.trains.size(),200.0)
	w.place_train(t,edge,s,1);t.speed=speed;w.trains[t.id]=t
	return t

func _settle(crossings: Dictionary, w: RailWorld) -> void:
	for i in 20:Gates.refresh(crossings,w)

func _closed(entry: Dictionary) -> bool:
	return entry.pivots.all(func(p):return is_zero_approx(p.rotation.z))

func _open(entry: Dictionary) -> bool:
	return entry.pivots.all(func(p):return is_equal_approx(p.rotation.z,float(p.get_meta("open"))))

func test_shipped_sites_are_well_formed():
	var jobs:=Gates.jobs()
	if jobs.size()<200:return "Only %d crossings" % jobs.size()
	var ids:={}
	var boards:=0
	for job: Dictionary in jobs:
		if ids.has(job.id):return "Duplicate "+job.id
		ids[job.id]=true
		if job.item=="whistle_board":boards+=1;continue
		if absf(job.road.length()-1.0)>.01 or job.width<2.0 or job.span<0:return "Bad site %s" % job
	return boards>100 or "Only %d W/L boards" % boards

func test_barriers_close_for_an_approaching_train_and_rise_after_it():
	var w:=_world();var x:=_crossing(1500.0)
	var crossings:={lc=x.entry}
	var t:=_train(w,"L",1000.0,20.0)
	_settle(crossings,w)
	var result: Variant=true
	if not _closed(x.entry):result="Open with a train 500 m away"
	else:
		w.place_train(t,"L",1600.0,1)   # the head 100 m past, its 200 m body still on it
		_settle(crossings,w)
		if not _closed(x.entry):result="Opened under the train"
		else:
			w.place_train(t,"L",1900.0,1)
			_settle(crossings,w)
			if not _open(x.entry):result="Still down after the train has gone"
	x.node.free()
	return result

func test_a_far_train_or_one_on_another_line_leaves_them_up():
	var w:=_world();var x:=_crossing(1500.0)
	var crossings:={lc=x.entry}
	_train(w,"L",200.0,20.0)      # 1.3 km off
	_train(w,"P",1450.0,20.0)     # 60 m away, on the line alongside
	_settle(crossings,w)
	var result: Variant=true
	if not _open(x.entry):result="Closed for a train that is not coming"
	x.node.free()
	return result
