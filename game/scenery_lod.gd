extends RefCounted
## One placement partition and one conservative AABB for every representation.
## Godot measures visibility ranges from the AABB centre, not the node origin.
const Cells:=preload("res://game/spatial_batches.gd")

static func groups(placements: Array,parts: Array,cell_size: float=64.0) -> Array:
	if parts.is_empty():return []
	var model_bounds:=AABB()
	var first:=true
	for part in parts:
		var box: AABB=part.mesh.get_aabb()
		if part.get("impostor",false):
			# The shader rotates the quad toward the eye. Its unrotated, planar
			# AABB cannot describe its silhouette from every camera direction.
			var radius: float=part.mesh.size.x*.5
			box=AABB(Vector3(-radius,box.position.y,-radius),Vector3(radius*2,box.size.y,radius*2))
		box=part.transform*box
		model_bounds=box if first else model_bounds.merge(box)
		first=false
	var result:=[]
	for group in Cells.split(placements,cell_size).values():
		first=true
		var bounds:=AABB()
		for pose: Transform3D in group.transforms:
			var box: AABB=pose*model_bounds
			bounds=box if first else bounds.merge(box)
			first=false
		group.bounds=bounds.grow(.25) # Covers .13 m foliage wind and scaled instances.
		# How far a placement stands from the point Godot measures the batch from.
		var centre:=bounds.get_center()
		var reach:=0.0
		for pose: Transform3D in group.transforms:
			reach=maxf(reach,Vector2(pose.origin.x-centre.x,pose.origin.z-centre.z).length())
		group.reach=reach
		result.append(group)
	return result

static func instance(group: Dictionary,part: Dictionary) -> MultiMeshInstance3D:
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_custom_data=true
	mm.mesh=part.mesh;mm.instance_count=group.transforms.size()
	for i in group.transforms.size():
		var pose: Transform3D=group.transforms[i]
		mm.set_instance_transform(i,pose*part.transform)
		var p: Vector3=group.origin+pose.origin
		var seed:=float(posmod(roundi(p.x*17+p.z*31),127))/126.0
		mm.set_instance_custom_data(i,Color(seed,.5,.5,1))
	# Explicit static bounds avoid repeated instance-bound scans and keep all
	# LOD/density variants at exactly the same distance from the observer.
	mm.custom_aabb=group.bounds
	var node:=MultiMeshInstance3D.new()
	node.multimesh=mm;node.position=group.origin
	node.custom_aabb=group.bounds
	return node

## Hand-over between a model and its billboard (docs/detail-hand-over.md).
## Godot's own visibility-range fade moves a fading object into the
## transparent pass, where nothing writes depth: the trees of a batch in its
## fade band drew over each other in batch order and flickered, and the
## billboard shader's ALPHA replaced the fade altogether. So nothing here
## fades through the engine. Model levels switch outright; the billboard
## appears over the model tree by tree, dithered in its own shader, in the
## opaque pass.
const HYSTERESIS := 2.0      # a level changes this far beyond its distance, so it never chatters
const HAND_OVER_BAND := 12.0 # metres over which one tree's billboard dithers in

const NEAR_ENOUGH := 110.0   # no tree turns into a billboard nearer than this (or than its kind's own range)

## Where a batch's last model level ends, for a kind whose model nominally ends
## at `nominal`. A batch goes all at once and its nearest tree is `reach`
## nearer than its centre, so a short-range kind (bananas at 85 m) would show
## billboards from 40 m. Those batches stay longer, until their nearest tree is
## at the kind's own range; long-range kinds (lineside trees, 190 m) keep their
## range, and their trees turn at about 150-175 m.
static func model_end(group: Dictionary,nominal: float) -> float:
	return maxf(nominal,minf(nominal,NEAR_ENOUGH)+HYSTERESIS+float(group.get("reach",45.0)))

## A model level between two distances from the eye.
static func level(node: GeometryInstance3D,begin: float,end: float) -> void:
	node.visibility_range_begin=begin;node.visibility_range_end=end
	node.visibility_range_begin_margin=HYSTERESIS if begin>0.0 else 0.0
	node.visibility_range_end_margin=HYSTERESIS
	node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED

## The billboard that takes over from a model batch that ends at `model_end`.
static func billboard(node: GeometryInstance3D,group: Dictionary,model_end: float,far: float) -> void:
	node.set_meta("hand_over",{reach=float(group.get("reach",45.0)),model_end=model_end})
	node.visibility_range_end=far;node.visibility_range_end_margin=0.0
	node.visibility_range_begin_margin=0.0
	node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	hand_over(node,model_end,HYSTERESIS)

## Sets where each tree's billboard appears. The model batch is measured from
## its centre and goes all at once; a tree in it stands up to `reach` nearer
## or farther. Every billboard is whole before the batch can go, and stays
## drawn in front of the model until the batch is certainly gone.
static func hand_over(node: GeometryInstance3D,model_end: float,margin: float) -> void:
	var reach: float=node.get_meta("hand_over").reach
	var whole:=maxf(model_end-margin-reach,0.0)
	var appear:=maxf(whole-HAND_OVER_BAND,0.0)
	node.visibility_range_begin=maxf(appear-reach,0.0)
	node.set_instance_shader_parameter("hand_over",Vector3(appear,whole,model_end+margin+reach))
