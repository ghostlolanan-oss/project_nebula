shader_type canvas_item;
render_mode unshaded;

uniform vec2 panel_size = vec2(92.0, 92.0);
uniform float corner_radius : hint_range(2.0, 24.0) = 12.0;
uniform float border_width : hint_range(1.0, 4.0) = 1.6;
uniform float dot_grid_step : hint_range(4.0, 12.0) = 6.0;
uniform float enable_dot_grid : hint_range(0.0, 1.0) = 1.0;

uniform vec4 fill_color : source_color = vec4(0.031, 0.027, 0.071, 0.88);
uniform vec4 dot_color : source_color = vec4(0.133, 0.098, 0.231, 0.88);
uniform vec4 border_color : source_color = vec4(0.55, 0.42, 0.83, 0.94);
uniform vec4 inner_glint_color : source_color = vec4(0.85, 0.78, 1.00, 0.34);

float rounded_box_sdf(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - (half_size - vec2(r));
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 px = floor(UV * panel_size) + vec2(0.5);
	vec2 half_sz = panel_size * 0.5;
	vec2 p = px - half_sz;
	float r = min(corner_radius, min(half_sz.x, half_sz.y));

	float sdf = rounded_box_sdf(p, half_sz, r);
	if (sdf > 0.0) {
		COLOR = vec4(0.0);
	} else if (sdf >= -border_width) {
		// Crisp pixel-snapped rounded border with subtle top-edge luminance lift
		vec4 bcol = border_color;
		if (p.y < -half_sz.y + r * 0.55) {
			bcol.rgb = mix(bcol.rgb, vec3(0.90, 0.84, 1.0), 0.22);
		}
		COLOR = bcol;
	} else {
		vec4 col = fill_color;
		// Subtle minimap-style pixel dot grid
		if (enable_dot_grid > 0.5) {
			vec2 cell_mod = mod(floor(px), dot_grid_step);
			if (cell_mod.x == floor(dot_grid_step * 0.5) && cell_mod.y == floor(dot_grid_step * 0.5)) {
				col = dot_color;
			}
		}
		// Delicate 1px inner top highlight bar inside curved shoulders
		if (floor(px.y) == floor(border_width + 1.0) && px.x > r && px.x < panel_size.x - r) {
			col.rgb = mix(col.rgb, inner_glint_color.rgb, inner_glint_color.a);
		}
		COLOR = col;
	}
}
