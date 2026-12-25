shader_type canvas_item;
render_mode unshaded;

uniform vec2 panel_size = vec2(92.0, 92.0);
uniform float corner_radius : hint_range(2.0, 24.0) = 12.0;
uniform float border_width : hint_range(1.0, 4.0) = 2.0;
uniform float dot_grid_step : hint_range(4.0, 12.0) = 6.0;
uniform float enable_dot_grid : hint_range(0.0, 1.0) = 1.0;

// Abyssal Navy & Arctic-Steel palette (harmonized with dark navy nebula gradient)
uniform vec4 fill_color : source_color = vec4(0.024, 0.043, 0.086, 0.88);
uniform vec4 dot_color : source_color = vec4(0.071, 0.133, 0.220, 0.88);
uniform vec4 border_color : source_color = vec4(0.290, 0.447, 0.608, 0.94);
uniform vec4 inner_glint_color : source_color = vec4(0.596, 0.769, 0.922, 0.30);

// Automatically converts legacy purple HUD/Minimap uniforms into Abyssal Navy / Arctic-Steel
// while leaving weapon accent highlights (orange, cyan, white, bright photon charge) untouched.
uniform bool remap_legacy_purple = true;

float rounded_box_sdf(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - (half_size - vec2(r));
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

vec4 theme_fill(vec4 c) {
	if (remap_legacy_purple && c.a > 0.01 && c.b > c.r && c.r >= c.g && c.b < 0.26) {
		float l = clamp(c.b / 0.14, 0.55, 1.35);
		return vec4(vec3(0.024, 0.043, 0.086) * l, c.a);
	}
	return c;
}

vec4 theme_dot(vec4 c) {
	if (remap_legacy_purple && c.a > 0.01 && c.b > c.r && c.r >= c.g && c.b < 0.40) {
		return vec4(0.071, 0.133, 0.220, c.a);
	}
	return c;
}

vec4 theme_border(vec4 c) {
	if (remap_legacy_purple && c.a > 0.01 && c.b > c.r + 0.04 && c.r > c.g + 0.03 && c.r < 0.74) {
		float t = clamp((c.b - 0.25) / 0.60, 0.0, 1.0);
		vec3 steel_lo = vec3(0.118, 0.196, 0.294); // #1e324b
		vec3 steel_hi = vec3(0.320, 0.510, 0.690); // #5282b0
		return vec4(mix(steel_lo, steel_hi, t), c.a);
	}
	return c;
}

vec4 theme_glint(vec4 c) {
	if (remap_legacy_purple && c.a > 0.01 && c.b > c.r && c.r > c.g + 0.02) {
		return vec4(0.596, 0.769, 0.922, c.a);
	}
	return c;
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
		// Crisp pixel-snapped rounded border with cool glacial top-edge luminance lift
		vec4 bcol = theme_border(border_color);
		if (p.y < -half_sz.y + r * 0.55) {
			bcol.rgb = mix(bcol.rgb, vec3(0.84, 0.93, 1.0), 0.22);
		}
		COLOR = bcol;
	} else {
		vec4 col = theme_fill(fill_color);
		// Subtle minimap-style pixel dot grid
		if (enable_dot_grid > 0.5) {
			vec2 cell_mod = mod(floor(px), dot_grid_step);
			if (cell_mod.x == floor(dot_grid_step * 0.5) && cell_mod.y == floor(dot_grid_step * 0.5)) {
				col = theme_dot(dot_color);
			}
		}
		// Delicate 1px inner top highlight bar inside curved shoulders
		if (floor(px.y) == floor(border_width + 1.0) && px.x > r && px.x < panel_size.x - r) {
			vec4 gcol = theme_glint(inner_glint_color);
			col.rgb = mix(col.rgb, gcol.rgb, gcol.a);
		}
		COLOR = col;
	}
}
