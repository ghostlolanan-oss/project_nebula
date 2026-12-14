shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Single-Layer Slowly Rolling Lava Fissures Planet Shader (Lightning Branching)
// Dark volcanic crust split by jagged, hierarchical lightning-like molten lava
// fissures (main magma trunks -> forked branches -> fine tapering cracks)
// + Power of Ten thick shaded outline
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 180.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 6.8;
uniform float outline_width_px : hint_range(1.0, 12.0, 0.5) = 3.0;
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.015;

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.58;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.26;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.2) = 0.06;

group_uniforms Lightning_Lava_Fissures;
uniform float bolt_scale : hint_range(1.5, 8.0, 0.1) = 3.0;
uniform float bolt_jaggedness : hint_range(0.4, 2.5, 0.05) = 1.35;
uniform float vein_width : hint_range(0.03, 0.20, 0.005) = 0.095;
uniform float branch_reach : hint_range(0.2, 1.0, 0.05) = 0.72;
uniform float crust_scale : hint_range(2.0, 18.0, 0.5) = 6.5;
uniform int octaves : hint_range(1, 4) = 3;

group_uniforms Palette_Crust;
uniform vec4 crust_light : source_color = vec4(0.369, 0.220, 0.263, 1.0); // #5e3843
uniform vec4 crust_mid : source_color = vec4(0.231, 0.141, 0.188, 1.0);   // #3b2430
uniform vec4 crust_dark : source_color = vec4(0.125, 0.082, 0.122, 1.0);  // #20151f

group_uniforms Palette_Lava;
uniform vec4 lava_hot : source_color = vec4(1.000, 0.878, 0.420, 1.0);    // #ffe06b
uniform vec4 lava_mid : source_color = vec4(0.980, 0.396, 0.173, 1.0);    // #fa652c
uniform vec4 lava_cool : source_color = vec4(0.678, 0.153, 0.235, 1.0);   // #ad273c

group_uniforms Palette_Outline;
uniform vec4 outline_light : source_color = vec4(0.961, 0.486, 0.224, 1.0); // #f57c39
uniform vec4 outline_mid : source_color = vec4(0.498, 0.173, 0.227, 1.0);   // #7f2c3a
uniform vec4 outline_dark : source_color = vec4(0.098, 0.055, 0.098, 1.0);  // #190e19
uniform float outline_light_border : hint_range(0.0, 1.0) = 0.64;
uniform float outline_shadow_border : hint_range(0.0, 1.0) = 0.30;

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.39, seed * 2.17), vec2(127.1, 311.7))) * 43758.5453123);
}

// Sharp linear value noise creates angular zig-zag lightning kinks instead of rounded blobs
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

// Jagged multi-octave field whose 0.0 zero-crossings form crisp lightning fissures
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

		// Sharp angular displacement warp for jagged lightning-like magma fractures
		vec2 warp = vec2(
			lightning_field(uv_roll * (bolt_scale * 1.45), 2),
			lightning_field(uv_roll * (bolt_scale * 1.45) + vec2(9.4, 5.2), 2)
		) * bolt_jaggedness;

		vec2 bp = uv_roll * bolt_scale + warp;

		// 1. Primary magma trunks (bold jagged fractures across the planet)
		float f_trunk = abs(lightning_field(bp, octaves));
		float trunk_mask = 1.0 - smoothstep(0.0, vein_width * 0.72, f_trunk);
		float trunk_halo = 1.0 - smoothstep(0.0, 0.24 * branch_reach, f_trunk);

		// 2. Secondary forked magma branches (angled ~42 deg off main trunks, tapering outward)
		vec2 bp_fork1 = mat2(vec2(0.74, -0.67), vec2(0.67, 0.74)) * (bp * 2.15) + vec2(4.7, 11.3);
		float f_b1 = abs(lightning_field(bp_fork1, octaves));
		float b1_w = vein_width * 0.52 * (0.35 + 0.65 * trunk_halo);
		float b1_mask = (1.0 - smoothstep(0.0, max(b1_w, 0.002), f_b1)) * smoothstep(0.08, 0.55, trunk_halo);
		float b1_halo = (1.0 - smoothstep(0.0, 0.16 * branch_reach, f_b1)) * trunk_halo;

		// 3. Fine tertiary magma cracks (angled -38 deg, tapering into hairline fracture tips)
		vec2 bp_fork2 = mat2(vec2(0.79, 0.61), vec2(-0.61, 0.79)) * (bp * 4.1) + vec2(15.2, 6.8);
		float f_b2 = abs(lightning_field(bp_fork2, 2));
		float parent_halo = max(trunk_halo * 0.85, b1_halo);
		float b2_w = vein_width * 0.34 * parent_halo;
		float b2_mask = (1.0 - smoothstep(0.0, max(b2_w, 0.0015), f_b2)) * smoothstep(0.18, 0.65, parent_halo);

		// Combine hierarchy: hot magma trunks > glowing forks > thin cooling fracture tips
		float bolt = max(trunk_mask, max(b1_mask * 0.80, b2_mask * 0.58));

		float crust_n = crust_fbm(uv_roll * crust_scale + vec2(3.7, 8.2));

		vec4 final_col;
		if (bolt > 0.14) {
			float heat = bolt * mix(0.78, 1.12, ndotl) + dith * 0.4;
			if (heat > 0.64) {
				final_col = lava_hot;
			} else if (heat > 0.32) {
				final_col = lava_mid;
			} else {
				final_col = lava_cool;
			}
		} else {
			float shade = ndotl + (crust_n - 0.5) * 0.22 + dith;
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