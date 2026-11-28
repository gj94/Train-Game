extends RefCounted
const Kerala := preload("res://sim/layouts/kerala_coast.gd")

func _connects(w: RailWorld,other: Dictionary,road: String,d: int,before: bool) -> bool:
	for o in other.platform_tracks:
		if not w.graph.allows(o,d):continue
		var a: String=o if before else road
		var b: String=road if before else o
		if is_finite(w._stop_distance(a,d,w.graph.edges[a].length*.5,{block=b,direction=d,s=w.graph.edges[b].length*.5},[])):return true
	return false

func test_every_passenger_road_serves_both_lines():
	var w:=Kerala.build()
	for i in w.stations.size():
		var st: Dictionary=w.stations[i]
		if st.through_halt:continue
		for road: String in st.platform_tracks:
			if st.platform_details[road].get("platform_width",0)<=0:continue
			for d in [1,-1]:
				if i-d>=0 and i-d<w.stations.size() and not _connects(w,w.stations[i-d],road,d,true):return "%s not reachable in direction %d" % [road,d]
				if i+d>=0 and i+d<w.stations.size() and not _connects(w,w.stations[i+d],road,d,false):return "%s cannot leave in direction %d" % [road,d]
	return true

func test_crossovers_have_straight_normal_legs_and_no_diamond():
	var w:=Kerala.build()
	var diagonals:=0
	for id in w.graph.edges:
		if not "_XOVER_" in id:continue
		diagonals+=1
		var e: Dictionary=w.graph.edges[id]
		for node in [e.a,e.b]:
			var sw: Dictionary=w.graph.switches.get(node,{})
			if sw.is_empty() or sw.reverse!=id:return "Diagonal %s is not the reverse leg at %s" % [id,node]
			for leg in [sw.trunk,sw.normal]:
				if "_XOVER_" in leg:return "Straight leg at %s is a diagonal" % node
	return diagonals>=60

func test_opposite_side_road_is_a_costlier_loop_choice():
	return preload("res://sim/priority_dispatch.gd").OTHER_SIDE_COST>20.0
