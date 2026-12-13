shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Neutron Star Extra Layer: Animated Visible Magnetic Coils / Force Lines
// Place on an overlay Sprite2D (z_index = 1) matching the Neutron Star's scale,
// pixels, star_radius, seed, and rotation. Renders pulsing dipole magnetic
// coils around the star AND arching across its front surface.
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(32.0, 1024.0, 2.0) = 240.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.38;
uniform float seed : hint_range(1.0, 100.0) = 7.7;
uniform float star_radius : hint_range(0.14, 0.30, 0.01) = 0.24;

group_uniforms Magnetic_Coils;
uniform float coil_flow_speed : hint_range(-2.0, 2.0, 0.05) = 0.65;
uniform float coil_pulse_speed : hint_range(0.0, 2.0, 0.05) = 0.40;
uniform float outer_reach : hint_range(0.28, 0.49, 0.01) = 0.46;
uniform float coil_count : hint_range(2.0, 7.0, 1.0) = 4.0;
uniform float surface_arcs : hint_range(2.0, 8.0, 1.0) = 5.0;
uniform float line_sharpness : hint_range(4.0, 18.0) = 10.0;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.15) = 0.045;

group_uniforms Palette_Coils;
uniform vec4 coil_white : source_color = vec4(1.000, 1.000, 1.000, 0.98);  // #ffffff traveling energy pulse
uniform vec4 coil_cyan : source_color = vec4(0.451, 0.929, 1.000, 0.90);   // #73edff glowing magnetic filament
uniform vec4 coil_blue : source_color = vec4(0.180, 0.510, 1.000, 0.78);   // #2e82ff outer field line
uniform vec4 coil_indigo : source_color = vec4(0.251, 0.165, 0.722, 0.62); // #402ab8 faint magnetic aura

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.67, seed * 2.31), vec2(127.1, 311.7))) * 43758.5453123);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);

	float a = rand(i);
	float b = rand(i + vec2(1.0, 0.0));
	float c = rand(i + vec2(0.0, 1.0));
	float d = rand(i + vec2(1.0, 1.0));

	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

vec2 rotate_uv(vec2 coord, float angle) {
	coord -= 0.5;
	float c = cos(angle);
	float s = sin(angle);
	coord = mat2(vec2(c, -s), vec2(s, c)) * coord;
	return coord + 0.5;
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

void fragment() {
	vec2 cell = floor(UV * pixels);
	vec2 uv = (cell + 0.5) / pixels;
	vec2 uv_rot = rotate_uv(uv, rotation);

	vec2 rel = uv_rot - vec2(0.5);
	float d = length(rel);
	if (d > 0.495) {
		discard;
	}

	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;
	float t_flow = TIME * coil_flow_speed;
	float t_pulse = TIME * coil_pulse_speed;
	float shimmer = value_noise(rel * 16.0 + vec2(0.0, -t_flow * 2.0));

	float field_val = 0.0;
	float pulse_boost = 0.0;

	if (d > star_radius * 0.96) {
		// 1. OUTER MAGNETIC COILS: Dipole shells L = d / sin^2(theta) looping pole-to-pole
		float sin_theta = abs(rel.x) / max(d, 0.0001);
		float sin2 = sin_theta * sin_theta;
		float L_shell = d / max(sin2, 0.018);

		float coils = max(round(coil_count), 2.0);
		float L_norm = (L_shell - star_radius) / max(outer_reach - star_radius, 0.05);

		// Crisp concentric dipole loops gently breathing outward
		float coil_wave = sin(L_norm * coils * 3.1415926 - t_pulse * 2.0 + (shimmer - 0.5) * 0.7);
		float coil_line = pow(max(0.0, coil_wave), line_sharpness);

		// Traveling energy surges flowing from North pole (+y) to South pole (-y) along each coil
		float pole_angle = atan(rel.y, abs(rel.x)); // -PI/2 .. +PI/2 along each loop
		float surge = pow(0.5 + 0.5 * sin(pole_angle * 4.0 - t_flow * 4.5 + L_norm * 5.0), 4.0);

		float env = smoothstep(outer_reach + 0.03, star_radius + 0.02, L_shell)
			* smoothstep(0.495, 0.38, d)
			* smoothstep(0.04, 0.22, sin_theta);

		field_val = coil_line * env * (0.68 + 0.42 * shimmer);
		pulse_boost = coil_line * env * surge * 0.55;
	} else {
		// 2. SURFACE MAGNETIC COILS: 3D-projected meridian flux lines & helical current arcs
		vec2 p = rel / max(star_radius, 0.001);
		float z = sqrt(max(0.0, 1.0 - dot(p, p)));
		// Longitude across the visible front hemisphere + slow magnetic rotation
		float lon = atan(p.x, max(z, 0.001));
		float lat = asin(clamp(p.y, -1.0, 1.0));

		float arcs = max(round(surface_arcs), 2.0);
		// Primary pole-to-pole meridian flux lines wrapping over the spinning sphere
		float merid_phase = lon * arcs + t_pulse * 1.6 + sin(lat * 2.5) * 0.45 + (shimmer - 0.5) * 0.35;
		float merid_line = pow(max(0.0, cos(merid_phase)), line_sharpness + 2.0);

		// Secondary twisted magnetic coil rings tightening near the magnetic poles
		float coil_ring_phase = lat * 7.0 - t_flow * 3.6 + lon * 2.0;
		float coil_ring = pow(max(0.0, sin(coil_ring_phase)), line_sharpness + 4.0) * smoothstep(0.15, 0.78, abs(p.y));

		// Traveling luminous plasma pulses racing along the surface field lines
		float surf_surge = pow(0.5 + 0.5 * sin(lat * 5.0 - t_flow * 5.2 + lon * 2.0), 4.0);

		// Slight limb attenuation so coils curve naturally around the sphere
		float sphere_mask = smoothstep(0.0, 0.25, z);
		float combined_surf = max(merid_line * 0.85, coil_ring * 0.75) * sphere_mask;

		field_val = combined_surf * (0.62 + 0.38 * shimmer);
		pulse_boost = combined_surf * surf_surge * 0.60;
	}

	float total = field_val + pulse_boost + dith;
	if (total < 0.24) {
		discard;
	}

	vec4 col = coil_indigo;
	if (total > 0.76) {
		col = coil_white;
	} else if (total > 0.52) {
		col = coil_cyan;
	} else if (total > 0.34) {
		col = coil_blue;
	}

	COLOR = col;
}
