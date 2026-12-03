shader_type spatial;
global uniform float extreme_detail;
#include "extreme_surface_detail.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world_pos;
varying vec3 extreme_cast_position;
varying vec2 sleeper_local; // across the sleeper (x) and height (y), near and far meshes alike
// Weathered PSC concrete in service: a mid grey (new sleepers are pale, but within
// months they take a brown film of ballast dust and brake/rail dust), darker towards
// the ballast, with rust run-off spreading from each rail seat and its clips.
const vec3 CONCRETE = vec3(.132,.127,.116);
const vec3 DUST = vec3(.170,.150,.120);
const vec3 RUST = vec3(.118,.068,.040);
vec3 weathered(vec3 c, float grain, float x, float height, vec3 at) {
	float dust_noise = texture(rough_tex, at.xz/3.1).r;
	float ends = smoothstep(1.05,1.36,abs(x));
	float low = 1.0-smoothstep(.20,.295,height);
	float dust = clamp(.22+.40*ends+.40*low+(dust_noise-.5)*.7,0.0,1.0);
	c = mix(c, DUST*mix(.82,1.12,grain), dust*.55);
	// Rust stain round the rail seat: patchy, strongest just outside the pad.
	float seat = exp(-pow((abs(x)-.874)/.17,2.0));
	float stain_noise = texture(rough_tex, at.xz*1.9+vec2(.37,.11)).r;
	float rust = seat*smoothstep(.30,.80,stain_noise+.12)*.40;
	return mix(c*(1.0-seat*.18), RUST*mix(.8,1.25,stain_noise), rust);
}
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	sleeper_local = VERTEX.xy;
	if(extreme_detail>0.0) { extreme_cast_position = VERTEX; }
}
void fragment() {
	vec2 p = world_pos.xz/.7;
	float grain = texture(albedo_tex,p).r;
	float patches = .5+.5*sin(world_pos.x*4.2+sin(world_pos.z*3.7));
	float film = texture(rough_tex,world_pos.xz/2.2).r;
	ALBEDO = weathered(CONCRETE*mix(.72,1.22,grain)*COLOR.rgb*(.82+.24*patches)*mix(.78,1.0,film),grain,sleeper_local.x,sleeper_local.y,world_pos);
	NORMAL_MAP = texture(normal_tex,p).rgb;
	NORMAL_MAP_DEPTH = .8;
	ROUGHNESS = max(.88,texture(rough_tex,p).r);
	SPECULAR = .2;
	if(extreme_detail>0.0) {
		float strength = clamp(extreme_detail,0.0,1.0);
		// The cast follows each sleeper, including moving/rebased MultiMeshes.
		// Its local x/z projection matches the authored near-mesh UV tangents.
		vec2 cast_p = extreme_cast_position.xz/.7+vec2(COLOR.r*13.1,COLOR.r*7.7);
		float cast_grain = texture(albedo_tex,cast_p).r;
		float cast_rough = texture(rough_tex,cast_p).r;
		float resolved = extreme_detail_filter(extreme_cast_position.xz*45.0);
		// A compacted dirt band belongs at the ballast contact, not over the
		// whole crown. Rail-seat rust and the dust film stay as above.
		float contact = 1.0-smoothstep(.16,.265,extreme_cast_position.y);
		float pores = (1.0-smoothstep(.07,.15,cast_grain))*resolved;
		vec3 cast_color = CONCRETE*mix(.66,1.30,cast_grain)*COLOR.rgb*mix(.86,1.0,cast_rough);
		cast_color = weathered(cast_color,cast_grain,sleeper_local.x,extreme_cast_position.y,world_pos);
		cast_color *= mix(vec3(1.0),vec3(.65,.60,.49),contact*.40);
		ALBEDO = mix(ALBEDO,cast_color,strength);
		NORMAL_MAP = mix(NORMAL_MAP,texture(normal_tex,cast_p).rgb,strength);
		NORMAL_MAP = mix(NORMAL_MAP,vec3(.5,.5,1.0),strength*(1.0-resolved)*.75);
		NORMAL_MAP_DEPTH = mix(NORMAL_MAP_DEPTH,.7,strength);
		ROUGHNESS = mix(ROUGHNESS,clamp(.65+cast_rough*.30+contact*.06+pores*.04,.84,.98),strength);
	}
}
