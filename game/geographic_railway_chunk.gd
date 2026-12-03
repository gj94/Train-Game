extends RefCounted
## Station platforms, electrification and mapped bridge spans. Local geometry.
const MeshBuilder := preload("res://game/geographic_mesh.gd")
const Library := preload("res://game/scenery_library.gd")
const Context := preload("res://game/world_view.gd")
var graph: TrackGraph
var world: RailWorld
var materials: Dictionary
var assets
var geo
var origin := Vector3.ZERO
var root: Node3D
var batch

func _init(w: RailWorld, data, shared_materials: Dictionary, shared_assets) -> void:
	world=w; graph=w.graph; geo=data; materials=shared_materials; assets=shared_assets

func _add_authored_annexes(station: Dictionary, p: Vector3, f: Vector3, right: Vector3, extent: float) -> void:
	if station.code=="ERS" and not preload("res://game/kerala_station_building.gd").replaces("ERS_EAST"):_mount_authored("ERS_EAST",p+right*(extent+24),f,right)
	for road: String in world.depots:
		if world.depots[road].station!=station.code or not road.ends_with("ROAD4"):continue
		var s: float=graph.edges[road].length*.65
		var forward:=graph.tangent(road,s,1)
		var outward:=forward.cross(Vector3.UP)*(1.0 if graph.edges[road].lateral>0 else -1.0)
		_mount_authored("ERS_WORKSHOP",graph.position_relative(road,s,origin)+outward*24,forward*(1.0 if graph.edges[road].lateral>0 else -1.0),outward)

func _mount_authored(code: String, position: Vector3, forward: Vector3, right: Vector3) -> void:
	var assembly:=preload("res://game/authored_station.gd").add_building(root,code,position,forward,right,true)
	preload("res://game/geographic_station_foundation.gd").draw(batch,geo,assembly.position,assembly.basis,assembly.footprint,origin)
	batch.box("concrete",assembly.position-Vector3.UP*.065,Vector3(assembly.footprint.x,.10,assembly.footprint.y),Color.WHITE,assembly.basis)

func build_station(index: int) -> Dictionary:
	var station: Dictionary=world.stations[index]
	origin=Vector3(floorf(station.origin.x/256)*256,0,floorf(station.origin.z/256)*256)
	root=Node3D.new(); root.name="Station_"+station.code
	batch=MeshBuilder.new()
	var furnished:={}
	preload("res://game/station_board_screens.gd").draw(batch,root,graph,station,origin,materials)
	# Drawn faces: islands meet on their midline, no slab over a neighbouring track.
	var nameboards:=[]
	for face in preload("res://game/station_platform_bands.gd").faces(station):
		preload("res://game/station_furniture.gd").draw(batch,root,graph,station,face,origin,furnished)
		var road: String=face.edge
		var detail: Dictionary=face
		var side: float=detail.platform_side
		var platform_far: float=2.02+detail.platform_width
		var e: Dictionary=graph.edges[road]
		var span:=preload("res://sim/berth_clearance.gd").platform_span(world,road)
		var half_platform: float=(span.y-span.x)*.5
		var start: float=span.x
		var end: float=span.y
		for s in range(ceili(start),floori(end),8):
			var a:=graph.position_relative(road,s,origin)
			var b:=graph.position_relative(road,minf(s+8,end),origin)
			# Each end of a piece takes the track's own normal there, so curved
			# platforms bend smoothly instead of leaving faceted, overlapping slabs.
			var right:=graph.tangent(road,s,1).cross(Vector3.UP)
			var right_b:=graph.tangent(road,minf(s+8,end),1).cross(Vector3.UP)
			var near:=right*side*2.02;var near_b:=right_b*side*2.02
			var far_edge:=right*side*platform_far;var far_b:=right_b*side*platform_far
			preload("res://game/station_platform_civil.gd").edge(batch,geo,a,b,right,side,detail.platform_width,origin,false,false,right_b)
			batch.quad("platform",a+near+Vector3.UP*1.26,b+near_b+Vector3.UP*1.26,b+far_b+Vector3.UP*1.26,a+far_edge+Vector3.UP*1.26,Vector3.UP)
			batch.quad("concrete",a+near+Vector3.UP*.20,b+near_b+Vector3.UP*.20,b+near_b+Vector3.UP*1.26,a+near+Vector3.UP*1.26,-right*side)
			batch.quad("paint",a+near+right*side*.18+Vector3.UP*1.268,b+near_b+right_b*side*.18+Vector3.UP*1.268,b+near_b+right_b*side*.37+Vector3.UP*1.268,a+near+right*side*.37+Vector3.UP*1.268,Vector3.UP,Color(.78,.70,.30))
		for ramp_end in [0,1]:
			preload("res://game/station_platform_civil.gd").ramp(batch,geo,graph,road,float(ceili(start)) if ramp_end==0 else end,-1.0 if ramp_end==0 else 1.0,side,detail.platform_width,origin)
		preload("res://game/station_platform_civil.gd").shelters(batch,graph,station,face,origin)
		if not preload("res://game/station_platform_bands.gd").usable(face):continue
		var board_offset:=maxf(0,half_platform-28)
		for s in [e.length*.5-board_offset,e.length*.5+board_offset]:
			var p:=graph.position_relative(road,s,origin)
			var f:=graph.tangent(road,s,1)
			var right:=f.cross(Vector3.UP)
			var position:=p+right*side*(platform_far-.5)
			nameboards.append({position=position,basis=Basis.looking_at(right*side)})
	# An island platform is drawn from both its faces; each face's boards would stand
	# back to back a few metres apart. One double-sided board between them instead.
	var merged:=[]
	for board: Dictionary in nameboards:
		var twin:=-1
		for i in merged.size():
			if Vector2(merged[i].position.x-board.position.x,merged[i].position.z-board.position.z).length()<14.0:twin=i;break
		if twin<0:merged.append(board)
		else:merged[twin].position=(merged[twin].position+board.position)*.5
	for board: Dictionary in merged:
		var position: Vector3=board.position;var basis: Basis=board.basis
		batch.box("sign",position+Vector3.UP*3.45,Vector3(5.6,1.5,.10),Color(.91,.72,.20),basis)
		for x in [-2.4,2.4]: batch.box("concrete",position+basis.x*x+Vector3.UP*2.45,Vector3(.13,2.4,.13))
		preload("res://game/station_nameboard.gd").add(root,station,position+Vector3.UP*3.45,basis)
	preload("res://game/station_platform_civil.gd").perimeter(batch,geo,world,station,origin)
	# Frontage runs along the railway, with the distinctive entrance facing out.
	var road: String=station.platform_tracks[0]
	var midpoint: float=graph.edges[road].length*.5
	var p:=graph.position_relative(road,midpoint,origin)
	var f:=graph.tangent(road,midpoint,1)
	var right:=f.cross(Vector3.UP)
	var left_extent:=0.0
	var right_extent:=0.0
	for detail in station.operating_roads:
		left_extent=minf(left_extent,detail.offset)
		right_extent=maxf(right_extent,detail.offset)
	var position:=p+right*(left_extent-26)
	var basis:=Basis(f,Vector3.UP,right)
	var kind: String={"ERS":"kerala_ers_entry","TVC":"kerala_tvc_heritage","NCJ":"kerala_ncj_entry"}.get(station.code,"kerala_coastal_station")
	if preload("res://game/coastal_station_placement.gd").available(station.code):
		var site:=preload("res://game/coastal_station_placement.gd").site(world,station,origin)
		position=site.position;f=site.forward;right=site.right;basis=Basis(f,Vector3.UP,right)
	if preload("res://game/kerala_station_building.gd").replaces(station.code):
		preload("res://game/kerala_station_building.gd").build(batch,geo,world,station,origin,root)
	elif preload("res://game/authored_station.gd").available(station.code):
		var assembly:=preload("res://game/authored_station.gd").add_building(root,station.code,position,f,right)
		preload("res://game/geographic_station_foundation.gd").draw(batch,geo,assembly.position,assembly.basis,assembly.footprint,origin)
		batch.box("concrete",assembly.position-Vector3.UP*.065,Vector3(assembly.footprint.x,.10,assembly.footprint.y),Color.WHITE,assembly.basis)
		preload("res://game/coastal_station_foundation.gd").draw(batch,geo,assembly,origin)
		if preload("res://game/coastal_station_placement.gd").available(station.code):position=assembly.position-right*assembly.footprint.y*.5
	elif station.major or station.code in ["SRTL","VAK","NYY","KZT","ERL"]:
		var footprint: Vector2={"ERS":Vector2(96,22),"TVC":Vector2(114,24),"NCJ":Vector2(84,24)}.get(station.code,Vector2(66,17))
		preload("res://game/geographic_station_foundation.gd").draw(batch,geo,position,basis,footprint,origin)
		for part in assets.asset(kind):
			var model:=MeshInstance3D.new()
			model.mesh=part.mesh
			model.transform=Transform3D(basis,position)*part.transform
			root.add_child(model)
		var name_height: float={"TVC":15.85,"ERS":7.6,"NCJ":9.42}.get(station.code,5.5)
		var front: float={"TVC":4.6,"ERS":8.2,"NCJ":8.1}.get(station.code,7.15)
		_label(station.get("board_name",station.name).to_upper(),position+Vector3.UP*name_height-right*front,basis*Basis(Vector3.UP,PI),.012 if station.code=="TVC" else .014,Color(.43,.085,.06),500)
	else:
		preload("res://game/geographic_station_foundation.gd").draw(batch,geo,position,basis,Vector2(18,8),origin)
		batch.box("architecture",position+Vector3.UP*2,Vector3(18,4,8),Color(.69,.68,.54,1.0/15.0),basis)
		for x in range(-7,8,3):
			batch.box("architecture",position+f*x-right*4.03+Vector3.UP*1.8,Vector3(1.3,1.8,.06),Color(.1,.16,.17,4.0/15.0),basis)
	if station.get("through_halt",false):
		preload("res://game/station_precinct_view.gd").halt_boundary(batch,geo,station,origin)
		batch.finish(root,materials,"Railway")
		return {node=root,origin=origin}
	preload("res://game/station_furniture.gd").footbridge_roof(batch,world,station,origin)
	_add_authored_annexes(station,p,f,right,right_extent)
	preload("res://game/station_platform_civil.gd").bridge(batch,world,station,origin)

	var context:=Context.new(); context.root=root
	var props:=Library.new(context); props.meshes=assets.meshes; props.finishes=assets.finishes;props.impostors=assets.impostors
	# Waiting crowd, luggage and bench sitters from the shared plan (the walker's
	# platform navigation blocks exactly these positions).
	var crowd: Dictionary=preload("res://game/platform_crowd_plan.gd").plan(graph,station)
	for eid in crowd:
		var detail: Dictionary=preload("res://game/station_platform_bands.gd").face(station,eid)
		var side: float=detail.platform_side
		for item in crowd[eid]:
			var forward:=graph.tangent(eid,item.s,1)
			var across_dir:=forward.cross(Vector3.UP)
			var out:=across_dir*side
			var at: Vector3=graph.position_relative(eid,item.s,origin)+out*(2.02+detail.platform_width*.5+item.across)+Vector3.UP*1.27
			var d: Vector3=(-out if item.get("facing_track",false) else -across_dir) if item.get("seated",false) else forward*cos(item.angle)+out*sin(item.angle)
			props.place(item.kind,at+(Vector3.UP*.0 if not item.get("seated",false) else Vector3.UP*-.02),atan2(d.x,d.z)+PI)
			for bag in item.bags:
				var bf:=graph.tangent(eid,bag.s,1)
				var bp: Vector3=graph.position_relative(eid,bag.s,origin)+bf.cross(Vector3.UP)*side*(2.02+detail.platform_width*.5+bag.across)+Vector3.UP*(1.27+bag.size.y*.5)
				preload("res://game/station_furniture.gd").luggage(batch,bp,bag.size,bag.colour,Basis.looking_at(bf))
	for eid in station.platform_tracks:
		var edge: Dictionary=graph.edges[eid]
		var detail: Dictionary=station.platform_details[eid]
		if detail.platform_width<=0:continue
		var side: float=detail.platform_side
		var at:=graph.position_relative(eid,edge.length*.5-110,origin)
		var forward:=graph.tangent(eid,edge.length*.5-110,1)
		if detail.platform_width>=4.4:
			props.place("tea_kiosk",at+forward.cross(Vector3.UP)*side*(2.02+detail.platform_width*.6)+Vector3.UP*1.27,atan2(forward.x,forward.z))
	preload("res://game/station_precinct_view.gd").draw(batch,geo,world,station,origin,props)
	props.flush()
	batch.finish(root,materials,"Railway")
	return {node=root,origin=origin}



func _label(text: String,position: Vector3,basis: Basis,pixel: float,color: Color,distance: float) -> void:
	var label:=Label3D.new()
	var font:=SystemFont.new(); font.font_names=PackedStringArray(["Nirmala UI","Arial"])
	label.font=font
	label.text=text; label.font_size=64; label.pixel_size=pixel
	label.modulate=color; label.outline_size=0
	label.position=position; label.basis=basis
	label.visibility_range_end=distance
	root.add_child(label)

## Indian Railways mast numbers: a white plate "km/n" on each OHE mast, facing
## the track, n counting the masts (rows) within that route kilometre.
func _mast_numbers(plan: Dictionary,ohe_layout) -> void:
	var chain: float=plan.chainage
	# The second line's masts count kilometres from Ernakulam, not along its
	# 400 km chainage offset.
	for line: Dictionary in world.scenery.get("lines",[]):
		if chain>=float(line.base)-20000.0:chain=chain-float(line.base)+float(line.get("km_offset",0.0))
	# North of Ernakulam the coast axis runs below zero: count outwards.
	chain=absf(chain)
	var km:=floori(chain/1000.0)
	var row:=roundi(chain/ohe_layout.SPACING)-ceili(km*1000.0/ohe_layout.SPACING)+1
	var text:="%d/%d" % [km,maxi(1,row)]
	for base: Vector3 in plan.posts:
		var toward: Vector3=plan.points[0]-base;toward.y=0
		if plan.points.size()>1 and (plan.points[-1]-base).length()<toward.length():toward=plan.points[-1]-base;toward.y=0
		var facing: Vector3=toward.normalized() if toward.length()>.1 else plan.right
		# Turned towards oncoming trains so the driver can read it on approach.
		facing=(facing-plan.forward*.85).normalized()
		var at: Vector3=base+Vector3.UP*2.7+facing*.16
		var b:=Basis.looking_at(-facing,Vector3.UP)
		batch.box("furniture",at,Vector3(.42,.22,.02),Color(.93,.92,.86),b)
		var label:=Label3D.new()
		label.text=text;label.font_size=48;label.pixel_size=.0036
		label.modulate=Color("121514");label.outline_size=0;label.double_sided=false;label.shaded=true
		label.position=at+facing*.012;label.basis=b
		label.visibility_range_end=140
		root.add_child(label)

func build_ohe(eid: String,start: float,end: float,ohe_layout) -> Dictionary:
	origin=graph.position(eid,(start+end)*.5)
	origin=Vector3(floorf(origin.x/256)*256,0,floorf(origin.z/256)*256)
	root=Node3D.new(); root.name="Electrification_"+eid
	batch=MeshBuilder.new()
	for span in ohe_layout.wire_spans(eid,start,end,origin):
		for j in range(1,span.contacts.size()):
			batch.beam("wire",span.contacts[j-1],span.contacts[j],.012)
			batch.beam("wire",span.messengers[j-1],span.messengers[j],.012)
			# No sun shadow: 6 m up, the sun's disc blurs a 12 mm wire's umbra
			# away (penumbra ~5.6 cm), and any caster thin enough to match
			# aliased into stair-stepped lines across platforms (Nov 2026).
		for dropper in span.droppers:batch.beam("wire",dropper[0],dropper[1],.009)

	for support in ohe_layout.plans(eid,start,end,origin):
		ohe_layout.draw(batch,support)
		_mast_numbers(support,ohe_layout)
	preload("res://game/geographic_bridges.gd").draw(batch,graph,geo,ohe_layout,eid,start,end,origin)

	batch.finish(root,materials,"OHE")
	return {node=root,origin=origin}
