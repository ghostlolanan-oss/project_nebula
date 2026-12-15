shader_type canvas_item;

// ============================================================================
// Volcanic Obsidian Glass Asteroid Shader (Drop-in for asteroid.gd Polygon2D)
// Domain-warped conchoidal chipped glass cleavages, pitch-black volcanic body,
// razor-sharp specular slashes, violet-silver fracture edges, and subtle rim.
// ============================================================================

group_uniforms Obsidian_Palette;
uniform vec4 obs_pitch : source_color = vec4(0.039, 0.035, 0.063, 1.0);       // #0a0910 pitch obsidian
uniform vec4 obs_dark : source_color = vec4(0.090, 0.078, 0.145, 1.0);        // #171425 deep volcanic glass
uniform vec4 obs_mid : source_color = vec4(0.176, 0.153, 0.267, 1.0);         // #2d2744 smoky obsidian slate
uniform vec4 obs_sheen : source_color = vec4(0.341, 0.302, 0.486, 1.0);       // #574d7c glossy violet-slate sheen
uniform vec4 spec_mid_color : source_color = vec4(0.560, 0.520, 0.760, 1.0);  // #8f85c2 glass specular halo
uniform vec4 spec_bright_color : source_color = vec4(0.910, 0.890, 1.000, 1.0); // #e8e3ff razor mirror glint
uniform vec4 ridge_lit_color : source_color = vec4(0.820, 0.790, 0.980, 1.0);
uniform vec4 ridge_mid_color : source_color = vec4(0.310, 0.270, 0.460, 1.0);
uniform vec4 ridge_dark_color : source_color = vec4(0.025, 0.020, 0.045, 1.0);
uniform vec4 rim_lit_color : source_color = vec4(0.640, 0.600, 0.850, 1.0);
uniform vec4 rim_dark_color : source_color = vec4(0.125, 0.110, 0.195, 1.0);
uniform float shadow_border : hint_range(0.05, 0.50) = 0.14;
uniform float highlight_border : hint_range(0.50, 1.15) = 0.86;
uniform float dither_band_width : hint_range(0.0, 0.30) = 0.07;

group_uniforms Conchoidal_Glass_Facets;
uniform float facet_normal_strength : hint_range(0.3, 2.0) = 0.92;
uniform float flake_scale_x : hint_range(24.0, 80.0) = 46.0;
uniform float flake_scale_y : hint_range(18.0, 64.0) = 31.0;
uniform float warp_strength : hint_range(0.0, 42.0) = 26.0;
uniform float flake_tilt_strength : hint_range(0.2, 1.5) = 0.85;
uniform float ridge_width : hint_range(0.03, 0.20) = 0.095;
uniform float ripple_strength : hint_range(0.0, 0.15) = 0.065;
uniform float light_elevation : hint_range(0.15, 1.5) = 0.52;

group_uniforms Progressive_Specular_Cracks;
uniform bool has_crack_map = false;
uniform sampler2D crack_map : filter_nearest, repeat_disable;
uniform vec4 crack_trough_color : source_color = vec4(0.015, 0.010, 0.030, 1.0);
uniform vec4 crack_specular_color : source_color = vec4(0.86, 0.82, 1.00, 1.0);
uniform float crack_bevel_strength : hint_range(0.2, 3.0) = 1.35;
uniform float crack_specular_strength : hint_range(0.0, 2.0) = 1.10;
uniform float crack_shininess : hint_range(4.0, 48.0) = 18.0;

group_uniforms Break_Debris_Particles;
uniform int debris_count : hint_range(0, 40) = 18;
uniform vec4 debris_color : source_color = vec4(0.58, 0.54, 0.78, 1.0);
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
uniform vec4 smoke_color_light : source_color = vec4(0.46, 0.42, 0.58, 1.0);
uniform vec4 smoke_color_dark : source_color = vec4(0.14, 0.12, 0.22, 1.0);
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

// Smooth C2 gradient noise (eliminates axis-aligned value_noise grid ridges)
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

float bayer_4x4(vec2 cell) {
	vec2 p = mod(floor(cell), 4.0);
	vec2 p2 = mod(p, 2.0);
	vec2 p4 = floor(p * 0.5);
	float b2 = p2.x * 2.0 + p2.y * 3.0 - 4.0 * p2.x * p2.y;
	float b4 = p4.x * 2.0 + p4.y * 3.0 - 4.0 * p4.x * p4.y;
	return (b2 * 4.0 + b4 + 0.5) / 16.0;
}

float quantize_dither(float shade, int steps, float dither_w, vec2 dither_cell) {
	float bands = float(max(steps - 1, 1));
	float scaled = clamp(shade, 0.0, 0.9999) * bands;
	float base_idx = floor(scaled);
	float frac = fract(scaled);
	float checker = mod(dither_cell.x + dither_cell.y, 2.0);
	float half_d = dither_w * 0.5;
	float final_idx = base_idx;
	if (frac > 0.5 + half_d) {
		final_idx = base_idx + 1.0;
	} else if (frac > 0.5 - half_d) {
		final_idx = base_idx + checker;
	}
	return clamp(final_idx, 0.0, bands);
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


void eval_obsidian_flakes(
	vec2 pat_pos, float s,
	out vec2 out_n, out float out_ridge, out float out_ripple, out float out_bias
) {
	float o_ang = s * 1.91 + 0.77;
	float oc = cos(o_ang);
	float os = sin(o_ang);
	mat2 o_rot = mat2(vec2(oc, os), vec2(-os, oc));
	mat2 o_rot_inv = mat2(vec2(oc, -os), vec2(os, oc));

	vec2 warp = vec2(
		fbm_grad(pat_pos * 0.022 + vec2(5.1, -3.4), s + 11.0) - 0.5,
		fbm_grad(pat_pos * 0.022 + vec2(-7.3, 6.2), s + 29.0) - 0.5
	) * warp_strength;

	vec2 rp = o_rot * (pat_pos + warp);
	vec2 p = vec2(rp.x / max(flake_scale_x, 16.0), rp.y / max(flake_scale_y, 16.0));
	vec2 cell_base = floor(p);

	float d1 = 99.0;
	float d2 = 99.0;
	vec2 f_n_rot = vec2(0.0);
	vec2 f_diff = vec2(0.0);
	float f_bias = 0.0;

	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 cid = cell_base + vec2(float(i), float(j));
			vec2 rnd = hash22(cid, s + 43.0);
			float row_sh = mod(cid.y, 2.0) * 0.34 - 0.17;
			vec2 pt = cid + vec2(0.18 + 0.64 * rnd.x + row_sh, 0.18 + 0.64 * rnd.y);
			vec2 diff = p - pt;
			float d = length(diff);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				float af = hash12(cid + vec2(11.0, 23.0), s + 59.0) * 6.2831853;
				float tilt = 0.28 + 0.42 * hash12(cid + vec2(5.0, 7.0), s + 71.0);
				f_n_rot = vec2(cos(af), sin(af)) * tilt;
				f_diff = diff;
				f_bias = (hash12(cid + vec2(31.0, 17.0), s + 89.0) - 0.5) * 0.12;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}

	// Combine flat cleavage tilt + subtle concave conchoidal shell scoop curvature
	vec2 combined_rot = f_n_rot * flake_tilt_strength - f_diff * 0.34;
	out_n = o_rot_inv * combined_rot;
	out_ridge = smoothstep(ridge_width, 0.012, d2 - d1);
	out_ripple = sin(d1 * 18.0) * ripple_strength * smoothstep(0.12, 0.65, d1);
	out_bias = f_bias;
}

vec3 sample_obsidian(float idx) {
	if (idx < 0.5) return obs_pitch.rgb;
	if (idx < 1.5) return obs_dark.rgb;
	if (idx < 2.5) return obs_mid.rgb;
	return obs_sheen.rgb;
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

		vec2 flake_n;
		float ridge_raw;
		float scoop_ripple;
		float flake_bias;
		eval_obsidian_flakes(pat_pos, seed, flake_n, ridge_raw, scoop_ripple, flake_bias);
		float ridge_mask = ridge_raw * smoothstep(0.06, 0.28, edge_height);

		float crack_val = 0.0;
		vec2 crack_wall_n = vec2(0.0);
		float chunk_albedo_bias = 0.0;
		if (has_crack_map) {
			vec4 cdata = texture(crack_map, q_uv);
			crack_val = cdata.r;
			crack_wall_n = cdata.gb * 2.0 - 1.0;
			chunk_albedo_bias = (cdata.a - 0.5) * 0.55;
		}
		float wall_mask = smoothstep(0.10, 0.50, crack_val) * (1.0 - smoothstep(0.68, 0.88, crack_val));
		vec2 crack_n = crack_wall_n * crack_bevel_strength * smoothstep(0.08, 0.45, crack_val);

		vec3 normal = normalize(vec3(poly_n + flake_n + crack_n, 0.94));
		vec3 light_dir = normalize(vec3(v_light_dir_local, light_elevation));
		float ndotl = clamp(dot(normal, light_dir), 0.0, 1.0);

		vec3 half_vec = normalize(light_dir + vec3(0.0, 0.0, 1.0));
		float ndoth = max(dot(normal, half_vec), 0.0);

		float spec_broad = pow(ndoth, 14.0) * 0.28;
		float spec_slash = pow(ndoth, 42.0);
		float rim_fresnel = smoothstep(0.30, 0.02, edge_height) * pow(max(1.0 - normal.z, 0.0), 0.72) * 0.58;
		float crack_spec = pow(ndoth, crack_shininess) * crack_specular_strength * wall_mask;

		float shade = ndotl * 0.56 + flake_bias + scoop_ripple + chunk_albedo_bias + spec_broad + rim_fresnel * 0.36 + crack_spec * 0.35;
		shade = clamp((shade - shadow_border) / max(highlight_border - shadow_border, 0.05), 0.0, 0.9999);

		vec3 base_rgb = sample_obsidian(quantize_dither(shade, 4, dither_band_width, dither_cell));

		// Razor mirror specular slashes on chipped volcanic glass planes
		if (spec_slash > 0.50) {
			base_rgb = spec_bright_color.rgb;
		} else if (spec_slash > 0.26) {
			base_rgb = spec_mid_color.rgb;
		}

		// Crisp chipped-glass cleavage edges
		if (ridge_mask > 0.44 && ndotl > 0.40) {
			base_rgb = ridge_lit_color.rgb;
		} else if (ridge_mask > 0.48 && ndotl > 0.16) {
			base_rgb = ridge_mid_color.rgb;
		} else if (ridge_mask > 0.50 && ndotl <= 0.16) {
			base_rgb = ridge_dark_color.rgb;
		}

		// Subtle glassy silhouette edge so pitch-black obsidian stays readable over dark space
		if (edge_height < 0.11 && ndotl > 0.48) {
			base_rgb = rim_lit_color.rgb;
		} else if (edge_height < 0.08 && ndotl <= 0.48) {
			base_rgb = rim_dark_color.rgb;
		}

		float trough_mask = step(0.68, crack_val);
		vec3 final_rgb = mix(base_rgb, crack_trough_color.rgb, trough_mask);
		final_rgb = mix(final_rgb, crack_specular_color.rgb, clamp(crack_spec * 0.78, 0.0, 0.92) * (1.0 - trough_mask));

		final_rgb = mix(final_rgb, smoke.rgb, smoke.a);
		final_rgb = mix(final_rgb, debris_front.rgb, debris_front.a);

		vec3 rock_nmap = vec3(normal.x, -normal.y, max(normal.z, 0.15)) * 0.5 + 0.5;
		NORMAL_MAP = mix(rock_nmap, vec3(0.5, 0.5, 1.0), clamp(debris_front.a + smoke.a * 0.5, 0.0, 1.0));
		COLOR = vec4(final_rgb * v_modulate.rgb, v_modulate.a);
	}
}
