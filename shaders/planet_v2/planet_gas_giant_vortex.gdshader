shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Single-Layer Slowly Rolling Striped Gas Giant with Dense Multi-Arm Vortex
// Smooth C2 streamline deflection (zero centerline seam/gradient artifacts),
// 12+ sweeping spiral arms (up to 24) with wide rotation arc, slow roll rate,
// unified punchy palette & Power of Ten thick shaded outline
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 240.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.22;
uniform float seed : hint_range(1.0, 100.0) = 6.3;
uniform float outline_width_px : hint_range(1.0, 14.0, 0.5) = 4.0;
uniform float roll_speed : hint_range(-0.2, 0.2, 0.002) = 0.01;

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.68;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.44;
uniform float light_border_3 : hint_range(0.0, 1.0) = 0.22;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.15) = 0.06;

group_uniforms Stripes_And_Vortex;
uniform float stripe_freq : hint_range(4.0, 20.0) = 24.0;
uniform float band_turbulence : hint_range(0.0, 0.5) = 0.18;
uniform float vortex_lat : hint_range(0.22, 0.78) = 0.56;
uniform vec2 vortex_radius = vec2(0.1, 0.05);
uniform float vortex_arms : hint_range(2.0, 24.0, 1.0) = 2.0;
uniform float vortex_swirl : hint_range(2.0, 24.0) = 13.5;
uniform float vortex_spin_speed : hint_range(-2.0, 2.0, 0.05) = 0.035;
uniform int octaves : hint_range(1, 5) = 4;

group_uniforms Palette_Preset;
// 0 = Custom / Default (Punchy Pink-Magenta-Purple)
// 1 = Punchy Green-Yellow-Teal
// 2 = Electric Cyan-Indigo-Violet
uniform int palette_preset : hint_range(0, 2) = 0;

group_uniforms Palette_Custom_Body;
uniform vec4 col_0 : source_color = vec4(1.000, 0.690, 0.859, 1.0); // #ffb0db bright pastel pink highlight
uniform vec4 col_1 : source_color = vec4(0.957, 0.369, 0.659, 1.0); // #f45ea8 punchy hot pink
uniform vec4 col_2 : source_color = vec4(0.690, 0.220, 0.635, 1.0); // #b038a2 rich orchid purple
uniform vec4 col_3 : source_color = vec4(0.361, 0.133, 0.471, 1.0); // #5c2278 deep royal purple
uniform vec4 col_4 : source_color = vec4(0.145, 0.059, 0.251, 1.0); // #250f40 dark violet shadow

group_uniforms Palette_Custom_Outline;
uniform vec4 outline_light : source_color = vec4(1.000, 0.745, 0.890, 1.0); // #ffbee3
uniform vec4 outline_mid : source_color = vec4(0.745, 0.251, 0.635, 1.0);   // #be40a2
uniform vec4 outline_dark : source_color = vec4(0.114, 0.047, 0.200, 1.0);  // #1d0c33
uniform float outline_light_border : hint_range(0.0, 1.0) = 0.64;
uniform float outline_shadow_border : hint_range(0.0, 1.0) = 0.30;

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.61, seed * 2.29), vec2(127.1, 311.7))) * 43758.5453123);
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
		p = rot * p * 2.02 + vec2(14.3, 27.9);
		amp *= 0.5;
	}
	return val;
}

float noise1d(float x) {
	float i = floor(x);
	float f = fract(x);
	float u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(rand(vec2(i, 3.7)), rand(vec2(i + 1.0, 3.7)), u);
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
	out vec4 c0, out vec4 c1, out vec4 c2, out vec4 c3, out vec4 c4,
	out vec4 o0, out vec4 o1, out vec4 o2
) {
	if (palette_preset == 1) {
		// Punchy Green-Yellow-Teal
		c0 = vec4(0.941, 0.980, 0.451, 1.0); // #f0fa73
		c1 = vec4(0.514, 0.871, 0.353, 1.0); // #83de5a
		c2 = vec4(0.165, 0.659, 0.451, 1.0); // #2aa873
		c3 = vec4(0.106, 0.369, 0.380, 1.0); // #1b5e61
		c4 = vec4(0.055, 0.145, 0.212, 1.0); // #0e2536
		o0 = vec4(0.969, 0.992, 0.588, 1.0); // #f7fd96
		o1 = vec4(0.247, 0.722, 0.463, 1.0); // #3fb876
		o2 = vec4(0.043, 0.118, 0.180, 1.0); // #0b1e2e
	} else if (palette_preset == 2) {
		// Electric Cyan-Indigo-Violet
		c0 = vec4(0.635, 0.961, 1.000, 1.0); // #a2f5ff
		c1 = vec4(0.251, 0.729, 1.000, 1.0); // #40baff
		c2 = vec4(0.353, 0.396, 0.910, 1.0); // #5a65e8
		c3 = vec4(0.220, 0.165, 0.569, 1.0); // #382a91
		c4 = vec4(0.086, 0.067, 0.259, 1.0); // #161142
		o0 = vec4(0.753, 0.976, 1.000, 1.0); // #c0f9ff
		o1 = vec4(0.329, 0.514, 0.941, 1.0); // #5483f0
		o2 = vec4(0.071, 0.055, 0.220, 1.0); // #120e38
	} else {
		c0 = col_0; c1 = col_1; c2 = col_2; c3 = col_3; c4 = col_4;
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

	vec4 c0, c1, c2, c3, c4, o0, o1, o2;
	get_palette(c0, c1, c2, c3, c4, o0, o1, o2);

	vec2 raw_light = light_origin - vec2(0.5);
	vec2 light_2d = (length(raw_light) > 0.0001) ? normalize(raw_light) : vec2(-0.7071, -0.7071);
	vec3 light_dir = normalize(vec3(light_2d, light_elevation));

	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;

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
		vec2 p = (uv - 0.5) / inner_r;
		float z = sqrt(max(0.0, 1.0 - dot(p, p)));
		vec3 normal = normalize(vec3(p, z));
		float ndotl = clamp(dot(normal, light_dir), 0.0, 1.0);

		vec2 uv_s = spherify_inner(rotate_uv(uv, rotation), inner_r);
		float scroll = TIME * roll_speed;

		// Seamless slow-panning longitude for the storm center
		float lon = fract(uv_s.x + scroll + fract(seed * 0.37));
		vec2 d_vortex = vec2(lon - 0.5, uv_s.y - vortex_lat);
		if (d_vortex.x > 0.5) d_vortex.x -= 1.0;
		if (d_vortex.x < -0.5) d_vortex.x += 1.0;

		// Elliptical storm coordinates
		vec2 vn = d_vortex / max(vortex_radius, vec2(0.02));
		float vr = length(vn);

		// 1. Smooth C2 streamline deflection (zero sign() discontinuity or centerline seam)
		float smooth_y_dir = d_vortex.y / sqrt(d_vortex.y * d_vortex.y + 0.004);
		float deflect_env = smoothstep(2.4, 0.6, vr) * smoothstep(0.0, 0.75, vr);
		float y_deflect = smooth_y_dir * deflect_env * vortex_radius.y * 0.65;

		// 2. Wider rotation arc: smooth compactly supported twist (zero wrap seam at back of sphere)
		float swirl_falloff = smoothstep(1.85, 0.0, vr);
		float twist = swirl_falloff * swirl_falloff * vortex_swirl;
		float ct = cos(twist);
		float st = sin(twist);
		vec2 vn_rot = mat2(vec2(ct, -st), vec2(st, ct)) * vn;

		vec2 flow_uv = vec2(uv_s.x + scroll, uv_s.y + y_deflect) + (vn_rot - vn) * vortex_radius * 0.90;

		// 3. Turbulent gas stripes
		float turb = fbm(flow_uv * vec2(4.5, 11.0));
		float y_stripe = flow_uv.y * stripe_freq + (turb - 0.5) * band_turbulence * 4.8;
		float band_a = noise1d(y_stripe);
		float band_b = sin(y_stripe * 3.1415926) * 0.5 + 0.5;
		float stripe_val = mix(band_a, band_b, 0.45);

		// 4. Dense multi-arm sweeping spiral vortex organically feathered by turbulence
		float ang = atan(vn.y, vn.x);
		float arms = max(round(vortex_arms), 2.0);
		float radial_arc = pow(max(vr, 0.001), 0.85) * (vortex_swirl * 1.65);
		float spiral_phase = radial_arc - ang * arms - TIME * vortex_spin_speed + (turb - 0.5) * 2.4;
		// Crisp arm crests so high arm counts stay legible at pixel-art resolutions
		float spiral = smoothstep(-0.65, 0.65, sin(spiral_phase));

		// Feathered organic mask so arms dissolve naturally into the deflected stripes
		float organic_vr = vr + (turb - 0.5) * 0.30;
		float eye_mask = smoothstep(1.42, 0.20, organic_vr);
		float center_calm = smoothstep(0.10, 0.34, vr);
		float spiral_pattern = mix(0.88, spiral, center_calm);

		float vortex_val = mix(stripe_val, spiral_pattern, eye_mask * 0.88);

		// Unified stepped palette shading with Bayer dithering
		float shade = ndotl * 0.72 + vortex_val * 0.44 + dith;

		vec4 final_col = c4;
		if (shade > light_border_1 + 0.14) {
			final_col = c0;
		} else if (shade > light_border_1 - 0.05) {
			final_col = c1;
		} else if (shade > light_border_2) {
			final_col = c2;
		} else if (shade > light_border_3) {
			final_col = c3;
		}

		COLOR = final_col;
	}
}