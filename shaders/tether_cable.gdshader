shader_type canvas_item;

uniform float cable_length = 120.0;
uniform float cable_width = 6.0;
uniform float pixel_size : hint_range(1.0, 6.0, 0.5) = 2.0;
uniform float scroll_speed = 18.0; // Positive scrolls links toward ship (UV.x = 0)
uniform vec4 color_dark : source_color = vec4(0.16, 0.20, 0.27, 1.0);
uniform vec4 color_mid : source_color = vec4(0.45, 0.53, 0.64, 1.0);
uniform vec4 color_light : source_color = vec4(0.80, 0.88, 0.96, 1.0);
uniform vec4 color_pulse : source_color = vec4(0.45, 0.95, 1.0, 1.0);

void fragment() {
	float px = floor((UV.x * cable_length) / pixel_size);
	float py = floor((UV.y * cable_width) / pixel_size);
	float total_px = max(floor(cable_length / pixel_size), 1.0);
	float max_py = max(floor(cable_width / pixel_size) - 1.0, 1.0);

	float scroll = floor(TIME * scroll_speed);
	float link = mod(px + scroll, 4.0);

	bool is_center = abs(py - (max_py * 0.5)) < 0.51;
	vec4 col = vec4(0.0);

	if (is_center) {
		// Solid inner cable core with alternating braided highlights
		col = (link < 2.0) ? color_light : color_mid;

		// Traveling winch/tension pulse moving from chunk back to ship
		float pulse_pos = mod(px + floor(TIME * scroll_speed * 1.8), 18.0);
		if (pulse_pos < 2.0) {
			col = color_pulse;
		}
	} else {
		// Notched outer cable jacket so movement reads clearly like a mechanical line
		if (link < 3.0) {
			col = color_dark;
		} else {
			discard;
		}
	}

	// Bright grapple clamp pixels at the latching tip (UV.x near 1.0)
	if (px >= total_px - 2.0) {
		col = is_center ? color_pulse : color_light;
	}

	COLOR = col;
}