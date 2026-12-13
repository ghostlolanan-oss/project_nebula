shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Single-Layer Slowly Rolling Mercury-Like Planet Shader
// Sun-baked warm bronze / iron-ochre / scorched copper palette (distinct from Moons)
// Inspired by PixelPlanets (Rivers.gdshader rilles + craters) & Power of Ten outlines
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 150.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 5.2;
uniform float outline_width_px : hint_range(1.0, 12.0, 0.5) = 3.0;
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.015;

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.68;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.42;
uniform float light_border_3 : hint_range(0.0, 1.0) = 0.18;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.2) = 0.07;

group_uniforms Surface_Features;
uniform float rille_scale : hint_range(2.0, 20.0) = 5.5;
uniform float rille_warp : hint_range(0.5, 4.0) = 2.3;
uniform float rille_cutoff : hint_range(0.40, 0.80) = 0.60;
uniform float crater_scale : hint_range(3.0, 16.0) = 7.0;
uniform float crater_strength : hint_range(0.0, 0.6) = 0.26;
uniform int octaves : hint_range(1, 6) = 4;

group_uniforms Palette_Surface;
// Warm sun-baked bronze / copper-taupe palette (clearly distinct from grey Moons)
uniform vec4 rock_highlight : source_color = vec4(0.890, 0.757, 0.576, 1.0); // #e3c193 sunlit bronze-sand
uniform vec4 rock_lit : source_color = vec4(0.722, 0.518, 0.361, 1.0);       // #b8845c warm iron-ochre
uniform vec4 rock_mid : source_color = vec4(0.451, 0.298, 0.259, 1.0);       // #734c42 scorched copper-umber
uniform vec4 rock_dark : source_color = vec4(0.208, 0.137, 0.169, 1.0);      // #35232b deep plum-charcoal

group_uniforms Palette_Outline;
uniform vec4 outline_light : source_color = vec4(0.941, 0.824, 0.651, 1.0);  // #f0d2a6
uniform vec4 outline_mid : source_color = vec4(0.549, 0.353, 0.278, 1.0);    // #8c5a47
uniform vec4 outline_dark : source_color = vec4(0.145, 0.090, 0.122, 1.0);   // #25171f
uniform float outline_light_border : hint_range(0.0, 1.0) = 0.64;
uniform float outline_shadow_border : hint_range(0.0, 1.0) = 0.30;

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.41, seed * 2.53), vec2(127.1, 311.7))) * 43758.5453123);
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
		p = rot * p * 2.02 + vec2(11.3, 23.9);
		amp *= 0.5;
	}
	return val;
}

vec2 crater_field(vec2 p) {
	vec2 base = floor(p);
	float bowl = 0.0;
	float rim = 0.0;

	for (int gy = -1; gy <= 1; gy++) {
		for (int gx = -1; gx <= 1; gx++) {
			vec2 cell_id = base + vec2(float(gx), float(gy));
			float h = rand(cell_id + vec2(19.0, 7.0));
			if (h < 0.38) continue;

			float r = mix(0.16, 0.36, fract(h * 13.7));
			vec2 center = cell_id + vec2(0.25 + fract(h * 3.1) * 0.5, 0.25 + fract(h * 7.3) * 0.5);
			float u = length(p - center) / r;

			if (u < 1.35) {
				if (u < 1.0) {
					bowl = max(bowl, 1.0 - u * u);
				}
				float rd = (u - 1.0) / 0.22;
				rim = max(rim, exp(-(rd * rd)) * smoothstep(0.6, 0.95, u));
			}
		}
	}
	return vec2(bowl, rim);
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

		float warp_n = fbm(uv_s * rille_scale);
		float rille_n = fbm(uv_s * 1.9 + vec2(warp_n * rille_warp, -warp_n * rille_warp * 0.6));
		float in_rille = smoothstep(rille_cutoff - 0.04, rille_cutoff + 0.05, rille_n);

		vec2 cr = crater_field(uv_s * crater_scale + vec2(3.1, 7.4));

		float shade = ndotl;
		shade += (warp_n - 0.5) * 0.16;
		shade -= in_rille * 0.24;
		shade -= cr.x * crater_strength;
		shade += cr.y * crater_strength * 0.55 * smoothstep(0.25, 0.85, ndotl);
		shade += dith;

		vec4 final_col = rock_dark;
		if (shade > light_border_1) {
			final_col = rock_highlight;
		} else if (shade > light_border_2) {
			final_col = rock_lit;
		} else if (shade > light_border_3) {
			final_col = rock_mid;
		}

		COLOR = final_col;
	}
}
