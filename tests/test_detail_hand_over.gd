extends RefCounted
## Model-to-billboard hand-over (game/scenery_lod.gd, docs/detail-hand-over.md).
const Lod:=preload("res://game/scenery_lod.gd")
const Options:=preload("res://game/graphics_options.gd")

func _group() -> Dictionary:
	var part:={mesh=BoxMesh.new(),transform=Transform3D.IDENTITY}
	var groups: Array=Lod.groups([Transform3D(Basis.IDENTITY,Vector3(2,0,2)),Transform3D(Basis.IDENTITY,Vector3(62,0,2))],[part])
	return groups[0] if groups.size()==1 else {}

func test_a_batch_knows_how_far_its_trees_stand_from_its_centre():
	var group:=_group()
	return not group.is_empty() and is_equal_approx(group.reach,30.0)

func test_model_levels_never_fade_through_the_engine():
	var node:=MeshInstance3D.new()
	Lod.level(node,45,95)
	var ok: bool=node.visibility_range_fade_mode==GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	ok=ok and node.visibility_range_begin==45 and node.visibility_range_end==95
	ok=ok and node.visibility_range_begin_margin==Lod.HYSTERESIS and node.visibility_range_end_margin==Lod.HYSTERESIS
	node.free();return ok

func test_every_billboard_is_whole_before_the_model_batch_can_go():
	var group:=_group()
	var node:=MeshInstance3D.new()
	Lod.billboard(node,group,190,2700)
	var set: Vector3=node.get_instance_shader_parameter("hand_over")
	# The batch may go once its centre is 188 m off; its nearest tree is then 158 m off.
	var ok: bool=node.visibility_range_fade_mode==GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	ok=ok and is_equal_approx(set.y,190-Lod.HYSTERESIS-30) and is_equal_approx(set.x,set.y-Lod.HAND_OVER_BAND)
	# The billboard stays in front of the model until the farthest tree's batch is certainly gone.
	ok=ok and is_equal_approx(set.z,190+Lod.HYSTERESIS+30)
	# The batch of billboards is drawn from where its nearest tree can start to appear.
	ok=ok and is_equal_approx(node.visibility_range_begin,set.x-30) and node.visibility_range_end==2700
	node.free();return ok

func test_a_short_range_leaves_the_billboard_whole_from_the_eye():
	var group:=_group()
	var node:=MeshInstance3D.new()
	Lod.billboard(node,group,20,2700)
	var set: Vector3=node.get_instance_shader_parameter("hand_over")
	var ok: bool=set.x==0.0 and set.y==0.0 and node.visibility_range_begin==0.0
	node.free();return ok

func test_the_vegetation_distance_setting_moves_the_hand_over_with_the_model():
	var group:=_group()
	var model:=MeshInstance3D.new();model.set_meta("scenery_kind","tf3_KL_LS_Jackfruit_Tree_LOD2")
	var image:=MeshInstance3D.new();image.set_meta("scenery_kind","tf3_KL_LS_Jackfruit_Tree");image.set_meta("impostor",true)
	Lod.level(model,95,190);Lod.billboard(image,group,190,2700)
	var settings:=Options.new();settings.preset("High");settings.set_option("vegetation_distance",0.5)
	settings.apply_tree(model);settings.apply_tree(image)
	var set: Vector3=image.get_instance_shader_parameter("hand_over")
	var ok: bool=model.visibility_range_end==95 and model.visibility_range_end_margin==1
	ok=ok and is_equal_approx(set.y,95-1-30) and is_equal_approx(set.z,95+1+30) and image.visibility_range_end==2700
	settings.set_option("vegetation_distance",1.0)
	settings.apply_tree(model);settings.apply_tree(image)
	set=image.get_instance_shader_parameter("hand_over")
	ok=ok and model.visibility_range_end==190 and is_equal_approx(set.y,190-2-30)
	model.free();image.free();return ok

func test_a_short_range_kind_keeps_its_models_until_its_nearest_tree_is_at_that_range():
	var group:=_group()
	var far: float=Lod.model_end(group,190)
	var near: float=Lod.model_end(group,85)
	var node:=MeshInstance3D.new()
	Lod.billboard(node,group,near,420)
	var set: Vector3=node.get_instance_shader_parameter("hand_over")
	var ok: bool=far==190 and is_equal_approx(near,85+Lod.HYSTERESIS+30) and is_equal_approx(set.y,85)
	node.free();return ok
