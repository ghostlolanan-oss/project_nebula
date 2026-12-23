shader_type canvas_item;
render_mode unshaded;

// Wide canvas_width (128 px) so simmering particles can spread wide as they blow in the wind!
uniform float canvas_width = 128.0;
uniform float beam_length = 1400.0;
uniform float pixel_size : hint_range(1.0, 4.0, 1.0) = 1.0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float hit_active : hint_range(0.0, 1.0) = 0.0;
// Wind vector in trail-local space (x = across beam, y = along beam toward tip)
uniform vec2 wind_dir = vec2(0.92, 0.38);
uniform float wind_strength_px = 46.0;
uniform float seed = 1.0;

uniform vec4 col_white : source_color = vec4(1.00, 1.00, 1.00, 1.0);
uniform vec4 col_ice : source_color = vec4(0.76, 0.96, 1.00, 1.0);
uniform vec4 col_cyan : source_color = vec4(0.24, 0.80, 1.00, 1.0);
uniform vec4 col_blue : source_color = vec4(0.10, 0.44, 0.95, 0.90);

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float bayer4(vec2 p) {
	vec2 c = floor(mod(p, 4.0));
	float b0 = mod(floor(c.x * 0.5), 2.0);
	float b1 = mod(floor(c.y * 0.5), 2.0);
	float b2 = mod(c.x, 2.0);
	float b3 = mod(c.y, 2.0);
	float v = mod(b2 + b3, 2.0) * 8.0 + b3 * 4.0 + mod(b0 + b1, 2.0) * 2.0 + b1;
	return (v + 0.5) / 16.0;
}

vec4 blend_over(vec4 dst, vec4 src) {
	if (src.a <= 0.001) {
		return dst;
	}
	float out_a = src.a + dst.a * (1.0 - src.a);
	if (out_a <= 0.001) {
		return vec4(0.0);
	}
	vec3 out_rgb = (src.rgb * src.a + dst.rgb * dst.a * (1.0 - src.a)) / out_a;
	return vec4(out_rgb, out_a);
}

void fragment() {
	float ps = max(pixel_size, 1.0);
	float len_safe = max(beam_length, 8.0);
	vec2 cell = vec2(
		floor((UV.x * canvas_width) / ps),
		floor(((1.0 - UV.y) * len_safe) / ps)
	);
	float x_px = (cell.x + 0.5) * ps - canvas_width * 0.5;
	float d_px = (cell.y + 0.5) * ps;
	float ax = abs(x_px);
	float bayer = bayer4(cell);

	float t = clamp(progress, 0.0, 1.0);
	vec4 out_col = vec4(0.0);
	vec2 wdir = normalize(wind_dir + vec2(0.0001, 0.0));

	// 1. INSTANTANEOUS HYPER-VELOCITY SLUG FLASH (blinding core snaps cleanly in 0.0..0.22)
	if (t < 0.22) {
		float ft = t / 0.22;
		float core_hw = mix(6.5, 0.8, pow(ft, 0.65));
		if (ax <= core_hw + 3.0) {
			float norm_x = ax / max(core_hw, 0.5);
			vec4 bcol = vec4(0.0);
			if (norm_x < 0.42) {
				bcol = col_white;
			} else if (norm_x < 0.78) {
				bcol = col_ice;
			} else if (norm_x < 1.15 && (1.0 - ft) > bayer * 0.55) {
				bcol = col_cyan;
			}
			bcol.a *= (1.0 - smoothstep(0.45, 1.0, ft));
			out_col = blend_over(out_col, bcol);
		}
	}

	// 2. WIND-DRIFTING IONIZED AFTER-RIBBON (bends & billows gently with the wind!)
	if (t < 0.52) {
		float rt = t / 0.52;
		float gust = sin(d_px * 0.025 - TIME * 4.5 + seed * 3.1) * (2.5 + rt * 7.5);
		float ribbon_center = wdir.x * (rt * rt * wind_strength_px * 0.45) + gust;
		float r_ax = abs(x_px - ribbon_center);
		float r_hw = mix(3.4, 1.0, rt);
		if (r_ax <= r_hw && (1.0 - rt) > bayer * 0.70) {
			vec4 rcol = (r_ax < r_hw * 0.45 && rt < 0.32) ? col_ice : col_cyan;
			rcol.a = (1.0 - rt) * 0.72;
			out_col = blend_over(out_col, rcol);
		}
	}

	// 3. WIND-SWEPT SIMMERING SPARKLING PARTICLES (2 staggered wind layers spreading wide & curling!)
	float simmer_fade = 1.0 - smoothstep(0.55, 1.0, t);
	if (simmer_fade > 0.01) {
		for (int layer = 0; layer < 2; layer++) {
			float fl = float(layer);
			// Layer 0 drifts steadily with the wind; Layer 1 catches faster gusts & spreads wider!
			float speed_mult = (layer == 0) ? 0.65 : 1.18;
			float gust_wave = sin(d_px * (0.022 + fl * 0.015) + t * 4.2 + seed * (3.7 + fl * 5.0)) * (3.0 + t * 11.0);
			vec2 wind_shift = wdir * (pow(t, 1.15) * wind_strength_px * speed_mult);
			vec2 src_pos = vec2(x_px - wind_shift.x - gust_wave * 0.55, d_px - wind_shift.y);

			// Spread envelope widens cleanly over time as the wind scatters the particles!
			float spread_half_w = mix(5.5, 22.0 + fl * 14.0, pow(t, 0.72));
			float src_ax = abs(src_pos.x);
			if (src_ax <= spread_half_w) {
				vec2 cell_sz = vec2(ps * 2.5, ps * 3.0);
				vec2 sp_cell = floor(src_pos / cell_sz);
				float rnd = hash21(sp_cell + vec2(seed * 19.7 + fl * 37.0, seed * 7.3 + fl * 13.0));
				float rnd2 = hash21(sp_cell * 1.7 + vec2(seed * 3.1, 41.2 + fl * 9.0));

				float radial_prob = 1.0 - (src_ax / max(spread_half_w, 1.0));
				float twinkle = sin(TIME * (13.0 + rnd2 * 18.0) + rnd * 50.0) * 0.5 + 0.5;
				float gate = mix(0.93, 0.72, radial_prob * simmer_fade);

				if (rnd > gate && twinkle > 0.24) {
					vec2 sub_p = fract(src_pos / cell_sz);
					if (length(sub_p - vec2(0.5, 0.5)) < 0.45) {
						vec4 scol = (twinkle > 0.72 && t < 0.68)
							? col_white
							: ((rnd > gate + 0.06) ? col_ice : ((rnd > gate + 0.03) ? col_cyan : col_blue));
						scol.a = simmer_fade * (0.55 + twinkle * 0.45);
						out_col = blend_over(out_col, scol);
					}
				}
			}
		}
	}

	// 4. MUZZLE DISCHARGE RING FLASH (at d_px == 0)
	if (t < 0.28) {
		float mt = t / 0.28;
		float md = length(vec2(x_px, d_px - 3.0));
		float mr = mix(10.0, 20.0, mt);
		if (abs(md - mr) < 2.2 && (1.0 - mt) > bayer * 0.5) {
			vec4 mcol = (mt < 0.4) ? col_white : col_ice;
			mcol.a = 1.0 - mt;
			out_col = blend_over(out_col, mcol);
		}
	}

	// 5. IMPACT FLASH AT END OF PATH
	if (hit_active > 0.5 && t < 0.34) {
		float it = t / 0.34;
		float id = length(vec2(x_px, len_safe - d_px));
		float ir = mix(14.0, 4.0, it);
		if (id < ir && (1.0 - it) > bayer * 0.45) {
			vec4 icol = (id < ir * 0.45) ? col_white : col_cyan;
			icol.a = 1.0 - it;
			out_col = blend_over(out_col, icol);
		}
	}

	COLOR = out_col;
}
