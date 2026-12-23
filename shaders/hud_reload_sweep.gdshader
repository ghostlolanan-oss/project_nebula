shader_type canvas_item;
render_mode unshaded;

uniform vec2 panel_size = vec2(92.0, 92.0);
uniform float corner_radius : hint_range(2.0, 24.0) = 12.0;
// 0.0 = just fired (empty) -> 1.0 = full 360 deg complete (ready to fire!)
uniform float reload_progress : hint_range(0.0, 1.0) = 1.0;
// 1.0 -> 0.0 brief soft white completion flash when reload hits 100%
uniform float ready_flash : hint_range(0.0, 1.0) = 0.0;
// Optional charge progress (0..1) for hold-to-charge weapons (Laser / Railgun / Photon Rail)
uniform float charge_progress : hint_range(0.0, 1.0) = 0.0;
uniform float charge_ready : hint_range(0.0, 1.0) = 0.0;
uniform vec4 accent_color : source_color = vec4(0.95, 0.92, 1.0, 1.0);

float rounded_box_sdf(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - (half_size - vec2(r));
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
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
	vec2 px = floor(UV * panel_size) + vec2(0.5);
	vec2 half_sz = panel_size * 0.5;
	vec2 p = px - half_sz;
	float r = min(corner_radius - 1.5, min(half_sz.x, half_sz.y));

	float sdf = rounded_box_sdf(p, half_sz - vec2(1.5), r);
	if (sdf > 0.0) {
		COLOR = vec4(0.0);
	} else {
		float bayer = bayer4(floor(px));
		vec4 out_col = vec4(0.0);

		// Clockwise angle starting at 12 o'clock (0, -1) in [0 .. TAU)
		float ang = atan(p.x, -p.y);
		if (ang < 0.0) {
			ang += 6.2831853;
		}
		float dist_c = length(p);

		// 1. 360-DEGREE EXPANDING FAINT-WHITE DARKENING RELOAD ARC
		if (reload_progress < 0.999) {
			float target_ang = clamp(reload_progress, 0.0, 1.0) * 6.2831853;
			if (ang <= target_ang) {
				float edge_gap = target_ang - ang;
				// Faint white wash across the expanding swept sector
				vec4 sweep_col = vec4(0.93, 0.92, 0.99, 0.14);
				// Crisp bright white leading-edge sweep ray + subtle trailing feather
				if (edge_gap < 0.055 && dist_c > 3.5) {
					sweep_col = vec4(1.0, 1.0, 1.0, 0.68);
				} else if (edge_gap < 0.22) {
					float feather = 1.0 - (edge_gap / 0.22);
					sweep_col = vec4(0.96, 0.95, 1.0, 0.14 + feather * 0.20);
				}
				// Subtle darkening underneath the swept area as well so the whole icon stays dimly veiled until ready
				out_col = blend_over(vec4(0.04, 0.03, 0.09, 0.28), sweep_col);

				// Crisp thin white rim expanding cleanly around the curved border!
				if (sdf >= -2.2) {
					out_col = blend_over(out_col, vec4(0.96, 0.95, 1.0, 0.72));
				}
			} else {
				// Un-reloaded dark veil waiting for the 360° arc to reach it
				out_col = vec4(0.03, 0.025, 0.075, 0.56);
			}
		}

		// 2. OPTIONAL CHARGE INDICATOR (when holding fire on Plasma Laser / Railgun / Photon Rail)
		if (charge_progress > 0.005 && reload_progress >= 0.999) {
			float c_ang = clamp(charge_progress, 0.0, 1.0) * 6.2831853;
			if (sdf >= -2.5 && ang <= c_ang) {
				vec4 rim_c = (charge_ready > 0.5)
					? vec4(1.0, 0.98, 0.86, 0.75 + 0.25 * sin(TIME * 18.0))
					: vec4(accent_color.rgb, 0.82);
				out_col = blend_over(out_col, rim_c);
			}
			if (charge_ready > 0.5) {
				float p_glow = sin(TIME * 14.0) * 0.5 + 0.5;
				out_col = blend_over(out_col, vec4(accent_color.rgb, 0.08 + p_glow * 0.10));
			}
		}

		// 3. BRIEF CRISP WHITE READY FLASH WHEN 360° RELOAD FINISHES
		if (ready_flash > 0.005) {
			float rf = ready_flash * ready_flash;
			float ring_hit = (sdf >= -3.0) ? 0.75 : 0.26;
			if (rf * ring_hit > bayer * 0.20) {
				out_col = blend_over(out_col, vec4(1.0, 1.0, 1.0, rf * ring_hit));
			}
		}

		COLOR = out_col;
	}
}
