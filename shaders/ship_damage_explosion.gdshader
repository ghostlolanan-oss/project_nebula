shader_type canvas_item;

uniform float hframes = 9.0;
uniform float vframes = 1.0;
uniform vec2 frame_size = vec2(128.0, 128.0);

// Hull state
uniform float health_ratio : hint_range(0.0, 1.0) = 1.0;
uniform float char_amount : hint_range(0.0, 1.0) = 0.0;
uniform float explosion_progress : hint_range(0.0, 1.0) = 0.0;
uniform float drift_burn : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 1.0;

// --- Undulating Hull Fire, Glow & Smoke Controls ---
uniform float fire_speed : hint_range(2.0, 24.0) = 11.5;
uniform float fire_sway_amp : hint_range(0.5, 6.0) = 2.4;
uniform float fire_dither_amount : hint_range(0.0, 1.0) = 0.80;
// Scales fire & smoke brightness (lower on destroyed/detached parts to sit in background)
uniform float fire_luminosity : hint_range(0.25, 1.5) = 1.0;
// Warm flickering firelight cast onto the surrounding hull metal around each flame
uniform float fire_glow_strength : hint_range(0.0, 1.8) = 0.85;
uniform float fire_glow_radius_mult : hint_range(1.5, 5.0) = 3.2;

// --- Power of Ten Cloud Explosion Controls ---
uniform int explosion_poof_count : hint_range(3, 18) = 12;
uniform float explosion_poof_min_radius : hint_range(6.0, 28.0) = 11.0;
uniform float explosion_poof_max_radius : hint_range(12.0, 44.0) = 26.0;
uniform int explosion_cloud_lobes : hint_range(3, 5) = 4;
// 0.0 = all poofs burst together, 0.7 = cascading chain reaction across hull
uniform float explosion_stagger : hint_range(0.0, 0.72) = 0.52;
// Higher = punchier initial cloud pop-in
uniform float explosion_expand_speed : hint_range(1.0, 4.5) = 2.6;
// Normalized poof lifetime when hot fireball cools into billowing smoke
uniform float explosion_smoke_phase : hint_range(0.25, 0.80) = 0.54;
// 0.0 = flat cel bands, 1.0 = strong 4x4 Bayer dithering on bands and dissolve
uniform float explosion_dither_amount : hint_range(0.0, 1.0) = 0.75;

// Palette
uniform vec4 flash_color : source_color = vec4(1.0, 0.99, 0.88, 1.0);
uniform vec4 fire_yellow : source_color = vec4(1.0, 0.84, 0.22, 1.0);
uniform vec4 fire_orange : source_color = vec4(1.0, 0.42, 0.06, 1.0);
uniform vec4 fire_red : source_color = vec4(0.76, 0.14, 0.08, 1.0);
uniform vec4 fire_glow_color : source_color = vec4(1.0, 0.44, 0.12, 1.0);
uniform vec4 smoke_white : source_color = vec4(0.92, 0.93, 0.96, 1.0);
uniform vec4 smoke_light : source_color = vec4(0.68, 0.70, 0.75, 1.0);
uniform vec4 smoke_mid : source_color = vec4(0.38, 0.39, 0.45, 1.0);
uniform vec4 smoke_dark : source_color = vec4(0.17, 0.16, 0.21, 1.0);

const int FIRE_SITES = 10;
const int MAX_POOFS = 18;
const int MAX_LOBES = 5;

varying vec2 v_local_up;

void vertex() {
	// Project world screen-UP (0, -1) into local sprite axes so flames & smoke rise upward at any rotation
	vec2 ax = MODEL_MATRIX[0].xy;
	vec2 ay = MODEL_MATRIX[1].xy;
	ax /= max(length(ax), 0.0001);
	ay /= max(length(ay), 0.0001);
	vec2 up_local = vec2(-ax.y, -ay.y);
	v_local_up = length(up_local) > 0.001 ? normalize(up_local) : vec2(0.0, -1.0);
}

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Array-free 4x4 ordered Bayer dither matrix [0..1) (OpenGL 3.3 / GL Compatibility safe)
float bayer4(vec2 p) {
	vec2 c = floor(mod(p, 4.0));
	float b0 = mod(floor(c.x * 0.5), 2.0);
	float b1 = mod(floor(c.y * 0.5), 2.0);
	float b2 = mod(c.x, 2.0);
	float b3 = mod(c.y, 2.0);
	float v = mod(b2 + b3, 2.0) * 8.0 + b3 * 4.0 + mod(b0 + b1, 2.0) * 2.0 + b1;
	return (v + 0.5) / 16.0;
}

// Multi-lobe puffy cloud signed distance field (negative = inside cloud)
float cloud_poof_sdf(vec2 p, float r, float angle_offset, float spread_factor, float id_seed) {
	float d = length(p) - r * 0.68;

	float f_lobes = float(explosion_cloud_lobes);
	for (int l = 0; l < MAX_LOBES; l++) {
		if (l >= explosion_cloud_lobes) {
			break;
		}
		float fl = float(l);
		float jitter = (hash11(id_seed * 13.1 + fl * 7.7) - 0.5) * 0.55;
		float ang = angle_offset + (fl / f_lobes) * 6.28318 + jitter;
		float lobe_dist = r * mix(0.30, 0.52, spread_factor) * mix(0.82, 1.15, hash11(id_seed + fl * 19.3));
		float lobe_r = r * mix(0.42, 0.56, hash11(id_seed * 2.3 + fl * 11.9));
		vec2 lobe_pos = vec2(cos(ang), sin(ang)) * lobe_dist;
		d = min(d, length(p - lobe_pos) - lobe_r);
	}
	return d;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	// Faithful silhouette clipping across all frames
	if (tex.a <= 0.05) {
		discard;
	}

	vec2 frame_uv = vec2(fract(UV.x * hframes), fract(UV.y * vframes));
	vec2 px = floor(frame_uv * frame_size) + 0.5;
	float bayer = bayer4(px);

	vec2 up_dir = length(v_local_up) > 0.001 ? normalize(v_local_up) : vec2(0.0, -1.0);
	vec2 right_dir = vec2(-up_dir.y, up_dir.x);

	vec3 col = tex.rgb;

	// -------------------------------------------------------------------------
	// 1. HULL DARKENING / CHARRING
	// -------------------------------------------------------------------------
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	float soot_noise = value_noise(px * 0.14 + vec2(seed * 3.1, seed * 1.7));
	vec3 charred_rgb = vec3(luma * (0.20 + soot_noise * 0.14)) * vec3(0.95, 0.90, 0.88);
	col = mix(col, charred_rgb, clamp(char_amount, 0.0, 1.0));

	// -------------------------------------------------------------------------
	// 2. UNDULATING HULL FIRES + FIRELIGHT GLOW ON HULL + WHITE & GRAY SMOKE
	// -------------------------------------------------------------------------
	float dmg = clamp(1.0 - health_ratio, 0.0, 1.0);
	float burn_level = max(smoothstep(0.20, 0.95, dmg), drift_burn);

	if (burn_level > 0.01) {
		int active_fires = int(clamp(ceil(burn_level * float(FIRE_SITES)), 0.0, float(FIRE_SITES)));
		float ship_scale = clamp(min(frame_size.x, frame_size.y) / 96.0, 0.78, 1.45);
		float t_fire = TIME * fire_speed;
		float t_smoke = TIME * (fire_speed * 0.42);

		// Subdue white-hot peaks when fire_luminosity < 1.0 so destroyed-part fire looks recessed in background
		float lum = clamp(fire_luminosity, 0.25, 1.5);
		float hot_boost = mix(1.0, 1.18, smoothstep(0.65, 1.0, lum));
		vec3 eff_flash = mix(fire_yellow.rgb, flash_color.rgb, smoothstep(0.45, 0.95, lum)) * lum * hot_boost;
		vec3 eff_yellow = fire_yellow.rgb * lum * mix(0.96, 1.12, smoothstep(0.65, 1.0, lum));
		vec3 eff_orange = fire_orange.rgb * lum * mix(0.95, 1.06, smoothstep(0.65, 1.0, lum));
		vec3 eff_red = fire_red.rgb * lum;
		// Smoke luminosity tracks fire_luminosity closely so smoke blends into background on destroyed parts
		float smoke_lum = mix(lum * 0.88, 1.0, smoothstep(0.85, 1.0, lum));
		vec3 eff_smoke_w = smoke_white.rgb * smoke_lum;
		vec3 eff_smoke_l = smoke_light.rgb * smoke_lum;
		vec3 eff_smoke_m = smoke_mid.rgb * smoke_lum;

		// Pass 2A: Warm flickering firelight bounce emitted onto surrounding hull metal
		if (fire_glow_strength > 0.01) {
			float total_glow = 0.0;
			for (int i = 0; i < FIRE_SITES; i++) {
				if (i >= active_fires) {
					break;
				}
				float fi = float(i);
				float phase = hash11(fi * 13.7 + seed * 2.1) * 6.28318;
				float size_var = mix(0.82, 1.25, hash11(fi * 29.1 + seed * 4.3));

				vec2 site_uv = vec2(
					mix(0.22, 0.78, hash11(fi * 19.7 + seed)),
					mix(0.22, 0.78, hash11(fi * 43.3 + seed + 5.2))
				);
				vec2 site_px = site_uv * frame_size;
				vec2 rel = px - site_px;
				float u = dot(rel, right_dir);
				float h = dot(rel, up_dir);

				float flame_w = mix(3.4, 5.8, burn_level) * ship_scale * size_var;
				float glow_r = flame_w * fire_glow_radius_mult;

				// Center glow slightly up the flame body where luminance peaks
				vec2 g_rel = vec2(u, (h - flame_w * 0.75) * 0.78);
				float g_dist = length(g_rel);
				if (g_dist < glow_r) {
					float flick = 0.84 + 0.16 * sin(t_fire * 1.35 + phase) + 0.07 * sin(t_fire * 2.7 + phase * 1.9);
					float falloff = pow(max(1.0 - g_dist / max(glow_r, 0.5), 0.0), 1.65);
					// Subtle stepped/dithered pixel-art glow quantization on the outer rim
					float q_glow = floor(falloff * 5.0 + bayer * 0.75) / 5.0;
					total_glow += mix(falloff, q_glow, 0.45 * fire_dither_amount) * flick;
				}
			}
			total_glow = clamp(total_glow, 0.0, 1.15);
			if (total_glow > 0.01) {
				// Illuminate dark charred hull with warm orange-amber bounce light
				float hull_reflect = 0.38 + 0.62 * luma;
				vec3 glow_tint = mix(fire_red.rgb, fire_glow_color.rgb, clamp(total_glow * 1.15, 0.0, 1.0));
				col += glow_tint * total_glow * fire_glow_strength * lum * hull_reflect * 0.62;
			}
		}

		// Pass 2B: Scorch breaches, undulating white/gray smoke plumes, and multi-tongue flames
		for (int i = 0; i < FIRE_SITES; i++) {
			if (i >= active_fires) {
				break;
			}
			float fi = float(i);
			float phase = hash11(fi * 13.7 + seed * 2.1) * 6.28318;
			float size_var = mix(0.82, 1.25, hash11(fi * 29.1 + seed * 4.3));

			vec2 site_uv = vec2(
				mix(0.22, 0.78, hash11(fi * 19.7 + seed)),
				mix(0.22, 0.78, hash11(fi * 43.3 + seed + 5.2))
			);
			vec2 site_px = site_uv * frame_size;
			vec2 rel = px - site_px;

			// Project into screen-aligned fire coords: u = horizontal, h = rising upward
			float u = dot(rel, right_dir);
			float h = dot(rel, up_dir);

			float flame_h = mix(11.0, 21.0, burn_level) * ship_scale * size_var;
			float flame_w = mix(3.4, 5.8, burn_level) * ship_scale * size_var;
			float smoke_h = mix(20.0, 38.0, burn_level) * ship_scale * size_var;
			float smoke_w = mix(5.0, 10.5, burn_level) * ship_scale * size_var;

			// Fast bounding reject
			if (h < -6.0 * ship_scale || h > smoke_h + 4.0 * ship_scale || abs(u) > smoke_w * 2.2) {
				continue;
			}

			// A. Small jagged scorched hull breach right at the base
			float base_dist = length(vec2(u * 0.85, h * 1.35));
			float scorch_r = flame_w * 1.15;
			if (base_dist < scorch_r && bayer < (1.0 - base_dist / max(scorch_r, 0.5)) * 1.35) {
				col = mix(col, charred_rgb * 0.55, 0.72);
			}

			// B. Undulating White & Gray Smoke Plume rising behind/above the flame
			if (h >= 2.0 * ship_scale && h <= smoke_h) {
				float sn = clamp((h - 2.0 * ship_scale) / max(smoke_h - 2.0 * ship_scale, 1.0), 0.0, 1.0);
				float s_sway = sin(h * 0.18 - t_smoke + phase) * (fire_sway_amp * 0.9 + sn * 3.8 * ship_scale)
					+ sin(h * 0.34 - t_smoke * 1.45 + phase * 1.7) * (1.1 * ship_scale);
				float su = u - s_sway;

				float s_noise = value_noise(vec2(su * 0.17, h * 0.16 - t_smoke * 1.8) + vec2(fi * 5.3, seed));
				float cur_sw = mix(flame_w * 0.95, smoke_w, pow(sn, 0.65)) * mix(0.72, 1.28, s_noise);
				cur_sw *= mix(1.0, 0.55, smoothstep(0.68, 1.0, sn));

				float s_edge = abs(su) / max(cur_sw, 0.5);
				if (s_edge < 1.12) {
					float density = (1.12 - s_edge) * (1.0 - smoothstep(0.50, 1.0, sn)) * (0.68 + 0.55 * s_noise);
					float dither_gate = mix(0.45, bayer, fire_dither_amount);
					if (density > dither_gate * 0.78) {
						float s_lit = (1.0 - s_edge) * 0.55 - (su / max(cur_sw, 1.0)) * 0.25 + (1.0 - sn) * 0.20 + (bayer - 0.5) * 0.22;
						// Lower smoke catches a warm amber under-glow from the flame below it
						float under_glow = (1.0 - smoothstep(0.0, 0.42, sn)) * 0.28 * fire_glow_strength;
						vec3 s_col;
						if (s_lit > 0.62) {
							s_col = eff_smoke_w;
						} else if (s_lit > 0.34) {
							s_col = eff_smoke_l;
						} else {
							s_col = eff_smoke_m;
						}
						col = mix(s_col, eff_orange, clamp(under_glow, 0.0, 0.38));
					}
				}
			}

			// C. Undulating Multi-Tongue Pixel Fire
			if (h >= -2.5 * ship_scale && h <= flame_h) {
				float hn = clamp((h + 2.0 * ship_scale) / max(flame_h + 2.0 * ship_scale, 1.0), 0.0, 1.0);
				float f_sway = (
					sin(h * 0.34 - t_fire + phase) * fire_sway_amp
					+ sin(h * 0.68 - t_fire * 1.65 + phase * 2.1) * (fire_sway_amp * 0.42)
				) * pow(hn, 0.85) * ship_scale;

				float fu = u - f_sway;
				float f_noise = value_noise(vec2(fu * 0.26, h * 0.24 - t_fire * 1.35) + vec2(fi * 8.1, seed * 1.7));
				float tongue_mod = mix(0.62, 1.35, f_noise);

				float profile_w = (hn < 0.20)
					? mix(flame_w * 0.62, flame_w, hn / 0.20)
					: flame_w * pow(max(1.0 - (hn - 0.20) / 0.80, 0.0001), 0.78);
				float main_w = max(profile_w * tongue_mod, 0.4);
				float d_main = abs(fu) / main_w;

				float side_sign = (hash11(fi * 7.3 + seed) > 0.5) ? 1.0 : -1.0;
				float sub_hn = clamp((h + 1.0 * ship_scale) / max(flame_h * 0.72, 1.0), 0.0, 1.0);
				float sub_u = u - f_sway * 0.78 - side_sign * flame_w * 0.55 * (1.0 - sub_hn * 0.35);
				float sub_w = max(flame_w * 0.52 * (1.0 - sub_hn) * mix(0.7, 1.3, f_noise), 0.35);
				float d_sub = (sub_hn < 0.98) ? (abs(sub_u) / sub_w) : 9.0;

				float fn = min(d_main, d_sub);
				if (fn < 1.08) {
					float keep_edge = clamp((1.08 - fn) * 2.2 * (1.18 - hn * 0.55), 0.0, 1.0);
					if (bayer < keep_edge || fn < 0.65) {
						float heat = (1.0 - fn * 0.78) * (1.12 - hn * 0.68) + (f_noise - 0.5) * 0.28 + (bayer - 0.5) * 0.18 * fire_dither_amount;
						if (heat > 0.78 && hn < 0.42) {
							col = eff_flash;
						} else if (heat > 0.52) {
							col = eff_yellow;
						} else if (heat > 0.28) {
							col = eff_orange;
						} else {
							col = eff_red;
						}
					}
				}
			}

			// D. Occasional flickering pixel spark rising right off the flame tip
			if (h > flame_h * 0.75 && h < flame_h * 1.45) {
				float spark_cycle = fract(TIME * 2.6 + hash11(fi * 31.3 + seed));
				float spark_h = mix(flame_h * 0.78, flame_h * 1.42, spark_cycle);
				float spark_u = sin(spark_h * 0.25 - t_fire * 0.6 + phase) * fire_sway_amp * ship_scale;
				if (abs(h - spark_h) < 1.1 && abs(u - spark_u) < 1.1 && spark_cycle < 0.85) {
					col = spark_cycle < 0.45 ? eff_yellow : eff_orange;
				}
			}
		}

		// Death-drift burning: undulating upward fire licks & white/gray smoke streaks across hull
		if (drift_burn > 0.05) {
			float gu = dot(px, right_dir);
			float gh = dot(px, up_dir);
			float wave_u = gu - sin(gh * 0.22 - t_fire * 0.85 + seed) * 2.8;
			float drift_n = value_noise(vec2(wave_u * 0.16, gh * 0.12 - t_fire * 0.75) + seed * 9.0);
			if (drift_n > 0.62) {
				float heat = (drift_n - 0.62) / 0.38;
				if (heat > 0.72) {
					col = eff_yellow;
				} else if (heat > 0.44) {
					col = eff_orange;
				} else if (heat > 0.22) {
					col = eff_red;
				} else if (bayer < 0.65) {
					col = mix(eff_smoke_l, eff_smoke_w, step(0.5, bayer));
				}
			}
		}
	}

	// -------------------------------------------------------------------------
	// 3. POWER OF TEN-STYLE CLOUD EXPLOSION POOFS (SILHOUETTE-CLIPPED)
	// -------------------------------------------------------------------------
	if (explosion_progress > 0.001) {
		float f_count = float(max(explosion_poof_count, 1));

		for (int i = 0; i < MAX_POOFS; i++) {
			if (i >= explosion_poof_count) {
				break;
			}
			float fi = float(i);
			float h1 = hash11(fi * 17.3 + seed * 1.9);
			float h2 = hash11(fi * 31.7 + seed * 3.3 + 4.1);
			float h3 = hash11(fi * 53.1 + seed * 5.7 + 9.7);

			float start_t = (fi / max(f_count - 1.0, 1.0)) * explosion_stagger;
			start_t = clamp(start_t + (h1 - 0.5) * 0.08, 0.0, 0.78);
			float dur = max(1.0 - start_t, 0.24) * mix(0.75, 1.0, h2);
			float pt = (explosion_progress - start_t) / dur;

			if (pt < 0.0 || pt > 1.0) {
				continue;
			}

			vec2 center_px = vec2(
				mix(0.16, 0.84, hash11(fi * 23.9 + seed + 1.3)),
				mix(0.16, 0.84, hash11(fi * 61.7 + seed + 8.4))
			) * frame_size;

			float max_r = mix(explosion_poof_min_radius, explosion_poof_max_radius, h3);
			float grow = 1.0 - pow(max(1.0 - min(pt * explosion_expand_speed, 1.0), 0.0001), 2.8);
			float cur_r = max_r * mix(0.28, 1.0, grow);

			vec2 rel = px - center_px;
			if (dot(rel, rel) > (cur_r * 1.65) * (cur_r * 1.65)) {
				continue;
			}

			float ang_offset = h2 * 6.28318;
			float sdf = cloud_poof_sdf(rel, cur_r, ang_offset, grow, fi + seed * 3.7);
			if (sdf > 0.0) {
				continue;
			}

			if (pt > explosion_smoke_phase) {
				float hollow_t = (pt - explosion_smoke_phase) / max(1.0 - explosion_smoke_phase, 0.01);
				vec2 bite_offset = vec2(cos(ang_offset), sin(ang_offset)) * (cur_r * 0.22);
				float bite_r = cur_r * hollow_t * 0.95;
				float bite_d = length(rel - bite_offset) - bite_r;
				if (bite_d < 0.0) {
					continue;
				}
				float dither_fade = smoothstep(0.35, 1.0, hollow_t);
				if (bayer < dither_fade * (0.45 + 0.55 * explosion_dither_amount)) {
					continue;
				}
			}

			float depth = clamp(-sdf / max(cur_r * 0.55, 1.0), 0.0, 1.0);
			vec2 norm_rel = rel / max(cur_r, 1.0);
			float light_bias = dot(norm_rel, vec2(-0.55, -0.65)) * 0.32;
			float dither_nudge = (bayer - 0.5) * 0.26 * explosion_dither_amount;

			float heat = clamp((1.0 - pt) * 1.15 + depth * 0.42 + light_bias + dither_nudge - 0.22, 0.0, 1.25);

			if (pt < 0.14) {
				col = depth > 0.20 ? flash_color.rgb * 1.45 : fire_yellow.rgb * 1.25;
			} else if (pt < explosion_smoke_phase) {
				if (heat > 0.88) {
					col = flash_color.rgb * 1.35;
				} else if (heat > 0.64) {
					col = fire_yellow.rgb * 1.22;
				} else if (heat > 0.40) {
					col = fire_orange.rgb * 1.10;
				} else if (heat > 0.22) {
					col = fire_red.rgb;
				} else {
					col = smoke_mid.rgb;
				}
			} else {
				float smoke_lit = depth * 0.65 + light_bias + dither_nudge;
				if (heat > 0.44 && pt < explosion_smoke_phase + 0.14) {
					col = fire_red.rgb;
				} else if (smoke_lit > 0.58) {
					col = smoke_white.rgb;
				} else if (smoke_lit > 0.34) {
					col = smoke_light.rgb;
				} else if (smoke_lit > 0.14) {
					col = smoke_mid.rgb;
				} else {
					col = smoke_dark.rgb;
				}
			}
		}
	}

	COLOR = vec4(col, tex.a) * COLOR;
}
