shader_type spatial;
render_mode cull_back;
// Retro-reflective sheeting on the lineside speed boards (track_speed_board_view.gd).
// Real Indian Railways boards are retro-reflective: in a locomotive headlight they read
// from 600-800 m while the lineside around them stays dark. By day this is the plain
// painted plate. At night (train_night_glow: 0 by day, 1.8 at full night) the face
// returns light towards the viewer: emission = plate colour x night x facing x distance
// gain. Seen from the side it fades out; from behind the steel back shows, never this.
// Close up the gain is low so the plate is not a glowing billboard; far off it is
// strong and the plate is held to a few pixels across, so it does not flicker away
// between pixels (the signal lens does the same).
global uniform float train_night_glow;
uniform vec4 plate_color : source_color = vec4(0.918, 0.765, 0.153, 1.0);
uniform float plate_roughness = 0.68;
// The plate is about a metre across; at night hold it to at least this many pixels.
uniform float min_pixels = 5.0;
uniform float max_grow = 3.0;
uniform float near_gain = 0.35;
uniform float far_gain = 4.5;
varying float night_k;
varying float distance_m;

void vertex() {
	night_k = clamp(train_night_glow / 1.8, 0.0, 1.0);
	// UV holds the corner's offset from the plate's centre, in metres on the face.
	vec3 centre = VERTEX - vec3(UV, 0.0);
	distance_m = length((MODELVIEW_MATRIX * vec4(centre, 1.0)).xyz);
	float pixel = 2.0 * distance_m / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float grow = clamp(pixel * min_pixels, 1.0, max_grow);
	VERTEX = centre + (VERTEX - centre) * mix(1.0, grow, night_k);
}

void fragment() {
	ALBEDO = plate_color.rgb;
	ROUGHNESS = plate_roughness;
	// Sheeting returns light within a wide cone about its normal (entrance angles to
	// about 40 degrees), then falls away quickly.
	float facing = smoothstep(0.35, 0.8, dot(normalize(NORMAL), normalize(VIEW)));
	float gain = mix(near_gain, far_gain, smoothstep(60.0, 500.0, distance_m));
	EMISSION = plate_color.rgb * night_k * facing * gain;
}
