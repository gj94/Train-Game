extends RefCounted
## Adapter for the user's Blender fleet. Simulation owns motion and occupancy.
const Stock := preload("res://sim/stock/ported_stock.gd")
const RAIL_TOP := .5
const CONTACT_HEIGHT := 5.6
var train: Train
var motion
var ride
## False while the sway is not being worked out (another train too far to see it): the pose then has none.
var ride_shown := true
var graph: TrackGraph
var choice := ""
var cars: Array[Node3D] = []
var models: Array[Node3D] = []
var passenger_portals := []
var gangways
var specs: Array = []
var formation: Array = []
var bogies: Array = []
var axles: Array = []
var pantographs: Array = []
var glass: Array = []
var interior_meshes: Array = []
var interior_visible: Array = []
var shadow_parts: Array = []
var shadow_proxies: Array = []
var shadow_detail: Array = []
static var _shadow_box: BoxMesh
var lamps: Array = []
## Red tail lamps [front end, rear end] per car; lit on the outer end of the last vehicle.
var tail_lamps: Array = []
var headlight_mode := 2
## Beyond this camera distance wheelsets and couplers are not drawn (engine
## visibility range): a 0.9 m wheel is ~3 px at 1080p; bogie frames remain.
const FAR_PARTS_RANGE := 300.0
## Set each frame by main: far from the camera, skip bogie steering and wheel
## spin. Bodies still follow the track exactly.
var distant := false
## Only an in-process A/B benchmark turns this off.
static var far_detail_enabled := true

func cycle_headlights() -> String:
	headlight_mode=(headlight_mode+1)%3
	apply_headlights()
	return ["OFF","DIM","BRIGHT"][headlight_mode]

func apply_headlights() -> void:
	for pair in lamps:
		for lamp in pair:preload("res://game/train_night_lights.gd").set_mode(lamp,headlight_mode)
var passenger_coach := 0
var passenger_bay := 0
var passenger_seat := false
var passenger_head_out := false
var passenger_seat_index := -1
var walk_car := -1
var walk_eye := Vector3.ZERO
var passenger_on := false
var cab_on := false
var cab_position := 0
var _last_odometer := 0.0
var _wheel_angles: Array[float] = []
var _interior_light: Node3D
var _interior_fixtures: Array[OmniLight3D] = []
var _window_fills: Array[SpotLight3D] = []   # daylight through a cab windscreen
var _cab_bounce: Array[OmniLight3D] = []      # that daylight bounced off desk and floor
var _lit_car := -1
var _equipment_cab := 0
var _build_parent: Node3D
var _build_catalog: Dictionary = {}


func build(t: Train, g: TrackGraph, parent: Node3D, _world_view) -> void:
	begin_build(t,g,parent)
	while not build_next_car():pass
	finish_build()

var build_profile:={}
## The material step of assembling a coach.
static func apply_materials(model: Node3D,model_name: String,spec: Dictionary) -> void:
	if model_name != "wap7" and spec.get("detailed_materials",false):
		preload("res://game/authored_vehicle_materials.gd").apply(model,model_name,not spec.passengers.is_empty())
	else:
		preload("res://game/fleet_surface.gd").apply(model, model_name.begins_with("vb_") or Stock.gj94(model_name))

## The same step on a throwaway copy, run on a worker thread ahead of assembly
## (train_build_queue.gd). It leaves the model's materials and compiled shaders
## in their caches, so the first coach of a type no longer stalls a frame: the
## WAP-7 took about two seconds on the main thread, an LHB coach half a second.
## The door and gangway cut-outs go with it (passenger_portals.gd keeps their shader
## variants and materials by model): the first coach of a type spent 25-50 ms on them,
## and up to 0.8 s when the renderer was busy.
static func prepare_materials(scene: PackedScene,model_name: String,spec: Dictionary) -> void:
	var model: Node3D=scene.instantiate()
	apply_materials(model,model_name,spec)
	if Stock.gj94(model_name): preload("res://game/stone_guards.gd").apply(model)
	preload("res://game/passenger_portals.gd").new(model,model_name,spec,[])
	model.free()

func begin_build(t: Train,g: TrackGraph,parent: Node3D) -> void:
	_build_parent=parent
	train = t
	graph = g
	choice = t.stock_kind.trim_prefix("ported:")
	formation = Stock.formation(choice, t.rake_profile)
	_build_catalog=JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))

func build_next_car() -> bool:
	if cars.size()>=formation.size():return true
	var entry: Dictionary=formation[cars.size()]
	var catalog:=_build_catalog
	var parent:=_build_parent
	var t:=train
	var spec: Dictionary = catalog[entry.model]
	specs.append(spec)
	var car := Node3D.new()
	car.name = "%s_%s_%d" % [t.id, entry.model, cars.size()]
	parent.add_child(car)
	cars.append(car)
	var _t0:=Time.get_ticks_usec()
	var model: Node3D = (load("res://assets/models/ported/%s.glb" % entry.model) as PackedScene).instantiate()
	var _t1:=Time.get_ticks_usec()
	car.add_child(model)
	var _t2:=Time.get_ticks_usec()
	apply_materials(model,entry.model,spec)
	if Stock.gj94(entry.model): preload("res://game/stone_guards.gd").apply(model)
	var _t3:=Time.get_ticks_usec()
	models.append(model)
	passenger_portals.append(preload("res://game/passenger_portals.gd").new(model,entry.model,spec,preload("res://game/gangway_connection.gd").connected_ends(formation,cars.size()-1)))
	preload("res://game/coach_ends.gd").dress(model,entry.model,formation,cars.size()-1)
	preload("res://game/coach_route_boards.gd").dress(model,entry.model,t)
	var _t4:=Time.get_ticks_usec()
	var car_bogies := []
	for pivot in spec.bogies:
		car_bogies.append(model.find_child(pivot.node, true, false))
	bogies.append(car_bogies)
	var car_axles := []
	for pivot in spec.axles:
		car_axles.append(model.find_child(pivot.node, true, false))
	axles.append(car_axles)
	_wheel_angles.append(0.0)
	var car_pantos := []
	for mechanism in spec.pantographs:
		var pivots := []
		for node_name in mechanism.nodes:
			pivots.append(model.find_child(node_name, true, false))
		car_pantos.append(pivots)
	pantographs.append(car_pantos)
	var car_glass := []
	var car_interiors := []
	var car_shadows := []
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		# Most stock isolates its interior. ICF shell/roof batches also carry
		# the inner lining; LHB/VB body batches also hold the floor. Keep lamps
		# off bogies and exterior locomotive paint.
		var part_name:=str(mesh.name)
		var shared_lining: bool=(entry.model.begins_with("icf_") and ("SHELL_SIDE" in part_name or "ROOF_ASSEMBLY" in part_name or "END_" in part_name)) or ((entry.model.begins_with("lhb_") or entry.model.begins_with("vb_") or Stock.gj94(entry.model)) and "BODY" in part_name)
		if "INTERIOR" in part_name or "door" in part_name.to_lower() or shared_lining:
			mesh.layers |= 2
		if entry.model=="wap7" and part_name.begins_with("Visual_CAB_") and "INTERIOR" in part_name:
			mesh.material_overlay=cab_wear(mesh,car)
		car_shadows.append({node=mesh,mode=mesh.cast_shadow})
		if far_part(mesh):
			mesh.visibility_range_end = FAR_PARTS_RANGE
			mesh.visibility_range_end_margin = 10.0
		# Engine-generated mesh LODs handle distant views. Interior-only groups
		# disappear beyond 100 m, keeping full detail for onboard cameras.
		if "INTERIOR" in str(mesh.name) and not str(mesh.name).begins_with("Shadow_"):
			car_interiors.append(mesh)
			mesh.visibility_range_end = 100.0
			mesh.visibility_range_end_margin = 15.0
		for surface in mesh.mesh.get_surface_count():
			var material: Material = mesh.get_active_material(surface)
			if material is ShaderMaterial and material.get_meta("optical_glass",false):
				var role := material.resource_name.to_lower()
				if (entry.model != "wap7" and spec.get("detailed_materials",false)) or "laminated_cab_glass" in role or "windscreen" in role:
					car_glass.append({node=mesh,surface=surface,clear=clear_glass(material),exterior=material})
			if material is StandardMaterial3D and material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				car_glass.append({node = mesh, surface = surface, clear = clear_glass(material), exterior = material})
	var _t5:=Time.get_ticks_usec()
	glass.append(car_glass)
	interior_meshes.append(car_interiors)
	interior_visible.append(true)
	shadow_parts.append(car_shadows)
	shadow_detail.append(true)
	if _shadow_box==null:_shadow_box=BoxMesh.new();_shadow_box.size=Vector3.ONE
	var proxy:=MeshInstance3D.new();proxy.name="DistantShadowHull";proxy.mesh=_shadow_box
	proxy.scale=Vector3(3.05,2.9,entry.pitch-1.4);proxy.position=Vector3(0,2.7,0)
	proxy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	proxy.visible=false;proxy.visibility_range_end=400.0
	car.add_child(proxy);shadow_proxies.append(proxy)
	var _t6:=Time.get_ticks_usec()
	var NightLights:=preload("res://game/train_night_lights.gd")
	var front: SpotLight3D=NightLights.headlight(car,-entry.pitch*.5+.30,false)
	var rear: SpotLight3D=NightLights.headlight(car,entry.pitch*.5-.30,true)
	front.visible=false;rear.visible=false
	lamps.append([front, rear])
	tail_lamps.append([NightLights.tail_lamp(car,-entry.pitch*.5+.1,false),NightLights.tail_lamp(car,entry.pitch*.5-.1,true)])
	if not spec.passengers.is_empty():NightLights.window_spill(car,entry.pitch)
	# Where this coach's assembly went, for the loading profile (train_build_queue.gd).
	build_profile={instantiate_ms=(_t1-_t0)*.001,enter_tree_ms=(_t2-_t1)*.001,materials_ms=(_t3-_t2)*.001,portals_ms=(_t4-_t3)*.001,parts_ms=(Time.get_ticks_usec()-_t4)*.001,
		meshes_ms=(_t5-_t4)*.001,proxy_ms=(_t6-_t5)*.001,lights_ms=(Time.get_ticks_usec()-_t6)*.001}
	return cars.size()==formation.size()

func finish_build() -> void:
	assert(cars.size()==formation.size())
	ride=preload("res://game/vehicle_ride.gd").new(self)
	_interior_setup(_build_parent)
	gangways=preload("res://game/gangway_view.gd").new(self,_build_parent)
	# The first vehicle with seats: behind the locomotive (and its power car).
	passenger_coach=0
	for i in formation.size():
		if not _build_catalog.get(formation[i].model,{}).get("passengers",[]).is_empty():
			passenger_coach=i;break
	_build_parent=null;_build_catalog={}
	update()


## The see-through copy of a glass material, shown from inside the vehicle. One copy
## for each material, shared by every vehicle that carries it: it is only ever swapped
## in, never changed. (A copy for each pane of each coach cost about 100 ms a coach:
## copying a material asks the renderer for its shader's parameters, and with the
## renderer on its own thread every question waits for it.)
static var _clear_glass := {}
static func clear_glass(material: Material) -> Material:
	var found: Material = _clear_glass.get(material)
	if found != null: return found
	var clear: Material = material.duplicate()
	if clear is ShaderMaterial: (clear as ShaderMaterial).set_shader_parameter("onboard_glass",true)
	elif clear is StandardMaterial3D: (clear as StandardMaterial3D).albedo_color.a = 0
	_clear_glass[material] = clear
	return clear

## Wheelsets, axle-driven alternators and couplers (incl. their shadow-only
## copies): small rotating/underframe parts that vanish into a few pixels.
static func far_part(mesh: MeshInstance3D) -> bool:
	var node: Node = mesh
	for i in 3:
		if node == null: break
		var label := str(node.name).to_upper()
		if "AXLE" in label or "COUPLING" in label or "SCREW_" in label or "ALTERNATOR" in label: return true
		node = node.get_parent()
	return false


## Grime/scuff pass over a locomotive cab interior (game/shaders/cab_wear.gdshader),
## expressed in car space so floor height and wall runs line up with the cab.
static func cab_wear(mesh: MeshInstance3D,car: Node3D) -> ShaderMaterial:
	var to_car:=mesh.transform
	var node: Node=mesh.get_parent()
	while node!=null and node!=car:
		if node is Node3D:to_car=(node as Node3D).transform*to_car
		node=node.get_parent()
	var wear:=ShaderMaterial.new()
	wear.shader=preload("res://game/shaders/cab_wear.gdshader")
	wear.set_shader_parameter("to_car",Projection(to_car))
	return wear

func _interior_setup(parent: Node3D) -> void:
	_interior_light = Node3D.new()
	_interior_light.name = "InteriorFixtures"
	_interior_light.visible = false
	parent.add_child(_interior_light)
	# One bounded rig follows the occupied carriage. Sources stay at ceiling
	# fittings, rather than acting as a torch attached to the camera.
	for i in 4:
		var fixture:=OmniLight3D.new()
		fixture.name="CeilingLight%d"%i
		fixture.light_color=Color("f4f0e6")
		# Approximate a broad fluorescent diffuser, not a point-bulb glint.
		fixture.light_specular=0.0   # glossy partition glass mirrored the soft source as a large oval
		fixture.light_volumetric_fog_energy=0.0  # no haze inside the coach
		# The two middle fittings cast soft shadows (passengers, seat backs,
		# luggage racks); the end ones stay cheap fill. Without any, the saloon
		# read as flat, evenly painted surfaces.
		fixture.shadow_enabled=i in [1,2]
		fixture.light_size=0.0   # soft-light sampling shimmered; blur instead
		fixture.shadow_blur=1.6
		fixture.shadow_bias=.03;fixture.shadow_normal_bias=1.2
		fixture.omni_attenuation=1.0
		fixture.light_cull_mask=2
		_interior_light.add_child(fixture)
		_interior_fixtures.append(fixture)
	# A locomotive cab is lit by day mostly through its big windscreen. One
	# sky-coloured spot per cab end stands in for that daylight; without it the
	# cab ceiling and walls rendered black around a bright windscreen.
	for i in 2:
		var fill:=SpotLight3D.new()
		fill.name="WindscreenDaylight%d"%i
		fill.light_color=Color(.86,.91,1.0)
		fill.light_specular=0.0
		fill.light_volumetric_fog_energy=0.0
		fill.shadow_enabled=false
		fill.spot_range=4.2;fill.spot_angle=72.0;fill.spot_attenuation=.7
		fill.light_cull_mask=2
		fill.visible=false
		_interior_light.add_child(fill)
		_window_fills.append(fill)
		var bounce:=OmniLight3D.new()
		bounce.name="CabDaylightBounce%d"%i
		bounce.light_color=Color(.96,.94,.9)
		bounce.light_specular=0.0;bounce.light_volumetric_fog_energy=0.0
		bounce.shadow_enabled=false;bounce.omni_range=2.6;bounce.omni_attenuation=.8
		bounce.light_cull_mask=2;bounce.visible=false
		_interior_light.add_child(bounce)
		_cab_bounce.append(bounce)

func update_interior_lighting() -> void:
	if _interior_light==null:return
	var active:=walk_car if walk_car>=0 else (passenger_coach if passenger_on else (cars.size()-1 if train.cab_end==2 else 0))
	if active==_lit_car:return
	_lit_car=active
	_interior_light.reparent(cars[active],false)
	_interior_light.transform=Transform3D.IDENTITY
	var key: String=formation[active].model
	for i in _interior_fixtures.size():
		var fixture:=_interior_fixtures[i]
		if key in Stock.LOCOMOTIVES:
			# Cab lamps just below their diffusers (cab ceiling 3.6 m); the two
			# machine-room fittings never cast shadows.
			fixture.position=Vector3(0,3.28 if i in [0,3] else 3.55,[-8.3,-5.0,5.0,8.3][i])
			fixture.omni_range=3.4 if i in [0,3] else 3.8;fixture.light_energy=.85 if i in [0,3] else .50
			fixture.shadow_enabled=i in [0,3];fixture.light_size=0.0
		else:
			fixture.shadow_enabled=i in [1,2];fixture.light_size=0.0
			# Just below the diffuser housings: a source inside them shadowed the saloon.
			fixture.position=Vector3(0,(3.15 if key.begins_with("icf_") else 3.42)-.28,[-8.1,-2.7,2.7,8.1][i])
			fixture.omni_range=6.6;fixture.light_energy=.95
		fixture.set_meta("base_energy",fixture.light_energy)
	for i in _window_fills.size():
		var fill:=_window_fills[i]
		fill.visible=key in Stock.LOCOMOTIVES
		# Just inside each windscreen, shining back into the cab and slightly down.
		var end:=-1.0 if i==0 else 1.0
		fill.position=Vector3(0,2.85,end*9.2)
		fill.rotation=Vector3(deg_to_rad(-18),0.0 if end>0 else PI,0)
		# Bounce source just above the desk, lighting ceiling and upper walls.
		_cab_bounce[i].visible=key in Stock.LOCOMOTIVES
		_cab_bounce[i].position=Vector3(0,2.35,end*8.55)
	tune_interior_lighting()

## Daylight through the windows dominates by day; the tube lights take over at
## dusk. Called every update while an interior is shown.
func tune_interior_lighting() -> void:
	var night: float=preload("res://game/train_night_lights.gd")._night
	var cab: bool=not _window_fills.is_empty() and _window_fills[0].visible
	for fixture in _interior_fixtures:
		# Cab lamps are barely used by day; saloon tubes stay on but faint.
		fixture.light_energy=float(fixture.get_meta("base_energy",.95))*(lerpf(.15,1.0,night) if cab else lerpf(.4,1.15,night))
	for fill in _window_fills:
		fill.light_energy=2.0*(1.0-night)
	for bounce in _cab_bounce:
		bounce.light_energy=.9*(1.0-night)


## The lit headlight's beam is shaped by a projector that needs the lamp's
## shadow, which ends 140 m from the camera; beyond, the lamp is a plain cone.
## One distance a frame per train.
func _lamps_near() -> void:
	if lamps.is_empty():return
	var lead:=cars.size()-1 if train.cab_end==2 else 0
	for lamp: SpotLight3D in lamps[lead]:
		if not lamp.visible or not lamp.is_inside_tree():continue
		var camera:=lamp.get_viewport().get_camera_3d()
		if camera==null:continue
		var reach:=NightLightsScript.SHADOW_REACH-10.0
		preload("res://game/train_night_lights.gd").set_near(lamp,camera.global_position.distance_squared_to(lamp.global_position)<reach*reach)

const NightLightsScript := preload("res://game/train_night_lights.gd")

func _point(back: float) -> Vector3:
	var distance := clampf(back, 0.0, train.length)
	if motion != null: return motion.point(distance)
	var loc: Dictionary = train.locate_behind(graph, distance)
	return graph.position(loc.edge, loc.s)


func _center(index: int) -> float:
	return train.length - formation[index].center if train.cab_end == 2 else formation[index].center


func _direction(index: int) -> float:
	return -1.0 if bool(formation[index].reverse) != (train.cab_end == 2) else 1.0


## Section timings for the frame tracer (frame_trace.gd turns this on): microseconds, summed.
static var profiling := false
static var part_us := {}
static func _part(key: String,since: int) -> int:
	var now:=Time.get_ticks_usec()
	part_us[key]=int(part_us.get(key,0))+now-since
	return now

## Per vehicle, fixed once built: half the bogie-centre spacing, bogie pivots, wheel radius.
var _half := PackedFloat64Array()
var _bogie_at: Array = []
var _radius := PackedFloat64Array()
## This frame's distances behind the head and their track positions (reused buffers).
var _backs := PackedFloat64Array()
var _spots := PackedVector3Array()
## What placed the vehicles at the last update (update()): unchanged, nothing moves.
var _still_key: Array = []

func _fixed_parts() -> void:
	if _half.size()==cars.size(): return
	_half.resize(cars.size());_radius.resize(cars.size());_bogie_at.clear()
	for i in cars.size():
		_half[i]=float(Stock.geometry(formation[i].model).bogie)
		_radius[i]=float(specs[i].axles[0].radius) if not specs[i].axles.is_empty() else 1.0
		var at:=[]
		for pivot in specs[i].bogies:at.append(_v(pivot.position))
		_bogie_at.append(at)

## Track positions for `_backs`, into `_spots`: one walk of the route for the whole rake.
func _positions() -> void:
	if motion!=null and motion.has_method("points_into"):
		motion.points_into(_backs,_spots)
		return
	_spots.resize(_backs.size())
	for k in _backs.size():_spots[k]=_point(_backs[k])

func update() -> void:
	var _p:=Time.get_ticks_usec() if profiling else 0
	if profiling:part_us.n_trains=int(part_us.get("n_trains",0))+1000
	var equipment_changed:=_equipment_cab!=train.cab_end
	var distance: float = motion.odometer() if motion != null else train.odometer
	var travelled := distance - _last_odometer
	_last_odometer = distance
	# Nothing that places a vehicle has changed since the last update (a train at a stand,
	# settled on its springs): every pose would come out the same, so none is worked out.
	var key:=[distance,train.head_s,train.cab_end,distant,ride_shown,ride.version if ride!=null else -1]
	if motion!=null:key.append_array([motion.coordinate_origin,motion.get("version")])
	else:key.append(train.path.hash())
	if key==_still_key and not equipment_changed:
		if profiling:_p=_part("view_still",_p)
		_lamps_near()
		if cab_on or passenger_on or walk_car>=0:update_interior_lighting();tune_interior_lighting()
		return
	var moved:=0
	_fixed_parts()
	var skip_parts:=distant and not equipment_changed
	var length:=train.length
	# First every distance this frame needs (car bogie centres, each bogie's ends and
	# centre), then their positions in one walk, then the poses: as _point() each.
	_backs.resize(0)
	for i in cars.size():
		var back := _center(i)
		_backs.append(clampf(back-_half[i],0.0,length));_backs.append(clampf(back+_half[i],0.0,length))
		if skip_parts: continue
		var sign_dir := _direction(i)
		for position: Vector3 in _bogie_at[i]:
			var bogie_back := back + sign_dir * position.z
			_backs.append(clampf(bogie_back-1.0,0.0,length));_backs.append(clampf(bogie_back+1.0,0.0,length));_backs.append(clampf(bogie_back,0.0,length))
	_positions()
	if profiling:_p=_part("view_track",_p)
	var k:=0
	for i in cars.size():
		var sign_dir := _direction(i)
		var front := _spots[k]
		var rear := _spots[k+1]
		k+=2
		var bogie_count: int=0 if skip_parts else _bogie_at[i].size()
		if front.distance_squared_to(rear) < .0001:
			k+=3*bogie_count;continue
		var pose:=Transform3D(Basis.looking_at((front - rear) * sign_dir, Vector3.UP), (front + rear) * .5 + Vector3.UP * RAIL_TOP)
		if ride!=null and ride_shown:pose*=ride.offset(i)
		if cars[i].global_transform!=pose:
			cars[i].global_transform=pose
			moved+=1
		if skip_parts: continue
		for j in bogie_count:
			var position: Vector3 = _bogie_at[i][j]
			var a := _spots[k]
			var b := _spots[k+1]
			var centre := _spots[k+2]
			k+=3
			if a.distance_squared_to(b) > .0001:
				var bogie_pose:=Transform3D(Basis.looking_at((a - b) * sign_dir, Vector3.UP), centre + Vector3.UP * (RAIL_TOP + position.y))
				if bogies[i][j].global_transform!=bogie_pose:bogies[i][j].global_transform=bogie_pose
		_wheel_angles[i] -= travelled * sign_dir / _radius[i]
		if travelled!=0:
			for axle in axles[i]:axle.rotation.x=_wheel_angles[i]
		if equipment_changed:
			_update_pantographs(i)
			var leading := i == (cars.size() - 1 if train.cab_end == 2 else 0)
			lamps[i][0].visible = leading and sign_dir > 0
			lamps[i][1].visible = leading and sign_dir < 0
			var trailing := i == (0 if train.cab_end == 2 else cars.size() - 1)
			tail_lamps[i][0].visible = trailing and sign_dir < 0
			tail_lamps[i][1].visible = trailing and sign_dir > 0
	_equipment_cab=train.cab_end
	_still_key=key
	if profiling:
		# A count, not a time: vehicles moved this frame (the tracer shows "n_moved 23.00").
		part_us.n_moved=int(part_us.get("n_moved",0))+moved*1000
		_p=_part("view_cars",_p)
	_lamps_near()
	if profiling:_p=_part("view_lamps",_p)
	if gangways!=null:gangways.update()
	if profiling:_p=_part("view_gangways",_p)
	if cab_on or passenger_on or walk_car>=0:update_interior_lighting();tune_interior_lighting()
	if profiling:_p=_part("view_interior",_p)


func _update_pantographs(index: int) -> void:
	for j in pantographs[index].size():
		var mechanism: Dictionary = specs[index].pantographs[j]
		if mechanism.has("rotations"):
			# Solved poses from the converter (raised to the wire / housed).
			# Each locomotive raises the pantograph trailing in the direction
			# of travel, so both push-pull WAP-5s run on their rear one.
			var up: bool = bool(mechanism.rear) == (_direction(index) > 0)
			var pose: Array = mechanism.rotations[0 if up else 1]
			for k in 3:pantographs[index][j][k].rotation.x = float(pose[k])
			continue
		var raised := true
		if pantographs[index].size() == 2:
			raised = ("REAR" in mechanism.nodes[0]) == (train.cab_end == 1)
		elif choice == "wag12":
			raised = index == (1 if train.cab_end == 1 else 0)
		var angle: float = asin((CONTACT_HEIGHT - mechanism.base) / mechanism.arms) if raised else mechanism.lower_angle
		for k in 3:
			# Source Y axis maps to Godot -X. The centre joint counter-rotates.
			pantographs[index][j][k].rotation.x = -mechanism.sign * angle * (-2.0 if k == 1 else 1.0)


func cab_transform() -> Transform3D:
	var i := cars.size() - 1 if train.cab_end == 2 else 0
	var eyes: Array = specs[i].eyes
	var opposite := cars.size() == 1 and train.cab_end == 2
	var eye := _v(eyes[1 if opposite else 0].position)
	var look := Vector3(0, -.06, 1 if opposite else -1)
	if formation[i].model=="wap7" and specs[i].get("detailed_materials", false):
		# Driver and assistant sit 1.4 m behind the windscreen (was 1.7 m: the screen was a
		# narrow band above the desk and signals were hard to see).
		var positions := [Vector3(-.78,3.10,-8.25),Vector3(.90,3.10,-8.25),Vector3(0,3.13,-7.47),Vector3(0,3.0,-6.6)]
		eye = positions[cab_position]
		if opposite: eye = Vector3(-eye.x,eye.y,-eye.z)
		if cab_position == 3: look.z *= -1.0
	var transform := cars[i].global_transform
	return Transform3D(Basis.looking_at(transform.basis * look, transform.basis.y), transform * eye)


func head_out_transform(side: int) -> Transform3D:
	if passenger_head_out:
		var car: Node3D=cars[passenger_coach]
		var eye: Vector3=car.to_local(passenger_transform().origin)
		var direction: float=-1.0 if formation[passenger_coach].reverse else 1.0
		if train.cab_end==2:direction*=-1
		eye.x=side*1.90*direction
		var forward: Vector3=car.global_basis*Vector3(0,-.025,-direction)
		return Transform3D(Basis.looking_at(forward,car.global_basis.y),car.to_global(eye))
	var i := cars.size() - 1 if train.cab_end == 2 else 0
	var opposite := cars.size() == 1 and train.cab_end == 2
	var eye := _v(specs[i].eyes[1 if opposite else 0].position)
	if formation[i].model=="wap7" and specs[i].get("detailed_materials", false):
		eye = Vector3(0, 3.05, 7.8 if opposite else -7.8)
	eye.x = side * 1.90 * (-1.0 if opposite else 1.0)
	var transform := cars[i].global_transform
	var forward := transform.basis * Vector3(0, -.025, 1 if opposite else -1)
	return Transform3D(Basis.looking_at(forward, transform.basis.y), transform * eye)


func cycle_cab_position() -> String:
	var i := cars.size()-1 if train.cab_end==2 else 0
	if formation[i].model!="wap7" or not specs[i].get("detailed_materials", false): return ""
	cab_position = (cab_position+1)%4
	return ["WAP-7 driver seat", "WAP-7 assistant seat", "WAP-7 cab overview", "WAP-7 machinery aisle"][cab_position]


func set_cab_view(on: bool) -> void:
	cab_on = on
	_apply_glass()


func set_passenger_view(on: bool) -> void:
	passenger_on = on
	_apply_glass()


func _apply_glass() -> void:
	var active := walk_car if walk_car>=0 else (passenger_coach if passenger_on else (cars.size() - 1 if train.cab_end == 2 else 0))
	for i in glass.size():
		for pane in glass[i]:
			pane.node.set_surface_override_material(pane.surface, pane.clear if i == active and (cab_on or passenger_on or walk_car>=0) else pane.exterior)
	_interior_light.visible = cab_on or passenger_on or walk_car>=0
	if _interior_light.visible:update_interior_lighting()


func passenger_coaches() -> Array:
	var result := []
	for i in cars.size():
		if not specs[i].passengers.is_empty(): result.append(i)
	if train.cab_end == 2: result.reverse()
	return result


func change_passenger_coach(delta: int) -> void:
	passenger_coach = posmod(passenger_coach + delta, cars.size())
	while specs[passenger_coach].passengers.is_empty():
		passenger_coach = posmod(passenger_coach + delta, cars.size())
	passenger_bay = 0
	passenger_seat_index = -1
	_apply_glass()


func change_passenger_bay(delta: int) -> void:
	passenger_seat_index = -1
	passenger_bay = posmod(passenger_bay + delta, 9)


func passenger_transform() -> Transform3D:
	var model: String = formation[passenger_coach].model
	var aisle := 0.0
	if specs[passenger_coach].has("aisle"): aisle = float(specs[passenger_coach].aisle)
	elif model.ends_with("_1a"): aisle = -1.05
	elif model.right(2) in ["2a", "3a", "sl"]: aisle = -.60
	var eye := Vector3(aisle, 2.65, 6.5 - passenger_bay * 1.6)
	var look := Vector3(0, -.02, -1)
	if passenger_seat:
		var seats: Array = specs[passenger_coach].passengers
		var seat: Dictionary = seats[clampi(passenger_seat_index,0,seats.size()-1) if passenger_seat_index>=0 else mini(passenger_bay*maxi(1,seats.size()/9),seats.size()-1)]
		eye = _v(seat.position) + Vector3.UP * 1.12
		look = _v(seat.forward) + Vector3.DOWN * .04
	var transform := cars[passenger_coach].global_transform
	return Transform3D(Basis.looking_at(transform.basis * look, transform.basis.y), transform * eye)


func passenger_name() -> String:
	return "%s · CAR %d · %s %d" % [str(formation[passenger_coach].model).to_upper().replace("_", " "), passenger_coach + 1, "SEAT" if passenger_seat else "AISLE", passenger_seat_index+1 if passenger_seat and passenger_seat_index>=0 else passenger_bay+1]


func interior_audio_position() -> Vector2:
	if walk_car>=0: return Vector2(_center(walk_car)+_direction(walk_car)*walk_eye.z,maxf(.8,walk_eye.y-.5))
	var i := passenger_coach if passenger_on else (cars.size() - 1 if train.cab_end == 2 else 0)
	var camera := passenger_transform() if passenger_on else cab_transform()
	var eye := cars[i].to_local(camera.origin)
	return Vector2(_center(i) + _direction(i) * eye.z, maxf(.8, eye.y - .5))


func passenger_audio_position() -> Vector2:
	return interior_audio_position()


func head_position() -> Vector3:
	return _point(0)


func overview_position() -> Vector3:
	return _point(train.length * .5)


func sound_axles() -> Array:
	return Stock.sound_axles(choice, train.cab_end == 2, train.rake_profile)


func _v(value: Array) -> Vector3:
	return Vector3(value[0], value[1], value[2])
