shader_type canvas_item;

// ============================================================================
// Chunk-Based Soft-Poly Asteroid Shader with UV Cracks, Craters, Debris & Smoke
// ============================================================================

group_uniforms Color_Ramp_And_Dither;
uniform bool use_color_ramp = false;
uniform sampler2D color_ramp : source_color, filter_nearest, repeat_disable;
uniform int color_steps : hint_range(2, 8) = 3;

// Default 3-tone screenshot palette (active when use_color_ramp is OFF)
uniform vec4 color_shadow : source_color = vec4(0.208, 0.133, 0.149, 1.0);    // #352226
uniform vec4 color_mid : source_color = vec4(0.498, 0.220, 0.196, 1.0);       // #7F3832
uniform vec4 color_highlight : source_color = vec4(0.871, 0.631, 0.400, 1.0); // #DEA166

uniform float shadow_border : hint_range(0.05, 0.55) = 0.27;
uniform float highlight_border : hint_range(0.45, 0.98) = 0.79;
uniform float dither_band_width : hint_range(0.0, 0.45) = 0.22;

group_uniforms Soft_Poly_And_UV_Craters;
uniform float facet_normal_strength : hint_range(0.3, 2.0) = 1.15;
uniform float hill_scale : hint_range(0.008, 0.05) = 0.020;
uniform float hill_bump : hint_range(0.0, 2.0) = 0.55;
uniform float crater_chance : hint_range(0.0, 1.0) = 0.46;
uniform float crater_cell_size : hint_range(24.0, 96.0) = 52.0;
uniform float crater_depth : hint_range(0.0, 2.5) = 1.35;
uniform float crater_rim_strength : hint_range(0.0, 1.2) = 0.45;
uniform float crater_cavity_ao : hint_range(0.0, 0.6) = 0.26;
uniform float light_elevation : hint_range(0.15, 1.5) = 0.55;

group_uniforms Progressive_Specular_Cracks;
uniform bool has_crack_map = false;
uniform sampler2D crack_map : filter_nearest, repeat_disable;
uniform vec4 crack_trough_color : source_color = vec4(0.09, 0.05, 0.07, 1.0);
uniform vec4 crack_specular_color : source_color = vec4(1.0, 0.89, 0.72, 1.0);
uniform float crack_bevel_strength : hint_range(0.2, 3.0) = 1.65;
uniform float crack_specular_strength : hint_range(0.0, 2.0) = 0.95;
uniform float crack_shininess : hint_range(4.0, 48.0) = 16.0;

group_uniforms Break_Debris_Particles;
uniform int debris_count : hint_range(0, 40) = 18;
uniform vec4 debris_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
// Fraction of debris rendered IN FRONT of asteroids (0.55 = 55% over, 45% behind)
uniform float debris_over_ratio : hint_range(0.0, 1.0) = 0.55;
uniform float debris_speed_min : hint_range(5.0, 250.0) = 32.0;
uniform float debris_speed_max : hint_range(10.0, 350.0) = 105.0;
uniform float debris_lifetime : hint_range(0.15, 3.0) = 0.85;
uniform float debris_drag : hint_range(0.0, 6.0) = 1.8;
uniform int debris_min_size_px : hint_range(1, 3) = 1;
uniform int debris_max_size_px : hint_range(1, 3) = 3;
uniform float debris_spread : hint_range(0.0, 1.0) = 0.65;
uniform float debris_origin_jitter : hint_range(0.0, 48.0) = 16.0;

group_uniforms Cloudy_Smoke_Explosion;
uniform int smoke_puff_count : hint_range(0, 14) = 8;
uniform float smoke_radius_max : hint_range(8.0, 96.0) = 42.0;
uniform float smoke_lifetime : hint_range(0.15, 2.5) = 0.75;
// Keep subtle (0.30-0.50) so puffs read as soft dusty clouds rather than solid blobs
uniform float smoke_opacity : hint_range(0.0, 1.0) = 0.42;
uniform vec4 smoke_color_light : source_color = vec4(0.84, 0.78, 0.73, 1.0);
uniform vec4 smoke_color_dark : source_color = vec4(0.39, 0.33, 0.36, 1.0);
uniform bool smoke_dither_fade = true;

// Driven per-asteroid on its duplicated ShaderMaterial by asteroid.gd
uniform float seed = 1.0;
uniform float render_half_size = 128.0;
uniform float art_pixel_world = 4.0;
uniform vec2 pattern_origin_offset = vec2(0.0, 0.0);
uniform float light_angle = -0.785398;

// Runtime FX controls (animated by asteroid.gd)
// debris_layer_filter: 0 = Both back & front, 1 = Back only, 2 = Front only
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

float bayer_4x4(vec2 cell) {
	vec2 p = mod(floor(cell), 4.0);
	vec2 p2 = mod(p, 2.0);
	vec2 p4 = floor(p * 0.5);
	float b2 = p2.x * 2.0 + p2.y * 3.0 - 4.0 * p2.x * p2.y;
	float b4 = p4.x * 2.0 + p4.y * 3.0 - 4.0 * p4.x * p4.y;
	return (b2 * 4.0 + b4 + 0.5) / 16.0;
}

float rock_hills(vec2 p, float s) {
	vec2 q = rot2d(0.73 + s * 0.41) * p;
	float n1 = value_noise(q, s + 2.1);
	float n2 = value_noise(rot2d(1.1) * (q * 1.95), s + 7.3);
	return n1 * 0.68 + n2 * 0.32;
}

vec3 eval_craters_uv(vec2 pat_pos, float s, float edge_height) {
	if (crater_chance <= 0.001 || edge_height <= 0.16) {
		return vec3(0.0);
	}
	float c_size = max(crater_cell_size, 18.0);
	mat2 c_rot = rot2d(s * 1.83 + 0.55);
	mat2 c_rot_inv = transpose(c_rot);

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
			float r_world = mix(0.24, 0.40, hash12(cell_id + vec2(63.1, 13.7), s + 31.0)) * c_size;

			float ell = mix(0.82, 1.0, hash12(cell_id + vec2(9.2, 55.4), s + 31.0));
			vec2 rel = c_rot * (pat_pos - center_local);
			vec2 crater_uv = vec2(rel.x, rel.y / ell) / max(r_world, 1.0);
			float u = length(crater_uv);

			if (u < 1.28 && u < best_u) {
				best_u = u;
				vec2 uv_dir_rot = (u > 0.0001) ? (crater_uv / u) : vec2(0.0);
				vec2 uv_dir = c_rot_inv * uv_dir_rot;

				if (u < 1.0) {
					float slope = smoothstep(0.12, 0.90, u) * crater_depth;
					best_n = -uv_dir * slope;
					best_ao = (1.0 - u * u) * crater_cavity_ao;
				} else {
					float rt = (u - 1.0) / 0.28;
					float rim_slope = sin(rt * 3.14159) * (1.0 - rt) * crater_rim_strength;
					best_n = uv_dir * rim_slope;
					best_ao = 0.0;
				}
			}
		}
	}

	float mask = smoothstep(0.16, 0.48, edge_height);
	return vec3(best_n * mask, best_ao * mask);
}

vec3 sample_palette(float u) {
	if (use_color_ramp) {
		return texture(color_ramp, vec2(clamp(u, 0.0, 1.0), 0.5)).rgb;
	}
	if (u < 0.34) {
		return color_shadow.rgb;
	} else if (u < 0.67) {
		return color_mid.rgb;
	}
	return color_highlight.rgb;
}

// Evaluates 1-3 art-pixel space debris split into BACK (behind rock) and FRONT (over rock)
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

// Evaluates subtle, billowy pixel-art smoke puffs on chunk destruction
vec4 eval_smoke_cloud(vec2 q_pos, vec2 cur_cell) {
	if (smoke_age < 0.0 || smoke_age >= smoke_lifetime || smoke_puff_count <= 0 || smoke_opacity <= 0.001) {
		return vec4(0.0);
	}

	float t = clamp(smoke_age / max(smoke_lifetime, 0.001), 0.0, 1.0);
	float expand = 1.0 - pow(1.0 - t, 2.3);
	// Automatically clamp radius inside fixed 64/128/256 bounds so clouds never clip edges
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

		// Slight staggered growth per lobe for an organic billowing silhouette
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

	// Directional starlight shading across the cloudy lobes (dithered 2-tone)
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

void fragment() {
	// 1. Snap strictly to baked art-pixel centers
	vec2 tex_res = vec2(textureSize(TEXTURE, 0));
	vec2 q_cell = floor(UV * tex_res);
	vec2 q_uv = (q_cell + 0.5) / tex_res;

	float texel_world = max(art_pixel_world, 1.0);
	vec2 q_pos = (q_uv - 0.5) * (render_half_size * 2.0);
	vec2 cur_cell = floor(q_pos / texel_world);

	// 2. Evaluate layered debris (back & front) and cloudy smoke
	vec4 debris_back;
	vec4 debris_front;
	eval_break_debris(cur_cell, texel_world, debris_back, debris_front);
	vec4 smoke = eval_smoke_cloud(q_pos, cur_cell);

	vec4 shape_data = hide_rock ? vec4(0.0) : texture(TEXTURE, q_uv);

	// 3. Empty space or FX-only overlay pass (back debris -> smoke -> front debris)
	if (shape_data.a < 0.5) {
		vec4 fx = debris_back;
		fx = blend_over(fx, smoke);
		fx = blend_over(fx, debris_front);
		if (fx.a < 0.02) {
			discard;
		}
		NORMAL_MAP = vec3(0.5, 0.5, 1.0);
		COLOR = vec4(fx.rgb * v_modulate.rgb, fx.a * v_modulate.a);
	} else {
		// 4. Solid Rock Surface
		vec2 pat_pos = q_pos + pattern_origin_offset;
		vec2 dither_cell = floor(pat_pos / texel_world);

		vec2 poly_n = (shape_data.rg * 2.0 - 1.0) * facet_normal_strength;
		float edge_height = shape_data.b;

		float h_c = rock_hills(pat_pos * hill_scale, seed);
		vec2 hill_n = vec2(0.0);
		if (hill_bump > 0.0001) {
			float h_x = rock_hills((pat_pos + vec2(texel_world, 0.0)) * hill_scale, seed);
			float h_y = rock_hills((pat_pos + vec2(0.0, texel_world)) * hill_scale, seed);
			hill_n = -vec2(h_x - h_c, h_y - h_c) * (hill_bump * 10.0);
		}

		vec3 crater = eval_craters_uv(pat_pos, seed, edge_height);

		float crack_val = 0.0;
		vec2 crack_wall_n = vec2(0.0);
		float chunk_albedo_bias = 0.0;

		if (has_crack_map) {
			vec4 cdata = texture(crack_map, q_uv);
			crack_val = cdata.r;
			crack_wall_n = cdata.gb * 2.0 - 1.0;
			chunk_albedo_bias = cdata.a - 0.5;
		}

		float wall_mask = smoothstep(0.10, 0.50, crack_val) * (1.0 - smoothstep(0.68, 0.88, crack_val));
		vec3 normal = normalize(vec3(
			poly_n.x + hill_n.x + crater.x + crack_wall_n.x * crack_bevel_strength * smoothstep(0.08, 0.45, crack_val),
			poly_n.y + hill_n.y + crater.y + crack_wall_n.y * crack_bevel_strength * smoothstep(0.08, 0.45, crack_val),
			1.0
		));

		vec3 light_dir = normalize(vec3(v_light_dir_local, light_elevation));
		float ndotl = clamp((dot(normal, light_dir) + 0.14) / 1.14, 0.0, 1.0);

		vec3 half_vec = normalize(light_dir + vec3(0.0, 0.0, 1.0));
		float crack_spec = pow(max(dot(normal, half_vec), 0.0), crack_shininess) * crack_specular_strength * wall_mask;

		float shade = ndotl + (h_c - 0.5) * 0.14 + chunk_albedo_bias - crater.z + crack_spec * 0.45;
		shade = clamp((shade - shadow_border) / max(highlight_border - shadow_border, 0.05), 0.0, 0.9999);

		int steps = use_color_ramp ? color_steps : 3;
		float bands = float(steps - 1);
		float scaled = shade * bands;
		float base_idx = floor(scaled);
		float frac = fract(scaled);

		float checker = mod(dither_cell.x + dither_cell.y, 2.0);
		float half_d = dither_band_width * 0.5;

		float final_idx = base_idx;
		if (frac > 0.5 + half_d) {
			final_idx = base_idx + 1.0;
		} else if (frac > 0.5 - half_d) {
			final_idx = base_idx + checker;
		}
		final_idx = clamp(final_idx, 0.0, bands);

		float ramp_u = (final_idx + 0.5) / float(steps);
		vec3 base_rgb = sample_palette(ramp_u);

		float trough_mask = step(0.68, crack_val);
		vec3 final_rgb = mix(base_rgb, crack_trough_color.rgb, trough_mask);
		final_rgb = mix(final_rgb, crack_specular_color.rgb, clamp(crack_spec * 0.65, 0.0, 0.85) * (1.0 - trough_mask));

		// 5. Composite subtle smoke & FOREGROUND debris cleanly OVER the rock (debris_back stays behind)
		final_rgb = mix(final_rgb, smoke.rgb, smoke.a);
		final_rgb = mix(final_rgb, debris_front.rgb, debris_front.a);

		vec3 rock_nmap = vec3(normal.x, -normal.y, max(normal.z, 0.15)) * 0.5 + 0.5;
		NORMAL_MAP = mix(rock_nmap, vec3(0.5, 0.5, 1.0), clamp(debris_front.a + smoke.a * 0.5, 0.0, 1.0));
		COLOR = vec4(final_rgb * v_modulate.rgb, v_modulate.a);
	}
}