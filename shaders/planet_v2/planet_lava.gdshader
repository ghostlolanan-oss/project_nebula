shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Single-Layer Slowly Rolling Lava Planet Shader
// Organic curved-edge tectonic basalt plates (multi-scale warped Voronoi) with
// dramatic noise-gradient magma vein width variation (no uniform soccer-ball look)
// + Power of Ten thick shaded outline
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 180.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 3.7;
uniform float outline_width_px : hint_range(1.0, 12.0, 0.5) = 3.0;
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.015;

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.58;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.26;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.2) = 0.06;

group_uniforms Tectonic_Lava_Veins;
uniform float plate_scale : hint_range(2.0, 12.0) = 4.0;
uniform float edge_curve : hint_range(0.2, 2.2) = 1.25;
uniform float vein_width_min : hint_range(0.0, 0.08) = 0.015;
uniform float vein_width_max : hint_range(0.05, 0.30) = 0.175;
uniform float crust_roughness : hint_range(0.0, 0.3) = 0.16;
uniform int octaves : hint_range(1, 5) = 4;

group_uniforms Palette_Crust;
uniform vec4 crust_light : source_color = vec4(0.451, 0.263, 0.302, 1.0); // #73434d
uniform vec4 crust_mid : source_color = vec4(0.286, 0.169, 0.212, 1.0);   // #492b36
uniform vec4 crust_dark : source_color = vec4(0.157, 0.102, 0.145, 1.0);  // #281a25

group_uniforms Palette_Lava;
uniform vec4 lava_hot : source_color = vec4(1.000, 0.851, 0.369, 1.0);    // #ffd95e
uniform vec4 lava_mid : source_color = vec4(0.965, 0.369, 0.184, 1.0);    // #f65e2f
uniform vec4 lava_cool : source_color = vec4(0.651, 0.153, 0.220, 1.0);   // #a62738

group_uniforms Palette_Outline;
uniform vec4 outline_light : source_color = vec4(0.941, 0.459, 0.224, 1.0); // #f07539
uniform vec4 outline_mid : source_color = vec4(0.478, 0.180, 0.224, 1.0);   // #7a2e39
uniform vec4 outline_dark : source_color = vec4(0.110, 0.063, 0.106, 1.0);  // #1c101b
uniform float outline_light_border : hint_range(0.0, 1.0) = 0.64;
uniform float outline_shadow_border : hint_range(0.0, 1.0) = 0.30;

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.37, seed * 2.13), vec2(127.1, 311.7))) * 43758.5453123);
}

vec2 rand2(vec2 p) {
	vec2 q = p + vec2(seed * 1.83, seed * 2.91);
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
		p = rot * p * 2.01 + vec2(17.1, 31.7);
		amp *= 0.5;
	}
	return val;
}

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

		// Two-scale curved noise gradient warp bends tectonic plates organically
		vec2 warp_broad = vec2(
			fbm(uv_s * 2.2 + vec2(2.1, 4.7)) - 0.5,
			fbm(uv_s * 2.2 + vec2(9.4, 1.3)) - 0.5
		) * edge_curve;
		vec2 warp_fine = vec2(
			fbm(uv_s * 5.6 + vec2(6.2, 2.8)) - 0.5,
			fbm(uv_s * 5.6 + vec2(1.9, 8.5)) - 0.5
		) * (edge_curve * 0.34);
		vec2 warped_p = uv_s * plate_scale + warp_broad + warp_fine;

		// Primary tectonic crust plates + localized secondary magma rifts
		vec2 vp_main = voronoi_plates(warped_p);
		vec2 vp_sub = voronoi_plates(warped_p * 1.9 + vec2(5.1, 8.7));

		// High-contrast noise gradient drives dramatic magma vein width variation
		float width_grad = smoothstep(0.22, 0.78, fbm(uv_s * 3.2 + vec2(5.2, 8.1)));
		float edge_detail = fbm(uv_s * 8.0 + vec2(3.4, 7.2));
		float main_w = mix(vein_width_min, vein_width_max, width_grad) * mix(0.60, 1.40, edge_detail);

		float sub_zone = smoothstep(0.45, 0.72, fbm(uv_s * 2.5 + vec2(10.3, 4.1)));
		float sub_w = main_w * 0.45 * sub_zone;

		// Compute normalized heat across whichever fissure is closest
		float heat_main = (vp_main.x < main_w) ? (1.0 - vp_main.x / max(main_w, 0.001)) : -1.0;
		float heat_sub = (sub_w > 0.008 && vp_sub.x < sub_w) ? (1.0 - vp_sub.x / max(sub_w, 0.001)) * 0.85 : -1.0;
		float best_heat = max(heat_main, heat_sub);

		float crust_n = fbm(uv_s * 7.5 + vec2(4.2, 9.1));

		vec4 final_col;
		if (best_heat >= 0.0) {
			float heat = best_heat * mix(0.72, 1.15, ndotl) + dith * 0.4;
			if (heat > 0.58) {
				final_col = lava_hot;
			} else if (heat > 0.25) {
				final_col = lava_mid;
			} else {
				final_col = lava_cool;
			}
		} else {
			float plate_tint = (vp_main.y - 0.5) * 0.14;
			float shade = ndotl + plate_tint + (crust_n - 0.5) * crust_roughness + dith;
			if (shade > light_border_1) {
				final_col = crust_light;
			} else if (shade > light_border_2) {
				final_col = crust_mid;
			} else {
				final_col = crust_dark;
			}
		}

		COLOR = final_col;
	}
}
