shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Single-Layer Interstellar Monochrome Black Hole Shader (Gargantua Style)
// Pure black-and-white palette: uncut pitch-black event horizon, razor-crisp
// white photon ring, wide sweeping monochrome accretion disk with relativistic
// Doppler brightening, and tall gravitationally lensed top/bottom arches.
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(32.0, 1024.0, 2.0) = 260.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.22;
uniform float seed : hint_range(1.0, 100.0) = 21.4;
uniform float bh_radius : hint_range(0.10, 0.24, 0.005) = 0.145;
uniform float outline_width_px : hint_range(1.0, 8.0, 0.5) = 2.5;

group_uniforms Gargantua_Disk;
uniform float disk_speed : hint_range(-0.5, 0.5, 0.005) = 0.05;
uniform float disk_outer_radius : hint_range(0.35, 0.495, 0.005) = 0.49;
uniform float disk_tilt : hint_range(2.2, 6.0, 0.05) = 3.25;
uniform float lensed_arch_thickness : hint_range(0.05, 0.18, 0.005) = 0.115;
uniform float blend_smoothness : hint_range(0.05, 0.45, 0.01) = 0.24;
uniform int octaves : hint_range(1, 4) = 3;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.15) = 0.055;

group_uniforms Palette_Monochrome;
uniform vec4 col_void : source_color = vec4(0.012, 0.012, 0.018, 1.0);    // #030305 pitch-black shadow
uniform vec4 mono_white : source_color = vec4(1.000, 1.000, 1.000, 1.0);  // #ffffff pure blazing white
uniform vec4 mono_silver : source_color = vec4(0.839, 0.859, 0.890, 1.0); // #d6dbe3 bright silver
uniform vec4 mono_mid : source_color = vec4(0.561, 0.588, 0.639, 1.0);    // #8f96a3 cool mid-grey
uniform vec4 mono_dark : source_color = vec4(0.275, 0.294, 0.329, 1.0);   // #464b54 deep ash grey
uniform vec4 mono_faint : source_color = vec4(0.114, 0.125, 0.149, 1.0);  // #1d2026 faint outer wisp

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.51, seed * 2.33), vec2(127.1, 311.7))) * 43758.5453123);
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
		p = rot * p * 2.02 + vec2(14.1, 19.7);
		amp *= 0.5;
	}
	return val;
}

float smax(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / max(k, 0.0001), 0.0, 1.0);
	return mix(a, b, h) + k * h * (1.0 - h);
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

// Fine silky concentric streaks like Gargantua's luminous disk
float gargantua_streaks(float angle, float radial_pos, float t) {
	float rot_a = angle - t * 6.283185;
	vec2 dir1 = vec2(cos(rot_a), sin(rot_a));
	float n1 = fbm(dir1 * 2.4 + vec2(radial_pos * 10.5, -t * 1.2));
	float n2 = fbm(vec2(cos(rot_a * 2.0), sin(rot_a * 2.0)) * 1.8 + vec2(radial_pos * 19.0, t * 0.8));
	float bands = 0.5 + 0.5 * sin(radial_pos * 28.0 + n1 * 4.5 - t * 3.0);
	return clamp(n1 * 0.45 + n2 * 0.30 + bands * 0.35, 0.0, 1.0);
}

vec4 mono_gradient_color(float lum) {
	if (lum > 0.78) {
		return mono_white;
	} else if (lum > 0.56) {
		return mono_silver;
	} else if (lum > 0.36) {
		return mono_mid;
	} else if (lum > 0.20) {
		return mono_dark;
	}
	return mono_faint;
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
	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;
	float t = TIME * disk_speed;

	// Event horizon + crisp pure-white photon ring always stay 100% circular & uncut
	if (d <= bh_radius) {
		COLOR = col_void;
	} else if (d <= photon_outer) {
		COLOR = mono_white;
	} else {
		// Relativistic Doppler beaming: approaching left side burns brighter pure white
		float doppler = clamp(-rel.x / max(disk_outer_radius, 0.01) * 0.22, -0.14, 0.22);

		// 1. Wide sweeping horizontal Gargantua disk
		vec2 eq_p = vec2(rel.x, rel.y * disk_tilt);
		float eq_r = length(eq_p);
		float eq_ang = atan(eq_p.y, eq_p.x);
		float eq_inner = photon_outer * 0.90;
		float eq_norm = clamp((eq_r - eq_inner) / max(disk_outer_radius - eq_inner, 0.02), 0.0, 1.0);

		float eq_mask = smoothstep(eq_inner - 0.02, eq_inner + 0.025, eq_r)
			* smoothstep(disk_outer_radius, disk_outer_radius - 0.08, eq_r);
		float eq_streaks = gargantua_streaks(eq_ang, eq_norm, t);
		float eq_lum = eq_mask * (1.0 - eq_norm * 0.62) * (0.66 + 0.56 * eq_streaks) + doppler * eq_mask;

		// 2. Tall gravitationally lensed upper arch + tighter lower arch (smoothly flared into wings)
		float arch_inner = photon_outer - 0.005;
		vec2 arch_p = vec2(rel.x / 1.15, rel.y);
		float arch_r = length(arch_p);
		float arch_ang = atan(arch_p.y, arch_p.x);

		float hemi_scale = (rel.y < 0.0) ? 1.24 : 0.84;
		float arch_width = lensed_arch_thickness * hemi_scale * (0.62 + 0.50 * abs(sin(arch_ang)));
		float arch_norm = clamp((arch_r - arch_inner) / max(arch_width, 0.01), 0.0, 1.0);

		float arch_mask = smoothstep(arch_inner - 0.012, arch_inner + 0.008, arch_r)
			* smoothstep(1.0, 0.04, arch_norm);

		float arch_t = (rel.y < 0.0) ? t * 1.15 : -t * 1.15;
		float arch_streaks = gargantua_streaks(arch_ang, arch_norm, arch_t);
		float arch_lum = arch_mask * (1.0 - arch_norm * 0.72) * (0.68 + 0.54 * arch_streaks) + doppler * 0.75 * arch_mask;

		float total_lum = smax(eq_lum, arch_lum, blend_smoothness) + dith;
		if (total_lum > 0.13) {
			COLOR = mono_gradient_color(clamp(total_lum, 0.0, 1.0));
		} else {
			discard;
		}
	}
}