shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Single-Layer Uranium-Rich Planet Shader (Fine Lightning-Branching Fissures)
// Dark irradiated basalt crust split by thin, widely branching glowing green
// lightning fissures (main trunks -> dual angled forks -> fine tapering tips)
// + Power of Ten thick shaded outline
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 240.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 13.7;
uniform float outline_width_px : hint_range(1.0, 12.0, 0.5) = 3.0;
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.012;
uniform float pulse_speed : hint_range(0.0, 2.0, 0.05) = 0.35;

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.58;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.26;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.2) = 0.055;

group_uniforms Lightning_Fissures;
uniform float bolt_scale : hint_range(1.5, 8.0, 0.1) = 3.6;
uniform float bolt_jaggedness : hint_range(0.4, 2.5, 0.05) = 1.50;
uniform float vein_width : hint_range(0.02, 0.14, 0.004) = 0.052;
uniform float branch_reach : hint_range(0.3, 1.5, 0.05) = 1.05;
uniform float crust_scale : hint_range(2.0, 18.0, 0.5) = 7.5;
uniform int octaves : hint_range(1, 4) = 3;

group_uniforms Palette_Crust;
uniform vec4 crust_light : source_color = vec4(0.231, 0.278, 0.255, 1.0); // #3b4741 irradiated slate
uniform vec4 crust_mid : source_color = vec4(0.133, 0.169, 0.165, 1.0);   // #222b2a dark basalt
uniform vec4 crust_dark : source_color = vec4(0.067, 0.090, 0.094, 1.0);  // #111718 deep shadow crust

group_uniforms Palette_Uranium_Glow;
uniform vec4 uranium_core : source_color = vec4(0.910, 1.000, 0.659, 1.0);   // #e8ffa8 blazing pale lime-white
uniform vec4 uranium_bright : source_color = vec4(0.431, 1.000, 0.278, 1.0); // #6eff47 vivid uranium green
uniform vec4 uranium_mid : source_color = vec4(0.098, 0.741, 0.259, 1.0);    // #19bd42 radioactive emerald
uniform vec4 uranium_deep : source_color = vec4(0.043, 0.400, 0.180, 1.0);   // #0b662e deep glowing green edge

group_uniforms Palette_Outline;
uniform vec4 outline_light : source_color = vec4(0.549, 1.000, 0.400, 1.0); // #8cff66 bright uranium rim
uniform vec4 outline_mid : source_color = vec4(0.176, 0.431, 0.227, 1.0);   // #2d6e3a mid green-slate rim
uniform vec4 outline_dark : source_color = vec4(0.047, 0.078, 0.071, 1.0);  // #0c1412 dark shadow rim
uniform float outline_light_border : hint_range(0.0, 1.0) = 0.64;
uniform float outline_shadow_border : hint_range(0.0, 1.0) = 0.30;

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.47, seed * 2.23), vec2(127.1, 311.7))) * 43758.5453123);
}

// Sharp linear value noise creates angular zig-zag lightning kinks
float jagged_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);

	float a = rand(i);
	float b = rand(i + vec2(1.0, 0.0));
	float c = rand(i + vec2(0.0, 1.0));
	float d = rand(i + vec2(1.0, 1.0));

	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float smooth_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);

	float a = rand(i);
	float b = rand(i + vec2(1.0, 0.0));
	float c = rand(i + vec2(0.0, 1.0));
	float d = rand(i + vec2(1.0, 1.0));

	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float lightning_field(vec2 p, int octs) {
	float val = 0.0;
	float amp = 0.54;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		if (i >= octs) break;
		val += (jagged_noise(p) - 0.5) * amp;
		p = rot * p * 2.15 + vec2(17.3, 29.1);
		amp *= 0.52;
	}
	return val;
}

float crust_fbm(vec2 p) {
	float val = 0.0;
	float amp = 0.5;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 3; i++) {
		val += smooth_noise(p) * amp;
		p = rot * p * 2.02 + vec2(11.3, 19.7);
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

vec2 spherify_inner(vec2 uv, float inner_r) {
	vec2 centered = (uv - 0.5) / max(inner_r, 0.001);
	float r2 = min(dot(centered, centered), 0.9999);
	float z = sqrt(1.0 - r2);
	vec2 sphere = centered / (z + 1.0);
	return sphere * 0.5 + 0.5;
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

void fragment() {
	vec2 cell = floor(UV * pixels);
	vec2 uv = (cell + 0.5) / pixels;

	float outer_r = 0.495;
	float outline_r = outline_width_px / pixels;
	float inner_r = max(outer_r - outline_r, 0.05);

	float d_circle = distance(uv, vec2(0.5));
	if (d_circle > outer_r) {
		discard;
	}

	vec2 raw_light = light_origin - vec2(0.5);
	vec2 light_2d = (length(raw_light) > 0.0001) ? normalize(raw_light) : vec2(-0.7071, -0.7071);
	vec3 light_dir = normalize(vec3(light_2d, light_elevation));

	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;

	if (d_circle > inner_r) {
		vec2 rim_dir = normalize(uv - vec2(0.5) + vec2(0.0001));
		float rim_lit = dot(rim_dir, light_2d) * 0.5 + 0.5 + dith * 0.6;
		vec4 out_col = outline_dark;
		if (rim_lit > outline_light_border) {
			out_col = outline_light;
		} else if (rim_lit > outline_shadow_border) {
			out_col = outline_mid;
		}
		COLOR = out_col;
	} else {
		vec2 p = (uv - 0.5) / inner_r;
		float z = sqrt(max(0.0, 1.0 - dot(p, p)));
		vec3 normal = normalize(vec3(p, z));
		float ndotl = clamp(dot(normal, light_dir), 0.0, 1.0);

		vec2 uv_s = spherify_inner(rotate_uv(uv, rotation), inner_r);
		vec2 uv_roll = uv_s + vec2(TIME * roll_speed, 0.0);

		// Sharp angular displacement warp for jagged lightning trajectories
		vec2 warp = vec2(
			lightning_field(uv_roll * (bolt_scale * 1.5), 2),
			lightning_field(uv_roll * (bolt_scale * 1.5) + vec2(9.4, 5.2), 2)
		) * bolt_jaggedness;

		vec2 bp = uv_roll * bolt_scale + warp;

		// 1. Thin primary lightning trunks
		float f_trunk = abs(lightning_field(bp, octaves));
		float trunk_mask = 1.0 - smoothstep(0.0, vein_width * 0.62, f_trunk);
		float trunk_halo = 1.0 - smoothstep(0.0, 0.34 * branch_reach, f_trunk);

		// 2a. Secondary forks branching right (~+42 deg)
		vec2 bp_f1a = mat2(vec2(0.74, -0.67), vec2(0.67, 0.74)) * (bp * 2.15) + vec2(4.7, 11.3);
		float f_b1a = abs(lightning_field(bp_f1a, octaves));
		float b1a_w = vein_width * 0.48 * (0.35 + 0.65 * trunk_halo);
		float b1a_mask = (1.0 - smoothstep(0.0, max(b1a_w, 0.0015), f_b1a)) * smoothstep(0.04, 0.45, trunk_halo);
		float b1a_halo = (1.0 - smoothstep(0.0, 0.24 * branch_reach, f_b1a)) * trunk_halo;

		// 2b. Secondary forks branching left (~-48 deg) for dense spiderweb splitting
		vec2 bp_f1b = mat2(vec2(0.67, 0.74), vec2(-0.74, 0.67)) * (bp * 2.45) + vec2(19.1, 3.6);
		float f_b1b = abs(lightning_field(bp_f1b, 2));
		float b1b_w = vein_width * 0.44 * (0.30 + 0.70 * trunk_halo);
		float b1b_mask = (1.0 - smoothstep(0.0, max(b1b_w, 0.0015), f_b1b)) * smoothstep(0.06, 0.50, trunk_halo);
		float b1b_halo = (1.0 - smoothstep(0.0, 0.22 * branch_reach, f_b1b)) * trunk_halo;

		// 3. Fine hairline tertiary lightning twigs sprouting from all trunks & forks
		vec2 bp_f2 = mat2(vec2(0.82, -0.57), vec2(0.57, 0.82)) * (bp * 4.4) + vec2(15.2, 6.8);
		float f_b2 = abs(lightning_field(bp_f2, 2));
		float parent_halo = max(trunk_halo * 0.90, max(b1a_halo, b1b_halo));
		float b2_w = vein_width * 0.34 * (0.35 + 0.65 * parent_halo);
		float b2_mask = (1.0 - smoothstep(0.0, max(b2_w, 0.0012), f_b2)) * smoothstep(0.10, 0.55, parent_halo);

		// Combine hierarchy: bright thin trunks > forked branches > hairline tapering tips
		float bolt = max(trunk_mask, max(max(b1a_mask, b1b_mask) * 0.84, b2_mask * 0.66));

		float crust_n = crust_fbm(uv_roll * crust_scale + vec2(3.7, 8.2));

		vec4 final_col;
		if (bolt > 0.14) {
			float pulse = 0.07 * sin(TIME * pulse_speed * 3.0 + bp.x * 3.5 + bp.y * 2.5);
			float glow = bolt * mix(0.86, 1.12, ndotl) + pulse + dith * 0.45;

			if (glow > 0.74) {
				final_col = uranium_core;
			} else if (glow > 0.46) {
				final_col = uranium_bright;
			} else if (glow > 0.24) {
				final_col = uranium_mid;
			} else {
				final_col = uranium_deep;
			}
		} else {
			float shade = ndotl + (crust_n - 0.5) * 0.24 + dith;
			if (shade > light_border_1) {
				final_col = crust_light;
			} else if (shade > light_border_2) {
				final_col = crust_mid;
			} else {
				final_col = crust_dark;
			}
		}

		COLOR = final_col;
	}
}