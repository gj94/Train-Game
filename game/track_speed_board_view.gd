extends RefCounted
## Physical Indian-style permanent speed indicators. Numbers are track km/h.
## Static shared geometry/materials; bounded by the geographic streamer.
const Plan := preload("res://sim/track_speed_boards.gd")
const Clearance := preload("res://game/scenery_clearance.gd")
const Batch := preload("res://game/geographic_mesh.gd")
var jobs := []
var materials := {}

func _init(world: RailWorld, exclusion=null) -> void:
	var clearance := Clearance.new(world.graph)
	var groups := {}
	var codes := {}
	for station in world.stations:codes[str(station.code)]=true
	for board: Dictionary in Plan.build(world):
		# Boards for the line's own restrictions only (curves, bridges, line speed).
		# As on Indian Railways, speed through points, loops, platform roads and
		# depots is governed by the signals and the rules, not by lineside boards:
		# boarding every turnout put six masts a kilometre along the route.
		if not running_line(str(board.source),codes) or not running_line(str(board.edge),codes):continue
		# Depot ladders are approached under their entry board/signals. Fanning
		# their 1.2 km warnings backwards across every passenger road filled
		# whole platforms with unrelated depot cautions.
		if board.kind=="caution" and depot_branch(board.source) and not depot_branch(board.edge):continue
		var key := "%s:%d:%d" % [board.edge,board.dir,roundi(board.s)]
		if not groups.has(key):groups[key]=[]
		groups[key].append(board)
	for key: String in groups:
		var plates: Array=groups[key]
		var board: Dictionary=plates[0]
		var p := world.graph.position(board.edge,board.s)
		var f := world.graph.tangent(board.edge,board.s,board.dir)
		var left := Vector3.UP.cross(f).normalized()
		var offset := 3.4
		while offset<100:
			var candidate: Vector3=p+left*offset
			if clearance.clear_point(candidate,3.05) and (exclusion==null or exclusion.clear(Vector2(candidate.x,candidate.z),.8)):break
			offset+=.5
		var point := p+left*offset
		# Numbers only: no road plaques (the driver knows the road from the route set).
		var route := ""
		jobs.append({id="speed-board:"+key,kind="speed_board",point=point,forward=f,plates=plates,road=route,rail_y=p.y})
	jobs=consolidate(jobs)
	for pair in [["yellow",Color("eac327")],["black",Color("171b18")],["white",Color("d5d3c6")],["steel",Color("4e544e")]]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color=pair[1];mat.roughness=.68
		mat.vertex_color_use_as_albedo=true
		if pair[0]=="steel":mat.metallic=.65
		materials[pair[0]]=mat

## A running-line edge between two stations (CODE_CODE_...), not a road inside a
## station's limits (platform roads, ladders, crossovers, loops, depot leads).
static func running_line(edge: String, codes: Dictionary) -> bool:
	var parts:=edge.split("_")
	return parts.size()>=2 and codes.has(parts[0]) and codes.has(parts[1]) and not "DEPOT" in edge

static func depot_branch(edge: String) -> bool:
	# ACCESS is a through-running segment at the junction, despite its prefix.
	return "_DEPOT_" in edge and not edge.ends_with("_ACCESS")

## Shared verge positions must produce shared, road-qualified signs, not a
## forest of overlapping masts. Release masts stay separate from starts/cautions.
## Start/caution anchors move earlier; release anchors move later, never earlier.
static func consolidate(source: Array) -> Array:
	var result:=[]
	for item: Dictionary in source:
		var job: Dictionary=item.duplicate(true)
		job.members=[{point=job.point,id=job.id}]
		for plate: Dictionary in job.plates:
			plate.roads=[plate.route if not plate.route.is_empty() else Plan.label(plate.edge)]
		var target: Dictionary={}
		for candidate: Dictionary in result:
			if job.forward.dot(candidate.forward)<.995:continue
			# A caution may share a mast with a nearby start. A release cannot:
			# it must remain after tail clearance, rather than moving upstream.
			var releasing: bool=job.plates.any(func(p):return p.kind=="termination")
			if releasing!=candidate.plates.any(func(p):return p.kind=="termination"):continue
			# A pre-existing mixed boundary has incompatible movement bounds:
			# leave it exactly where it is instead of moving either plate unsafely.
			if releasing and (not job.plates.all(func(p):return p.kind=="termination") or not candidate.plates.all(func(p):return p.kind=="termination")):continue
			if not candidate.members.all(func(m):return m.point.distance_to(job.point)<=8.0):continue
			target=candidate;break
		if target.is_empty():result.append(job);continue
		var along: float=(job.point-target.point).dot(target.forward)
		if (job.plates[0].kind=="termination" and along>0) or (job.plates[0].kind!="termination" and along<0):
			target.point=job.point;target.rail_y=job.rail_y;target.forward=job.forward
		target.members.append_array(job.members)
		for plate: Dictionary in job.plates:
			var existing: Array=target.plates.filter(func(p):return p.kind==plate.kind and is_equal_approx(p.limit,plate.limit))
			if existing.is_empty():target.plates.append(plate)
			else:
				for road: String in plate.roads:
					if road not in existing[0].roads:existing[0].roads.append(road)
	for job: Dictionary in result:
		# Even one original mast can contain equivalent route-qualified plates.
		var plates:=[]
		for plate: Dictionary in job.plates:
			var same: Array=plates.filter(func(p):return p.kind==plate.kind and is_equal_approx(p.limit,plate.limit))
			if same.is_empty():plates.append(plate)
			else:
				for road: String in plate.roads:
					if road not in same[0].roads:same[0].roads.append(road)
		job.plates=plates
		for plate: Dictionary in job.plates:
			plate.roads.sort()
			# Numbers only: shared masts no longer carry road plaques.
			plate.route=""
	return result

static func road_label(roads: Array) -> String:
	var station: String=roads[0].get_slice(" ",0)+" "
	if roads.all(func(r):return r.begins_with(station+"P") and r.trim_prefix(station+"P").is_valid_int()):
		var numbers: Array=roads.map(func(r):return r.trim_prefix(station+"P").to_int());numbers.sort()
		var ranges:=[];var first: int=numbers[0];var last:=first
		for number: int in numbers.slice(1):
			if number==last+1:last=number;continue
			ranges.append("P%d"%first if first==last else "P%d–P%d"%[first,last]);first=number;last=number
		ranges.append("P%d"%first if first==last else "P%d–P%d"%[first,last])
		return station+" / ".join(ranges)
	var result: String=station+" / ".join(roads.map(func(r):return r.trim_prefix(station))) if roads.all(func(r):return r.begins_with(station)) else " / ".join(roads)
	return result if result.length()<=26 else "\n".join(roads)

func build(job: Dictionary, geo=null) -> Dictionary:
	var origin := Vector3(floorf(job.point.x/256)*256,0,floorf(job.point.z/256)*256)
	var node := Node3D.new();node.name="SpeedIndicators"
	var assembly := Node3D.new();node.add_child(assembly)
	var ground: float=job.rail_y
	if geo!=null:ground=geo.ground_at(job.point.x,job.point.z)
	var base_height: float=maxf(ground,job.rail_y-.15)
	assembly.position=job.point-origin;assembly.position.y=base_height
	# Local +Z faces the approaching driver; labels and front faces agree.
	assembly.basis=Basis.looking_at(job.forward,Vector3.UP)
	var batch := Batch.new()
	var plates: Array=job.plates
	var slots:=[]
	var height:=2.7
	for plate: Dictionary in plates:
		var route: String=""
		var slot:=1.22
		slots.append(slot);height+=slot
	height-=1.22
	batch.box("white",Vector3(0,-(base_height-ground)*.5+.09,0),Vector3(.52,base_height-ground+.34,.52))
	for i in ceili(height/.3):
		var h := minf(.3,height-i*.3)
		batch.box("black" if i%2 else "white",Vector3(0,i*.3+h*.5,0),Vector3(.085,h,.085))
	var y:=height
	for i in plates.size():
		var plate: Dictionary=plates[i]
		_face(batch,plate.kind,y)
		if plate.kind=="speed":_text(assembly,str(roundi(plate.limit*3.6)),Vector3(0,y-.055,.067),.0046,72)
		elif plate.kind=="termination":
			_text(assembly,"T/P",Vector3(0,y,.067),.0043,72)

		if plate.kind=="caution" and plate.limit>0:_text(assembly,str(roundi(plate.limit*3.6)),Vector3(0,y,.067),.0040,72)

		y-=slots[i]
	batch.finish(assembly,materials,"Indicator")
	return {node=node,origin=origin}

func _face(batch,kind: String,y: float) -> void:
	var polygon := PackedVector2Array()
	if kind=="speed":polygon=PackedVector2Array([Vector2(-.5,-.289),Vector2(.5,-.289),Vector2(0,.577)])
	elif kind=="caution":polygon=PackedVector2Array([Vector2(-.7,-.2),Vector2(.5,-.2),Vector2(.7,0),Vector2(.5,.2),Vector2(-.7,.2),Vector2(-.5,0)])
	else:
		for i in 48:
			var a:=TAU*i/48.0
			polygon.append(Vector2(cos(a),sin(a))*.5)
	var triangles := Geometry2D.triangulate_polygon(polygon)
	for j in range(0,triangles.size(),3):
		var v := []
		for k in 3:v.append(Vector3(polygon[triangles[j+k]].x,y+polygon[triangles[j+k]].y,.052))
		batch.triangle("yellow",v[0],v[1],v[2],Vector3.BACK)
		batch.triangle("steel",v[0]-Vector3.BACK*.025,v[1]-Vector3.BACK*.025,v[2]-Vector3.BACK*.025,Vector3.FORWARD)
	for j in polygon.size():
		var a := Vector3(polygon[j].x,y+polygon[j].y,.052)
		var b := Vector3(polygon[(j+1)%polygon.size()].x,y+polygon[(j+1)%polygon.size()].y,.052)
		batch.beam("black",a,b,.012)
	for x in [-.17,.17]:batch.box("steel",Vector3(x,y,.060),Vector3(.013,.013,.007))

func _plaque(batch,root: Node3D,text: String,y: float) -> void:
	var lines:=text.split("\n")
	var longest:=1
	for line in lines:longest=maxi(longest,line.length())
	batch.box("yellow",Vector3(0,y,.045),Vector3(1.6,.24*lines.size(),.028))
	_text(root,text,Vector3(0,y,.066),minf(.0028,1.45/(longest*36.0)),64)

func _text(root: Node3D,value: String,p: Vector3,pixel: float,size: int) -> void:
	var label := Label3D.new()
	label.text=value;label.position=p;label.font_size=size;label.pixel_size=pixel
	label.modulate=Color("101512");label.outline_size=0;label.double_sided=false
	label.no_depth_test=false;label.shaded=true
	label.visibility_range_end=450
	root.add_child(label)
