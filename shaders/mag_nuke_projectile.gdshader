shader_type canvas_item;
render_mode unshaded;

uniform vec2 canvas_size = vec2(72.0, 72.0);
uniform float pixel_size : hint_range(1.0, 4.0, 1.0) = 1.0;
uniform float orb_radius_px : hint_range(6.0, 18.0, 0.5) = 11.5;
// 0.0 = launched -> 1.0 = critical just before light-flash detonation
uniform float arm_progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 1.0;

uniform vec4 col_white : source_color = vec4(1.00, 1.00, 1.00, 1.0);
uniform vec4 col_ice : source_color = vec4(0.76, 0.96, 1.00, 1.0);
uniform vec4 col_cyan : source_color = vec4(0.28, 0.80, 1.00, 1.0);
uniform vec4 col_blue : source_color = vec4(0.10, 0.44, 0.96, 0.95);
uniform vec4 col_corona : source_color = vec4(0.08, 0.28, 0.82, 0.65);

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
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
	vec2 p = (cell + 0.5) * ps - canvas_size * 0.5;
	float bayer = bayer4(cell);

	float t = TIME;
	float dist = length(p);
	float ang = atan(p.y, p.x);

	float pulse_freq = mix(8.0, 26.0, arm_progress * arm_progress);
	float pulse = sin(t * pulse_freq + seed) * 0.5 + 0.5;
	vec4 out_col = vec4(0.0);

	// 1. Soft dithered outer light aura + 4 rotating light rays
	float ray_rot = t * mix(2.2, 6.8, arm_progress) + seed;
	float ray_wave = pow(abs(cos((ang - ray_rot) * 2.0)), 6.0);
	float ray_reach = orb_radius_px * (1.55 + arm_progress * 0.55 + pulse * 0.25) * (0.45 + 0.55 * ray_wave);
	if (dist < ray_reach) {
		float rf = 1.0 - dist / max(ray_reach, 1.0);
		if (rf * (0.55 + ray_wave * 0.75) > bayer * 0.85) {
			vec4 rcol = (rf > 0.55) ? col_ice : ((rf > 0.28) ? col_cyan : col_corona);
			rcol.a *= clamp(rf * 1.4, 0.0, 0.88);
			out_col = blend_over(out_col, rcol);
		}
	}

	// 2. Orbiting magnetic containment arcs around the ball of light
	float ring_r = orb_radius_px * (1.28 + sin(t * 10.0) * 0.08 - arm_progress * 0.16);
	float ring_d = abs(dist - ring_r);
	float arc_gate = sin(ang * 3.0 + t * mix(7.0, 18.0, arm_progress) + seed * 3.0);
	if (ring_d <= 1.35 && arc_gate > 0.15) {
		vec4 acol = (arc_gate > 0.65) ? col_white : col_cyan;
		out_col = blend_over(out_col, acol);
	}

	// 3. Radiant Ball of Pure Light (blinding white center -> ice cyan -> electric blue)
	float eff_r = orb_radius_px * (0.90 + pulse * 0.16 + arm_progress * 0.12);
	float r_norm = dist / max(eff_r, 1.0);
	if (r_norm < 1.15) {
		vec4 ocol = vec4(0.0);
		if (r_norm < 0.48 + arm_progress * 0.16) {
			ocol = col_white;
		} else if (r_norm < 0.76) {
			ocol = col_ice;
		} else if (r_norm < 0.96) {
			ocol = col_cyan;
		} else {
			float rim = (1.15 - r_norm) / 0.19;
			if (rim > bayer * 0.75) {
				ocol = col_blue;
			}
		}
		out_col = blend_over(out_col, ocol);
	}

	// 4. Orbiting sparkling light motes
	for (int i = 0; i < 6; i++) {
		float fi = float(i);
		float ma = t * (3.5 + fi * 0.65) + fi * 1.047 + seed;
		float mr = orb_radius_px * (1.25 + 0.45 * sin(t * 5.0 + fi * 2.1));
		vec2 mp = vec2(cos(ma), sin(ma)) * mr;
		if (length(p - mp) <= ps * 1.15) {
			out_col = blend_over(out_col, (mod(fi, 2.0) < 0.5) ? col_white : col_ice);
		}
	}

	COLOR = out_col;
}
