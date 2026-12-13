shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Single-Layer Slowly Rolling Earth-Like Planet Shader
// Ocean + Continents + Polar Caps; pairs optionally with planet_clouds.gdshader
// Uses trig hash, quintic smoothing, and rotated-octave FBM (zero grid artifacts)
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 180.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 4.1;
uniform float outline_width_px : hint_range(1.0, 12.0, 0.5) = 3.0;
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.015;

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.56;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.24;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.2) = 0.06;

group_uniforms Continents_And_Poles;
uniform float continent_scale : hint_range(2.0, 14.0) = 4.5;
uniform float coast_warp : hint_range(0.0, 1.5) = 0.65;
uniform float land_cutoff : hint_range(0.30, 0.75) = 0.52;
uniform float highland_cutoff : hint_range(0.50, 0.90) = 0.66;
uniform float polar_cap_size : hint_range(0.0, 0.40) = 0.14;
uniform int octaves : hint_range(1, 6) = 5;

group_uniforms Palette_Ocean;
uniform vec4 ocean_shallow : source_color = vec4(0.396, 0.788, 0.749, 1.0); // #65c9bf
uniform vec4 ocean_lit : source_color = vec4(0.247, 0.580, 0.722, 1.0);     // #3f94b8
uniform vec4 ocean_mid : source_color = vec4(0.165, 0.369, 0.561, 1.0);     // #2a5e8f
uniform vec4 ocean_dark : source_color = vec4(0.114, 0.169, 0.294, 1.0);    // #1d2b4b

group_uniforms Palette_Land;
uniform vec4 land_highland : source_color = vec4(0.753, 0.812, 0.373, 1.0); // #c0cf5f
uniform vec4 land_lit : source_color = vec4(0.365, 0.671, 0.298, 1.0);      // #5dab4c
uniform vec4 land_mid : source_color = vec4(0.196, 0.420, 0.349, 1.0);      // #326b59
uniform vec4 land_dark : source_color = vec4(0.125, 0.200, 0.251, 1.0);     // #203340

group_uniforms Palette_Poles;
uniform vec4 ice_lit : source_color = vec4(0.929, 0.969, 1.000, 1.0);       // #edf7ff
uniform vec4 ice_mid : source_color = vec4(0.678, 0.788, 0.886, 1.0);       // #adc9e2
uniform vec4 ice_dark : source_color = vec4(0.329, 0.420, 0.580, 1.0);      // #546b94

group_uniforms Palette_Outline;
uniform vec4 outline_light : source_color = vec4(0.490, 0.886, 0.961, 1.0); // #7de2f5
uniform vec4 outline_mid : source_color = vec4(0.212, 0.498, 0.722, 1.0);   // #367fb8
uniform vec4 outline_dark : source_color = vec4(0.086, 0.125, 0.235, 1.0);  // #16203c
uniform float outline_light_border : hint_range(0.0, 1.0) = 0.64;
uniform float outline_shadow_border : hint_range(0.0, 1.0) = 0.30;

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.57, seed * 2.33), vec2(127.1, 311.7))) * 43758.5453123);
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
	for (int i = 0; i < 6; i++) {
		if (i >= octaves) break;
		val += value_noise(p) * amp;
		p = rot * p * 2.02 + vec2(15.7, 27.3);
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

		vec2 uv_rot = rotate_uv(uv, rotation);
		vec2 uv_s = spherify_inner(uv_rot, inner_r);
		float lat = abs(uv_s.y - 0.5) * 2.0;
		uv_s.x += TIME * roll_speed;

		float warp_x = fbm(uv_s * continent_scale * 0.8 + vec2(3.4, 8.1));
		float warp_y = fbm(uv_s * continent_scale * 0.8 + vec2(11.7, 2.9));
		float elev = fbm(uv_s * continent_scale + vec2(warp_x * coast_warp, warp_y * coast_warp));

		float is_pole = step(1.0 - polar_cap_size, lat + (elev - 0.5) * 0.22);

		float shade = ndotl + dith;
		vec4 final_col;

		if (is_pole > 0.5) {
			if (shade > light_border_1) {
				final_col = ice_lit;
			} else if (shade > light_border_2) {
				final_col = ice_mid;
			} else {
				final_col = ice_dark;
			}
		} else if (elev > land_cutoff) {
			float land_shade = shade + (elev - land_cutoff) * 0.28;
			if (land_shade > light_border_1 && elev > highland_cutoff) {
				final_col = land_highland;
			} else if (land_shade > light_border_1) {
				final_col = land_lit;
			} else if (land_shade > light_border_2) {
				final_col = land_mid;
			} else {
				final_col = land_dark;
			}
		} else {
			float coastal = step(land_cutoff - 0.045, elev);
			if (shade > light_border_1) {
				final_col = (coastal > 0.5) ? ocean_shallow : ocean_lit;
			} else if (shade > light_border_2) {
				final_col = ocean_mid;
			} else {
				final_col = ocean_dark;
			}
		}

		COLOR = final_col;
	}
}
