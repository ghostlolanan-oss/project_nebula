shader_type canvas_item;

// ============================================================================
// Angular Matte Rocky + Shiny Silver & Gold Ore Asteroid Shader (4x4 Bayer) (Drop-in for asteroid.gd Polygon2D)
// - Angular dark matte rocky architecture (craggy fractured planes + craters)
// - Small shiny faceted metallic ores scattered across surface (zero outlines)
// - 4x4 Bayer ordered dithering on rock & ores (gl_compatibility safe)
// ============================================================================

group_uniforms Host_Rock_Palette;
uniform vec4 rock_deep : source_color = vec4(0.055, 0.067, 0.094, 1.0);      // #0e1118 deep charcoal-iron
uniform vec4 rock_shadow : source_color = vec4(0.110, 0.129, 0.169, 1.0);    // #1c212b dark matte basalt
uniform vec4 rock_mid : source_color = vec4(0.180, 0.208, 0.263, 1.0);       // #2e3543 angular slate rock
uniform vec4 rock_highlight : source_color = vec4(0.275, 0.314, 0.384, 1.0); // #465062 matte lit rock edge
uniform float bayer_dither_strength : hint_range(0.0, 1.2) = 0.72;
uniform float ore_bayer_strength : hint_range(0.0, 1.2) = 0.55;

group_uniforms Silver_Ore_Palette;
uniform vec4 silver_shadow : source_color = vec4(0.322, 0.373, 0.455, 1.0);  // #525f74 steel shadow
uniform vec4 silver_mid : source_color = vec4(0.580, 0.647, 0.733, 1.0);     // #94a5bb brushed silver
uniform vec4 silver_bright : source_color = vec4(0.831, 0.890, 0.945, 1.0);  // #d4e3f1 polished silver
uniform vec4 silver_glint : source_color = vec4(0.980, 0.996, 1.000, 1.0);   // #fafeff metallic flash

group_uniforms Gold_Ore_Palette;
uniform float gold_ore_ratio : hint_range(0.0, 1.0) = 0.38;
uniform vec4 gold_shadow : source_color = vec4(0.471, 0.239, 0.047, 1.0);    // #783d0c rich bronze-gold
uniform vec4 gold_mid : source_color = vec4(0.824, 0.518, 0.094, 1.0);       // #d28418 warm gleaming gold
uniform vec4 gold_bright : source_color = vec4(0.988, 0.824, 0.220, 1.0);    // #fcd238 bright shiny gold
uniform vec4 gold_glint : source_color = vec4(1.000, 0.976, 0.718, 1.0);     // #fff9b7 blazing gold glint

group_uniforms Angular_Rock_And_Scattered_Ores;
uniform float facet_normal_strength : hint_range(0.3, 2.0) = 0.98;
uniform float rock_plane_scale : hint_range(22.0, 72.0) = 42.0;
uniform float rock_warp_strength : hint_range(0.0, 28.0) = 14.0;
uniform float rock_facet_strength : hint_range(0.2, 1.6) = 0.92;
uniform float ore_cell_size : hint_range(20.0, 52.0) = 30.0;
uniform float ore_chance : hint_range(0.1, 1.0) = 0.52;
uniform float pointy_ratio : hint_range(0.0, 1.0) = 0.55;
uniform float ore_size_scale : hint_range(0.5, 1.5) = 1.0;
uniform float crater_chance : hint_range(0.0, 1.0) = 0.45;
uniform float crater_cell_size : hint_range(28.0, 96.0) = 58.0;
uniform float crater_depth : hint_range(0.0, 1.8) = 0.65;
uniform float crater_rim_strength : hint_range(0.0, 1.0) = 0.36;
uniform float crater_cavity_ao : hint_range(0.0, 0.45) = 0.18;
uniform float light_elevation : hint_range(0.15, 1.5) = 0.56;

group_uniforms Progressive_Specular_Cracks;
uniform bool has_crack_map = false;
uniform sampler2D crack_map : filter_nearest, repeat_disable;
uniform vec4 crack_trough_color : source_color = vec4(0.035, 0.042, 0.062, 1.0);
uniform vec4 crack_specular_color : source_color = vec4(0.80, 0.86, 0.94, 1.0);
uniform float crack_bevel_strength : hint_range(0.2, 3.0) = 1.30;
uniform float crack_specular_strength : hint_range(0.0, 2.0) = 0.90;
uniform float crack_shininess : hint_range(4.0, 48.0) = 16.0;

group_uniforms Break_Debris_Particles;
uniform int debris_count : hint_range(0, 40) = 18;
uniform vec4 debris_color : source_color = vec4(0.94, 0.78, 0.34, 1.0);
uniform float debris_over_ratio : hint_range(0.0, 1.0) = 0.55;
uniform float debris_speed_min : hint_range(5.0, 250.0) = 48.0;
uniform float debris_speed_max : hint_range(10.0, 350.0) = 98.0;
uniform float debris_lifetime : hint_range(0.15, 3.0) = 1.55;
uniform float debris_drag : hint_range(0.0, 6.0) = 2.1;
uniform int debris_min_size_px : hint_range(1, 3) = 2;
uniform int debris_max_size_px : hint_range(1, 3) = 3;
uniform float debris_spread : hint_range(0.0, 1.0) = 0.65;
uniform float debris_origin_jitter : hint_range(0.0, 48.0) = 10.0;

group_uniforms Cloudy_Smoke_Explosion;
uniform int smoke_puff_count : hint_range(0, 14) = 8;
uniform float smoke_radius_max : hint_range(8.0, 96.0) = 42.0;
uniform float smoke_lifetime : hint_range(0.15, 2.5) = 0.75;
uniform float smoke_opacity : hint_range(0.0, 1.0) = 0.40;
uniform vec4 smoke_color_light : source_color = vec4(0.58, 0.62, 0.68, 1.0);
uniform vec4 smoke_color_dark : source_color = vec4(0.18, 0.21, 0.26, 1.0);
uniform bool smoke_dither_fade = true;

// Driven per-asteroid by asteroid.gd
uniform float seed = 1.0;
uniform float render_half_size = 128.0;
uniform float art_pixel_world = 2.0;
uniform vec2 pattern_origin_offset = vec2(0.0, 0.0);
uniform float light_angle = -0.785398;

uniform int debris_layer_filter : hint_range(0, 2) = 0;
uniform bool hide_rock = false;
uniform float debris_age = -1.0;
uniform vec2 debris_origin_local = vec2(0.0, 0.0);
uniform vec2 debris_dir_local = vec2(1.0, 0.0);
uniform float debris_seed = 1.0;

uniform float smoke_age = -1.0;
uniform vec2 smoke_origin_local = vec2(0.0, 0.0);
uniform float smoke_seed = 1.0;

varying vec2 v_light_dir_local;
varying vec4 v_modulate;

mat2 rot2d(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, s), vec2(-s, c));
}

float hash12(vec2 p, float s) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031 + vec3(s * 0.137, s * 0.293, s * 0.419));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p, float s) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973) + vec3(s * 0.173, s * 0.311, s * 0.487));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float value_noise(vec2 p, float s) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float a = hash12(i, s);
	float b = hash12(i + vec2(1.0, 0.0), s);
	float c = hash12(i + vec2(0.0, 1.0), s);
	float d = hash12(i + vec2(1.0, 1.0), s);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(a, b, u.x) + (c - a) * u.y * (1.0 - u.x) + (d - b) * u.x * u.y;
}

float grad_dot(vec2 cid, vec2 f, float s) {
	float a = hash12(cid, s) * 6.2831853;
	return dot(vec2(cos(a), sin(a)), f);
}

float grad_noise(vec2 p, float s) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float n00 = grad_dot(i, f, s);
	float n10 = grad_dot(i + vec2(1.0, 0.0), f - vec2(1.0, 0.0), s);
	float n01 = grad_dot(i + vec2(0.0, 1.0), f - vec2(0.0, 1.0), s);
	float n11 = grad_dot(i + vec2(1.0, 1.0), f - vec2(1.0, 1.0), s);
	float nx0 = mix(n00, n10, u.x);
	float nx1 = mix(n01, n11, u.x);
	return mix(nx0, nx1, u.y) * 0.5 + 0.5;
}

float fbm_grad(vec2 p, float s) {
	vec2 q1 = rot2d(0.73 + s * 0.41) * p;
	float n1 = grad_noise(q1, s + 2.1);
	vec2 q2 = rot2d(1.13) * (q1 * 1.97 + vec2(4.3, -2.7));
	float n2 = grad_noise(q2, s + 7.3);
	return n1 * 0.65 + n2 * 0.35;
}

// Canonical 4x4 Bayer ordered dithering threshold in (0..1)
float bayer_4x4(vec2 cell) {
	vec2 p = mod(floor(cell), 4.0);
	vec2 p2 = mod(p, 2.0);
	vec2 p4 = floor(p * 0.5);
	float b2 = p2.x * 2.0 + p2.y * 3.0 - 4.0 * p2.x * p2.y;
	float b4 = p4.x * 2.0 + p4.y * 3.0 - 4.0 * p4.x * p4.y;
	return (b2 * 4.0 + b4 + 0.5) / 16.0;
}

float quantize_bayer(float shade, int steps, float strength, vec2 dither_cell) {
	float b = bayer_4x4(dither_cell) - 0.5;
	float v = clamp(shade, 0.0, 0.9999) * float(steps) + b * strength;
	return clamp(floor(v), 0.0, float(max(steps - 1, 1)));
}

void eval_break_debris(vec2 cur_cell, float texel_world, out vec4 out_back, out vec4 out_front) {
	out_back = vec4(0.0);
	out_front = vec4(0.0);
	if (debris_age < 0.0 || debris_age >= debris_lifetime || debris_count <= 0) {
		return;
	}

	float base_ang = (length(debris_dir_local) > 0.001)
		? atan(debris_dir_local.y, debris_dir_local.x)
		: 0.0;
	float eff_t = (debris_drag > 0.01)
		? (1.0 - exp(-debris_drag * debris_age)) / debris_drag
		: debris_age;

	int min_sz = min(debris_min_size_px, debris_max_size_px);
	int max_sz = max(debris_min_size_px, debris_max_size_px);
	float sz_span = float(max_sz - min_sz + 1);

	for (int i = 0; i < 40; i++) {
		if (i >= debris_count) {
			break;
		}
		float fi = float(i);
		float depth_roll = hash12(vec2(fi * 5.71, debris_seed + 19.3), seed + 61.0);
		bool is_front = depth_roll < debris_over_ratio;

		if (debris_layer_filter == 1 && is_front) {
			continue;
		}
		if (debris_layer_filter == 2 && !is_front) {
			continue;
		}

		vec2 r1 = hash22(vec2(fi * 1.37, debris_seed), seed + 13.0);
		vec2 r2 = hash22(vec2(fi * 2.91, debris_seed + 5.7), seed + 29.0);
		float r3 = hash12(vec2(fi * 4.13, debris_seed + 11.3), seed + 47.0);

		float p_life = debris_lifetime * mix(0.55, 1.0, r2.y);
		if (debris_age >= p_life) {
			continue;
		}
		float life_frac = debris_age / p_life;

		float start_sz = float(min_sz) + floor(r3 * sz_span);
		float p_sz = max(1.0, ceil(start_sz * (1.0 - smoothstep(0.55, 1.0, life_frac))));

		float ang = base_ang + (r1.x - 0.5) * 6.2831853 * debris_spread;
		float spd = mix(debris_speed_min, debris_speed_max, r1.y);
		vec2 jitter = (r2 - 0.5) * 2.0 * debris_origin_jitter;

		vec2 p_pos = debris_origin_local + jitter + vec2(cos(ang), sin(ang)) * (spd * eff_t);
		vec2 p_cell = floor(p_pos / texel_world);
		vec2 delta = cur_cell - p_cell;

		if (delta.x >= 0.0 && delta.x < p_sz && delta.y >= 0.0 && delta.y < p_sz) {
			if (p_sz > 2.5 && delta.x > 1.5 && delta.y > 1.5) {
				continue;
			}
			float alpha = (1.0 - smoothstep(0.75, 1.0, life_frac)) * debris_color.a;
			vec4 col = vec4(debris_color.rgb, alpha);
			if (is_front) {
				if (col.a > out_front.a) {
					out_front = col;
				}
			} else {
				if (col.a > out_back.a) {
					out_back = col;
				}
			}
		}
	}
}

vec4 eval_smoke_cloud(vec2 q_pos, vec2 cur_cell) {
	if (smoke_age < 0.0 || smoke_age >= smoke_lifetime || smoke_puff_count <= 0 || smoke_opacity <= 0.001) {
		return vec4(0.0);
	}

	float t = clamp(smoke_age / max(smoke_lifetime, 0.001), 0.0, 1.0);
	float expand = 1.0 - pow(1.0 - t, 2.3);
	float max_rad = min(smoke_radius_max, render_half_size * 0.90);

	float density = 0.0;
	vec2 n_acc = vec2(0.0);

	for (int i = 0; i < 14; i++) {
		if (i >= smoke_puff_count) {
			break;
		}
		float fi = float(i);
		vec2 r1 = hash22(vec2(fi * 1.93, smoke_seed), seed + 7.1);
		vec2 r2 = hash22(vec2(fi * 3.47, smoke_seed + 9.2), seed + 23.7);

		float ang = r1.x * 6.2831853;
		float drift = max_rad * mix(0.14, 0.62, r1.y);
		vec2 c_pos = smoke_origin_local + vec2(cos(ang), sin(ang)) * (drift * expand);

		float p_rad = max_rad * mix(0.28, 0.54, r2.x) * (0.42 + 0.58 * expand);
		vec2 rel = q_pos - c_pos;
		float dist = length(rel);

		float billow = value_noise(rel * 0.06 + vec2(fi * 3.7, -smoke_age * 1.5), smoke_seed + 4.3);
		float u = dist / max(p_rad * (0.80 + 0.38 * billow), 1.0);
		float puff = clamp(1.0 - u * u, 0.0, 1.0);

		density += puff * 0.72;
		if (dist > 0.001) {
			n_acc += (rel / dist) * puff;
		}
	}

	density = clamp(density, 0.0, 1.0);
	float dissolve = mix(0.16, 0.96, smoothstep(0.10, 1.0, t));
	float edge_val = clamp((density - dissolve) / 0.30, 0.0, 1.0);
	if (edge_val <= 0.001) {
		return vec4(0.0);
	}

	float bayer = bayer_4x4(cur_cell);
	if (smoke_dither_fade && edge_val < bayer) {
		return vec4(0.0);
	}

	vec2 cn = (length(n_acc) > 0.001) ? normalize(n_acc) : vec2(0.0);
	float lit = clamp(dot(cn, v_light_dir_local) * 0.5 + 0.5, 0.0, 1.0);
	float tone = step(0.42 + (bayer - 0.5) * 0.38, lit);
	vec3 s_rgb = mix(smoke_color_dark.rgb, smoke_color_light.rgb, tone);

	float alpha_fade = 1.0 - smoothstep(0.45, 1.0, t);
	float s_alpha = smoke_opacity * alpha_fade * (smoke_dither_fade ? 1.0 : edge_val);
	return vec4(s_rgb, s_alpha);
}

vec4 blend_over(vec4 dst, vec4 src) {
	float out_a = src.a + dst.a * (1.0 - src.a);
	if (out_a <= 0.0001) {
		return vec4(0.0);
	}
	vec3 out_rgb = (src.rgb * src.a + dst.rgb * dst.a * (1.0 - src.a)) / out_a;
	return vec4(out_rgb, out_a);
}

void vertex() {
	v_modulate = COLOR;
	vec2 axis_x = normalize(MODEL_MATRIX[0].xy);
	vec2 axis_y = normalize(MODEL_MATRIX[1].xy);
	vec2 l_world = vec2(cos(light_angle), sin(light_angle));
	v_light_dir_local = normalize(vec2(dot(l_world, axis_x), dot(l_world, axis_y)));
}


// Warped angular fracture planes so host rock reads as craggy broken stone (not smooth blobs or crystal tiles)
void eval_angular_rock(vec2 pat_pos, float s, out vec2 out_n, out float out_bias) {
	float r_ang = s * 1.41 + 0.52;
	float rc = cos(r_ang);
	float rs = sin(r_ang);
	mat2 r_rot = mat2(vec2(rc, rs), vec2(-rs, rc));
	mat2 r_rot_inv = mat2(vec2(rc, -rs), vec2(rs, rc));

	vec2 warp = vec2(
		fbm_grad(pat_pos * 0.025 + vec2(4.1, -2.3), s + 13.0) - 0.5,
		fbm_grad(pat_pos * 0.025 + vec2(-6.7, 5.9), s + 29.0) - 0.5
	) * rock_warp_strength;

	vec2 p = r_rot * ((pat_pos + warp) / max(rock_plane_scale, 18.0));
	vec2 cell_base = floor(p);

	float rd1 = 99.0;
	vec2 f_n_r = vec2(0.0);
	float f_bias = 0.0;

	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 cid = cell_base + vec2(float(i), float(j));
			vec2 rnd = hash22(cid, s + 19.0);
			float row_sh = mod(cid.y, 2.0) * 0.28 - 0.14;
			vec2 pt = cid + vec2(0.18 + 0.64 * rnd.x + row_sh, 0.18 + 0.64 * rnd.y);
			vec2 diff = p - pt;
			float d = 0.64 * length(diff) + 0.36 * (abs(diff.x) + abs(diff.y)) * 0.78;
			if (d < rd1) {
				rd1 = d;
				float af = hash12(cid + vec2(11.0, 23.0), s + 41.0) * 6.2831853;
				float tilt = 0.22 + 0.34 * hash12(cid + vec2(5.0, 7.0), s + 53.0);
				f_n_r = vec2(cos(af), sin(af)) * tilt;
				f_bias = (hash12(cid + vec2(31.0, 17.0), s + 71.0) - 0.5) * 0.10;
			}
		}
	}

	out_n = r_rot_inv * (f_n_r * rock_facet_strength);
	out_bias = f_bias;
}

vec3 eval_craters_uv(vec2 pat_pos, float s, float edge_height) {
	if (crater_chance <= 0.001 || edge_height <= 0.16) {
		return vec3(0.0);
	}
	float c_size = max(crater_cell_size, 22.0);
	float ang = s * 1.83 + 0.55;
	float cs = cos(ang);
	float sn = sin(ang);
	mat2 c_rot = mat2(vec2(cs, sn), vec2(-sn, cs));
	mat2 c_rot_inv = mat2(vec2(cs, -sn), vec2(sn, cs));

	vec2 p = c_rot * (pat_pos / c_size);
	vec2 n = floor(p);
	vec2 best_n = vec2(0.0);
	float best_ao = 0.0;
	float best_u = 99.0;

	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 cell_id = n + vec2(float(i), float(j));
			if (hash12(cell_id + vec2(17.3, 41.9), s + 31.0) > crater_chance) {
				continue;
			}
			vec2 pt = 0.22 + 0.56 * hash22(cell_id, s + 31.0);
			vec2 center_local = c_rot_inv * ((cell_id + pt) * c_size);
			float r_world = mix(0.22, 0.36, hash12(cell_id + vec2(63.1, 13.7), s + 31.0)) * c_size;
			float ell = mix(0.80, 1.0, hash12(cell_id + vec2(9.2, 55.4), s + 31.0));
			vec2 rel = c_rot * (pat_pos - center_local);
			vec2 crater_uv = vec2(rel.x, rel.y / ell) / max(r_world, 1.0);
			float u = length(crater_uv);
			if (u < 1.26 && u < best_u) {
				best_u = u;
				vec2 uv_dir = c_rot_inv * ((u > 0.0001) ? (crater_uv / u) : vec2(0.0));
				if (u < 1.0) {
					best_n = -uv_dir * smoothstep(0.14, 0.90, u) * crater_depth;
					best_ao = (1.0 - u * u) * crater_cavity_ao;
				} else {
					float rt = (u - 1.0) / 0.26;
					best_n = uv_dir * sin(rt * 3.14159) * (1.0 - rt) * crater_rim_strength;
					best_ao = 0.0;
				}
			}
		}
	}
	float mask = smoothstep(0.16, 0.48, edge_height);
	return vec3(best_n * mask, best_ao * mask);
}

// Small shiny faceted metallic ores scattered across the rock (rotated + hex-staggered, ZERO outlines)
void eval_scattered_ores(
	vec2 pat_pos, float s, float edge_height,
	out float out_type, out vec2 out_n, out float out_bias
) {
	out_type = 0.0;
	out_n = vec2(0.0);
	out_bias = 0.0;

	if (edge_height <= 0.14) {
		return;
	}

	float c_sz = max(ore_cell_size, 18.0);
	float o_ang = s * 2.37 + 1.15;
	float oc = cos(o_ang);
	float os = sin(o_ang);
	mat2 o_rot = mat2(vec2(oc, os), vec2(-os, oc));
	mat2 o_rot_inv = mat2(vec2(oc, -os), vec2(os, oc));

	vec2 p = o_rot * (pat_pos / c_sz);
	vec2 cell_base = floor(p);
	float best_d = 99.0;

	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 cid = cell_base + vec2(float(i), float(j));
			if (hash12(cid + vec2(13.7, 29.1), s + 37.0) > ore_chance) {
				continue;
			}
			vec2 rnd = hash22(cid, s + 17.0);
			float row_sh = mod(cid.y, 2.0) * 0.30 - 0.15;
			vec2 pt = cid + vec2(0.24 + 0.52 * rnd.x + row_sh, 0.24 + 0.52 * rnd.y);
			vec2 rel = o_rot_inv * ((p - pt) * c_sz);

			float c_ang = hash12(cid + vec2(41.0, 7.0), s + 61.0) * 6.2831853;
			float ca = cos(c_ang);
			float sa = sin(c_ang);
			vec2 loc = vec2(ca * rel.x + sa * rel.y, -sa * rel.x + ca * rel.y);

			bool is_pointy = hash12(cid + vec2(3.1, 51.9), s + 83.0) < pointy_ratio;
			float sz = min((3.8 + 3.0 * hash12(cid + vec2(19.0, 43.0), s + 97.0)) * ore_size_scale, c_sz * 0.30);

			float bw = sz * (0.85 + 0.28 * hash12(cid + vec2(9.0, 12.0), s + 23.0));
			float bh = sz * (0.78 + 0.26 * hash12(cid + vec2(21.0, 33.0), s + 29.0));

			float d_main = is_pointy
				? (abs(loc.x) / (sz * 1.38) + abs(loc.y) / (sz * 0.70))
				: max(abs(loc.x) / bw, abs(loc.y) / bh);

			bool has_bud = hash12(cid + vec2(55.0, 11.0), s + 149.0) < 0.55;
			vec2 loc2 = loc - vec2(sz * 0.72, sz * 0.42);
			float d_sub = 99.0;
			if (has_bud) {
				d_sub = is_pointy
					? (abs(loc2.x * 0.86 - loc2.y * 0.50) / (sz * 0.85) + abs(loc2.x * 0.50 + loc2.y * 0.86) / (sz * 0.46))
					: max(abs(loc2.x) / (bw * 0.62), abs(loc2.y) / (bh * 0.62));
			}

			bool use_sub = d_sub < d_main;
			float d_final = min(d_main, d_sub);

			if (d_final < 1.0 && d_final < best_d) {
				best_d = d_final;
				vec2 lp = use_sub ? loc2 : loc;
				vec2 fn_loc;
				if (is_pointy) {
					fn_loc = vec2((lp.x >= 0.0 ? 1.0 : -1.0) * 0.82, (lp.y >= 0.0 ? 1.0 : -1.0) * 0.95);
				} else {
					if (lp.y < -0.577 * abs(lp.x)) {
						fn_loc = vec2(0.08, -0.80);
					} else if (lp.x < 0.0) {
						fn_loc = vec2(-0.82, 0.46);
					} else {
						fn_loc = vec2(0.82, 0.46);
					}
				}

				out_n = vec2(ca * fn_loc.x - sa * fn_loc.y, sa * fn_loc.x + ca * fn_loc.y);
				out_bias = (hash12(cid + vec2(2.0, 8.0), s + 11.0) - 0.5) * 0.14;

				float gold_roll = hash12(cid + vec2(77.3, 19.8), s + 131.0);
				bool is_gold = (gold_ore_ratio > 0.001) && (
					gold_roll < gold_ore_ratio
					|| (use_sub && gold_roll < min(gold_ore_ratio * 1.40, 0.90))
				);
				out_type = is_gold ? 2.0 : 1.0;
			}
		}
	}
}

vec3 sample_pal4(float idx, vec4 c0, vec4 c1, vec4 c2, vec4 c3) {
	if (idx < 0.5) return c0.rgb;
	if (idx < 1.5) return c1.rgb;
	if (idx < 2.5) return c2.rgb;
	return c3.rgb;
}

void fragment() {
	vec2 tex_res = vec2(textureSize(TEXTURE, 0));
	vec2 q_cell = floor(UV * tex_res);
	vec2 q_uv = (q_cell + 0.5) / tex_res;

	float texel_world = max(art_pixel_world, 1.0);
	vec2 q_pos = (q_uv - 0.5) * (render_half_size * 2.0);
	vec2 cur_cell = floor(q_pos / texel_world);

	vec4 debris_back;
	vec4 debris_front;
	eval_break_debris(cur_cell, texel_world, debris_back, debris_front);
	vec4 smoke = eval_smoke_cloud(q_pos, cur_cell);

	vec4 shape_data = hide_rock ? vec4(0.0) : texture(TEXTURE, q_uv);

	if (shape_data.a < 0.5) {
		vec4 fx = blend_over(blend_over(debris_back, smoke), debris_front);
		if (fx.a < 0.02) {
			discard;
		}
		NORMAL_MAP = vec3(0.5, 0.5, 1.0);
		COLOR = vec4(fx.rgb * v_modulate.rgb, fx.a * v_modulate.a);
	} else {
		vec2 pat_pos = q_pos + pattern_origin_offset;
		vec2 dither_cell = floor(pat_pos / texel_world);

		vec2 poly_n = (shape_data.rg * 2.0 - 1.0) * facet_normal_strength;
		float edge_height = shape_data.b;

		vec2 rock_fn;
		float rock_fbias;
		eval_angular_rock(pat_pos, seed, rock_fn, rock_fbias);

		float h_rock = fbm_grad(pat_pos * 0.032, seed + 5.0);
		vec3 crater = eval_craters_uv(pat_pos, seed, edge_height);

		float ore_type;
		vec2 ore_n;
		float ore_bias;
		eval_scattered_ores(pat_pos, seed, edge_height, ore_type, ore_n, ore_bias);

		float crack_val = 0.0;
		vec2 crack_wall_n = vec2(0.0);
		float chunk_albedo_bias = 0.0;
		if (has_crack_map) {
			vec4 cdata = texture(crack_map, q_uv);
			crack_val = cdata.r;
			crack_wall_n = cdata.gb * 2.0 - 1.0;
			chunk_albedo_bias = (cdata.a - 0.5) * 0.6;
		}
		float wall_mask = smoothstep(0.10, 0.50, crack_val) * (1.0 - smoothstep(0.68, 0.88, crack_val));
		vec2 crack_n = crack_wall_n * crack_bevel_strength * smoothstep(0.08, 0.45, crack_val);

		vec3 normal;
		if (ore_type > 0.5) {
			normal = normalize(vec3(poly_n * 0.42 + ore_n * 1.05 + crack_n * 0.5, 0.84));
		} else {
			normal = normalize(vec3(poly_n + rock_fn + crater.xy + crack_n, 0.96));
		}

		vec3 light_dir = normalize(vec3(v_light_dir_local, light_elevation));
		float ndotl = clamp((dot(normal, light_dir) + 0.14) / 1.14, 0.0, 1.0);

		vec3 half_vec = normalize(light_dir + vec3(0.0, 0.0, 1.0));
		float ndoth = max(dot(normal, half_vec), 0.0);
		float spec_ore = pow(ndoth, 9.0);
		float spec_glint = pow(ndoth, 22.0);
		float crack_spec = pow(ndoth, crack_shininess) * crack_specular_strength * wall_mask;

		vec3 base_rgb;
		if (ore_type > 1.5) {
			// Small shiny faceted Gold ore (Bayer dithered, zero outline)
			float g_shade = clamp((ndotl * 0.78 + spec_ore * 0.65 + ore_bias - 0.10) / 0.78, 0.0, 0.9999);
			base_rgb = sample_pal4(quantize_bayer(g_shade, 4, ore_bayer_strength, dither_cell), gold_shadow, gold_mid, gold_bright, gold_glint);
			if (spec_glint > 0.34) {
				base_rgb = gold_glint.rgb;
			}
		} else if (ore_type > 0.5) {
			// Small shiny faceted Silver-Gray ore (Bayer dithered, zero outline)
			float s_shade = clamp((ndotl * 0.78 + spec_ore * 0.62 + ore_bias - 0.10) / 0.78, 0.0, 0.9999);
			base_rgb = sample_pal4(quantize_bayer(s_shade, 4, ore_bayer_strength, dither_cell), silver_shadow, silver_mid, silver_bright, silver_glint);
			if (spec_glint > 0.38) {
				base_rgb = silver_glint.rgb;
			}
		} else {
			// Angular dark matte rocky asteroid surface (4x4 Bayer ordered dithering, zero shine)
			float r_shade = ndotl * 0.90 + rock_fbias + (h_rock - 0.5) * 0.12 + chunk_albedo_bias - crater.z + crack_spec * 0.35;
			r_shade = clamp((r_shade - 0.12) / 0.84, 0.0, 0.9999);
			base_rgb = sample_pal4(quantize_bayer(r_shade, 4, bayer_dither_strength, dither_cell), rock_deep, rock_shadow, rock_mid, rock_highlight);
		}

		float trough_mask = step(0.68, crack_val);
		vec3 final_rgb = mix(base_rgb, crack_trough_color.rgb, trough_mask);
		final_rgb = mix(final_rgb, crack_specular_color.rgb, clamp(crack_spec * 0.60, 0.0, 0.80) * (1.0 - trough_mask));

		final_rgb = mix(final_rgb, smoke.rgb, smoke.a);
		final_rgb = mix(final_rgb, debris_front.rgb, debris_front.a);

		vec3 rock_nmap = vec3(normal.x, -normal.y, max(normal.z, 0.15)) * 0.5 + 0.5;
		NORMAL_MAP = mix(rock_nmap, vec3(0.5, 0.5, 1.0), clamp(debris_front.a + smoke.a * 0.5, 0.0, 1.0));
		COLOR = vec4(final_rgb * v_modulate.rgb, v_modulate.a);
	}
}
