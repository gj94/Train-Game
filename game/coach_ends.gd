extends RefCounted
## The ends of a rake. A gangway with no coach beyond it is shut by its end door
## (ICF coaches have their own; LHB and gj94 shells are given one). The last
## vehicle's rear is closed off flush with its gangway frame and carries the Indian
## Railways last-vehicle marks as photographed on running trains: a tall, narrow X
## in plain yellow paint on the closed end, and the small red LV board with white
## letters low on the right, by the buffer. Drawing only: the formation and
## everything the simulation reads are as before. Called by
## game/ported_train_view.gd for each coach it builds.
const Gangway := preload("res://game/gangway_connection.gd")
const MARK := Vector2(.86, 1.22)   # the X: width and height
const MARK_STROKE := .11
const MARK_UP := 1.22              # centre of the X above the gangway floor
const BOARD := Vector2(.34, .25)
const BOARD_AT := Vector2(.95, .2) # across to the right, and up from the floor
static var _paint := {}

## By family, in carriage metres from the middle of the car: the outer face of the
## end door (face), its half width, whether the model draws that door itself (own);
## the end wall (wall) and the front of the gangway frame (front); the frame's half
## width and height; and the colour of the end.
static func end_door(model: String) -> Dictionary:
	if model.begins_with("icf_"):
		return {face = 10.503, half = .44, own = true, wall = 10.67, front = 11.0, frame = Vector2(.6, 2.3), colour = Color("2d5a9c")}
	if model.begins_with("lhb_"):
		return {face = 11.66, half = .52, own = false, wall = 11.77, front = 11.98, frame = Vector2(.6, 2.3), colour = Color("d8dbde")}
	if model.begins_with("vb_"):return {}
	return {face = 11.2, half = .52, own = false, wall = 11.58, front = 11.75, frame = Vector2(.66, 2.35), colour = Color("44474c")}

## The model end (+1 or -1) at the tail of the formation, or 0 if this car is not last.
static func tail_end(formation: Array, index: int) -> int:
	if index != formation.size() - 1:return 0
	return -1 if formation[index].reverse else 1

## The free gangway ends of a car: [{end, tail}] with tail true on the last vehicle's rear.
static func free_ends(model: String, formation: Array, index: int) -> Array:
	var profile: Dictionary = Gangway.load_profiles().get(model, {})
	if profile.is_empty() or end_door(model).is_empty():return []
	var connected := Gangway.connected_ends(formation, index)
	var tail := tail_end(formation, index)
	var out := []
	for end in profile.gangway_ends:
		if end in connected:continue
		out.append({end = int(end), tail = int(end) == tail})
	return out

static func dress(model: Node3D, key: String, formation: Array, index: int) -> Array:
	var made := []
	var ends := free_ends(key, formation, index)
	if ends.is_empty():return made
	var profile: Dictionary = Gangway.load_profiles()[key]
	var door := end_door(key)
	for item in ends:
		# Local +z points out of the car; z is measured from the car's middle.
		var base := Node3D.new()
		base.name = "TailMarks" if item.tail else "ClosedEnd"
		model.add_child(base)
		base.position = Vector3(0, float(profile.gangway_floor), 0)
		base.rotation.y = 0.0 if item.end > 0 else PI
		if item.tail:
			_closed_end(base, door)
			_mark(base, float(door.front))
			_board(base, float(door.wall))
		elif not door.own:
			_door_panel(base, float(door.face), float(door.half))
		made.append(base)
	return made

static func _material(name: String, color: Color, rough: float, metal: float = 0.0) -> StandardMaterial3D:
	if not _paint.has(name):
		var m := StandardMaterial3D.new()
		m.albedo_color = color;m.roughness = rough;m.metallic = metal
		_paint[name] = m
	return _paint[name]

static func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material, roll: float = 0.0) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new();box.size = size
	mesh.mesh = box;mesh.position = at;mesh.rotation.z = roll
	mesh.material_override = material
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.visibility_range_end = 300
	parent.add_child(mesh)
	return mesh

## A steel end door with its window, filling the gangway opening (an end next to
## the engine).
static func _door_panel(base: Node3D, face: float, half: float) -> void:
	var steel := _material("steel", Color("7c8288"), .5, .45)
	var glass := _material("glass", Color("1d2a30"), .15, .3)
	var rubber := _material("rubber", Color("1a1a1a"), .9)
	_box(base, Vector3(half * 2.0 + .08, 2.08, .03), Vector3(0, 1.02, face - .03), rubber)
	_box(base, Vector3(half * 2.0, 2.0, .04), Vector3(0, 1.0, face - .01), steel)
	_box(base, Vector3(.46, .52, .01), Vector3(0, 1.52, face + .012), glass)

## The last vehicle's rear: the gangway is closed off flush with its frame, in the
## colour of the end, so the end reads as one closed wall.
static func _closed_end(base: Node3D, door: Dictionary) -> void:
	var paint := _material("end_" + str(door.colour.to_html()), door.colour, .55, .15)
	var depth: float = float(door.front) - float(door.wall) + .02
	var frame: Vector2 = door.frame
	_box(base, Vector3(frame.x * 2.0, frame.y, depth), Vector3(0, frame.y * .5 - .05, float(door.front) - depth * .5 + .01), paint)

## The X, in plain yellow paint on the closed end.
static func _mark(base: Node3D, front: float) -> void:
	var yellow := _material("yellow", Color("f0b81c"), .55)
	var lean := atan2(MARK.x, MARK.y)
	var length := MARK.length()
	for roll in [lean, -lean]:
		_box(base, Vector3(MARK_STROKE, length, .006), Vector3(0, MARK_UP, front + .015), yellow, roll)

## The LV board: white letters on red, low on the right of the end wall.
static func _board(base: Node3D, wall: float) -> void:
	var red := _material("board_red", Color("c8102e"), .5)
	var at := Vector3(BOARD_AT.x, BOARD_AT.y, wall + .03)
	_box(base, Vector3(BOARD.x, BOARD.y, .015), at, red)
	var label := Label3D.new()
	label.text = "LV"
	label.font_size = 112
	label.pixel_size = .0017
	label.modulate = Color("ffffff")
	label.outline_size = 0
	label.position = at + Vector3(0, 0, .009)
	label.double_sided = false
	label.shaded = true
	label.visibility_range_end = 150
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	base.add_child(label)
