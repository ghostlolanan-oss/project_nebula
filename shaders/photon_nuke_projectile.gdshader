shader_type canvas_item;
render_mode unshaded;

uniform vec2 canvas_size = vec2(64.0, 48.0);
uniform float pixel_size : hint_range(1.0, 4.0, 1.0) = 1.0;
uniform float arm_progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 1.0;

uniform vec4 col_white : source_color = vec4(1.00, 1.00, 0.94, 1.0);
uniform vec4 col_light_yellow : source_color = vec4(1.00, 0.95, 0.60, 1.0);
uniform vec4 col_gold : source_color = vec4(1.00, 0.78, 0.22, 1.0);
uniform vec4 col_amber : source_color = vec4(0.88, 0.50, 0.12, 1.0);
uniform vec4 col_prism_lav : source_color = vec4(0.86, 0.72, 1.00, 0.92);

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
	vec2 p = (cell + 0.5) * ps - canvas_size * 0.5;
	float bayer = bayer4(cell);

	float t = TIME;
	float pulse = sin(t * mix(9.0, 28.0, arm_progress) + seed) * 0.5 + 0.5;
	vec4 out_col = vec4(0.0);

	// 1. Subtle radiant golden-lavender wake behind crystal
	if (p.x < -4.0 && p.x > -28.0) {
		float wt = (-p.x - 4.0) / 24.0;
		float hw = mix(5.5, 0.8, wt);
		if (abs(p.y) < hw && (1.0 - wt) > bayer * 0.65) {
			vec4 wcol = (abs(p.y) < hw * 0.45 && wt < 0.55) ? col_light_yellow : ((wt < 0.72) ? col_gold : col_prism_lav);
			wcol.a = (1.0 - wt) * 0.82;
			out_col = blend_over(out_col, wcol);
		}
	}

	// 2. Outer radiant glow aura around crystal
	float glow_r = 16.0 + arm_progress * 4.0 + pulse * 2.0;
	float dist = length(p * vec2(0.85, 1.15));
	if (dist < glow_r) {
		float gf = 1.0 - dist / glow_r;
		if (gf > bayer * 0.88) {
			out_col = blend_over(out_col, vec4(col_light_yellow.rgb, gf * 0.45));
		}
	}

	// 3. FACETED GLOWING YELLOW CRYSTAL WARHEAD (sharp elongated hexagonal crystal diamond!)
	// Normalized octagonal/diamond crystal SDF: |x|/13 + |y|/8.5 <= 1.0 with slight horizontal shoulder
	float cx_norm = abs(p.x) / 13.5;
	float cy_norm = abs(p.y) / 8.5;
	float crystal_d = max(cx_norm * 0.82 + cy_norm, max(cx_norm, cy_norm * 1.12));

	if (crystal_d <= 1.0) {
		// 4 crisp planar crystal facets around the center ridge!
		bool top_half = (p.y < 0.0);
		bool front_half = (p.x > 0.0);
		bool is_inner_facet = (crystal_d < 0.54);
		bool is_ridge = (abs(p.y) < 1.1) || (abs(p.x) < 1.1) || (abs(crystal_d - 0.54) < 0.09);

		vec4 ccol;
		if (is_inner_facet) {
			ccol = (pulse > 0.45 || arm_progress > 0.70) ? col_white : col_light_yellow;
		} else if (top_half && front_half) {
			ccol = col_white;
		} else if (top_half && !front_half) {
			ccol = col_light_yellow;
		} else if (!top_half && front_half) {
			ccol = col_gold;
		} else {
			ccol = (pulse > 0.65) ? col_prism_lav : col_amber;
		}

		// Crisp pure white specular bevel edges on the crystal ridges
		if (is_ridge || crystal_d > 0.89) {
			ccol = mix(ccol, col_white, 0.72);
		}
		out_col = blend_over(out_col, ccol);
	}

	COLOR = out_col;
}
