shader_type canvas_item;
render_mode unshaded;

uniform float canvas_pixels : hint_range(12.0, 48.0, 2.0) = 20.0;
uniform float orb_radius : hint_range(3.0, 14.0, 0.5) = 6.8;
uniform float pulse_speed : hint_range(0.0, 24.0, 0.5) = 12.0;
uniform float impact_progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 1.0;

uniform vec4 col_core : source_color = vec4(1.00, 0.95, 0.92, 1.0);
uniform vec4 col_mid : source_color = vec4(1.00, 0.24, 0.28, 1.0);
uniform vec4 col_rim : source_color = vec4(0.68, 0.06, 0.14, 1.0);
uniform vec4 col_glow : source_color = vec4(0.55, 0.04, 0.10, 0.58);

void fragment() {
	vec2 cell = floor(UV * canvas_pixels);
	vec2 px = cell + vec2(0.5) - vec2(canvas_pixels * 0.5);
	float dist = length(px);

	if (impact_progress > 0.001) {
		float t = clamp(impact_progress, 0.0, 1.0);
		float r_outer = orb_radius * (1.0 + t * 1.15);
		float r_inner = orb_radius * t * 0.95;
		if (dist > r_outer || dist < r_inner) {
			discard;
		}
		float alpha = (1.0 - t) * (1.0 - smoothstep(r_inner, r_outer, dist) * 0.35);
		vec3 rgb = mix(col_core.rgb, col_mid.rgb, t);
		COLOR = vec4(rgb, clamp(alpha, 0.0, 1.0));
	} else {
		float pulse = 0.5 + 0.5 * sin(TIME * pulse_speed + seed * 3.7);
		float r_core = orb_radius * (0.34 + 0.06 * pulse);
		float r_mid = orb_radius * 0.68;
		float r_rim = orb_radius * 0.94;
		float r_halo = orb_radius * (1.18 + 0.10 * pulse);

		if (dist <= r_core) {
			COLOR = col_core;
		} else if (dist <= r_mid) {
			COLOR = col_mid;
		} else if (dist <= r_rim) {
			COLOR = col_rim;
		} else if (dist <= r_halo) {
			float fade = 1.0 - (dist - r_rim) / max(r_halo - r_rim, 0.001);
			COLOR = vec4(col_glow.rgb, col_glow.a * fade);
		} else {
			discard;
		}
	}
}
