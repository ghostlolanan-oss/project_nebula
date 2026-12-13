shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Optional Slowly Rolling Clouds Overlay Shader (Sole Extra Layer)
// Uses trig hash + quintic rotated-octave FBM + circleNoise turbulence
// Clipped strictly inside the planet's inner_r so it never bleeds over the
// Power of Ten thick shaded outline.
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 180.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 9.3;
uniform float outline_width_px : hint_range(1.0, 12.0, 0.5) = 3.0;
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.026;

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.56;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.24;

group_uniforms Cloud_Noise;
uniform float size : hint_range(2.0, 16.0) = 6.5;
uniform float stretch : hint_range(1.0, 3.5) = 2.0;
uniform float cloud_curve : hint_range(0.5, 2.5) = 1.3;
uniform float cloud_cover : hint_range(0.20, 0.85) = 0.52;
uniform float cloud_opacity : hint_range(0.1, 1.0) = 0.92;
uniform int octaves : hint_range(1, 5) = 3;

group_uniforms Palette_Clouds;
uniform vec4 cloud_lit : source_color = vec4(0.957, 0.969, 0.992, 1.0);  // #f4f7fd
uniform vec4 cloud_mid : source_color = vec4(0.686, 0.729, 0.824, 1.0);  // #afb9d2
uniform vec4 cloud_dark : source_color = vec4(0.278, 0.325, 0.486, 1.0); // #47537c

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.43, seed * 2.19), vec2(127.1, 311.7))) * 43758.5453123);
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
		p = rot * p * 2.02 + vec2(11.1, 23.7);
		amp *= 0.5;
	}
	return val;
}

float circle_noise(vec2 uv) {
	float uv_y = floor(uv.y);
	uv.x += uv_y * 0.31;
	vec2 f = fract(uv);
	float h = rand(vec2(floor(uv.x), uv_y));
	float m = length(f - 0.25 - (h * 0.5));
	float r = h * 0.25;
	return smoothstep(0.0, max(r, 0.0001), m * 0.75);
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
	uv_s.y += smoothstep(0.0, cloud_curve, abs(uv_s.x - 0.4)) * 0.35;
	uv_s.x += TIME * roll_speed;
	vec2 stretched = uv_s * vec2(1.0, stretch);

	// Smooth domain-warped FBM + circleNoise turbulence (no grid seams)
	float c_turb = 0.0;
	for (int i = 0; i < 7; i++) {
		c_turb += circle_noise((stretched * size * 0.32) + vec2(float(i + 1) * 4.1 + 10.0, float(i) * 2.3));
	}
	float warp = fbm(stretched * (size * 0.55) + vec2(c_turb * 0.25));
	float cloud_val = fbm(stretched * (size * 0.75) + vec2(warp * 1.4, -warp * 0.9) + vec2(c_turb * 0.18));

	if (cloud_val < cloud_cover) {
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
