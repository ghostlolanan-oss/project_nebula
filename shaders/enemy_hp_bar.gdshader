shader_type canvas_item;
render_mode unshaded;

uniform vec2 bar_size = vec2(50.0, 10.0);
uniform float corner_radius : hint_range(1.0, 6.0) = 4.0;
uniform float border_width : hint_range(1.0, 2.0) = 1.0;

uniform float hp_ratio : hint_range(0.0, 1.0) = 1.0;
uniform float trail_ratio : hint_range(0.0, 1.0) = 1.0;
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float deflect_flash : hint_range(0.0, 1.0) = 0.0;

uniform vec4 bg_color : source_color = vec4(0.024, 0.043, 0.086, 0.90);
uniform vec4 bg_tick_color : source_color = vec4(0.065, 0.115, 0.195, 0.90);
uniform vec4 border_color : source_color = vec4(0.290, 0.447, 0.608, 0.95);
uniform vec4 fill_color : source_color = vec4(0.910, 0.220, 0.280, 1.0);
uniform vec4 fill_hi_color : source_color = vec4(1.000, 0.560, 0.580, 1.0);
uniform vec4 fill_lo_color : source_color = vec4(0.600, 0.110, 0.170, 1.0);
uniform vec4 trail_color : source_color = vec4(1.000, 0.910, 0.620, 0.95);

float rounded_box_sdf(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - (half_size - vec2(r));
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 cell = floor(UV * bar_size);
	vec2 px = cell + vec2(0.5);
	vec2 half_sz = bar_size * 0.5;
	vec2 p = px - half_sz;
	float r = min(corner_radius, min(half_sz.x, half_sz.y));

	float sdf = rounded_box_sdf(p, half_sz, r);
	if (sdf > 0.0) {
		discard;
	}

	if (sdf >= -border_width) {
		vec4 bcol = border_color;
		if (p.y < -half_sz.y + r * 0.65) {
			bcol.rgb = mix(bcol.rgb, vec3(0.84, 0.93, 1.0), 0.28);
		}
		if (deflect_flash > 0.001) {
			bcol.rgb = mix(bcol.rgb, vec3(0.55, 0.92, 1.0), deflect_flash * 0.90);
		}
		if (hit_flash > 0.001) {
			bcol.rgb = mix(bcol.rgb, vec3(1.0, 0.98, 0.95), hit_flash * 0.85);
		}
		COLOR = bcol;
	} else {
		float pad = border_width + 1.0;
		float inner_w = max(bar_size.x - pad * 2.0, 1.0);
		float bar_t = (px.x - pad) / inner_w;
		bool in_pad = (px.x >= pad) && (px.x <= bar_size.x - pad) && (px.y >= pad) && (px.y <= bar_size.y - pad);

		vec4 col = bg_color;
		if (mod(cell.x, 10.0) < 0.5 && cell.x > 4.0 && cell.x < bar_size.x - 4.0) {
			col = bg_tick_color;
		}

		if (in_pad && bar_t >= hp_ratio && bar_t < trail_ratio && trail_ratio > hp_ratio + 0.005) {
			col = trail_color;
		}

		if (in_pad && bar_t < hp_ratio && hp_ratio > 0.001) {
			vec3 f_rgb = fill_color.rgb;
			if (abs(cell.y - pad) < 0.5) {
				f_rgb = fill_hi_color.rgb;
			} else if (abs(cell.y - (bar_size.y - 1.0 - pad)) < 0.5) {
				f_rgb = fill_lo_color.rgb;
			}
			if (hit_flash > 0.001) {
				f_rgb = mix(f_rgb, vec3(1.0, 0.98, 0.94), hit_flash * 0.55);
			}
			col = vec4(f_rgb, 1.0);
		}

		if (deflect_flash > 0.001) {
			col.rgb = mix(col.rgb, vec3(0.45, 0.88, 1.0), deflect_flash * 0.45);
		}
		COLOR = col;
	}
}
