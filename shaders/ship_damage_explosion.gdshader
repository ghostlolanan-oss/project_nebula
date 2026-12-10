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

// --- Power of Ten Cloud Explosion Controls ---
uniform int explosion_poof_count : hint_range(3, 18) = 12;
uniform float explosion_poof_min_radius : hint_range(6.0, 28.0) = 11.0;
uniform float explosion_poof_max_radius : hint_range(12.0, 44.0) = 26.0;
uniform int explosion_cloud_lobes : hint_range(3, 5) = 4;
// 0.0 = all poofs burst together, 0.7 = cascading chain reaction across hull
uniform float explosion_stagger : hint_range(0.0, 0.72) = 0.52;
// Higher = punchier initial cloud pop-in
uniform float explosion_expand_speed : hint_range(1.0, 4.5) = 2.6;
// Normalized poof lifetime when hot fireball cools into dark billowing smoke
uniform float explosion_smoke_phase : hint_range(0.25, 0.80) = 0.54;
// 0.0 = flat cel bands, 1.0 = strong 4x4 Bayer dithering on bands and dissolve
uniform float explosion_dither_amount : hint_range(0.0, 1.0) = 0.75;

// Palette
uniform vec4 flash_color : source_color = vec4(1.0, 0.99, 0.86, 1.0);
uniform vec4 fire_yellow : source_color = vec4(1.0, 0.84, 0.20, 1.0);
uniform vec4 fire_orange : source_color = vec4(1.0, 0.42, 0.06, 1.0);
uniform vec4 fire_red : source_color = vec4(0.72, 0.14, 0.08, 1.0);
uniform vec4 smoke_mid : source_color = vec4(0.30, 0.27, 0.32, 1.0);
uniform vec4 smoke_dark : source_color = vec4(0.14, 0.12, 0.16, 1.0);

const int FIRE_SITES = 8;
const int MAX_POOFS = 18;
const int MAX_LOBES = 5;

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

// Array-free 4x4 ordered Bayer dither matrix [0..1) (OpenGL 3.3 safe)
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
	// Main central cloud puff
	float d = length(p) - r * 0.68;

	// Surrounding overlapping lobes create the billowing pixel-art cloud silhouette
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
	// Faithful silhouette clipping across all 9 strafe frames
	if (tex.a <= 0.05) {
		discard;
	}

	vec2 frame_uv = vec2(fract(UV.x * hframes), fract(UV.y * vframes));
	vec2 px = floor(frame_uv * frame_size) + 0.5;
	float bayer = bayer4(px);

	vec3 col = tex.rgb;

	// -------------------------------------------------------------------------
	// 1. HULL DARKENING / CHARRING
	// -------------------------------------------------------------------------
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	float soot_noise = value_noise(px * 0.14 + vec2(seed * 3.1, seed * 1.7));
	vec3 charred_rgb = vec3(luma * (0.20 + soot_noise * 0.14)) * vec3(0.95, 0.90, 0.88);
	col = mix(col, charred_rgb, clamp(char_amount, 0.0, 1.0));

	// -------------------------------------------------------------------------
	// 2. HEALTH-BASED HULL FIRES & DEATH-DRIFT BURNING (kept intact)
	// -------------------------------------------------------------------------
	float dmg = clamp(1.0 - health_ratio, 0.0, 1.0);
	float burn_level = max(smoothstep(0.22, 0.95, dmg), drift_burn);

	if (burn_level > 0.01) {
		int active_fires = int(clamp(ceil(burn_level * float(FIRE_SITES)), 0.0, float(FIRE_SITES)));
		float flicker_t = floor(TIME * 14.0);

		for (int i = 0; i < FIRE_SITES; i++) {
			if (i >= active_fires) {
				break;
			}
			float fi = float(i);
			vec2 site_uv = vec2(
				mix(0.20, 0.80, hash11(fi * 19.7 + seed)),
				mix(0.18, 0.82, hash11(fi * 43.3 + seed + 5.2))
			);
			vec2 site_px = site_uv * frame_size;

			vec2 d_px = px - site_px;
			float n = value_noise(px * 0.24 + vec2(0.0, TIME * 9.0) + fi * 7.3);
			float base_r = mix(4.5, 9.5, burn_level) + (n - 0.5) * 4.5;
			float dist = length(vec2(d_px.x, d_px.y * 0.82));

			if (dist < base_r * 1.45) {
				col = mix(col, charred_rgb * 0.75, 0.55);
			}

			if (dist < base_r) {
				float core_ratio = dist / max(base_r, 0.1);
				float flick = hash21(floor(px * 0.5) + vec2(flicker_t, fi));

				if (core_ratio < 0.30 && flick > 0.2) {
					col = flash_color.rgb * 1.25;
				} else if (core_ratio < 0.58) {
					col = fire_yellow.rgb * 1.2;
				} else if (core_ratio < 0.82) {
					col = fire_orange.rgb * 1.1;
				} else {
					col = mix(fire_red.rgb, smoke_dark.rgb, step(0.5, n));
				}
			}
		}

		if (drift_burn > 0.05) {
			float drift_n = value_noise(px * 0.11 + vec2(TIME * 3.5, -TIME * 7.0) + seed * 9.0);
			if (drift_n > 0.64) {
				float heat = (drift_n - 0.64) / 0.36;
				if (heat > 0.65) {
					col = fire_yellow.rgb * 1.25;
				} else if (heat > 0.30) {
					col = fire_orange.rgb * 1.15;
				} else {
					col = mix(fire_red.rgb, smoke_dark.rgb, 0.45);
				}
			}
		}
	}

	// -------------------------------------------------------------------------
	// 3. POWER OF TEN-STYLE CLOUD EXPLOSION POOFS (SILHOUETTE-CLIPPED)
	// -------------------------------------------------------------------------
	if (explosion_progress > 0.001) {
		float f_count = float(max(explosion_poof_count, 1));

		// Chronological loop so later hot pops naturally layer over earlier cooling smoke clouds
		for (int i = 0; i < MAX_POOFS; i++) {
			if (i >= explosion_poof_count) {
				break;
			}
			float fi = float(i);
			float h1 = hash11(fi * 17.3 + seed * 1.9);
			float h2 = hash11(fi * 31.7 + seed * 3.3 + 4.1);
			float h3 = hash11(fi * 53.1 + seed * 5.7 + 9.7);

			// Ordered stagger with slight organic jitter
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

			// Mix of small and medium cloud poofs using your Inspector radius controls
			float max_r = mix(explosion_poof_min_radius, explosion_poof_max_radius, h3);
			// Punchy pop-in growth curve
			float grow = 1.0 - pow(1.0 - min(pt * explosion_expand_speed, 1.0), 2.8);
			float cur_r = max_r * mix(0.28, 1.0, grow);

			// Fast bounding circle skip for performance
			vec2 rel = px - center_px;
			if (dot(rel, rel) > (cur_r * 1.65) * (cur_r * 1.65)) {
				continue;
			}

			float ang_offset = h2 * 6.28318;
			float sdf = cloud_poof_sdf(rel, cur_r, ang_offset, grow, fi + seed * 3.7);
			if (sdf > 0.0) {
				continue;
			}

			// Late-stage offset hollow cutout (classic pixel explosion smoke curl)
			if (pt > explosion_smoke_phase) {
				float hollow_t = (pt - explosion_smoke_phase) / max(1.0 - explosion_smoke_phase, 0.01);
				vec2 bite_offset = vec2(cos(ang_offset), sin(ang_offset)) * (cur_r * 0.22);
				float bite_r = cur_r * hollow_t * 0.95;
				float bite_d = length(rel - bite_offset) - bite_r;
				if (bite_d < 0.0) {
					continue;
				}
				// Bayer-dithered erosion on the thinning cloud rim
				float dither_fade = smoothstep(0.35, 1.0, hollow_t);
				if (bayer < dither_fade * (0.45 + 0.55 * explosion_dither_amount)) {
					continue;
				}
			}

			// Directional cel-shading inside the cloud (hot top-left core, dark lower-right belly)
			float depth = clamp(-sdf / max(cur_r * 0.55, 1.0), 0.0, 1.0);
			vec2 norm_rel = rel / max(cur_r, 1.0);
			float light_bias = dot(norm_rel, vec2(-0.55, -0.65)) * 0.32;
			float dither_nudge = (bayer - 0.5) * 0.26 * explosion_dither_amount;

			// Combine cloud volume depth + cooling over lifetime + Bayer dither
			float heat = clamp((1.0 - pt) * 1.15 + depth * 0.42 + light_bias + dither_nudge - 0.22, 0.0, 1.25);

			// Initial white-hot flash pop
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
					col = smoke_dark.rgb;
				}
			} else {
				// Cooling billowing smoke cloud with Bayer-dithered shadow band
				float smoke_lit = depth * 0.65 + light_bias + dither_nudge;
				if (heat > 0.42 && pt < explosion_smoke_phase + 0.16) {
					col = fire_red.rgb;
				} else if (smoke_lit > 0.30) {
					col = smoke_mid.rgb;
				} else {
					col = smoke_dark.rgb;
				}
			}
		}
	}

	COLOR = vec4(col, tex.a) * COLOR;
}