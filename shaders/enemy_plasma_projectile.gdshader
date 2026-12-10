shader_type canvas_item;
render_mode unshaded;

uniform float pixel_resolution : hint_range(8.0, 64.0, 1.0) = 16.0;
uniform float pulse_speed : hint_range(1.0, 25.0) = 11.0;
uniform float pulse_amount : hint_range(0.0, 0.35) = 0.16;

uniform vec4 core_color : source_color = vec4(1.0, 0.98, 0.78, 1.0);
uniform vec4 yellow_color : source_color = vec4(1.0, 0.80, 0.16, 1.0);
uniform vec4 orange_color : source_color = vec4(1.0, 0.40, 0.04, 1.0);
uniform vec4 rim_color : source_color = vec4(0.80, 0.14, 0.0, 0.75);

void fragment() {
	// Lock sampling to an exact 16x16 pixel grid
	vec2 p_uv = (floor(UV * pixel_resolution) + 0.5) / pixel_resolution;
	vec2 centered = (p_uv - 0.5) * 2.0;

	float dist = length(centered);
	float angle = atan(centered.y, centered.x);

	// Radial pulse + subtle rotating plasma ripple
	float pulse = sin(TIME * pulse_speed) * 0.5 + 0.5;
	float ripple = sin(angle * 4.0 + TIME * (pulse_speed * 0.75)) * 0.05;
	float r = dist - (pulse - 0.5) * pulse_amount + ripple;

	if (r > 0.96) {
		discard;
	}

	vec4 col;
	if (r < 0.32) {
		col = core_color;
	} else if (r < 0.56) {
		col = yellow_color;
	} else if (r < 0.78) {
		col = orange_color;
	} else {
		col = rim_color;
		// Subtle stepped flicker on outer pixels
		col.a *= 0.65 + 0.35 * step(0.35, sin(TIME * 24.0 + angle * 3.0) * 0.5 + 0.5);
	}

	// Boost brightness slightly at the peak of each pulse
	col.rgb *= 1.0 + pulse * 0.25;
	COLOR = col;
}