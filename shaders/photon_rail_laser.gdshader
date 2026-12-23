shader_type canvas_item;
render_mode unshaded;

// UV.x = 0.5 is centerline, UV.y = 1.0 is muzzle (d=0), UV.y = 0.0 is beam tip (d=beam_length).
uniform float canvas_width = 84.0;
uniform float beam_length = 1250.0;
uniform float pixel_size : hint_range(1.0, 4.0, 1.0) = 1.0;
uniform float core_half_width : hint_range(3.0, 14.0) = 6.5;
uniform float coil_radius_px : hint_range(8.0, 26.0) = 15.0;

uniform float fire_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float hit_active : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 1.0;

// Photonic Rail Palette (matches photon_rail gun: glowing yellow core + spiraling light-purple coils!)
uniform vec4 col_white : source_color = vec4(1.00, 1.00, 0.96, 1.0);
uniform vec4 col_light_yellow : source_color = vec4(1.00, 0.95, 0.58, 1.0);
uniform vec4 col_gold_yellow : source_color = vec4(1.00, 0.80, 0.24, 1.0);
uniform vec4 col_purple_hi : source_color = vec4(0.95, 0.86, 1.00, 1.0);
uniform vec4 col_light_purple : source_color = vec4(0.80, 0.58, 1.00, 1.0);
uniform vec4 col_deep_purple : source_color = vec4(0.50, 0.26, 0.86, 0.92);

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
	if (fire_intensity <= 0.005) {
		COLOR = vec4(0.0);
	} else {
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

		float t = TIME;
		vec4 out_col = vec4(0.0);

		float tip_taper = (hit_active > 0.5) ? 1.0 : smoothstep(0.0, 26.0, len_safe - d_px);
		float env = fire_intensity * tip_taper;

		// Helical coil phase running rapidly forward from muzzle (d=0) -> tip (d=len_safe)!
		float coil_freq = 0.095;
		float coil_speed = 24.0;
		float phase_a = d_px * coil_freq - t * coil_speed + seed * 3.1;
		float phase_b = phase_a + 3.14159265; // Twin counter-phased helix strands like the gun's coil rings!

		float c_rad = coil_radius_px * env * (0.92 + 0.08 * sin(d_px * 0.03 - t * 14.0));
		float coil_thick = 2.6 * env;

		// Coil strand A & B positions (x = sin, depth z = cos: z < 0 passes BEHIND core, z >= 0 wraps IN FRONT of core!)
		float xa = sin(phase_a) * c_rad;
		float za = cos(phase_a);
		float xb = sin(phase_b) * c_rad;
		float zb = cos(phase_b);

		// 1. BACK HALF OF HELICAL LIGHT-PURPLE COILS (behind the central yellow laser core!)
		if (za < 0.0) {
			float da = abs(x_px - xa);
			if (da <= coil_thick + 1.0) {
				vec4 cc = (da < coil_thick * 0.5) ? col_light_purple : col_deep_purple;
				cc.a *= 0.78;
				out_col = blend_over(out_col, cc);
			}
		}
		if (zb < 0.0) {
			float db = abs(x_px - xb);
			if (db <= coil_thick + 1.0) {
				vec4 cc = (db < coil_thick * 0.5) ? col_light_purple : col_deep_purple;
				cc.a *= 0.78;
				out_col = blend_over(out_col, cc);
			}
		}

		// 2. FOCUSED LIGHT-YELLOW & LIGHT-PURPLE CENTRAL LASER BEAM!
		float pulse_w = sin(d_px * 0.06 - t * 30.0) * 0.5 + 0.5;
		float hw = (core_half_width + exp(-d_px * 0.06) * 3.5) * env * (0.90 + pulse_w * 0.18);
		if (hw > 0.4 && ax <= hw + 4.0) {
			float nx = ax / max(hw, 0.5);
			vec4 bcol = vec4(0.0);
			if (nx < 0.34) {
				bcol = col_white;
			} else if (nx < 0.68) {
				bcol = (pulse_w > 0.65 && nx < 0.48) ? col_white : col_light_yellow;
			} else if (nx < 0.94) {
				bcol = col_gold_yellow;
			} else if (nx < 1.24) {
				float edge = (1.24 - nx) / 0.30;
				if (edge > bayer * 0.72) {
					bcol = vec4(col_light_purple.rgb, 0.72);
				}
			}
			out_col = blend_over(out_col, bcol);
		}

		// 3. FRONT HALF OF HELICAL LIGHT-PURPLE COILS (wrapping vibrantly IN FRONT of the yellow laser!)
		// Plus crisp light-yellow highlight glints where each coil crosses over the beam centerline!
		if (za >= 0.0) {
			float da = abs(x_px - xa);
			if (da <= coil_thick + 1.4) {
				float nf = da / max(coil_thick, 0.5);
				vec4 cc;
				if (nf < 0.42) {
					cc = (za > 0.72) ? col_white : col_purple_hi;
				} else if (nf < 0.88) {
					cc = col_light_purple;
				} else {
					cc = col_deep_purple;
					cc.a = 0.72;
				}
				// Highlight catchlight where the front purple coil crosses the yellow beam
				if (abs(xa) < hw * 0.85 && nf < 0.55) {
					cc = mix(cc, col_light_yellow, 0.45);
				}
				out_col = blend_over(out_col, cc);
			}
		}
		if (zb >= 0.0) {
			float db = abs(x_px - xb);
			if (db <= coil_thick + 1.4) {
				float nf = db / max(coil_thick, 0.5);
				vec4 cc;
				if (nf < 0.42) {
					cc = (zb > 0.72) ? col_white : col_purple_hi;
				} else if (nf < 0.88) {
					cc = col_light_purple;
				} else {
					cc = col_deep_purple;
					cc.a = 0.72;
				}
				if (abs(xb) < hw * 0.85 && nf < 0.55) {
					cc = mix(cc, col_light_yellow, 0.45);
				}
				out_col = blend_over(out_col, cc);
			}
		}

		// 4. MUZZLE BLOOM (light yellow & purple coil collar at d=0)
		float md = length(vec2(x_px, d_px - 2.0));
		float mr = (coil_radius_px * 0.95) * fire_intensity;
		if (md < mr) {
			float mf = 1.0 - md / max(mr, 1.0);
			if (mf > bayer * 0.55) {
				vec4 mcol = (mf > 0.58) ? col_white : ((mf > 0.30) ? col_light_yellow : col_light_purple);
				out_col = blend_over(out_col, mcol);
			}
		}

		// 5. IMPACT PRISM FLARE AT BEAM TIP
		if (hit_active > 0.5) {
			float id = length(vec2(x_px, len_safe - d_px));
			float ir = (coil_radius_px * 1.25 + sin(t * 36.0) * 2.5) * fire_intensity;
			if (id < ir) {
				float ifac = 1.0 - id / max(ir, 1.0);
				if (ifac > bayer * 0.50) {
					vec4 icol = (ifac > 0.58) ? col_white : ((ifac > 0.32) ? col_light_yellow : col_light_purple);
					out_col = blend_over(out_col, icol);
				}
			}
		}

		COLOR = out_col;
	}
}
