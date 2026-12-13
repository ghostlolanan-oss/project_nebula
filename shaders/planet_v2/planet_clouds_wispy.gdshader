shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Optional Slowly Rolling Wispy Thin Clouds Overlay Shader (Variant)
// Delicate high-altitude cirrus streaks & jet-stream filaments
// Clipped strictly inside the planet's inner_r so it never bleeds over the outline
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 180.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 14.7;
uniform float outline_width_px : hint_range(1.0, 12.0, 0.5) = 3.0;
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.032;

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.56;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.24;

group_uniforms Wispy_Noise;
uniform float size : hint_range(2.0, 16.0) = 5.5;
uniform float stretch : hint_range(2.0, 6.0) = 3.8;
uniform float wisp_warp : hint_range(0.2, 2.5) = 1.15;
uniform float wisp_thickness : hint_range(0.05, 0.45) = 0.17;
uniform float coverage_cutoff : hint_range(0.20, 0.80) = 0.46;
uniform float cloud_opacity : hint_range(0.1, 1.0) = 0.85;
uniform int octaves : hint_range(1, 5) = 4;

group_uniforms Palette_Clouds;
uniform vec4 cloud_lit : source_color = vec4(0.969, 0.980, 1.000, 1.0);  // #f7faff
uniform vec4 cloud_mid : source_color = vec4(0.745, 0.796, 0.886, 1.0);  // #becbe2
uniform vec4 cloud_dark : source_color = vec4(0.329, 0.388, 0.549, 1.0); // #54638c

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.51, seed * 2.37), vec2(127.1, 311.7))) * 43758.5453123);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);

	float a = rand(i);
	float b = rand(i + vec2(1.0, 0.0));
	float c = rand(i + vec2(0.0, 1.0));
	float d = rand(i + vec2(1.0, 1.0));

	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float val = 0.0;
	float amp = 0.5;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 5; i++) {
		if (i >= octaves) break;
		val += value_noise(p) * amp;
		p = rot * p * 2.02 + vec2(13.4, 29.1);
		amp *= 0.5;
	}
	return val;
}

vec2 rotate_uv(vec2 coord, float angle) {
	coord -= 0.5;
	float c = cos(angle);
	float s = sin(angle);
	coord = mat2(vec2(c, -s), vec2(s, c)) * coord;
	return coord + 0.5;
}

vec2 spherify_inner(vec2 uv, float inner_r) {
	vec2 centered = (uv - 0.5) / max(inner_r, 0.001);
	float r2 = min(dot(centered, centered), 0.9999);
	float z = sqrt(1.0 - r2);
	vec2 sphere = centered / (z + 1.0);
	return sphere * 0.5 + 0.5;
}

void fragment() {
	vec2 cell = floor(UV * pixels);
	vec2 uv = (cell + 0.5) / pixels;

	float outer_r = 0.495;
	float outline_r = outline_width_px / pixels;
	float inner_r = max(outer_r - outline_r, 0.05);

	float d_circle = distance(uv, vec2(0.5));
	if (d_circle > inner_r) {
		discard;
	}

	vec2 raw_light = light_origin - vec2(0.5);
	vec2 light_2d = (length(raw_light) > 0.0001) ? normalize(raw_light) : vec2(-0.7071, -0.7071);
	vec3 light_dir = normalize(vec3(light_2d, light_elevation));

	vec2 p = (uv - 0.5) / inner_r;
	float z = sqrt(max(0.0, 1.0 - dot(p, p)));
	vec3 normal = normalize(vec3(p, z));
	float ndotl = clamp(dot(normal, light_dir), 0.0, 1.0);

	vec2 uv_s = spherify_inner(rotate_uv(uv, rotation), inner_r);
	uv_s.x += TIME * roll_speed;

	// Broad envelope determines where cloud systems exist (leaves generous clear sky)
	float envelope = fbm(uv_s * vec2(size * 0.55, size * 0.9));

	// High-stretch sheared coordinates for delicate wispy cirrus filaments
	vec2 wisp_uv = uv_s * vec2(size * 0.65, size * stretch);
	float shear = fbm(wisp_uv * 0.45 + vec2(4.2, 7.8));
	float filament_field = fbm(wisp_uv + vec2(shear * wisp_warp, shear * wisp_warp * 0.45));

	// Iso-contour creates thin, graceful cloud ribbons instead of thick blobs
	float ribbon = 1.0 - abs(filament_field - 0.5) * 2.0;
	float is_wisp = step(1.0 - wisp_thickness, ribbon) * step(coverage_cutoff, envelope);

	if (is_wisp < 0.5) {
		discard;
	}

	vec4 col = cloud_dark;
	if (ndotl > light_border_1) {
		col = cloud_lit;
	} else if (ndotl > light_border_2) {
		col = cloud_mid;
	}

	COLOR = vec4(col.rgb, col.a * cloud_opacity);
}
