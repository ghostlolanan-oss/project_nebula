shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Single-Layer Slowly Rolling Desert Planet Shader
// Ridged wind-sculpted dunes + canyon mesas with Power of Ten thick shaded outline
// Uses trig hash, quintic smoothing, and rotated-octave FBM (zero grid artifacts)
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 180.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 2.9;
uniform float outline_width_px : hint_range(1.0, 12.0, 0.5) = 3.0;
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.015;

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.72;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.48;
uniform float light_border_3 : hint_range(0.0, 1.0) = 0.24;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.2) = 0.06;

group_uniforms Dune_And_Mesa_Noise;
uniform float dune_scale : hint_range(2.0, 20.0) = 6.5;
uniform float dune_stretch : hint_range(1.0, 4.0) = 2.1;
uniform float mesa_scale : hint_range(2.0, 12.0) = 4.0;
uniform int octaves : hint_range(1, 6) = 4;

group_uniforms Palette_Desert;
uniform vec4 sand_highlight : source_color = vec4(0.980, 0.675, 0.341, 1.0); // #faac57
uniform vec4 sand_lit : source_color = vec4(0.890, 0.420, 0.259, 1.0);       // #e36b42
uniform vec4 sand_mid : source_color = vec4(0.659, 0.231, 0.243, 1.0);       // #a83b3e
uniform vec4 sand_dark : source_color = vec4(0.325, 0.165, 0.212, 1.0);      // #532a36
uniform vec4 sand_deep : source_color = vec4(0.173, 0.098, 0.149, 1.0);      // #2c1926

group_uniforms Palette_Outline;
uniform vec4 outline_light : source_color = vec4(1.000, 0.776, 0.471, 1.0); // #ffc678
uniform vec4 outline_mid : source_color = vec4(0.702, 0.275, 0.243, 1.0);   // #b3463e
uniform vec4 outline_dark : source_color = vec4(0.133, 0.071, 0.114, 1.0);  // #22121d
uniform float outline_light_border : hint_range(0.0, 1.0) = 0.64;
uniform float outline_shadow_border : hint_range(0.0, 1.0) = 0.30;

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.49, seed * 2.27), vec2(127.1, 311.7))) * 43758.5453123);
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

float ridged_fbm(vec2 p) {
	float val = 0.0;
	float amp = 0.5;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 6; i++) {
		if (i >= octaves) break;
		float n = 1.0 - abs(value_noise(p) * 2.0 - 1.0);
		val += n * n * amp;
		p = rot * p * 2.03 + vec2(9.2, 17.6);
		amp *= 0.5;
	}
	return val;
}

float fbm(vec2 p) {
	float val = 0.0;
	float amp = 0.5;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 6; i++) {
		if (i >= octaves) break;
		val += value_noise(p) * amp;
		p = rot * p * 2.02 + vec2(21.4, 7.8);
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
		uv_s.x += TIME * roll_speed;

		float mesa = fbm(uv_s * mesa_scale);
		float mesa_w = fbm(uv_s * mesa_scale + vec2(4.7, 9.3));
		vec2 dune_uv = uv_s * vec2(dune_scale, dune_scale * dune_stretch) + vec2(mesa * 1.6, mesa_w * 0.9);
		float dunes = ridged_fbm(dune_uv);

		float terrace = floor(mesa * 4.0) / 4.0;
		float relief = mix(dunes, terrace, 0.42);

		float shade = ndotl * 0.76 + relief * 0.38 + dith;

		vec4 final_col = sand_deep;
		if (shade > light_border_1 + 0.14) {
			final_col = sand_highlight;
		} else if (shade > light_border_1 - 0.04) {
			final_col = sand_lit;
		} else if (shade > light_border_2) {
			final_col = sand_mid;
		} else if (shade > light_border_3) {
			final_col = sand_dark;
		}

		COLOR = final_col;
	}
}
