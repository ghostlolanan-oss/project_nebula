shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Single-Layer Slowly Rolling Lava Veins Planet Shader (Variant)
// Uses PixelPlanets Rivers.gdshader smooth domain-warped FBM iso-contours
// to carve sinuous, rounded glowing lava veins with ZERO sharp corners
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

group_uniforms Smooth_Lava_Veins;
uniform float vein_scale : hint_range(2.0, 12.0) = 4.2;
uniform float vein_warp : hint_range(0.8, 3.5) = 2.2;
uniform float vein_width : hint_range(0.04, 0.26) = 0.13;
uniform float crust_scale : hint_range(2.0, 18.0) = 6.5;
uniform int octaves : hint_range(1, 5) = 3;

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

// Low-octave rotated quintic FBM keeps curves sweeping and rounded (no sharp kinks)
float fbm_smooth(vec2 p) {
	float val = 0.0;
	float amp = 0.5;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 5; i++) {
		if (i >= octaves) break;
		val += value_noise(p) * amp;
		p = rot * p * 1.95 + vec2(15.3, 27.1);
		amp *= 0.48;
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

		// Rivers.gdshader-inspired smooth domain-warped FBM
		float fbm1 = fbm_smooth(uv_roll * vein_scale);
		float river_a = fbm_smooth(uv_roll * 1.55 + vec2(fbm1 * vein_warp, -fbm1 * vein_warp * 0.55));
		float river_b = fbm_smooth(uv_roll * 1.75 + vec2(-fbm1 * vein_warp * 0.7, fbm1 * vein_warp) + vec2(6.4, 3.1));

		// Smooth iso-contour veins around 0.5 (naturally rounded, zero sharp corners)
		float vein_a = 1.0 - abs(river_a - 0.5) * 2.0;
		float vein_b = 1.0 - abs(river_b - 0.5) * 2.0;
		// Smooth union so intersecting veins blend organically without pointy corners
		float k = 0.08;
		float h = clamp(0.5 + 0.5 * (vein_b - vein_a) / k, 0.0, 1.0);
		float vein = mix(vein_a, vein_b, h) + k * h * (1.0 - h);

		float crust_n = fbm_smooth(uv_roll * crust_scale + vec2(3.7, 8.2));
		float vein_thresh = 1.0 - vein_width;

		vec4 final_col;
		if (vein > vein_thresh) {
			float heat = (vein - vein_thresh) / max(vein_width, 0.001);
			heat = heat * mix(0.74, 1.12, ndotl) + dith * 0.4;
			if (heat > 0.62) {
				final_col = lava_hot;
			} else if (heat > 0.28) {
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
