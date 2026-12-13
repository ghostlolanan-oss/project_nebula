shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Neutron Star Version 1 (Pulsar) - BEHIND Thin Granular Jets & Faint Waves
// Draws BEHIND star_neutron_pulsar.gdshader (z_index = -1, zero surface coils):
//   - Thin, granular crackling bipolar pulsar beams emerging from the poles
//   - Outer jet filaments peel off and curve gently into faint magnetic waves
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(32.0, 1024.0, 2.0) = 300.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.35;
uniform float seed : hint_range(1.0, 100.0) = 7.7;
uniform float star_radius : hint_range(0.10, 0.28, 0.01) = 0.16;

group_uniforms Granular_Jets_And_Waves;
uniform float anim_speed : hint_range(0.0, 0.8, 0.01) = 0.07;
uniform float jet_width : hint_range(0.005, 0.030, 0.001) = 0.011;
uniform float grain_density : hint_range(12.0, 60.0) = 34.0;
uniform float wave_reach : hint_range(0.28, 0.49, 0.01) = 0.47;
uniform float wave_count : hint_range(5.0, 18.0, 1.0) = 11.0;
uniform float wave_opacity : hint_range(0.15, 0.90) = 0.46;
uniform int octaves : hint_range(1, 4) = 3;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.12) = 0.05;

group_uniforms Palette_FX;
uniform vec4 col_white : source_color = vec4(1.000, 1.000, 1.000, 0.98);   // #ffffff granular jet core sparks
uniform vec4 col_cyan : source_color = vec4(0.561, 0.910, 1.000, 0.86);    // #8fe8ff inner granular stream
uniform vec4 col_blue : source_color = vec4(0.200, 0.529, 1.000, 0.62);    // #3387ff faint curved magnetic waves
uniform vec4 col_violet : source_color = vec4(0.549, 0.251, 0.941, 0.68);  // #8c40f0 outer jet violet tint
uniform vec4 col_indigo : source_color = vec4(0.145, 0.165, 0.580, 0.36);  // #252a94 delicate outer wave veil

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.63, seed * 2.19), vec2(127.1, 311.7))) * 43758.5453123);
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
		p = rot * p * 2.02 + vec2(11.3, 19.1);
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

void fragment() {
	vec2 cell = floor(UV * pixels);
	vec2 uv = (cell + 0.5) / pixels;
	vec2 uv_rot = rotate_uv(uv, rotation);

	vec2 rel = uv_rot - vec2(0.5);
	float d = length(rel);
	// Draws strictly behind the pulsar sphere
	if (d > 0.495 || d < star_radius * 0.88) {
		discard;
	}

	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;
	float t = TIME * anim_speed;
	float ax = abs(rel.x);
	float ay = abs(rel.y);

	// 1. Thin, granular bipolar pulsar jets streaming outward from behind both poles
	float jet_t = clamp((ay - star_radius * 0.90) / max(0.495 - star_radius * 0.90, 0.05), 0.0, 1.0);
	float in_jet = smoothstep(star_radius * 0.88, star_radius * 1.01, ay);
	float jet_fade = 1.0 - smoothstep(0.74, 1.0, jet_t);

	// Fine streaming particle grain along the beam axis
	float grain_a = value_noise(vec2(rel.x * grain_density * 2.6, ay * grain_density - t * 18.0));
	float grain_b = value_noise(vec2(rel.x * grain_density * 4.5 + 13.1, ay * grain_density * 1.6 - t * 26.0));
	float granular = smoothstep(0.18, 0.88, grain_a * 0.58 + grain_b * 0.52);

	// Very thin crisp core + fine granular outer spray
	float w_core = jet_width * (0.45 + jet_t * 0.55);
	float w_spray = jet_width * (1.55 + jet_t * 1.45);
	float jet_core = smoothstep(w_core, 0.0, ax) * in_jet * jet_fade * (0.55 + 0.65 * granular);
	float jet_spray = smoothstep(w_spray, 0.0, ax) * in_jet * jet_fade * pow(granular, 1.35) * 0.95;

	// 2. Curved faint magnetic waves peeling gently off the polar jets
	float sin_theta = ax / max(d, 0.0001);
	float L_shell = d / max(sin_theta * sin_theta, 0.012);
	float L_norm = (L_shell - star_radius) / max(wave_reach - star_radius, 0.05);

	float pole_ang = atan(rel.y, ax);
	float wave_n = fbm(vec2(L_norm * 5.0 - t * 1.2, pole_ang * 4.5 + t * 1.5));
	float fine_grain = value_noise(vec2(L_norm * 24.0, pole_ang * 18.0 - t * 6.0));

	float waves = max(round(wave_count), 5.0);
	// Thin delicate magnetic ripple crests curving smoothly from poles around the sides
	float ripple = pow(0.5 + 0.5 * sin(L_norm * waves * 3.1415926 - t * 2.4 + (wave_n - 0.5) * 2.6), 7.0);

	// Smoothly fan out from the polar jet roots so jets visibly curve into the faint waves
	float polar_root = smoothstep(0.45, 0.03, sin_theta)
		* smoothstep(star_radius + 0.14, star_radius * 0.94, d)
		* smoothstep(star_radius * 0.86, star_radius * 1.0, ay)
		* (0.45 + 0.55 * granular);

	float wave_env = smoothstep(wave_reach + 0.04, star_radius + 0.01, L_shell)
		* smoothstep(0.495, 0.34, d)
		* (1.0 - L_norm * 0.45);

	float faint_waves = wave_env * ripple * (0.50 + 0.50 * fine_grain) * wave_opacity + polar_root * 0.52;

	float total = max(max(jet_core * 1.25, jet_spray * 0.92), faint_waves) + dith;
	if (total < 0.17) {
		discard;
	}

	bool is_violet_spray = (jet_spray > faint_waves * 1.2) && (jet_core < 0.40) && (jet_t > 0.16);

	vec4 col = col_indigo;
	if (total > 0.80) {
		col = col_white;
	} else if (total > 0.56) {
		col = col_cyan;
	} else if (is_violet_spray && total > 0.26) {
		col = col_violet;
	} else if (total > 0.30) {
		col = col_blue;
	}

	COLOR = col;
}
