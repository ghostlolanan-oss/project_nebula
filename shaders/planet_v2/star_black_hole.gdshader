shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Single-Layer Black Hole Shader
// Pitch-black event horizon, crisp white-red photon outline, and a glowing
// accretion disk rolling across the equator AND gravitationally lensed over
// the top and bottom with a white-yellow-orange-red plasma gradient
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(32.0, 1024.0, 2.0) = 240.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.24;
uniform float seed : hint_range(1.0, 100.0) = 9.1;
uniform float bh_radius : hint_range(0.12, 0.28, 0.01) = 0.14;
uniform float outline_width_px : hint_range(1.5, 10.0, 0.5) = 4.0;

group_uniforms Accretion_Disk;
uniform float disk_speed : hint_range(-0.5, 0.5, 0.005) = 0.06;
uniform float disk_outer_radius : hint_range(0.32, 0.49, 0.01) = 0.49;
uniform float disk_tilt : hint_range(2.2, 5.5, 0.1) = 3.5;
uniform float lensed_arch_thickness : hint_range(0.03, 0.12, 0.005) = 0.075;
uniform int octaves : hint_range(1, 4) = 3;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.15) = 0.055;

group_uniforms Palette_Horizon;
uniform vec4 col_void : source_color = vec4(0.016, 0.008, 0.024, 1.0);         // #040206 pitch black core
uniform vec4 outline_inner_white : source_color = vec4(1.000, 0.980, 0.941, 1.0); // #fffaf0 inner white photon ring
uniform vec4 outline_outer_red : source_color = vec4(0.878, 0.165, 0.110, 1.0);   // #e02a1c outer red photon outline

group_uniforms Palette_Accretion_Disk;
uniform vec4 disk_white : source_color = vec4(1.000, 0.984, 0.910, 1.0);   // #fffbe8 blazing white inner plasma
uniform vec4 disk_yellow : source_color = vec4(1.000, 0.878, 0.278, 1.0);  // #ffe047 bright solar yellow
uniform vec4 disk_orange : source_color = vec4(1.000, 0.482, 0.110, 1.0);  // #ff7b1c vivid fiery orange
uniform vec4 disk_red : source_color = vec4(0.788, 0.122, 0.078, 1.0);     // #c91f14 deep burning red
uniform vec4 disk_crimson : source_color = vec4(0.361, 0.039, 0.039, 1.0); // #5c0a0a dark outer ember red

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.43, seed * 2.57), vec2(127.1, 311.7))) * 43758.5453123);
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

float fbm(vec2 p) {
	float val = 0.0;
	float amp = 0.5;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		if (i >= octaves) break;
		val += value_noise(p) * amp;
		p = rot * p * 2.02 + vec2(12.3, 21.1);
		amp *= 0.5;
	}
	return val;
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

// Seamless orbital plasma streak noise along a circular ring (zero atan seam)
float orbital_plasma(float angle, float radial_pos, float t) {
	float rot_a = angle - t * 6.283185;
	vec2 ring_dir = vec2(cos(rot_a), sin(rot_a));
	float n1 = fbm(ring_dir * 2.8 + vec2(radial_pos * 7.5, -t * 1.4));
	float n2 = fbm(vec2(cos(rot_a * 2.0), sin(rot_a * 2.0)) * 2.2 + vec2(radial_pos * 13.0, t * 0.9));
	return clamp(n1 * 0.62 + n2 * 0.45, 0.0, 1.0);
}

vec4 disk_gradient_color(float heat) {
	if (heat > 0.80) {
		return disk_white;
	} else if (heat > 0.60) {
		return disk_yellow;
	} else if (heat > 0.40) {
		return disk_orange;
	} else if (heat > 0.22) {
		return disk_red;
	}
	return disk_crimson;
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

	float outline_r = outline_width_px / pixels;
	float photon_outer = bh_radius + outline_r;
	float photon_mid = bh_radius + outline_r * 0.52;
	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;
	float t = TIME * disk_speed;

	// 1. Equatorial accretion disk (tilted ellipse passing in front at rel.y >= -0.015)
	vec2 eq_p = vec2(rel.x, rel.y * disk_tilt);
	float eq_r = length(eq_p);
	float eq_ang = atan(eq_p.y, eq_p.x);
	float eq_inner = bh_radius * 0.92;
	float eq_norm = clamp((eq_r - eq_inner) / max(disk_outer_radius - eq_inner, 0.02), 0.0, 1.0);

	float eq_mask = smoothstep(eq_inner - 0.02, eq_inner + 0.03, eq_r) * smoothstep(disk_outer_radius, disk_outer_radius - 0.08, eq_r);
	float eq_streaks = orbital_plasma(eq_ang, eq_norm, t);
	// Subtle relativistic Doppler brightening on the approaching side (-x)
	float doppler = clamp(-rel.x / max(disk_outer_radius, 0.01) * 0.14, -0.10, 0.14);
	float eq_heat = eq_mask * (1.0 - eq_norm * 0.72) * (0.62 + 0.62 * eq_streaks) + doppler * eq_mask;

	// Front half of equatorial disk crosses IN FRONT of the black hole
	bool is_front_disk = (rel.y > -0.012) && (eq_heat + dith > 0.16);

	// 2. Gravitationally lensed accretion arches rolling over the TOP and BOTTOM
	// Top arch is slightly taller/brighter; bottom arch mirrors underneath like Gargantua
	float arch_inner = photon_outer - 0.008;
	float arch_stretch_x = 1.08;
	vec2 arch_p = vec2(rel.x / arch_stretch_x, rel.y);
	float arch_r = length(arch_p);
	float arch_ang = atan(arch_p.y, arch_p.x);

	// Make top arch slightly fuller than bottom arch for realistic perspective
	float hemi_scale = (rel.y < 0.0) ? 1.08 : 0.92;
	float arch_width = lensed_arch_thickness * hemi_scale * (0.45 + 0.65 * abs(sin(arch_ang)));
	float arch_norm = clamp((arch_r - arch_inner) / max(arch_width, 0.01), 0.0, 1.0);

	// Smoothly merge arches into equatorial wings near rel.y == 0
	float pole_weight = smoothstep(0.02, 0.24, abs(rel.y) / max(arch_r, 0.001));
	float arch_mask = smoothstep(arch_inner - 0.012, arch_inner + 0.012, arch_r)
		* smoothstep(1.0, 0.05, arch_norm)
		* pole_weight;

	// Opposite orbital flow direction on top vs bottom lensed images
	float arch_t = (rel.y < 0.0) ? t * 1.15 : -t * 1.15;
	float arch_streaks = orbital_plasma(arch_ang, arch_norm, arch_t);
	float arch_heat = arch_mask * (1.0 - arch_norm * 0.78) * (0.68 + 0.56 * arch_streaks) + doppler * 0.7 * arch_mask;

	// Combine disk layers behind the horizon
	float bg_heat = max(eq_heat, arch_heat);

	if (is_front_disk) {
		// Equatorial accretion disk passing in front of the black hole
		float h = clamp(eq_heat + dith, 0.0, 1.0);
		COLOR = disk_gradient_color(h);
	} else if (d <= bh_radius) {
		// Pitch-black event horizon core
		COLOR = col_void;
	} else if (d <= photon_mid) {
		// Crisp white inner photon outline
		COLOR = outline_inner_white;
	} else if (d <= photon_outer) {
		// Crisp red outer photon outline
		COLOR = outline_outer_red;
	} else if (bg_heat + dith > 0.14) {
		// Lensed top/bottom arches + back equatorial disk
		float h = clamp(bg_heat + dith, 0.0, 1.0);
		COLOR = disk_gradient_color(h);
	} else {
		discard;
	}
}
