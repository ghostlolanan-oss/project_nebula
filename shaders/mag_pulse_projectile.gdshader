shader_type canvas_item;
render_mode unshaded;

// Bolt head near +X, sparkling electric tail trailing toward -X
uniform vec2 canvas_size = vec2(96.0, 44.0);
uniform float pixel_size : hint_range(1.0, 4.0, 1.0) = 1.0;
uniform float bolt_length_px : hint_range(8.0, 28.0, 0.5) = 16.0;
uniform float bolt_half_w_px : hint_range(2.0, 8.0, 0.5) = 3.8;
uniform float tail_length_px : hint_range(16.0, 62.0, 1.0) = 44.0;
uniform float head_offset_x_px : hint_range(0.0, 28.0, 1.0) = 18.0;

uniform float impact_progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 1.0;

// Electric Mag-Blue Palette (matches Project Nebula Mag weapons)
uniform vec4 col_core : source_color = vec4(0.96, 0.99, 1.00, 1.0);
uniform vec4 col_ice : source_color = vec4(0.68, 0.95, 1.00, 1.0);
uniform vec4 col_cyan : source_color = vec4(0.24, 0.78, 1.00, 1.0);
uniform vec4 col_blue : source_color = vec4(0.08, 0.42, 0.92, 0.92);
uniform vec4 col_deep : source_color = vec4(0.05, 0.20, 0.62, 0.72);

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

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
	vec2 grid_dim = floor(canvas_size / ps);
	vec2 cell = floor(UV * grid_dim);
	vec2 px = (cell + 0.5) * ps - canvas_size * 0.5;
	float bayer = bayer4(cell);

	vec2 head_center = vec2(head_offset_x_px, 0.0);
	vec2 p = px - head_center;
	vec4 out_col = vec4(0.0);
	float t = TIME;

	if (impact_progress <= 0.001) {
		// 1. SPARKLING ELECTRIC TAIL BEHIND THE BOLT (p.x < 0.0)
		if (p.x <= 2.0 && p.x >= -tail_length_px) {
			float tail_t = clamp(-p.x / max(tail_length_px, 1.0), 0.0, 1.0);
			// Crisp crackling sine-zigzag magnetic filament along tail
			float arc_y = sin(tail_t * 16.0 - t * 34.0 + seed * 4.1) * (1.0 + tail_t * 2.6);
			float half_w = mix(bolt_half_w_px * 0.92, 0.65, pow(tail_t, 0.78));
			float dy = abs(p.y - arc_y * 0.52);

			// Core ion stream
			if (dy <= half_w + 1.5) {
				float norm_y = dy / max(half_w, 0.5);
				float stream_fade = (1.0 - tail_t * 0.85);
				vec4 scol = vec4(0.0);
				if (norm_y < 0.36 && tail_t < 0.55) {
					scol = col_ice;
				} else if (norm_y < 0.78 && stream_fade > bayer * 0.42) {
					scol = col_cyan;
				} else if (norm_y < 1.12 && stream_fade > bayer * 0.68) {
					scol = col_blue;
				}
				if (scol.a > 0.01) {
					out_col = blend_over(out_col, scol);
				}
			}

			// Twinkling pixel sparkles scattered inside the wake cone!
			float spark_cone = mix(bolt_half_w_px * 1.4, bolt_half_w_px * 3.1, tail_t);
			if (abs(p.y) <= spark_cone) {
				// Quantized scrolling sparkle grid so sparkles twinkle crisply pixel-by-pixel
				float time_step = floor(t * 18.0 + seed * 7.0);
				vec2 sp_cell = floor(vec2((p.x - t * 72.0) / (ps * 2.0), p.y / (ps * 2.0)));
				float rnd = hash21(sp_cell + vec2(seed * 11.3, time_step * 0.37));
				float twinkle = sin(t * 28.0 + rnd * 40.0) * 0.5 + 0.5;
				float prob_gate = mix(0.84, 0.93, tail_t);
				if (rnd > prob_gate && twinkle > 0.35) {
					vec4 sp_col = (rnd > prob_gate + 0.045) ? col_core : ((rnd > prob_gate + 0.02) ? col_ice : col_cyan);
					sp_col.a = (1.0 - tail_t * 0.72) * (0.65 + twinkle * 0.35);
					out_col = blend_over(out_col, sp_col);
				}
			}
		}

		// 2. SLEEK ELECTRIC-BLUE MAGNETIC PULSE BOLT HEAD
		// Tapered capsule-diamond silhouette pointing toward +X
		float pulse = sin(t * 18.0 + seed * 2.3) * 0.5 + 0.5;
		float half_l = bolt_length_px * 0.5;
		// Asymmetric tapered shape: sharper nose (+X), slightly fuller waist
		float rx = (p.x >= 0.0) ? (p.x / max(half_l * 1.05, 1.0)) : (p.x / max(half_l * 0.95, 1.0));
		float ry = p.y / max(bolt_half_w_px * (0.94 + pulse * 0.12), 1.0);
		float r_bolt = length(vec2(rx, ry));

		if (r_bolt < 1.25) {
			vec4 bcol = vec4(0.0);
			if (r_bolt < 0.38) {
				bcol = col_core;
			} else if (r_bolt < 0.68) {
				bcol = col_ice;
			} else if (r_bolt < 0.94) {
				bcol = col_cyan;
			} else if (r_bolt < 1.08) {
				bcol = col_blue;
			} else {
				float halo = (1.25 - r_bolt) / 0.17;
				if (halo > bayer * 0.80) {
					bcol = col_deep;
				}
			}
			out_col = blend_over(out_col, bcol);
		}
	} else {
		// 3. ELECTRIC SPARK IMPACT BURST
		float ip = clamp(impact_progress, 0.0, 1.0);
		float dist = length(p);
		float ring_r = 4.0 + pow(ip, 0.60) * 16.0;
		if (abs(dist - ring_r) <= mix(2.5, 1.0, ip) && (1.0 - ip) > bayer * 0.60) {
			vec4 rcol = mix(col_core, col_cyan, ip);
			rcol.a = 1.0 - ip * 0.85;
			out_col = blend_over(out_col, rcol);
		}
		// 4-point electric star flash at impact center
		float star_d = min(abs(p.x) + abs(p.y) * 2.4, abs(p.y) + abs(p.x) * 2.4);
		float star_r = (1.0 - ip) * 11.0;
		if (star_d < star_r && ip < 0.55) {
			vec4 fcol = (star_d < star_r * 0.45) ? col_core : col_ice;
			fcol.a = 1.0 - ip / 0.55;
			out_col = blend_over(out_col, fcol);
		}
		// Sparkling radial electric motes
		for (int i = 0; i < 10; i++) {
			float fi = float(i);
			float a = (fi / 10.0) * 6.28318 + hash11(fi * 13.7 + seed) * 0.55;
			float sd = (7.0 + hash11(fi * 29.1 + seed) * 15.0) * pow(ip, 0.62);
			vec2 sp = vec2(cos(a), sin(a)) * sd;
			if (length(p - sp) <= mix(1.8, 0.8, ip) && ip < 0.90) {
				vec4 scol = (ip < 0.40) ? col_core : ((ip < 0.72) ? col_ice : col_cyan);
				scol.a = 1.0 - smoothstep(0.55, 0.92, ip);
				out_col = blend_over(out_col, scol);
			}
		}
	}

	COLOR = out_col;
}
