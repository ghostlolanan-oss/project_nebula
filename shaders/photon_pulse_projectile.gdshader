shader_type canvas_item;
render_mode unshaded;

// Arrow head near +X, blazing golden-lavender trail stretching behind toward -X
uniform vec2 canvas_size = vec2(104.0, 44.0);
uniform float pixel_size : hint_range(1.0, 4.0, 1.0) = 1.0;
uniform float arrow_length_px : hint_range(10.0, 26.0, 0.5) = 17.0;
uniform float arrow_wing_px : hint_range(4.0, 12.0, 0.5) = 7.5;
uniform float trail_length_px : hint_range(20.0, 68.0, 1.0) = 52.0;
uniform float head_offset_x_px : hint_range(0.0, 28.0, 1.0) = 20.0;

uniform float impact_progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 1.0;

// Photonic Light-Yellow & Shimmering Light-Purple Palette
uniform vec4 col_white : source_color = vec4(1.00, 1.00, 0.96, 1.0);
uniform vec4 col_light_yellow : source_color = vec4(1.00, 0.95, 0.62, 1.0);
uniform vec4 col_gold_yellow : source_color = vec4(1.00, 0.80, 0.24, 1.0);
uniform vec4 col_blaze_orange : source_color = vec4(1.00, 0.54, 0.16, 0.92);
uniform vec4 col_light_purple : source_color = vec4(0.84, 0.66, 1.00, 1.0);
uniform vec4 col_purple_hi : source_color = vec4(0.95, 0.86, 1.00, 1.0);
uniform vec4 col_violet_glow : source_color = vec4(0.62, 0.38, 0.96, 0.85);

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

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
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

	vec2 head_pos = vec2(head_offset_x_px, 0.0);
	vec2 p = px - head_pos;
	vec4 out_col = vec4(0.0);
	float t = TIME;

	if (impact_progress <= 0.001) {
		// 1. BLAZING GOLDEN-YELLOW & LAVENDER TRAIL BEHIND THE ARROW (p.x <= 0.0)
		if (p.x <= 2.0 && p.x >= -trail_length_px) {
			float tail_t = clamp(-p.x / max(trail_length_px, 1.0), 0.0, 1.0);
			float wave = sin(tail_t * 10.0 - t * 28.0 + seed * 3.7) * (0.9 + tail_t * 2.2);
			float n = vnoise(vec2(tail_t * 9.0 - t * 20.0, (p.y - wave * 0.45) * 0.30 + seed * 7.0));
			float half_w = mix(arrow_wing_px * 0.72, 0.8, pow(tail_t, 0.80)) * (0.78 + n * 0.48);
			float dy = abs(p.y - wave * 0.42);
			float norm_y = dy / max(half_w, 0.5);

			float blaze = (1.0 - norm_y) * (1.0 - tail_t * 0.74) + (n - 0.44) * 0.38;
			if (blaze > 0.14) {
				vec4 tcol = vec4(0.0);
				if (blaze > 0.78) {
					tcol = col_white;
				} else if (blaze > 0.56) {
					tcol = col_light_yellow;
				} else if (blaze > 0.36) {
					tcol = col_gold_yellow;
				} else if (blaze > 0.22 + bayer * 0.14) {
					// Subtle prismatic light-purple edge flicker along outer blazing wake!
					tcol = (sin(p.x * 0.45 - t * 24.0 + abs(p.y)) > 0.25) ? col_light_purple : col_blaze_orange;
					tcol.a = 0.85;
				}
				if (tcol.a > 0.01 && (1.0 - tail_t) + 0.12 > bayer * 0.45) {
					out_col = blend_over(out_col, tcol);
				}
			}
		}

		// 2. SHARP ARROW-LIKE PHOTON PROJECTILE (light yellow body + shimmering light purple tips!)
		// Nose tip at x = +tip_x, swept arrow wings back to x = -back_x with a crisp V-notch at the rear!
		float tip_x = arrow_length_px * 0.56;
		float back_x = -arrow_length_px * 0.44;
		if (p.x <= tip_x + 1.5 && p.x >= back_x - 1.5) {
			float along = clamp((tip_x - p.x) / max(arrow_length_px, 1.0), 0.0, 1.0); // 0 at sharp tip -> 1 at rear wings
			float outer_y = along * arrow_wing_px;
			// Rear inner V-notch cuts out the center behind x = -2.0 so it reads unmistakably as an ARROW!
			float notch_x = back_x + 5.2;
			float inner_y = (p.x < notch_x) ? ((notch_x - p.x) / max(notch_x - back_x, 1.0)) * (arrow_wing_px * 0.62) : -1.0;

			float ay = abs(p.y);
			if (p.x <= tip_x && ay <= outer_y + 0.65 && ay >= inner_y) {
				float shimmer = sin(t * 24.0 + p.x * 0.85 + ay * 0.9 + seed * 5.0) * 0.5 + 0.5;
				// Leading arrowhead tip (along < 0.34) AND sharp wing tips (along > 0.72 & near outer_y) = SHIMMERING LIGHT PURPLE!
				bool is_nose_tip = along < 0.35;
				bool is_wing_tip = (along > 0.68 && ay > outer_y - 2.4);

				vec4 acol;
				if (is_nose_tip || is_wing_tip) {
					if (shimmer > 0.72 && (along < 0.16 || ay > outer_y - 1.1)) {
						acol = col_white;
					} else if (shimmer > 0.36) {
						acol = col_purple_hi;
					} else {
						acol = col_light_purple;
					}
				} else {
					// Radiant light-yellow crystalline arrow shaft & inner core
					float edge_dist = outer_y - ay;
					if (ay <= 1.35 || edge_dist > 2.2) {
						acol = (shimmer > 0.65) ? col_white : col_light_yellow;
					} else if (edge_dist > 0.9) {
						acol = col_light_yellow;
					} else {
						acol = col_gold_yellow;
					}
				}
				out_col = blend_over(out_col, acol);
			}
		}
	} else {
		// 3. PRISMATIC YELLOW & LIGHT-PURPLE ARROW IMPACT FLASH
		float ip = clamp(impact_progress, 0.0, 1.0);
		float dist = length(p);
		float ring_r = 4.0 + pow(ip, 0.58) * 18.0;
		if (abs(dist - ring_r) <= mix(2.6, 1.0, ip) && (1.0 - ip) > bayer * 0.58) {
			vec4 rcol = mix(col_light_yellow, col_light_purple, ip);
			rcol.a = 1.0 - ip * 0.85;
			out_col = blend_over(out_col, rcol);
		}
		float diamond_d = abs(p.x) + abs(p.y);
		float diamond_r = (1.0 - ip) * 11.5;
		if (diamond_d < diamond_r && ip < 0.60) {
			vec4 fcol = (diamond_d < diamond_r * 0.45) ? col_white : col_light_yellow;
			fcol.a = 1.0 - ip / 0.60;
			out_col = blend_over(out_col, fcol);
		}
		for (int i = 0; i < 10; i++) {
			float fi = float(i);
			float a = (fi / 10.0) * 6.28318 + hash11(fi * 17.3 + seed) * 0.50;
			float sd = (7.0 + hash11(fi * 29.7 + seed) * 16.0) * pow(ip, 0.62);
			vec2 sp = vec2(cos(a), sin(a)) * sd;
			if (length(p - sp) <= mix(1.9, 0.8, ip) && ip < 0.90) {
				vec4 scol = (mod(fi, 2.0) < 0.5) ? col_light_yellow : col_light_purple;
				if (ip < 0.30) {
					scol = col_white;
				}
				scol.a = 1.0 - smoothstep(0.55, 0.92, ip);
				out_col = blend_over(out_col, scol);
			}
		}
	}

	COLOR = out_col;
}
