extends RefCounted
## Presentation-only night lighting for rolling stock: the headlight beam and
## lens glare, and the pools of window light coaches throw onto the lineside.
## Window spill uses projected decals (no per-window lights), registered here
## so day_night can fade them with darkness in one pass.
const BEAM_ENERGY:=[0.0,14.0,42.0]  # OFF, DIM, BRIGHT (R62: was 4 / 11, too weak to see the track)
## Near flood: the bright pool on the track 20-100 m ahead. The ground takes
## the light at a grazing angle (4.25 m flood: N.L is .085 at 50 m), so this
## lamp falls off gently with distance; at 2.5 / 7 with a steep falloff it
## lit only a thin stripe of sleepers (survey, 3 December 2026).
const FLOOD_ENERGY:=[0.0,5.0,14.0]
static var spills: Array[Decal]=[]
static var beams: Array[SpotLight3D]=[]
static var _night:=0.0
static var _textures:={}
static var _lens_material: ShaderMaterial

static func headlight(car: Node3D, z: float, facing_back: bool) -> SpotLight3D:
	var lamp:=SpotLight3D.new()
	lamp.name="Headlight"
	lamp.position=Vector3(0,2.25,z)
	if facing_back:lamp.rotation.y=PI
	# A long, narrow main beam that picks out the rails far ahead, as on
	# Indian electric locomotives; a softer edge so the pool is not a disc.
	# The range window ended the beam at 280-320 m; it now carries to ~400 m
	# and fades softly, with a slightly gentler than 1/d falloff.
	lamp.spot_range=620
	lamp.spot_angle=17
	lamp.spot_angle_attenuation=1.6
	lamp.spot_attenuation=.9
	lamp.light_color=Color("fff4e0")
	lamp.set_meta("beam_mode",2)
	lamp.light_energy=beam_energy(2)
	# Only a trace of the beam in the haze: at .45 the air just ahead of the
	# lamp glowed as a white bloom in the middle of the driver's view (R63).
	lamp.light_volumetric_fog_energy=.04
	# Low specular: OHE mast steel 150-400 m ahead glowed like neon tubes.
	lamp.light_specular=.12
	# Real shadows of masts, signals and platforms in the beam, faded with
	# distance so only nearby trains pay for a shadow map.
	lamp.shadow_enabled=_night>.3
	lamp.shadow_bias=.06
	lamp.shadow_normal_bias=1.5
	lamp.distance_fade_enabled=true;lamp.distance_fade_begin=450;lamp.distance_fade_length=150
	lamp.distance_fade_shadow=140
	car.add_child(lamp)
	beams.append(lamp)
	var lens:=MeshInstance3D.new()
	lens.name="HeadlightGlare"
	var quad:=QuadMesh.new();quad.size=Vector2(1.1,1.1)
	lens.mesh=quad
	lens.rotation.y=PI                     # face forward, along the beam
	lens.position=Vector3(0,0,-.05)
	lens.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lens.material_override=_lens()
	lamp.add_child(lens)
	var flood:=SpotLight3D.new()
	flood.name="HeadlightFlood"
	# Mounted at the cab roof line, 1.5 m over the lamp (still under the contact
	# wire): a steeper angle onto the ground lights the track ahead more and
	# lineside masts and bushes less.
	flood.position=Vector3(0,1.5,0)
	flood.rotation.x=-.07                 # dipped onto the track ahead
	flood.spot_range=170
	# Wide with a long soft edge: spills onto the cess either side without
	# drawing a hard disc on the grass.
	flood.spot_angle=55
	flood.spot_angle_attenuation=1.2
	flood.spot_attenuation=.45
	flood.light_color=Color("fff4e0")
	flood.light_energy=flood_energy(2)
	flood.light_volumetric_fog_energy=0.0
	flood.light_specular=.1
	flood.shadow_enabled=false
	flood.distance_fade_enabled=true;flood.distance_fade_begin=250;flood.distance_fade_length=100
	lamp.add_child(flood)
	return lamp

static func _lens() -> ShaderMaterial:
	if _lens_material==null:
		_lens_material=ShaderMaterial.new()
		var shader:=Shader.new()
		shader.code="""shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;
global uniform float train_night_glow;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	// Bright core with a soft halo, strongest when looked at head-on.
	// Front face only: from the cab (behind the lamp) nothing is drawn.
	float facing = pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float core = exp(-r * r * 40.0) * 6.0 + exp(-r * r * 6.0) * .55;
	float glow = core * facing * train_night_glow * .45; // invisible by day
	ALBEDO = vec3(1.0, .93, .80) * glow;
	ALPHA = clamp(glow, 0.0, 1.0);
}
"""
		_lens_material.shader=shader
	return _lens_material

## Window light on both sides of a passenger coach of length `pitch`.
static func window_spill(car: Node3D, pitch: float) -> void:
	for side in [-1,1]:
		# Each side of each coach gets its own pattern: curtains, passengers and
		# frames make real window light uneven from window to window.
		var texture:=_spill_texture(pitch,(car.get_instance_id()+side*7)%SPILL_VARIANTS)
		var decal:=Decal.new()
		decal.name="WindowSpill"
		# R63 playtest: the light reached 4.6 m from the coach and read as
		# too long and too bright. Window light falls off within 2-3 m.
		decal.size=Vector3(SPILL_REACH,4.0,maxf(4.0,pitch-1.2))
		decal.position=Vector3(side*(1.65+SPILL_REACH*.5),.2,0)
		if side<0:decal.rotation.y=PI    # texture x=0 (bright) always toward the coach
		decal.texture_emission=texture
		decal.emission_energy=0.0
		decal.albedo_mix=0.0
		decal.normal_fade=.55
		decal.upper_fade=.15;decal.lower_fade=.35
		decal.distance_fade_enabled=true;decal.distance_fade_begin=110;decal.distance_fade_length=50
		decal.cull_mask=1
		decal.visible=_night>.02
		decal.emission_energy=_energy()
		car.add_child(decal)
		spills.append(decal)

## Headlights stay on by day (as in service) but daylight swamps them.
static func beam_energy(mode: int) -> float:
	return BEAM_ENERGY[mode]*lerpf(.12,1.0,_night)

static func flood_energy(mode: int) -> float:
	return FLOOD_ENERGY[mode]*lerpf(.05,1.0,_night)

static func set_mode(lamp: SpotLight3D, mode: int) -> void:
	lamp.set_meta("beam_mode",mode)
	lamp.light_energy=beam_energy(mode)
	var flood: SpotLight3D=lamp.get_node_or_null("HeadlightFlood")
	if flood!=null:flood.light_energy=flood_energy(mode)

static func _energy() -> float:
	return .55*_night

static func set_night(night: float) -> void:
	if is_equal_approx(night,_night):return
	_night=night
	var alive: Array[Decal]=[]
	for decal in spills:
		if not is_instance_valid(decal):continue
		decal.visible=night>.02
		decal.emission_energy=_energy()
		alive.append(decal)
	spills=alive
	# The beam's shadow map only matters once it is dark enough to see it.
	var lit: Array[SpotLight3D]=[]
	for lamp in beams:
		if not is_instance_valid(lamp):continue
		lamp.shadow_enabled=night>.3
		set_mode(lamp,int(lamp.get_meta("beam_mode",2)))
		lit.append(lamp)
	beams=lit

const SPILL_REACH := 3.0
const SPILL_VARIANTS := 4

## Soft, blurred window-shaped patches: brightest just beside the coach and
## falling off quickly away from it, one patch per window bay. Each bay has its
## own brightness (curtains drawn, passengers in the way) and the patches widen
## and blur as they spread, so they never read as a stencil.
static func _spill_texture(pitch: float,variant: int=0) -> ImageTexture:
	var bays:=maxi(4,roundi((pitch-3.0)/1.9))
	var key:=Vector2i(bays,variant)
	if _textures.has(key):return _textures[key]
	var rng:=RandomNumberGenerator.new();rng.seed=bays*131+variant*17+3
	var level:=[]
	for b in bays:
		var curtain: bool=rng.randf()<.15
		level.append(rng.randf_range(.1,.3) if curtain else rng.randf_range(.6,1.0))
	var w:=64;var h:=bays*24
	var image:=Image.create(w,h,false,Image.FORMAT_RGBA8)
	for y in h:
		var bay:=mini(y/24,bays-1)
		var along: float=fposmod(float(y)/24.0,1.0)
		for x in w:
			# x=0 is beside the coach; the light spreads, blurs and fades outward.
			var out: float=float(x)/float(w-1)
			var blur: float=.08+.22*out
			var window: float=smoothstep(.22-blur,.22+blur,along)*(1.0-smoothstep(.78-blur,.78+blur,along))
			var reach: float=exp(-out*out*7.0)*(1.0-smoothstep(.8,1.0,out))
			var spread: float=lerpf(window,.45,out*.7)
			var v: float=clampf(reach*spread*float(level[bay]),0,1)
			image.set_pixel(x,y,Color(1.0*v,.93*v,.78*v,1.0))
	var texture:=ImageTexture.create_from_image(image)
	_textures[key]=texture
	return texture
