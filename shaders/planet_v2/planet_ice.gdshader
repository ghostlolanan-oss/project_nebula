shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Single-Layer Slowly Rolling Ice Planet Shader
// Organic curved-edge tectonic ice plates (multi-scale warped Voronoi) with
// dramatic noise-gradient fissure width variation (no uniform soccer-ball look)
// Distinct glacial turquoise/mint-aqua palette + Power of Ten thick outline
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 180.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 8.6;
uniform float outline_width_px : hint_range(1.0, 12.0, 0.5) = 3.0;
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.015;

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.60;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.28;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.2) = 0.06;

group_uniforms Tectonic_Ice_Fissures;
uniform float plate_scale : hint_range(2.0, 12.0) = 4.2;
uniform float edge_curve : hint_range(0.2, 2.2) = 1.15;
uniform float fissure_width_min : hint_range(0.0, 0.08) = 0.012;
uniform float fissure_width_max : hint_range(0.04, 0.28) = 0.145;
uniform float plate_tone_variation : hint_range(0.0, 0.25) = 0.11;
uniform int octaves : hint_range(1, 5) = 4;

group_uniforms Palette_Ice;
// Glacial turquoise / mint-aqua palette (distinct from white clouds)
uniform vec4 ice_lit : source_color = vec4(0.545, 0.941, 0.902, 1.0);       // #8bf0e6 bright glacial aqua
uniform vec4 ice_mid : source_color = vec4(0.286, 0.722, 0.800, 1.0);       // #49b8cc glacier turquoise
uniform vec4 ice_dark : source_color = vec4(0.161, 0.427, 0.580, 1.0);      // #296d94 deep glacial blue

group_uniforms Palette_Fissures;
uniform vec4 fissure_lit : source_color = vec4(0.145, 0.369, 0.569, 1.0);   // #255e91 sapphire fissure
uniform vec4 fissure_mid : source_color = vec4(0.098, 0.220, 0.412, 1.0);   // #193869 abyssal glacier
uniform vec4 fissure_dark : source_color = vec4(0.059, 0.110, 0.239, 1.0);  // #0f1c3d midnight ice

group_uniforms Palette_Outline;
uniform vec4 outline_light : source_color = vec4(0.612, 0.969, 0.941, 1.0); // #9cf7f0
uniform vec4 outline_mid : source_color = vec4(0.216, 0.580, 0.722, 1.0);   // #3794b8
uniform vec4 outline_dark : source_color = vec4(0.047, 0.090, 0.200, 1.0);  // #0c1733
uniform float outline_light_border : hint_range(0.0, 1.0) = 0.64;
uniform float outline_shadow_border : hint_range(0.0, 1.0) = 0.30;

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.31, seed * 2.47), vec2(127.1, 311.7))) * 43758.5453123);
}

vec2 rand2(vec2 p) {
	vec2 q = p + vec2(seed * 1.73, seed * 3.11);
	return fract(sin(vec2(
		dot(q, vec2(127.1, 311.7)),
		dot(q, vec2(269.5, 183.3))
	)) * 43758.5453123);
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
		p = rot * p * 2.01 + vec2(12.3, 25.1);
		amp *= 0.5;
	}
	return val;
}

// Exact Voronoi edge distance with full jitter for irregular polygonal plates
vec2 voronoi_plates(vec2 x) {
	vec2 n = floor(x);
	vec2 f = fract(x);

	vec2 mg, mr;
	float md = 8.0;
	vec2 best_id = vec2(0.0);

	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = rand2(n + g) * 0.90 + 0.05;
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < md) {
				md = d;
				mr = r;
				mg = g;
				best_id = n + g;
			}
		}
	}

	md = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = mg + vec2(float(i), float(j));
			vec2 o = rand2(n + g) * 0.90 + 0.05;
			vec2 r = g + o - f;
			if (dot(mr - r, mr - r) > 0.00001) {
				md = min(md, dot(0.5 * (mr + r), normalize(r - mr)));
			}
		}
	}
	return vec2(md, rand(best_id));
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

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

void fragment() {
	vec2 cell = floor(UV * pixels);
	vec2 uv = (cell + 0.5) / pixels;

	float outer_r = 0.495;
	float outline_r = outline_width_px / pixels;
	float inner_r = max(outer_r - outline_r, 0.05);

	float d_circle = distance(uv, vec2(0.5));
	if (d_circle > outer_r) {
		discard;
	}

	vec2 raw_light = light_origin - vec2(0.5);
	vec2 light_2d = (length(raw_light) > 0.0001) ? normalize(raw_light) : vec2(-0.7071, -0.7071);
	vec3 light_dir = normalize(vec3(light_2d, light_elevation));

	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;

	if (d_circle > inner_r) {
		vec2 rim_dir = normalize(uv - vec2(0.5) + vec2(0.0001));
		float rim_lit = dot(rim_dir, light_2d) * 0.5 + 0.5 + dith * 0.6;
		vec4 out_col = outline_dark;
		if (rim_lit > outline_light_border) {
			out_col = outline_light;
		} else if (rim_lit > outline_shadow_border) {
			out_col = outline_mid;
		}
		COLOR = out_col;
	} else {
		vec2 p = (uv - 0.5) / inner_r;
		float z = sqrt(max(0.0, 1.0 - dot(p, p)));
		vec3 normal = normalize(vec3(p, z));
		float ndotl = clamp(dot(normal, light_dir), 0.0, 1.0);

		vec2 uv_s = spherify_inner(rotate_uv(uv, rotation), inner_r);
		uv_s.x += TIME * roll_speed;

		// Two-scale curved noise gradient warp breaks all soccer-ball regularity
		vec2 warp_broad = vec2(
			fbm(uv_s * 2.1 + vec2(1.7, 3.2)) - 0.5,
			fbm(uv_s * 2.1 + vec2(8.3, 5.1)) - 0.5
		) * edge_curve;
		vec2 warp_fine = vec2(
			fbm(uv_s * 5.4 + vec2(4.9, 1.2)) - 0.5,
			fbm(uv_s * 5.4 + vec2(2.3, 9.7)) - 0.5
		) * (edge_curve * 0.34);
		vec2 warped_p = uv_s * plate_scale + warp_broad + warp_fine;

		// Primary tectonic ice plates + regional secondary fracture sub-plates
		vec2 vp_main = voronoi_plates(warped_p);
		vec2 vp_sub = voronoi_plates(warped_p * 1.85 + vec2(6.3, 2.9));

		// High-contrast noise gradient controls fissure width (pinches thin & swells wide)
		float width_grad = smoothstep(0.24, 0.76, fbm(uv_s * 3.4 + vec2(7.1, 4.3)));
		float edge_detail = fbm(uv_s * 8.5 + vec2(2.8, 6.1));
		float main_w = mix(fissure_width_min, fissure_width_max, width_grad) * mix(0.65, 1.35, edge_detail);

		// Secondary cracks only appear in high-stress fracture zones
		float sub_zone = smoothstep(0.46, 0.72, fbm(uv_s * 2.6 + vec2(11.4, 3.8)));
		float sub_w = main_w * 0.45 * sub_zone;

		bool in_fissure = (vp_main.x < main_w) || (sub_w > 0.008 && vp_sub.x < sub_w);
		float plate_sheen = (vp_main.y - 0.5) * plate_tone_variation;
		float shade = ndotl + plate_sheen + dith;

		vec4 final_col;
		if (in_fissure) {
			if (shade > light_border_1) {
				final_col = fissure_lit;
			} else if (shade > light_border_2) {
				final_col = fissure_mid;
			} else {
				final_col = fissure_dark;
			}
		} else {
			if (shade > light_border_1) {
				final_col = ice_lit;
			} else if (shade > light_border_2) {
				final_col = ice_mid;
			} else {
				final_col = ice_dark;
			}
		}

		COLOR = final_col;
	}
}
