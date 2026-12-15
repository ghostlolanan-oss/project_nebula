shader_type canvas_item;

// ============================================================================
// Dark Blue Round Reflective Ice Asteroid Shader (Drop-in for asteroid.gd)
// Smoothly fused rounded sapphire-cobalt ice domes with glossy curved
// specular reflection pools and cool back-rim catchlight.
// ============================================================================

group_uniforms Dark_Blue_Ice_Palette;
uniform vec4 ice_abyss : source_color = vec4(0.031, 0.063, 0.157, 1.0);     // #081028 midnight navy shadow
uniform vec4 ice_sapphire : source_color = vec4(0.067, 0.153, 0.349, 1.0);  // #112759 deep dark sapphire
uniform vec4 ice_cobalt : source_color = vec4(0.118, 0.286, 0.569, 1.0);    // #1e4991 rich dark cobalt ice
uniform vec4 ice_sheen : source_color = vec4(0.235, 0.510, 0.792, 1.0);     // #3c82ca reflective blue sheen
uniform vec4 reflect_halo : source_color = vec4(0.580, 0.880, 0.990, 1.0);  // #94e0fc glossy cyan reflection ring
uniform vec4 reflect_core : source_color = vec4(0.940, 0.990, 1.000, 1.0);  // #f0fcff crisp specular mirror spot
uniform vec4 back_rim_color : source_color = vec4(0.190, 0.440, 0.720, 1.0);
uniform float shadow_border : hint_range(0.05, 0.55) = 0.15;
uniform float highlight_border : hint_range(0.50, 1.15) = 0.88;
uniform float dither_band_width : hint_range(0.0, 0.40) = 0.18;

group_uniforms Rounded_Glass_Domes;
uniform float facet_normal_strength : hint_range(0.3, 2.0) = 1.05;
uniform float dome_cell_size : hint_range(32.0, 96.0) = 62.0;
uniform float dome_blend_sharpness : hint_range(3.0, 14.0) = 7.5;
uniform float dome_normal_strength : hint_range(0.2, 1.5) = 0.80;
uniform float gloss_halo_threshold : hint_range(0.10, 0.65) = 0.26;
uniform float gloss_core_threshold : hint_range(0.25, 0.85) = 0.52;
uniform float light_elevation : hint_range(0.15, 1.5) = 0.56;

group_uniforms Progressive_Specular_Cracks;
uniform bool has_crack_map = false;
uniform sampler2D crack_map : filter_nearest, repeat_disable;
uniform vec4 crack_trough_color : source_color = vec4(0.015, 0.035, 0.105, 1.0);
uniform vec4 crack_specular_color : source_color = vec4(0.68, 0.92, 1.00, 1.0);
uniform float crack_bevel_strength : hint_range(0.2, 3.0) = 1.35;
uniform float crack_specular_strength : hint_range(0.0, 2.0) = 1.10;
uniform float crack_shininess : hint_range(4.0, 48.0) = 18.0;

group_uniforms Break_Debris_Particles;
uniform int debris_count : hint_range(0, 40) = 18;
uniform vec4 debris_color : source_color = vec4(0.42, 0.76, 0.98, 1.0);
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
uniform vec4 smoke_color_light : source_color = vec4(0.46, 0.74, 0.94, 1.0);
uniform vec4 smoke_color_dark : source_color = vec4(0.10, 0.22, 0.44, 1.0);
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


// Smooth-max metaball spherical domes for sleek fused rounded ice lobes
void eval_round_domes(
	vec2 pat_pos, float s,
	out vec2 out_n, out float out_h, out float out_crease
) {
	float c_sz = max(dome_cell_size, 24.0);
	vec2 p = pat_pos / c_sz;
	vec2 cell_base = floor(p);

	float sum_exp = 0.00001;
	vec2 w_n = vec2(0.0);
	float max_h = -1.0;
	float sec_h = -1.0;

	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 cid = cell_base + vec2(float(i), float(j));
			vec2 rnd = hash22(cid, s + 13.0);
			vec2 pt = cid + 0.20 + 0.60 * rnd;
			float rad = 0.68 + 0.28 * hash12(cid + vec2(17.0, 31.0), s + 22.0);
			vec2 dxy = (p - pt) / rad;
			float r2 = dot(dxy, dxy);
			if (r2 < 1.0) {
				float h = sqrt(max(0.0, 1.0 - r2)) * rad;
				float w = exp(dome_blend_sharpness * h);
				sum_exp += w;
				w_n += dxy * 0.95 * w;
				if (h > max_h) {
					sec_h = max_h;
					max_h = h;
				} else if (h > sec_h) {
					sec_h = h;
				}
			}
		}
	}

	out_n = (w_n / sum_exp) * dome_normal_strength;
	out_h = max(max_h, 0.0);
	out_crease = smoothstep(0.10, 0.0, max(max_h - sec_h, 0.0)) * step(0.08, sec_h) * 0.16;
}

vec3 sample_dark_ice(float idx) {
	if (idx < 0.5) return ice_abyss.rgb;
	if (idx < 1.5) return ice_sapphire.rgb;
	if (idx < 2.5) return ice_cobalt.rgb;
	return ice_sheen.rgb;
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

		vec2 dome_n;
		float dome_h;
		float dome_crease;
		eval_round_domes(pat_pos, seed, dome_n, dome_h, dome_crease);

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

		vec3 normal = normalize(vec3(
			poly_n.x + dome_n.x + crack_wall_n.x * crack_bevel_strength * smoothstep(0.08, 0.45, crack_val),
			poly_n.y + dome_n.y + crack_wall_n.y * crack_bevel_strength * smoothstep(0.08, 0.45, crack_val),
			0.96
		));

		vec3 light_dir = normalize(vec3(v_light_dir_local, light_elevation));
		float ndotl = clamp((dot(normal, light_dir) + 0.08) / 1.08, 0.0, 1.0);

		vec3 half_vec = normalize(light_dir + vec3(0.0, 0.0, 1.0));
		float ndoth = max(dot(normal, half_vec), 0.0);

		float gloss_band = pow(ndoth, 11.0);
		float gloss_spot = pow(ndoth, 38.0);
		float fresnel_rim = smoothstep(0.45, 0.04, edge_height) * pow(max(1.0 - normal.z, 0.0), 0.85) * 0.50;
		float crack_spec = pow(ndoth, crack_shininess) * crack_specular_strength * wall_mask;

		float shade = ndotl * 0.78 + dome_h * 0.14 - dome_crease + chunk_albedo_bias + gloss_band * 0.30 + fresnel_rim * 0.42 + crack_spec * 0.35;
		shade = clamp((shade - shadow_border) / max(highlight_border - shadow_border, 0.05), 0.0, 0.9999);

		vec3 base_rgb = sample_dark_ice(quantize_dither(shade, 4, dither_band_width, dither_cell));

		// Crisp curved mirror-like specular reflection pools on rounded ice domes
		if (gloss_spot > gloss_core_threshold) {
			base_rgb = reflect_core.rgb;
		} else if (gloss_spot > gloss_halo_threshold) {
			base_rgb = reflect_halo.rgb;
		} else {
			// Subtle translucent rim bounce along curved dark-blue shadow edge
			float back_ndot = clamp(-(normal.x * light_dir.x + normal.y * light_dir.y) * 0.65 + (1.0 - normal.z) * 0.55, 0.0, 1.0);
			if (edge_height < 0.20 && back_ndot > 0.62) {
				base_rgb = back_rim_color.rgb;
			}
		}

		float trough_mask = step(0.68, crack_val);
		vec3 final_rgb = mix(base_rgb, crack_trough_color.rgb, trough_mask);
		final_rgb = mix(final_rgb, crack_specular_color.rgb, clamp(crack_spec * 0.75, 0.0, 0.90) * (1.0 - trough_mask));

		final_rgb = mix(final_rgb, smoke.rgb, smoke.a);
		final_rgb = mix(final_rgb, debris_front.rgb, debris_front.a);

		vec3 rock_nmap = vec3(normal.x, -normal.y, max(normal.z, 0.15)) * 0.5 + 0.5;
		NORMAL_MAP = mix(rock_nmap, vec3(0.5, 0.5, 1.0), clamp(debris_front.a + smoke.a * 0.5, 0.0, 1.0));
		COLOR = vec4(final_rgb * v_modulate.rgb, v_modulate.a);
	}
}
