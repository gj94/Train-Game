extends RefCounted
## Indian Railways lineside furniture, streamed like the speed indicators:
## - kilometre posts: white concrete posts with black route-kilometre numbers,
##   one per whole kilometre beside the outermost running line;
## - signal location boxes: grey relay cabinets on concrete plinths, just in
##   rear of each signal on whichever side has room.
## Positions use the same rail clearance search as the speed boards, so nothing
## stands in the kinematic envelope, on a platform or on a bridge deck.
const Clearance := preload("res://game/scenery_clearance.gd")
const Batch := preload("res://game/geographic_mesh.gd")
const StationSites := preload("res://game/coastal_station_sites.gd")
var jobs := []
var materials := {}

func _init(world: RailWorld, geo=null, exclusion=null) -> void:
	var clearance := Clearance.new(world.graph)
	var best := {} # km -> {edge, s, lateral}
	for id: String in world.graph.edges:
		if "_DEPOT_" in id:continue
		var edge: Dictionary=world.graph.edges[id]
		var a: float=edge.get("chainage_start",0.0);var b: float=edge.get("chainage_end",0.0)
		if is_equal_approx(a,b):continue
		# Posts count kilometres from Ernakulam along each line. The second
		# line's chainage axis starts at its base, not at Ernakulam.
		var datum:=0.0;var group:=0
		for line: Dictionary in world.scenery.get("lines",[]):
			if minf(a,b)>=float(line.base)-20000.0:datum=float(line.base)-float(line.get("km_offset",0.0));group=1000
		for number in range(ceili((minf(a,b)-datum)/1000.0),floori((maxf(a,b)-datum)/1000.0)+1):
			var at: float=datum+number*1000.0
			var s: float=edge.length*(at-a)/(b-a)
			if s<0 or s>edge.length:continue
			var lateral: float=absf(edge.get("lateral",0.0))
			var km: int=group+number
			if not best.has(km) or lateral>best[km].lateral:best[km]={edge=id,s=s,lateral=lateral,chainage=at,number=number}
	for km: int in best:
		var pick: Dictionary=best[km]
		if geo!=null and not geo.bridge_at(pick.chainage).is_empty():continue
		var point: Vector3=world.graph.position(pick.edge,pick.s)
		if geo!=null and StationSites.contains(geo.station_sites,point.x,point.z,25):continue
		var forward: Vector3=world.graph.tangent(pick.edge,pick.s,1)
		var spot:=_clear_spot(clearance,exclusion,point,forward,3.4)
		if spot.is_empty():continue
		# North of Ernakulam the axis runs below zero; the posts count outwards.
		jobs.append({id="km-post:%d" % km,kind="lineside",item="km_post",km=absi(pick.number),point=spot.point,forward=forward,rail_y=point.y})
	for sid in world.signals:
		var sig: Dictionary=world.signals[sid]
		if "_DEPOT_" in str(sig.edge):continue
		var forward: Vector3=world.graph.tangent(sig.edge,sig.s,sig.get("dir",1))
		var at: Vector3=world.graph.position(sig.edge,sig.s)-forward*3.0
		var spot:=_clear_spot(clearance,exclusion,at,forward,4.2)
		if spot.is_empty():continue
		jobs.append({id="location-box:"+str(sid),kind="lineside",item="location_box",point=spot.point,forward=forward,side=spot.side,rail_y=at.y})
	if world.scenery.get("geographic",false):jobs.append_array(preload("res://game/level_crossing_view.gd").jobs())
	for pair in [["lc_white",Color("ecebe6")],["lc_red",Color("b8201c")],["lc_lamp",Color("3a1210")],["lc_shade",Color("2a2d2e")],["lc_deck",Color("3b3c3d")],["lc_yellow",Color("e8c21c")],["white",Color("e4e1d6")],["black",Color("16191a")],["cabinet",Color("8b9092")],["concrete",Color("a7a39a")],["shade",Color("3c4143")]]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color=pair[1];mat.roughness=.8 if pair[0] in ["white","concrete"] else .55
		mat.vertex_color_use_as_albedo=true
		if pair[0]=="cabinet":mat.metallic=.45
		materials[pair[0]]=mat
	_crossing_materials()

const PH := "res://assets/polyhaven/%s/%s_%s_2k.jpg"
## The level crossings' own surfaces (game/level_crossing_view.gd): RCC panels, the road's
## asphalt, flangeways, check rails, road paint, the road lamps that flash while the gates
## are down, the lodge's lit windows and lamp at night.
func _crossing_materials() -> void:
	var textured:=func(asset: String,tint: Color,metres: float,triplanar: bool=false)->StandardMaterial3D:
		var mat:=StandardMaterial3D.new()
		mat.albedo_texture=load(PH % [asset,asset,"diff"]);mat.albedo_color=tint
		mat.normal_enabled=true;mat.normal_texture=load(PH % [asset,asset,"nor_gl"])
		mat.roughness_texture=load(PH % [asset,asset,"rough"])
		mat.vertex_color_use_as_albedo=true
		if triplanar:mat.uv1_triplanar=true;mat.uv1_scale=Vector3.ONE/metres
		else:mat.uv1_scale=Vector3(1.0/metres,1.0/metres,1)
		return mat
	materials.lc_panel=textured.call("brushed_concrete",Color(.78,.77,.73),1.0)
	materials.lc_lodge=textured.call("plastered_wall",Color(.96,.86,.58),2.0,true)
	materials.lc_roof=textured.call("roof_tiles",Color(.86,.62,.5),1.6)
	# The road's own asphalt (game/geographic_world.gd), in absolute metre UVs.
	var road:=ShaderMaterial.new()
	road.shader=load("res://game/shaders/scenery_road.gdshader")
	road.set_shader_parameter("surface_albedo",load(PH % ["aerial_asphalt_01","aerial_asphalt_01","diff"]))
	road.set_shader_parameter("surface_normal",load(PH % ["aerial_asphalt_01","aerial_asphalt_01","nor_gl"]))
	road.set_shader_parameter("surface_rough",load(PH % ["aerial_asphalt_01","aerial_asphalt_01","rough"]))
	road.set_shader_parameter("metres",5.0)
	materials.lc_asphalt=road
	for pair in [["lc_groove",Color("101112"),.9,0.0],["lc_steel",Color("5d5f5e"),.45,.7],["lc_paint",Color("ffffff"),.75,0.0],
		["lc_wood",Color("5a3a22"),.8,0.0],["lc_disc",Color("c4120e"),.35,0.0]]:
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=pair[1];mat.roughness=pair[2];mat.metallic=pair[3];mat.vertex_color_use_as_albedo=true
		materials[pair[0]]=mat
	# Red reflective discs: a little light of their own so they read in headlights at dusk.
	materials.lc_disc.emission_enabled=true;materials.lc_disc.emission=Color("ff2010");materials.lc_disc.emission_energy_multiplier=.25
	var lamp:=ShaderMaterial.new()
	lamp.shader=Shader.new()
	lamp.shader.code="""shader_type spatial;
global uniform float train_night_glow;
instance uniform float lamp_on = 0.0;
void fragment() {
	vec3 red = vec3(1.0, .1, .04);
	ALBEDO = mix(vec3(.22, .04, .03), red, lamp_on * .7);
	ROUGHNESS = .25;
	EMISSION = red * lamp_on * (4.0 + 5.0 * train_night_glow);
}"""
	materials.lc_lamp=lamp
	var glow:=ShaderMaterial.new()
	glow.shader=Shader.new()
	glow.shader.code="""shader_type spatial;
global uniform float train_night_glow;
void fragment() {
	float night = clamp(train_night_glow / 1.8, 0.0, 1.0);
	ALBEDO = mix(vec3(.13, .15, .16), vec3(.55, .42, .25), night);
	ROUGHNESS = .3;
	EMISSION = vec3(1.0, .78, .46) * night * 2.4;
}"""
	materials.lc_glow=glow

## Nearest clear verge point on either side, starting `start` m from the rail.
static func _clear_spot(clearance, exclusion, p: Vector3, forward: Vector3, start: float) -> Dictionary:
	var left:=Vector3.UP.cross(forward).normalized()
	var offset:=start
	while offset<9.0:
		for side in [1,-1]:
			var candidate: Vector3=p+left*side*offset
			if clearance.clear_point(candidate,3.05) and (exclusion==null or exclusion.clear(Vector2(candidate.x,candidate.z),.9)):
				return {point=candidate,side=side}
		offset+=.5
	return {}

func build(job: Dictionary, geo=null) -> Dictionary:
	var origin := Vector3(floorf(job.point.x/256)*256,0,floorf(job.point.z/256)*256)
	var node := Node3D.new();node.name="Lineside"
	var assembly := Node3D.new();node.add_child(assembly)
	var ground: float=job.rail_y-.6
	if geo!=null:ground=geo.ground_at(job.point.x,job.point.z)
	assembly.position=job.point-origin;assembly.position.y=ground
	assembly.basis=Basis.looking_at(job.forward,Vector3.UP)
	var batch := Batch.new()
	if job.item=="level_crossing":
		# The road crosses at rail level; the gates stand on it.
		var lift: float=job.rail_y-.2
		assembly.position.y=lift
		var Gates:=preload("res://game/level_crossing_view.gd")
		# The ground under the crossing's ramps and furniture, in the assembly's frame.
		var ground_of:=Callable()
		if geo!=null:
			var frame: Basis=assembly.basis;var point: Vector3=job.point
			ground_of=func(x: float,z: float)->float:
				var p: Vector3=point+frame*Vector3(x,0,z)
				return float(geo.ground_at(p.x,p.z))-lift
		var pivots:=Gates.build(assembly,batch,job,ground_of)
		batch.finish(assembly,materials,"LevelCrossing")
		# Booms and road lamps are their own meshes (they swing, they flash).
		for holder in assembly.find_children("*","Node3D",true,false):
			if holder.has_meta("batch"):
				holder.get_meta("batch").finish(holder,materials,"Boom" if holder in pivots else str(holder.name));holder.remove_meta("batch")
		var lamps:=[]
		for holder: Node3D in assembly.get_meta("lamps",[]):
			for lamp in holder.get_children():
				if lamp is GeometryInstance3D:lamp.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;lamps.append(lamp)
		for child in assembly.find_children("*","GeometryInstance3D",true,false):
			if not child is Label3D:child.visibility_range_end=700
		return {node=node,origin=origin,crossing={pivots=pivots,point=Vector2(job.point.x,job.point.z),track=job.track,lamps=lamps,lights=assembly.get_meta("lights",[]),
			later=assembly.get_meta("later",[]),assembly=assembly,materials=materials}}
	if job.item=="whistle_board":
		preload("res://game/level_crossing_view.gd").build_whistle_board(assembly,batch)
		batch.finish(assembly,materials,"Lineside")
		for child in assembly.get_children():
			if child is GeometryInstance3D and not child is Label3D:child.visibility_range_end=700
		return {node=node,origin=origin}
	if job.item=="km_post":
		# Post, painted head and black band; the number reads both ways.
		batch.box("white",Vector3(0,.45,0),Vector3(.18,.9,.18))
		batch.box("white",Vector3(0,1.05,0),Vector3(.46,.36,.10))
		batch.box("black",Vector3(0,.12,0),Vector3(.19,.08,.19))
		for face in [1,-1]:
			var label := Label3D.new()
			label.text=str(job.km);label.font_size=64;label.pixel_size=.0046
			label.modulate=Color("101312");label.outline_size=0;label.double_sided=false;label.shaded=true
			label.position=Vector3(0,1.05,.052*face);label.rotation.y=0.0 if face>0 else PI
			label.visibility_range_end=260
			assembly.add_child(label)
	else:
		# Relay/location cabinet: plinth, body, door seams, rain cap.
		var side: float=job.get("side",1)
		var turn:=Basis(Vector3.UP,PI*.5*side)
		batch.box("concrete",Vector3(0,.10,0),Vector3(1.2,.2,.8),Color.WHITE,turn)
		batch.box("cabinet",Vector3(0,.95,0),Vector3(.95,1.5,.55),Color.WHITE,turn)
		batch.box("cabinet",Vector3(0,1.74,0),Vector3(1.05,.06,.65),Color.WHITE,turn)
		for x in [-.005]:batch.box("shade",turn*Vector3(x,.95,.28),Vector3(.012,1.36,.01),Color.WHITE,turn)
		batch.box("shade",turn*Vector3(.30,1.0,.28),Vector3(.04,.14,.02),Color.WHITE,turn)
	batch.finish(assembly,materials,"Lineside")
	for child in assembly.get_children():
		if child is GeometryInstance3D and not child is Label3D:child.visibility_range_end=700
	return {node=node,origin=origin}
