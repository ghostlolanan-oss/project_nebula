shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Single-Layer Slowly Rolling Icy Wind Planet Shader (Variant)
// Full solid glacial ice surface (no veins/cracks) with wispy darker wind-swept
// frost projections rolling across the sphere + Power of Ten thick shaded outline
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 180.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 12.4;
uniform float outline_width_px : hint_range(1.0, 12.0, 0.5) = 3.0;
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.022;

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.62;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.30;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.2) = 0.06;

group_uniforms Icy_Wind_Streaks;
uniform float wind_scale : hint_range(2.0, 12.0) = 4.6;
uniform float wind_stretch : hint_range(2.0, 6.0) = 3.6;
uniform float wind_warp : hint_range(0.4, 2.5) = 1.35;
uniform float wind_cutoff : hint_range(0.35, 0.80) = 0.56;
uniform int octaves : hint_range(1, 5) = 4;

group_uniforms Palette_Solid_Ice;
// Cool frosted periwinkle-aqua full ice sheet (distinct from white clouds)
uniform vec4 ice_lit : source_color = vec4(0.588, 0.878, 0.961, 1.0);       // #96e0f5 frosted sky-ice
uniform vec4 ice_mid : source_color = vec4(0.369, 0.647, 0.835, 1.0);       // #5ea5d5 glacier blue
uniform vec4 ice_dark : source_color = vec4(0.208, 0.376, 0.592, 1.0);      // #356097 deep frost blue

group_uniforms Palette_Icy_Wind;
// Wispy darker wind-blown ice projections
uniform vec4 wind_lit : source_color = vec4(0.278, 0.514, 0.729, 1.0);      // #4783ba wind shear blue
uniform vec4 wind_mid : source_color = vec4(0.173, 0.314, 0.525, 1.0);      // #2c5086 slate-indigo gust
uniform vec4 wind_dark : source_color = vec4(0.098, 0.161, 0.329, 1.0);     // #192954 dark polar gale

group_uniforms Palette_Outline;
uniform vec4 outline_light : source_color = vec4(0.678, 0.922, 0.988, 1.0); // #adebfc
uniform vec4 outline_mid : source_color = vec4(0.278, 0.549, 0.769, 1.0);   // #478cc4
uniform vec4 outline_dark : source_color = vec4(0.075, 0.125, 0.263, 1.0);  // #132043
uniform float outline_light_border : hint_range(0.0, 1.0) = 0.64;
uniform float outline_shadow_border : hint_range(0.0, 1.0) = 0.30;

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.53, seed * 2.41), vec2(127.1, 311.7))) * 43758.5453123);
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
	for (int i = 0; i < 5; i++) {
		if (i >= octaves) break;
		val += value_noise(p) * amp;
		p = rot * p * 2.02 + vec2(13.9, 26.3);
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
		// Subtle wind-arc curvature across the globe
		uv_s.y += smoothstep(0.0, 1.5, abs(uv_s.x - 0.5)) * 0.14;
		uv_s.x += TIME * roll_speed;

		// Soft underlying glacier texture (full ice sheet, no veins/cracks)
		float glacier_n = fbm(uv_s * 3.8);

		// Stretched, sheared wispy darker wind projections blowing across the ice
		vec2 wind_uv = uv_s * vec2(wind_scale * 0.7, wind_scale * wind_stretch);
		float shear = fbm(wind_uv * 0.45 + vec2(3.1, 7.4));
		float wisp_a = fbm(wind_uv + vec2(shear * wind_warp, shear * wind_warp * 0.4));
		float wisp_b = fbm(wind_uv * 1.4 + vec2(-shear * wind_warp * 0.7, shear * 0.5) + vec2(8.2, 1.9));

		// Soft wispy streaks (broader tapered plumes + sharper gale filaments)
		float gust = mix(wisp_a, 1.0 - abs(wisp_b - 0.5) * 2.0, 0.42);
		bool in_wind = gust > wind_cutoff;

		float shade = ndotl + (glacier_n - 0.5) * 0.14 + dith;
		vec4 final_col;

		if (in_wind) {
			if (shade > light_border_1) {
				final_col = wind_lit;
			} else if (shade > light_border_2) {
				final_col = wind_mid;
			} else {
				final_col = wind_dark;
			}
		} else {
			if (shade > light_border_1) {
				final_col = ice_lit;
			} else if (shade > light_border_2) {
				final_col = ice_mid;
			} else {
				final_col = ice_dark;
			}
		}

		COLOR = final_col;
	}
}
