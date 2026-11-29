extends Node3D
## Monsoon rain: GPU streaks in a 60 m box that follows the camera. World-space
## particles, so a moving train drives through them. Hidden inside cabs and
## coaches (a box this size would fall through the roof); head-out, platform,
## following and free cameras see it.
var game
var particles: GPUParticles3D
var intensity := 0.0

func _ready() -> void:
	particles=GPUParticles3D.new()
	particles.amount=14000
	particles.lifetime=1.6
	particles.preprocess=1.6
	particles.local_coords=false
	particles.visibility_aabb=AABB(Vector3(-40,-40,-40),Vector3(80,80,80))
	particles.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process:=ParticleProcessMaterial.new()
	process.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents=Vector3(30,1,30)
	process.direction=Vector3(.08,-1,.04)
	process.spread=2.0
	process.initial_velocity_min=11.0;process.initial_velocity_max=13.5
	process.gravity=Vector3(0,-2,0)
	particles.process_material=process
	var streak:=QuadMesh.new();streak.size=Vector2(.012,.62)
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color=Color(.78,.82,.86,.32)
	mat.billboard_mode=BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.disable_receive_shadows=true
	streak.material=mat
	particles.draw_pass_1=streak
	add_child(particles)

func set_intensity(value: float) -> void:
	intensity=value
	particles.amount_ratio=clampf(value,0,1)
	particles.emitting=value>0

func _process(_delta: float) -> void:
	if game==null or game.cam==null or intensity<=0:
		particles.visible=false;return
	# Cab, passenger seat and walking inside a carriage: under a roof. The rain
	# volume then starts 4 m out along the view (beyond the body side or the
	# windscreen) so it falls past the glass instead of through the cab.
	var inside: bool=game.cam.mode in [1,2] or (game.cam.mode==4 and not game.cam.get_meta("on_platform",false))
	particles.visible=true
	var eye: Vector3=game.cam.global_position
	if inside:
		var look: Vector3=-game.cam.global_basis.z;look.y=0
		look=look.normalized() if look.length()>.01 else Vector3.FORWARD
		particles.global_transform=Transform3D(Basis.looking_at(look,Vector3.UP),eye+look*(4.0+30.0)+Vector3.UP*16.0)
	else:
		particles.global_transform=Transform3D(Basis.IDENTITY,eye+Vector3.UP*16.0)
