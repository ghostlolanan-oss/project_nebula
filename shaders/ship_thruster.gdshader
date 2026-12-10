shader_type canvas_item;
render_mode unshaded;

// Pixel canvas dimensions (1 shader texel = 1 world pixel)
uniform vec2 canvas_size = vec2(56.0, 96.0);
uniform float seed = 1.0;

// --- Runtime Ship State (driven by ship_thruster.gd) ---
// 0.0 = idle/off, 1.0 = full thrust
uniform float throttle : hint_range(0.0, 1.0) = 0.0;
// 0.0 = below full speed (no particles), 1.0 = full speed reached
uniform float full_speed_amount : hint_range(0.0, 1.0) = 0.0;
// Curves exhaust opposite to ship turning/strafing (-1.0..+1.0)
uniform float exhaust_bend : hint_range(-1.0, 1.0) = 0.0;

// --- Layer 1: Neon Blue Poly Jet Flame Controls ---
uniform float nozzle_width : hint_range(2.0, 24.0) = 8.0;
uniform float flame_width : hint_range(4.0, 32.0) = 13.0;
uniform float flame_length : hint_range(8.0, 80.0) = 36.0;
uniform float idle_flame_scale : hint_range(0.0, 0.5) = 0.16;
uniform float flame_speed : hint_range(1.0, 24.0) = 11.5;
uniform float shock_diamonds : hint_range(1.0, 6.0) = 2.5;
uniform float dither_strength : hint_range(0.0, 1.0) = 0.85;

// --- Layer 2: Full-Speed Particle Controls ---
uniform int particle_count : hint_range(0, 28) = 18;
uniform float particle_lifetime : hint_range(0.10, 1.50) = 0.42;
uniform float particle_speed : hint_range(20.0, 260.0) = 135.0;
uniform float particle_spread : hint_range(0.0, 26.0) = 11.0;
uniform float particle_size : hint_range(1.0, 5.0) = 2.2;
// Fraction of particles that peel out as glowing stray sparks (0..1)
uniform float particle_stray_chance : hint_range(0.0, 1.0) = 0.45;
// Brightness multiplier & dithered diamond halo radius during pre-fadeout glow
uniform float stray_glow_boost : hint_range(1.0, 2.5) = 1.65;
uniform float stray_glow_radius : hint_range(0.0, 5.0) = 2.4;

// --- Neon Blue Poly Palette ---
uniform vec4 col_core : source_color = vec4(0.94, 0.99, 1.00, 1.0);
uniform vec4 col_neon_cyan : source_color = vec4(0.30, 0.90, 1.00, 1.0);
uniform vec4 col_neon_blue : source_color = vec4(0.08, 0.50, 1.00, 1.0);
uniform vec4 col_deep_blue : source_color = vec4(0.04, 0.18, 0.62, 1.0);

const int MAX_PARTICLES = 28;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

// Array-free 4x4 ordered Bayer matrix [0..1) (OpenGL 3.3 safe)
float bayer4(vec2 p) {
	vec2 c = floor(mod(p, 4.0));
	float b0 = mod(floor(c.x * 0.5), 2.0);
	float b1 = mod(floor(c.y * 0.5), 2.0);
	float b2 = mod(c.x, 2.0);
	float b3 = mod(c.y, 2.0);
	float v = mod(b2 + b3, 2.0) * 8.0 + b3 * 4.0 + mod(b0 + b1, 2.0) * 2.0 + b1;
	return (v + 0.5) / 16.0;
}

void fragment() {
	vec2 px = floor(UV * canvas_size) + 0.5;
	vec2 origin = vec2(canvas_size.x * 0.5, 2.0);
	vec2 rel = px - origin;

	if (rel.y < 0.0) {
		discard;
	}

	// Bend exhaust stream subtly when ship banks or turns
	float y_norm_canvas = clamp(rel.y / max(canvas_size.y, 1.0), 0.0, 1.0);
	vec2 p = vec2(rel.x - exhaust_bend * y_norm_canvas * y_norm_canvas * 16.0, rel.y);
	float bayer = bayer4(px);

	vec4 final_col = vec4(0.0);

	// -------------------------------------------------------------------------
	// LAYER 1: FACETED POLY NEON-BLUE JET FLAME (4x4 BAYER DITHERED)
	// -------------------------------------------------------------------------
	float active_scale = mix(idle_flame_scale, 1.0, clamp(throttle, 0.0, 1.0));
	// Extra crisp length surge when full speed hits
	active_scale *= 1.0 + full_speed_amount * 0.18;

	if (active_scale > 0.02) {
		// Triangle-wave flicker keeps the flame sharp and geometric rather than blobby
		float flicker = (abs(fract(TIME * flame_speed * 1.45) * 2.0 - 1.0) - 0.5) * 0.14;
		float cur_len = max(flame_length * active_scale * (1.0 + flicker), 2.0);
		float yn = p.y / cur_len;

		if (yn >= 0.0 && yn <= 1.0) {
			// Angular poly-diamond silhouette: flares quickly out of nozzle, tapers sharply to point
			float peak_y = 0.16;
			float cur_max_w = mix(nozzle_width, flame_width, clamp(throttle, 0.0, 1.0));
			float half_w = yn < peak_y
				? mix(nozzle_width * 0.5, cur_max_w * 0.5, yn / peak_y)
				: mix(cur_max_w * 0.5, 0.0, (yn - peak_y) / (1.0 - peak_y));

			// Traveling angular Mach shock diamonds down the plume
			float shock_tri = abs(fract(yn * shock_diamonds - TIME * flame_speed) * 2.0 - 1.0);
			half_w *= mix(0.84, 1.14, shock_tri);

			float xn = abs(p.x) / max(half_w, 0.25);

			if (xn <= 1.08) {
				// Sharp faceted inner diamond core + tapered jet heat
				float jet_heat = (1.0 - xn) * (1.0 - yn * 0.80) + shock_tri * 0.18 * (1.0 - yn);
				float core_diamond = 1.0 - (
					abs(p.x) / max(cur_max_w * 0.28, 0.5)
					+ p.y / max(cur_len * 0.54, 1.0)
				);
				float heat = max(jet_heat, core_diamond * 1.18);

				// 4x4 Bayer dithering controls both color band stepping and edge erosion
				float d_heat = heat + (bayer - 0.5) * 0.34 * dither_strength;

				if (d_heat >= 0.18) {
					if (d_heat > 0.80) {
						final_col = vec4(col_core.rgb * 1.25, 1.0);
					} else if (d_heat > 0.56) {
						final_col = vec4(col_neon_cyan.rgb * 1.12, 1.0);
					} else if (d_heat > 0.34) {
						final_col = vec4(col_neon_blue.rgb, 1.0);
					} else {
						final_col = vec4(col_deep_blue.rgb, 1.0);
					}
				}
			}
		}
	}

	// -------------------------------------------------------------------------
	// LAYER 2: FULL-SPEED BLUE-WHITE PARTICLES + STRAY PRE-FADEOUT GLOW
	// -------------------------------------------------------------------------
	if (full_speed_amount > 0.01 && particle_count > 0) {
		float f_count = float(max(particle_count, 1));

		for (int i = 0; i < MAX_PARTICLES; i++) {
			if (i >= particle_count) {
				break;
			}
			float fi = float(i);

			// Smoothly ramp active particle density as full_speed_amount climbs 0 -> 1
			float gate = (fi + 0.5) / f_count;
			if (gate > full_speed_amount) {
				continue;
			}

			float h1 = hash11(fi * 17.3 + seed);
			float h2 = hash11(fi * 31.7 + seed + 3.1);
			float h3 = hash11(fi * 47.9 + seed + 9.7);
			float h4 = hash11(fi * 71.1 + seed + 15.3);

			float p_life = max(particle_lifetime * mix(0.72, 1.28, h3), 0.08);
			float t = fract(TIME / p_life + h1);

			bool is_stray = h4 < particle_stray_chance;

			// Particle trajectory along exhaust cone (stray particles peel wider & travel further)
			float start_x = (h2 - 0.5) * nozzle_width * 0.80;
			float travel_y = (1.0 - pow(1.0 - t, 1.25)) * (particle_speed * p_life) * (is_stray ? 1.12 : 0.92);
			float spread_dir = (h2 - 0.5) * 2.0;
			float cone_x = spread_dir * particle_spread * pow(t, is_stray ? 1.35 : 0.85) * (is_stray ? 1.70 : 0.85);
			// Subtle geometric zigzag on stray sparks
			float stray_zig = is_stray ? (abs(fract(t * 2.5 + h3) * 2.0 - 1.0) - 0.5) * 4.0 * t : 0.0;

			vec2 p_pos = floor(vec2(start_x + cone_x + stray_zig, travel_y)) + 0.5;
			vec2 dp = abs(p - p_pos);

			// Faceted pixel-diamond distance (matches poly ship aesthetic)
			float poly_d = dp.x + dp.y;

			// Stray particles surge bright right before fading out (t in 0.58..0.90)
			float glow_peak = is_stray
				? smoothstep(0.56, 0.74, t) * (1.0 - smoothstep(0.78, 0.94, t))
				: 0.0;

			float base_r = max(particle_size * 0.5 * mix(0.75, 1.20, h3), 0.50);
			float core_r = max(base_r * (1.0 - t * 0.35) + glow_peak * 0.95, 0.55);
			float halo_r = core_r + (is_stray ? glow_peak * stray_glow_radius : 0.0);

			if (poly_d > halo_r) {
				continue;
			}

			// Bayer-dithered fadeout threshold
			float fade = is_stray
				? (1.0 - smoothstep(0.78, 1.0, t))
				: (1.0 - smoothstep(0.54, 1.0, t));
			float fade_dither = fade + (1.0 - dither_strength) * 0.30;

			vec4 p_col = vec4(0.0);

			if (poly_d <= core_r) {
				if (bayer <= fade_dither) {
					vec3 base_rgb = mix(col_core.rgb, col_neon_cyan.rgb, smoothstep(0.12, 0.52, t));
					base_rgb = mix(base_rgb, col_neon_blue.rgb, smoothstep(0.52, 0.90, t));
					// Pre-fadeout white-hot flash on stray particles
					vec3 lit_rgb = mix(base_rgb * 1.15, col_core.rgb * stray_glow_boost, glow_peak);
					p_col = vec4(lit_rgb, 1.0);
				}
			} else if (is_stray && glow_peak > 0.05) {
				// Dithered diamond glow halo expanding around stray sparks right before they vanish
				float halo_t = 1.0 - (poly_d - core_r) / max(halo_r - core_r, 0.1);
				float halo_prob = halo_t * glow_peak * fade * mix(0.65, 1.15, dither_strength);
				if (bayer < halo_prob) {
					vec3 halo_rgb = mix(col_neon_cyan.rgb, col_core.rgb, halo_t) * (1.05 + glow_peak * 0.40);
					p_col = vec4(halo_rgb, 1.0);
				}
			}

			// Brighter blue-white sparks override underlying dark jet bands cleanly
			if (p_col.a > 0.5) {
				float p_luma = dot(p_col.rgb, vec3(0.299, 0.587, 0.114));
				float f_luma = dot(final_col.rgb, vec3(0.299, 0.587, 0.114));
				if (final_col.a < 0.5 || p_luma >= f_luma) {
					final_col = p_col;
				}
			}
		}
	}

	if (final_col.a <= 0.01) {
		discard;
	}
	COLOR = final_col;
}