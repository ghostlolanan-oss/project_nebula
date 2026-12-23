shader_type canvas_item;
render_mode unshaded;

// Canvas spans width = 96 px (orb near +X front, burning trail stretching behind toward -X), height = 48 px.
uniform vec2 canvas_size = vec2(96.0, 48.0);
uniform float pixel_size : hint_range(1.0, 4.0, 1.0) = 1.0;
uniform float orb_radius_px : hint_range(4.0, 16.0, 0.5) = 8.5;
uniform float trail_length_px : hint_range(12.0, 64.0, 1.0) = 44.0;
uniform float orb_offset_x_px : hint_range(0.0, 32.0, 1.0) = 18.0;

uniform float pulse_speed : hint_range(1.0, 24.0) = 12.0;
uniform float impact_progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 1.0;

// Stepped molten plasma palette (matches Project Nebula orange-yellow plasma)
uniform vec4 col_core : source_color = vec4(1.00, 0.99, 0.84, 1.0);
uniform vec4 col_yellow : source_color = vec4(1.00, 0.84, 0.22, 1.0);
uniform vec4 col_orange : source_color = vec4(1.00, 0.44, 0.08, 1.0);
uniform vec4 col_crimson : source_color = vec4(0.76, 0.14, 0.04, 0.90);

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

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Array-free 4x4 Bayer matrix [0..1) (GL Compatibility / OpenGL 3.3 safe)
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
	vec2 grid_dim = floor(canvas_size / ps);
	vec2 cell = floor(UV * grid_dim);
	vec2 px = (cell + 0.5) * ps - canvas_size * 0.5;
	float bayer = bayer4(cell);

	// Orb center shifted slightly forward (+X) so there's ample room behind (-X) for the burning wake
	vec2 orb_center = vec2(orb_offset_x_px, 0.0);
	vec2 p = px - orb_center;

	vec4 out_col = vec4(0.0);
	float t = TIME;

	if (impact_progress <= 0.001) {
		float pulse = sin(t * pulse_speed + seed) * 0.5 + 0.5;

		// 1. BURNING FLAME TRAIL BEHIND THE ORB (p.x < 0.0)
		if (p.x <= 2.0 && p.x >= -trail_length_px) {
			float tail_t = clamp(-p.x / max(trail_length_px, 1.0), 0.0, 1.0);
			// Undulating turbulent plasma wake
			float wave_y = sin(tail_t * 9.0 - t * 24.0 + seed * 3.1) * (1.2 + tail_t * 2.4);
			float n1 = vnoise(vec2(tail_t * 7.0 - t * 14.0, (p.y - wave_y) * 0.25 + seed * 7.0));
			float n2 = vnoise(vec2(tail_t * 14.0 - t * 22.0, p.y * 0.45 + seed * 13.0));
			float turb = n1 * 0.65 + n2 * 0.35;

			float half_w = orb_radius_px * mix(0.88, 0.16, pow(tail_t, 0.85)) * (0.78 + turb * 0.48);
			float dy = abs(p.y - wave_y * 0.55);
			float norm_y = dy / max(half_w, 0.5);

			// Heat intensity drops off toward the rear tip & outer edges
			float heat = (1.0 - norm_y) * (1.0 - tail_t * 0.78) + (turb - 0.42) * 0.36;
			if (heat > 0.16) {
				vec4 tcol = vec4(0.0);
				if (heat > 0.76) {
					tcol = col_core;
				} else if (heat > 0.54) {
					tcol = col_yellow;
				} else if (heat > 0.34) {
					tcol = col_orange;
				} else if (heat > 0.18 + bayer * 0.16) {
					tcol = col_crimson;
					tcol.a = 0.85;
				}
				// Crisp pixel-dithered fade at the very tail tip
				if (tcol.a > 0.01 && (1.0 - tail_t) + 0.12 > bayer * 0.42) {
					out_col = blend_over(out_col, tcol);
				}
			}
		}

		// 2. GRADIENTED GLOWING PLASMA BALL
		float ang = atan(p.y, p.x);
		float surf_ripple = sin(ang * 5.0 + t * 15.0 + seed) * 0.06
			+ cos(ang * 3.0 - t * 10.0) * 0.04;
		float eff_r = orb_radius_px * (0.94 + pulse * 0.12);
		float r_norm = length(p) / max(eff_r, 1.0) + surf_ripple;

		// Smooth stepped multi-band plasma gradient (core -> yellow -> orange -> crimson corona)
		if (r_norm < 1.18) {
			vec4 orb_col = vec4(0.0);
			if (r_norm < 0.34) {
				orb_col = col_core;
			} else if (r_norm < 0.62) {
				// Subtle gradient shimmer between core & yellow
				float g_mix = smoothstep(0.34, 0.62, r_norm);
				orb_col = mix(col_core, col_yellow, step(bayer * 0.35 + 0.30, g_mix));
			} else if (r_norm < 0.86) {
				orb_col = col_orange;
			} else if (r_norm < 1.02) {
				orb_col = col_crimson;
			} else {
				// Faint flickering outer pixel glow halo
				float halo = (1.18 - r_norm) / 0.16;
				if (halo > bayer * 0.85) {
					orb_col = vec4(col_orange.rgb, 0.55);
				}
			}
			out_col = blend_over(out_col, orb_col);
		}
	} else {
		// 3. IMPACT BURST (at orb center)
		float ip = clamp(impact_progress, 0.0, 1.0);
		float core_r = orb_radius_px * (1.25 - ip * 1.15);
		float ring_r = orb_radius_px * (0.65 + pow(ip, 0.65) * 2.25);
		float dist = length(p);

		// Expanding hot plasma ring
		float ring_w = mix(3.5, 1.2, ip);
		if (abs(dist - ring_r) <= ring_w && (1.0 - ip) > bayer * 0.65) {
			vec4 rcol = mix(col_yellow, col_orange, ip);
			rcol.a = (1.0 - ip * 0.85);
			out_col = blend_over(out_col, rcol);
		}

		// Shrinking blinding core flash
		if (core_r > 0.5 && dist < core_r) {
			float f = dist / core_r;
			vec4 ccol = (f < 0.5) ? col_core : col_yellow;
			ccol.a = 1.0 - smoothstep(0.45, 1.0, ip);
			out_col = blend_over(out_col, ccol);
		}

		// Radial pixel sparks
		for (int i = 0; i < 10; i++) {
			float fi = float(i);
			float a = (fi / 10.0) * 6.28318 + hash11(fi * 17.3 + seed) * 0.55;
			float sp_dist = (8.0 + hash11(fi * 31.7 + seed) * 18.0) * pow(ip, 0.65);
			vec2 sp_pos = vec2(cos(a), sin(a)) * sp_dist;
			float sd = length(p - sp_pos);
			if (sd <= mix(2.0, 0.8, ip) && ip < 0.88) {
				vec4 scol = (ip < 0.35) ? col_core : ((ip < 0.65) ? col_yellow : col_orange);
				scol.a = 1.0 - smoothstep(0.55, 0.90, ip);
				out_col = blend_over(out_col, scol);
			}
		}
	}

	COLOR = out_col;
}
