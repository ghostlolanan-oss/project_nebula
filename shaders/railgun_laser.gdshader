shader_type canvas_item;
render_mode unshaded;

// Pixel canvas dimensions (ColorRect spans width = canvas_width, height = barrel_length + beam_length)
// UV.x = 0.5 is centerline; UV.y = 1.0 is breech (inside ship), UV.y = 0.0 is beam tip.
uniform float canvas_width = 160.0;
uniform float barrel_length = 76.0;
uniform float beam_length = 1650.0;
uniform float pixel_size : hint_range(1.0, 4.0, 1.0) = 1.0;
uniform float seed = 1.0;

// --- Runtime State (driven by railgun_beam.gd) ---
// 0.0 = idle/charge, 1.0 = firing/cooldown
uniform float is_firing : hint_range(0.0, 1.0) = 0.0;
// 0.0..1.0 during charge phase (also drives barrel glow during fire)
uniform float charge_progress : hint_range(0.0, 1.0) = 0.0;
// Fraction of charge where converging lines snap onto center & flash lock warning
uniform float aim_lock_ratio : hint_range(0.4, 0.95) = 0.76;
// 1.0 during full blast, decays 1.0 -> 0.0 during cooldown pinch-off
uniform float fire_intensity : hint_range(0.0, 1.0) = 0.0;
// 1.0 when the beam tip is hitting a solid target (renders pixel impact burst)
uniform float hit_active : hint_range(0.0, 1.0) = 0.0;
// Residual heat inside the 3 barrel slots right after firing
uniform float barrel_cooldown : hint_range(0.0, 1.0) = 0.0;

// --- Geometry & Telegraph Controls ---
uniform float barrel_half_width : hint_range(2.0, 10.0) = 4.5;
uniform float beam_half_width : hint_range(4.0, 28.0) = 11.0;
uniform float telegraph_start_offset : hint_range(12.0, 74.0) = 58.0;
uniform float telegraph_line_width : hint_range(1.0, 5.0) = 2.0;
uniform float telegraph_converge_curve : hint_range(0.6, 3.0) = 1.65;
uniform float telegraph_lane_fill_alpha : hint_range(0.0, 0.5) = 0.18;
uniform float telegraph_tick_spacing : hint_range(16.0, 120.0) = 48.0;

// --- Stepped Crimson / Red Railgun Palette ---
uniform vec4 col_core : source_color = vec4(1.00, 0.95, 0.92, 1.0);
uniform vec4 col_hot_red : source_color = vec4(1.00, 0.30, 0.22, 1.0);
uniform vec4 col_mid_red : source_color = vec4(0.92, 0.08, 0.12, 1.0);
uniform vec4 col_dark_red : source_color = vec4(0.46, 0.02, 0.07, 1.0);
uniform vec4 col_telegraph_lock : source_color = vec4(1.00, 0.80, 0.76, 1.0);

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

// Array-free 4x4 ordered Bayer matrix [0..1) (GL Compatibility / OpenGL 3.3 safe)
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
	float total_length = max(barrel_length + beam_length, 1.0);
	float ps = max(pixel_size, 1.0);

	// Snap to crisp pixel coordinates:
	// x_px = 0 at railgun centerline; d_px = 0 at breech, barrel_length at muzzle, total_length at tip
	vec2 cell = vec2(
		floor((UV.x * canvas_width) / ps),
		floor(((1.0 - UV.y) * total_length) / ps)
	);
	float x_px = (cell.x + 0.5) * ps - canvas_width * 0.5;
	float d_px = (cell.y + 0.5) * ps;
	float ax = abs(x_px);
	float bayer = bayer4(cell);

	vec4 final_col = vec4(0.0);
	float t_time = TIME + seed * 3.17;

	// =========================================================================
	// PHASE A: CHARGING — Barrel Capacitor Surge + Converging Straight Lines
	// =========================================================================
	if (is_firing < 0.5 && charge_progress > 0.001) {
		float cp = clamp(charge_progress, 0.0, 1.0);
		float focus_t = clamp(cp / max(aim_lock_ratio, 0.05), 0.0, 1.0);
		float lock_t = clamp((cp - aim_lock_ratio) / max(1.0 - aim_lock_ratio, 0.05), 0.0, 1.0);
		bool is_locked = cp >= aim_lock_ratio;

		// 1. INSIDE THE CLEARED-OUT BARREL CHANNEL (0 .. barrel_length)
		if (d_px <= barrel_length + 6.0 && ax <= barrel_half_width + 2.0) {
			float bn = clamp(d_px / max(barrel_length, 1.0), 0.0, 1.0);
			// Energy fills from breech toward muzzle rapidly during first 35% of charge
			float fill_front = clamp(cp * 2.8, 0.0, 1.0);

			if (bn <= fill_front + 0.04) {
				// Upward-racing capacitor pulses moving from breech -> muzzle
				float wave_speed = mix(48.0, 165.0, cp);
				float pulse_band = mod(d_px - t_time * wave_speed, 16.0) / 16.0;
				float surge = smoothstep(0.68, 0.96, pulse_band);

				// Width expands to fill the 8 px transparent slot as charge builds
				float ch_half = mix(1.5, barrel_half_width, smoothstep(0.0, 0.65, cp));
				float edge_norm = ax / max(ch_half, 0.5);

				if (edge_norm <= 1.08) {
					float heat = clamp(cp * 0.72 + surge * 0.35 + (is_locked ? 0.25 : 0.0), 0.0, 1.25);
					// Brighten slightly near the muzzle focal point
					heat += smoothstep(0.65, 1.0, bn) * cp * 0.22;

					vec4 ch_col = col_dark_red;
					if (edge_norm < 0.38 * clamp(heat, 0.2, 1.1)) {
						ch_col = mix(col_hot_red, col_core, smoothstep(0.55, 1.05, heat));
					} else if (edge_norm < 0.76) {
						ch_col = mix(col_mid_red, col_hot_red, smoothstep(0.35, 0.95, heat));
					} else {
						ch_col = col_dark_red;
						if (bayer > clamp(1.15 - edge_norm, 0.0, 1.0)) {
							ch_col.a = 0.0;
						}
					}
					// Taper leading edge of fill front
					if (bn > fill_front) {
						ch_col.a *= step(bayer, 0.45);
					}
					final_col = blend_over(final_col, ch_col);
				}
			}
		}

		// 2. MUZZLE CONVERGENCE FLARE (at d_px == barrel_length)
		vec2 m_rel = vec2(x_px, d_px - barrel_length);
		float m_diamond = abs(m_rel.x) + abs(m_rel.y) * 0.85;
		float m_radius = mix(2.0, 11.0, cp) + (is_locked ? sin(t_time * 48.0) * 2.5 : 0.0);
		if (m_diamond <= m_radius) {
			float mr = m_diamond / max(m_radius, 0.5);
			vec4 flare_col = col_mid_red;
			if (mr < 0.36) {
				flare_col = mix(col_hot_red, col_core, smoothstep(0.35, 0.9, cp));
			} else if (mr < 0.70) {
				flare_col = col_hot_red;
			} else if (bayer > (1.0 - mr) * 2.4) {
				flare_col.a = 0.0;
			}
			final_col = blend_over(final_col, flare_col);
		}

		// 3. TWO WIDE STRAIGHT TELEGRAPH LINES CLOSING TOGETHER ONTO THE FIRING PATH
		if (d_px >= barrel_length - 2.0) {
			float downrange = d_px - barrel_length;
			float dn = clamp(downrange / max(beam_length, 1.0), 0.0, 1.0);
			// Gentle fade only at very far tip of max range
			float tip_fade = 1.0 - smoothstep(0.92, 1.0, dn);

			// Offset closes from telegraph_start_offset down to 0.0 at aim_lock_ratio
			float inv_focus = max(1.0 - focus_t, 0.0001);
			float line_offset = is_locked
				? mix(2.0, 0.0, lock_t)
				: telegraph_start_offset * pow(inv_focus, telegraph_converge_curve);

			// Subtle Bayer-dithered crimson danger corridor between the two converging lines
			if (ax < line_offset && tip_fade > 0.05) {
				float corridor_density = mix(0.06, telegraph_lane_fill_alpha, focus_t) * tip_fade;
				// Slight scanline pulse marching forward
				float scan = step(0.86, mod(downrange - t_time * 220.0, 32.0) / 32.0) * 0.08;
				if (bayer < corridor_density + scan) {
					vec4 lane_col = mix(col_dark_red, col_mid_red, focus_t * 0.7);
					lane_col.a = 0.65;
					final_col = blend_over(final_col, lane_col);
				}
			}

			// The two crisp straight converging guide lines (symmetric at +/- line_offset)
			float dist_to_line = abs(ax - line_offset);
			float half_lw = max(telegraph_line_width * 0.5, 0.5);
			// Slightly thicken during lock flash
			if (is_locked) {
				half_lw += 0.65 * (0.5 + 0.5 * sin(t_time * 52.0));
			}

			if (dist_to_line <= half_lw && tip_fade > 0.02) {
				// Dotted/dashed energy look early, becoming solid crisp laser wire as it focuses
				float dash_phase = mod(downrange - t_time * mix(140.0, 340.0, cp), 22.0) / 22.0;
				float solid_gate = mix(0.55, 1.0, smoothstep(0.15, 0.72, focus_t));
				bool draw_px = (dash_phase < solid_gate) || is_locked;

				if (draw_px && bayer < tip_fade * mix(0.55, 1.0, smoothstep(0.0, 0.25, cp))) {
					vec4 line_col = vec4(0.0);
					if (is_locked) {
						// High-contrast rapid red/white-red strobe right before firing!
						float flash = step(0.45, fract(t_time * 13.0));
						line_col = mix(col_hot_red, col_telegraph_lock, flash);
						if (ax <= 1.0) {
							line_col = col_core;
						}
					} else {
						line_col = mix(col_mid_red, col_hot_red, focus_t);
						if (dist_to_line < 0.6 && focus_t > 0.55) {
							line_col = mix(col_hot_red, col_telegraph_lock, (focus_t - 0.55) * 1.4);
						}
					}
					final_col = blend_over(final_col, line_col);
				}
			}

			// Small inward-pointing range ticks along the two closing lines (gives clear forward motion)
			if (!is_locked && line_offset > 5.0 && tip_fade > 0.1) {
				float tick_pos = mod(downrange - t_time * 210.0, telegraph_tick_spacing);
				if (tick_pos < 2.0 * ps && ax <= line_offset && ax >= line_offset - 5.0) {
					vec4 tick_col = mix(col_mid_red, col_hot_red, focus_t);
					tick_col.a = 0.85 * tip_fade;
					final_col = blend_over(final_col, tick_col);
				}
			}
		}
	}

	// =========================================================================
	// PHASE B: FIRING & COOLDOWN — Massive Stepped Pixel Red Railgun Laser
	// =========================================================================
	if (is_firing > 0.5 && fire_intensity > 0.001) {
		float fi = clamp(fire_intensity, 0.0, 1.0);
		float in_barrel = 1.0 - smoothstep(barrel_length - 2.0, barrel_length + 4.0, d_px);

		// Traveling high-speed energy shockwaves racing downrange
		float downrange = max(d_px - barrel_length, 0.0);
		float wave1 = sin(d_px * 0.095 - t_time * 58.0);
		float wave2 = sin(d_px * 0.23 - t_time * 92.0 + 1.7);
		float pulse_w = (wave1 * 0.65 + wave2 * 0.35) * 1.75 * fi;

		// Inside barrel: stay clamped neatly inside the 8 px cleared-out slot
		// Past muzzle: burst to full beam_half_width and pinch down cleanly on cooldown
		float base_half_w = mix(beam_half_width, barrel_half_width, in_barrel);
		// Slight expansion right out of muzzle
		float muzzle_flare_w = exp(-abs(d_px - barrel_length) * 0.08) * 6.5 * fi;
		float cur_half_w = max((base_half_w + pulse_w + muzzle_flare_w) * fi, 0.5);

		// Taper very far end slightly only when not hitting a solid obstacle
		float end_dist = total_length - d_px;
		if (hit_active < 0.5 && end_dist < 48.0) {
			cur_half_w *= clamp(end_dist / 48.0, 0.15, 1.0);
		}

		// Stepped core/inner/outer red laser bands
		float rn = ax / max(cur_half_w, 0.5);
		if (rn <= 1.25) {
			// Crisp chevron energy surges moving forward along the beam
			float chevron = mod(downrange - t_time * 520.0 - ax * 1.4, 44.0) / 44.0;
			bool is_chevron = (chevron < 0.14) && (d_px > barrel_length) && (fi > 0.35);

			vec4 beam_col = vec4(0.0);
			if (rn < 0.30 * fi) {
				beam_col = col_core;
			} else if (rn < 0.58) {
				beam_col = is_chevron ? col_core : col_hot_red;
			} else if (rn < 0.86) {
				beam_col = is_chevron ? col_hot_red : col_mid_red;
			} else if (rn < 1.05) {
				// Bayer-dithered outer crimson edge
				float edge_keep = clamp((1.08 - rn) * 3.6 * fi, 0.0, 1.0);
				if (bayer < edge_keep) {
					beam_col = col_dark_red;
				}
			} else {
				// Occasional crackling outer pixel sparks along the beam edge
				float spark_hash = hash11(floor(d_px * 0.25) + floor(t_time * 30.0) * 19.1 + sign(x_px) * 7.3);
				if (d_px > barrel_length && spark_hash > 0.88 && fi > 0.45 && bayer < fi) {
					beam_col = col_hot_red;
				}
			}

			// During late cooldown, Bayer-dissolve the beam cleanly
			if (fi < 0.35 && bayer > fi * 2.9) {
				beam_col.a = 0.0;
			}
			final_col = blend_over(final_col, beam_col);
		}

		// Muzzle Blast Cross-Flare (at d_px == barrel_length)
		vec2 mb = vec2(x_px, d_px - barrel_length);
		float mb_diam = abs(mb.x) * 0.72 + abs(mb.y) * 1.15;
		float mb_rad = 18.0 * fi;
		if (mb_diam < mb_rad) {
			float mr = mb_diam / max(mb_rad, 0.5);
			vec4 mb_col = vec4(0.0);
			if (mr < 0.32) {
				mb_col = col_core;
			} else if (mr < 0.65) {
				mb_col = col_hot_red;
			} else if (bayer < (1.0 - mr) * 2.5) {
				mb_col = col_mid_red;
			}
			final_col = blend_over(final_col, mb_col);
		}

		// Impact Burst Flare at Tip (when hitting an asteroid or player ship)
		if (hit_active > 0.5) {
			vec2 ib = vec2(x_px, total_length - d_px);
			float ib_dist = length(vec2(ib.x * 0.9, ib.y * 1.05));
			float ib_rad = (20.0 + sin(t_time * 42.0) * 3.5) * fi;
			if (ib_dist < ib_rad) {
				float ir = ib_dist / max(ib_rad, 0.5);
				vec4 ib_col = vec4(0.0);
				if (ir < 0.35) {
					ib_col = col_core;
				} else if (ir < 0.68) {
					ib_col = col_hot_red;
				} else if (bayer < (1.0 - ir) * 2.6) {
					ib_col = col_mid_red;
				}
				final_col = blend_over(final_col, ib_col);
			}
		}
	}

	// =========================================================================
	// PHASE C: RESIDUAL BARREL AFTERGLOW (cools inside the 3 cleared-out slots)
	// =========================================================================
	if (barrel_cooldown > 0.001 && d_px <= barrel_length && ax <= barrel_half_width) {
		float bc = clamp(barrel_cooldown, 0.0, 1.0);
		float edge_k = clamp(1.0 - (ax / max(barrel_half_width, 1.0)), 0.0, 1.0);
		if (bayer < bc * edge_k * 1.35) {
			vec4 ember = mix(col_dark_red, col_hot_red, bc * 0.7);
			final_col = blend_over(final_col, ember);
		}
	}

	if (final_col.a <= 0.01) {
		discard;
	}
	COLOR = final_col;
}
