shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Single-Layer Slowly Rolling Gas Giant Shader
// Directly inspired by PixelPlanets GasPlanet.gdshader (9-iteration circleNoise
// billowing cloud bands over a deep contrasting under-atmosphere in ONE layer)
// + Power of Ten thick shaded outline + punchy PixelPlanets palettes
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 240.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.25;
uniform float seed : hint_range(1.0, 100.0) = 7.4;
uniform float outline_width_px : hint_range(1.0, 14.0, 0.5) = 4.0;
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.025;

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_border_1 : hint_range(0.0, 1.2) = 0.48;
uniform float light_border_2 : hint_range(0.0, 1.2) = 0.72;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.15) = 0.04;

group_uniforms PixelPlanets_Gas_Noise;
uniform float size : hint_range(2.0, 20.0) = 9.0;
uniform float stretch : hint_range(1.0, 3.5) = 1.6;
uniform float cloud_curve : hint_range(0.5, 2.5) = 1.3;
uniform float cloud_cover : hint_range(0.25, 0.75) = 0.50;
uniform int octaves : hint_range(1, 6) = 5;

group_uniforms Palette_Preset;
// 0 = Custom / Default (Punchy Pink-Purple)
// 1 = Punchy Green-Yellow
// 2 = Electric Cyan-Violet
// 3 = Warm Coral-Magenta
uniform int palette_preset : hint_range(0, 3) = 0;

group_uniforms Palette_Custom_Bands;
// Upper billowing cloud bands (default: punchy PixelPlanets pink-purple gradient)
uniform vec4 band_col_0 : source_color = vec4(1.000, 0.580, 0.788, 1.0); // #ff94c9 bright pink
uniform vec4 band_col_1 : source_color = vec4(0.886, 0.302, 0.580, 1.0); // #e24d94 punchy magenta
uniform vec4 band_col_2 : source_color = vec4(0.549, 0.208, 0.584, 1.0); // #8c3595 vivid purple
uniform vec4 band_col_3 : source_color = vec4(0.275, 0.110, 0.392, 1.0); // #461c64 deep royal violet

group_uniforms Palette_Custom_Under;
// Lower deep atmosphere visible between cloud bands
uniform vec4 base_col_0 : source_color = vec4(0.376, 0.153, 0.451, 1.0); // #602773
uniform vec4 base_col_1 : source_color = vec4(0.239, 0.094, 0.329, 1.0); // #3d1854
uniform vec4 base_col_2 : source_color = vec4(0.118, 0.051, 0.196, 1.0); // #1e0d32

group_uniforms Palette_Custom_Outline;
uniform vec4 outline_light : source_color = vec4(1.000, 0.678, 0.847, 1.0); // #ffadd8
uniform vec4 outline_mid : source_color = vec4(0.659, 0.235, 0.592, 1.0);   // #a83c97
uniform vec4 outline_dark : source_color = vec4(0.106, 0.043, 0.180, 1.0);  // #1b0b2e
uniform float outline_light_border : hint_range(0.0, 1.0) = 0.64;
uniform float outline_shadow_border : hint_range(0.0, 1.0) = 0.30;

float rand(vec2 coord) {
	coord = mod(coord, vec2(1.0, 1.0) * round(size));
	return fract(sin(dot(coord.xy, vec2(12.9898, 78.233))) * 15.5453 * seed);
}

float noise(vec2 coord) {
	vec2 i = floor(coord);
	vec2 f = fract(coord);

	float a = rand(i);
	float b = rand(i + vec2(1.0, 0.0));
	float c = rand(i + vec2(0.0, 1.0));
	float d = rand(i + vec2(1.0, 1.0));

	vec2 cubic = f * f * (3.0 - 2.0 * f);

	return mix(a, b, cubic.x) + (c - a) * cubic.y * (1.0 - cubic.x) + (d - b) * cubic.x * cubic.y;
}

float fbm(vec2 coord) {
	float value = 0.0;
	float scale = 0.5;
	for (int i = 0; i < 6; i++) {
		if (i >= octaves) break;
		value += noise(coord) * scale;
		coord *= 2.0;
		scale *= 0.5;
	}
	return value;
}

// Direct from PixelPlanets GasPlanet.gdshader (by Leukbaars)
float circleNoise(vec2 uv) {
	float uv_y = floor(uv.y);
	uv.x += uv_y * 0.31;
	vec2 f = fract(uv);
	float h = rand(vec2(floor(uv.x), floor(uv_y)));
	float m = length(f - 0.25 - (h * 0.5));
	float r = h * 0.25;
	return smoothstep(0.0, max(r, 0.0001), m * 0.75);
}

float cloud_alpha(vec2 uv, float scroll) {
	float c_noise = 0.0;
	for (int i = 0; i < 9; i++) {
		c_noise += circleNoise((uv * size * 0.3) + (float(i + 1) + 10.0) + vec2(scroll, 0.0));
	}
	return fbm(uv * size + c_noise + vec2(scroll, 0.0));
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

void get_palette(
	out vec4 b0, out vec4 b1, out vec4 b2, out vec4 b3,
	out vec4 u0, out vec4 u1, out vec4 u2,
	out vec4 o0, out vec4 o1, out vec4 o2
) {
	if (palette_preset == 1) {
		// Punchy Green-Yellow
		b0 = vec4(0.929, 0.969, 0.369, 1.0); // #edf75e
		b1 = vec4(0.494, 0.851, 0.341, 1.0); // #7ed957
		b2 = vec4(0.165, 0.635, 0.420, 1.0); // #2aa26b
		b3 = vec4(0.106, 0.369, 0.329, 1.0); // #1b5e54
		u0 = vec4(0.133, 0.412, 0.380, 1.0); // #226961
		u1 = vec4(0.082, 0.239, 0.278, 1.0); // #153d47
		u2 = vec4(0.047, 0.114, 0.169, 1.0); // #0c1d2b
		o0 = vec4(0.957, 0.988, 0.514, 1.0); // #f4fc83
		o1 = vec4(0.247, 0.710, 0.443, 1.0); // #3fb571
		o2 = vec4(0.043, 0.102, 0.157, 1.0); // #0b1a28
	} else if (palette_preset == 2) {
		// Electric Cyan-Violet
		b0 = vec4(0.557, 0.949, 1.000, 1.0); // #8ef2ff
		b1 = vec4(0.220, 0.714, 1.000, 1.0); // #38b6ff
		b2 = vec4(0.329, 0.388, 0.878, 1.0); // #5463e0
		b3 = vec4(0.212, 0.157, 0.525, 1.0); // #362886
		u0 = vec4(0.247, 0.235, 0.580, 1.0); // #3f3c94
		u1 = vec4(0.137, 0.118, 0.369, 1.0); // #231e5e
		u2 = vec4(0.067, 0.055, 0.200, 1.0); // #110e33
		o0 = vec4(0.710, 0.969, 1.000, 1.0); // #b5f7ff
		o1 = vec4(0.290, 0.514, 0.922, 1.0); // #4a83eb
		o2 = vec4(0.059, 0.047, 0.180, 1.0); // #0f0c2e
	} else if (palette_preset == 3) {
		// Warm Coral-Magenta
		b0 = vec4(1.000, 0.820, 0.361, 1.0); // #ffd15c
		b1 = vec4(0.941, 0.486, 0.243, 1.0); // #f07c3e
		b2 = vec4(0.722, 0.231, 0.369, 1.0); // #b83b5e
		b3 = vec4(0.361, 0.125, 0.282, 1.0); // #5c2048
		u0 = vec4(0.451, 0.153, 0.314, 1.0); // #732750
		u1 = vec4(0.239, 0.086, 0.204, 1.0); // #3d1634
		u2 = vec4(0.118, 0.047, 0.122, 1.0); // #1e0c1f
		o0 = vec4(1.000, 0.878, 0.514, 1.0); // #ffe083
		o1 = vec4(0.824, 0.302, 0.341, 1.0); // #d24d57
		o2 = vec4(0.106, 0.043, 0.114, 1.0); // #1b0b1d
	} else {
		// 0 = Custom Inspector colors (default: Punchy Pink-Purple)
		b0 = band_col_0; b1 = band_col_1; b2 = band_col_2; b3 = band_col_3;
		u0 = base_col_0; u1 = base_col_1; u2 = base_col_2;
		o0 = outline_light; o1 = outline_mid; o2 = outline_dark;
	}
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

	vec4 b0, b1, b2, b3, u0, u1, u2, o0, o1, o2;
	get_palette(b0, b1, b2, b3, u0, u1, u2, o0, o1, o2);

	vec2 raw_light = light_origin - vec2(0.5);
	vec2 light_2d = (length(raw_light) > 0.0001) ? normalize(raw_light) : vec2(-0.7071, -0.7071);
	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;

	// ---- Thick Shaded Outline (Power of Ten style) ----
	if (d_circle > inner_r) {
		vec2 rim_dir = normalize(uv - vec2(0.5) + vec2(0.0001));
		float rim_lit = dot(rim_dir, light_2d) * 0.5 + 0.5 + dith * 0.6;
		vec4 out_col = o2;
		if (rim_lit > outline_light_border) {
			out_col = o0;
		} else if (rim_lit > outline_shadow_border) {
			out_col = o1;
		}
		COLOR = out_col;
	} else {
		// ---- Single-Layer PixelPlanets GasPlanet Render ----
		float d_light = distance(uv, light_origin) + dith;

		vec2 uv_s = spherify_inner(rotate_uv(uv, rotation), inner_r);
		// Classic PixelPlanets gentle arc across the planet
		uv_s.y += smoothstep(0.0, cloud_curve, abs(uv_s.x - 0.4));

		float scroll_top = TIME * roll_speed;
		float c = cloud_alpha(uv_s * vec2(1.0, stretch), scroll_top);

		vec4 final_col;
		if (c >= cloud_cover) {
			// Upper billowing cloud bands (matches GasPlanet top layer)
			final_col = b0;
			if (c < cloud_cover + 0.035) {
				final_col = b1;
			}
			if (d_light + c * 0.2 > light_border_1) {
				final_col = b2;
			}
			if (d_light + c * 0.2 > light_border_2) {
				final_col = b3;
			}
		} else {
			// Lower deep contrasting gas atmosphere (matches GasPlanet base layer)
			float base_light = d_light + c * 0.15;
			final_col = u0;
			if (base_light > light_border_1) {
				final_col = u1;
			}
			if (base_light > light_border_2) {
				final_col = u2;
			}
		}

		COLOR = final_col;
	}
}
