shader_type canvas_item;
render_mode unshaded;

uniform vec2 canvas_size = vec2(60.0, 36.0);
uniform float pixel_size : hint_range(1.0, 4.0, 1.0) = 1.0;
// 0.0 = just fired -> 1.0 = about to detonate (speeds up armed blink & plasma core!)
uniform float arm_progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 1.0;

uniform vec4 col_hull_hi : source_color = vec4(0.68, 0.76, 0.88, 1.0);
uniform vec4 col_hull_mid : source_color = vec4(0.36, 0.44, 0.58, 1.0);
uniform vec4 col_hull_dk : source_color = vec4(0.14, 0.18, 0.28, 1.0);
uniform vec4 col_copper : source_color = vec4(0.84, 0.48, 0.22, 1.0);
uniform vec4 col_core : source_color = vec4(1.00, 0.98, 0.82, 1.0);
uniform vec4 col_yellow : source_color = vec4(1.00, 0.82, 0.20, 1.0);
uniform vec4 col_orange : source_color = vec4(1.00, 0.40, 0.06, 1.0);
uniform vec4 col_red : source_color = vec4(0.95, 0.18, 0.12, 1.0);

void fragment() {
	float ps = max(pixel_size, 1.0);
	vec2 grid_dim = floor(canvas_size / ps);
	vec2 cell = floor(UV * grid_dim);
	vec2 p = (cell + 0.5) * ps - canvas_size * 0.5;

	vec4 col = vec4(0.0);
	float blink_freq = mix(8.0, 34.0, arm_progress * arm_progress);
	float blink = sin(TIME * blink_freq + seed) * 0.5 + 0.5;

	// 1. Hot thruster flame behind warhead (p.x < -9.0)
	if (p.x < -8.5 && p.x > -26.0) {
		float tail = (-p.x - 8.5) / 17.5;
		float flicker = sin(TIME * 32.0 + p.x * 0.7 + seed) * 1.1;
		float half_w = mix(4.6, 0.7, tail) + flicker * 0.35;
		float dy = abs(p.y);
		if (dy < half_w) {
			float f = dy / max(half_w, 0.5);
			if (tail < 0.30 && f < 0.55) {
				col = col_core;
			} else if (tail < 0.62 && f < 0.75) {
				col = col_yellow;
			} else {
				col = col_orange;
				col.a = 1.0 - tail * 0.65;
			}
		}
	}

	// 2. Stabilizer tail fins (p.x in -10..-3, wider |p.y|)
	if (p.x >= -10.5 && p.x <= -3.0) {
		float fin_t = (p.x + 10.5) / 7.5;
		float fin_w = mix(9.2, 5.5, fin_t);
		if (abs(p.y) <= fin_w && abs(p.y) >= 4.2) {
			col = (p.y < 0.0) ? col_hull_mid : col_hull_dk;
			if (abs(p.y) > fin_w - 1.4) {
				col = col_copper;
			}
		}
	}

	// 3. Chunky bulbous nuke warhead body (p.x in -9..+12)
	if (p.x >= -9.0 && p.x <= 12.5) {
		float rx = (p.x - 1.0) / 11.5;
		float body_half_h = 6.8 * sqrt(max(0.0, 1.0 - rx * rx * 0.88));
		if (p.x < -3.0) {
			body_half_h = min(body_half_h, 5.4);
		}
		if (abs(p.y) <= body_half_h) {
			// Metallic cylindrical shading (top-lit -Y, shadowed +Y)
			float shade = p.y / max(body_half_h, 1.0);
			if (shade < -0.35) {
				col = col_hull_hi;
			} else if (shade < 0.30) {
				col = col_hull_mid;
			} else {
				col = col_hull_dk;
			}

			// Copper warhead collar band
			if (abs(p.x - 4.5) <= 1.3 || abs(p.x + 4.5) <= 1.1) {
				col = (shade < 0.25) ? col_copper : col_hull_dk;
			}

			// Glowing plasma containment ring in the belly of the nuke
			if (abs(p.x - 0.0) <= 2.3 && abs(p.y) <= body_half_h - 1.4) {
				float glow_r = abs(p.y) / max(body_half_h - 1.4, 1.0);
				if (glow_r < 0.42 + arm_progress * 0.25) {
					col = mix(col_yellow, col_core, 0.55 + blink * 0.45);
				} else {
					col = col_orange;
				}
			}

			// Armed blinking nose beacon (p.x > 8.2)
			if (p.x > 8.2) {
				if (blink > 0.45 || arm_progress > 0.82) {
					col = (arm_progress > 0.72) ? col_core : col_yellow;
				} else {
					col = col_red;
				}
			}
		}
	}

	COLOR = col;
}
