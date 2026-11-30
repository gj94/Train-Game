extends RefCounted
## Open only the platform-side passenger doors. Closed source geometry is retained.
## Interior VB saloon doors are replaced by separate sliding leaves the walker opens.
const Doors := preload("res://game/passage_doors.gd")
static var _shaders:={}
static var _variants:={}
static var _materials:={}
static var _doors:={}
var meshes: Array[MeshInstance3D]=[]
var leaves:=[]
var model_key:=""
var last:=Vector2(INF,INF)
var positions:=[]
var passage_doors:=[]   # [{node, door}] VB saloon sliding glass leaves
static var _glass: StandardMaterial3D
static var _frame: StandardMaterial3D
static var _frit: StandardMaterial3D

## The source shader with the passenger cut-outs (door openings, gangway
## passages) added: one per distinct source shader, compiled once.
static func variant(source: Shader) -> Shader:
	if _variants.has(source):return source
	if _shaders.has(source):return _shaders[source]
	var shader:=Shader.new()
	var code: String=source.code
	code=code.replace("void vertex() {","uniform vec4 passage_low[8];\nuniform vec4 passage_high[8];\nuniform int passage_count=0;\ninstance uniform vec2 passage_connected;\nvoid vertex() {")
	code=code.replace("void vertex() {","uniform mat4 passenger_from_mesh;\nuniform vec2 passenger_vertical;\ninstance uniform vec4 passenger_openings;\nvarying vec3 passenger_local;\nvoid vertex() {\n passenger_local=(passenger_from_mesh*vec4(VERTEX,1.0)).xyz;")
	code=code.replace("void fragment() {","void fragment() {\n if (passenger_openings.y>0.001 && passenger_local.x*passenger_openings.x>1.42 && passenger_local.y>passenger_vertical.x && passenger_local.y<passenger_vertical.y && min(abs(passenger_local.z-passenger_openings.z),abs(passenger_local.z-passenger_openings.w))<0.40*passenger_openings.y) { discard; }")
	code=code.replace("void fragment() {","void fragment() {\n for (int i=0;i<8;i++) { if (i>=passage_count) break; float e=passage_low[i].w; bool opened=abs(e)<0.5 || (e<0.0 ? passage_connected.x>0.5 : passage_connected.y>0.5); if (opened && all(greaterThan(passenger_local,passage_low[i].xyz)) && all(lessThan(passenger_local,passage_high[i].xyz))) discard; }")
	shader.code=code;_shaders[source]=shader;_variants[shader]=true
	return shader

func _init(model: Node3D, key: String, spec: Dictionary, connected: Array=[]) -> void:
	model_key=key
	if spec.passengers.is_empty():return
	if _doors.is_empty():_doors=JSON.parse_string(FileAccess.get_file_as_string("res://data/interiors/exterior_doors.json"))
	var floor: float=spec.passengers[0].position[1]-.08
	var passage: Dictionary=preload("res://game/gangway_connection.gd").load_profiles()[key]
	var passage_low:=PackedVector4Array();var passage_high:=PackedVector4Array()
	# WC doors were baked as passage boxes but are never walked through: keep them drawn.
	var boxes: Array=passage.open_doors.filter(func(b):return not Doors.keep_drawn(b))
	for i in 8:
		var box: Dictionary=boxes[i] if i<boxes.size() else {}
		var lo: Array=box.get("lo",[0,0,0]);var hi: Array=box.get("hi",[0,0,0])
		var end: int=signi(lo[2]) if absf(lo[2])>passage.gangway_join-1.2 else 0
		passage_low.append(Vector4(lo[0],maxf(lo[1],passage.gangway_floor+.035),lo[2],end))
		passage_high.append(Vector4(hi[0],hi[1],hi[2],0))
	_build_passage_doors(model,key)
	positions=_doors.get(key,{}).get("doors",[]).filter(func(d):return not (key=="vb_dtc" and absf(d.point[0])>1.61))
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if str(mesh.name).begins_with("Shadow_"):continue
		meshes.append(mesh)
		mesh.set_instance_shader_parameter("passage_connected",Vector2(1 if -1 in connected else 0,1 if 1 in connected else 0))
		for i in mesh.mesh.get_surface_count():
			var source: Material=mesh.get_active_material(i)
			if not source is ShaderMaterial:continue
			var identity: String=key+"/"+str(mesh.name)+"/"+str(i)
			if not _materials.has(identity):
				var material: ShaderMaterial=source.duplicate()
				material.shader=variant(source.shader)
				material.set_shader_parameter("passenger_from_mesh",model.global_transform.affine_inverse()*mesh.global_transform)
				material.set_shader_parameter("passenger_vertical",Vector2(floor,floor+1.93))
				material.set_shader_parameter("passage_low",passage_low)
				material.set_shader_parameter("passage_high",passage_high)
				material.set_shader_parameter("passage_count",boxes.size())
				_materials[identity]=material
			mesh.set_surface_override_material(i,_materials[identity])
	for side in [-1,1]:
		var ds:=indices(side)
		for index in ds:
			var d: Dictionary=positions[index]
			var hinge:=Node3D.new();model.add_child(hinge)
			hinge.position=Vector3(d.point[0],floor,d.point[1]-.39)
			var panel:=MeshInstance3D.new();var box:=BoxMesh.new();box.size=Vector3(.035,1.91,.78);panel.mesh=box
			panel.position=Vector3(0,.955,.39)
			var paint:=StandardMaterial3D.new()
			paint.albedo_color=Color("52667e") if key.begins_with("icf") else (Color("e6e6e2") if key.begins_with("vb") else Color("96282b"))
			paint.roughness=.55;paint.metallic=.3;panel.material_override=paint;hinge.add_child(panel)
			var pane:=MeshInstance3D.new();var window:=BoxMesh.new();window.size=Vector3(.045,.52,.43);pane.mesh=window;pane.position=Vector3(0,1.35,.39)
			var glass:=StandardMaterial3D.new();glass.albedo_color=Color("344c56");glass.metallic=.4;glass.roughness=.22;pane.material_override=glass;hinge.add_child(pane)
			hinge.visible=false
			leaves.append({node=hinge,side=side,z=hinge.position.z})

func _build_passage_doors(model: Node3D, key: String) -> void:
	if _glass==null:
		_glass=StandardMaterial3D.new();_glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.albedo_color=Color(.74,.84,.86,.24);_glass.roughness=.04;_glass.metallic=.1;_glass.metallic_specular=.7
		_glass.cull_mode=BaseMaterial3D.CULL_DISABLED
		_frame=StandardMaterial3D.new();_frame.albedo_color=Color("b8bdc1");_frame.metallic=.8;_frame.roughness=.34
		_frit=StandardMaterial3D.new();_frit.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		_frit.albedo_color=Color(.93,.95,.96,.62);_frit.roughness=.6;_frit.cull_mode=BaseMaterial3D.CULL_DISABLED
	for door in Doors.doors(key):
		var lo: Vector3=door.lo;var hi: Vector3=door.hi
		var leaf:=Node3D.new();leaf.name="PassageDoor"
		model.add_child(leaf)
		leaf.position=Vector3(0,lo.y,door.z)
		var w: float=door.half*2.0;var h: float=hi.y-lo.y
		var parts:=[[Vector3(w-.07,h-.1,.012),Vector3(0,h*.5,0),_glass],
			[Vector3(.035,h,.032),Vector3(-door.half+.0175,h*.5,0),_frame],
			[Vector3(.035,h,.032),Vector3(door.half-.0175,h*.5,0),_frame],
			[Vector3(w,.05,.032),Vector3(0,.025,0),_frame],
			[Vector3(w,.05,.032),Vector3(0,h-.025,0),_frame],
			[Vector3(w-.07,.07,.016),Vector3(0,2.19-lo.y,0),_frit],
			[Vector3(w-.07,.05,.016),Vector3(0,2.95-lo.y,0),_frit]]
		for part in parts:
			var mesh:=MeshInstance3D.new();var box:=BoxMesh.new();box.size=part[0]
			mesh.mesh=box;mesh.position=part[1];mesh.material_override=part[2]
			mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mesh.visibility_range_end=60
			leaf.add_child(mesh)
		passage_doors.append({node=leaf,door=door})

## Slide a saloon door leaf; 0 closed, 1 fully open.
func set_passage_door(index: int, amount: float) -> void:
	if index<0 or index>=passage_doors.size():return
	passage_doors[index].node.position.x=Doors.SLIDE*clampf(amount,0,1)

func indices(side: int) -> Array:
	var found:=[]
	for i in positions.size():
		if signi(positions[i].point[0])==side:found.append(i)
	found.sort_custom(func(a,b):return positions[a].point[1]<positions[b].point[1])
	return [found[0],found[-1]] if found.size()>1 else found

func update(side: int, amount: float) -> void:
	if last.is_equal_approx(Vector2(side,amount)):return
	last=Vector2(side,amount)
	var ds:=indices(side)
	var openings:=Vector4(side,amount,positions[ds[0]].point[1],positions[ds[-1]].point[1]) if not ds.is_empty() else Vector4.ZERO
	for mesh in meshes:mesh.set_instance_shader_parameter("passenger_openings",openings)
	for leaf in leaves:
		leaf.node.visible=leaf.side==side and amount>.001
		if model_key.begins_with("vb"):
			leaf.node.position.z=leaf.z+amount*.88
			leaf.node.position.x=leaf.side*(1.61+amount*.04)
		else:leaf.node.rotation.y=leaf.side*amount*PI*.5
