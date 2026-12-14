shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Single-Layer Gas Giant with Inward-Curling Kelvin-Helmholtz Fluid Billows
// 5-7 alternating atmospheric zones & belts whose borders break into 2D
// rotational Kelvin-Helmholtz eddies—leaning with the jet shear and swirling
// wave tips inward so neighboring bands visibly churn into one another—plus
// a cohesive multi-arm Great Vortex & Power of Ten shaded outline.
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

group_uniforms Stripes_And_KH_Borders;
uniform float stripe_freq : hint_range(4.0, 10.0, 0.5) = 6.0;          // 5-7 alternating bands
uniform float border_thickness : hint_range(0.05, 0.35) = 0.20;        // Turbulent shear mixing width
uniform float kh_amplitude : hint_range(0.0, 0.45) = 0.28;             // Eddy size & wave crest height
uniform float kh_wave_freq : hint_range(1.5, 10.0) = 6.6;              // KH billows around each border
uniform float kh_rollup : hint_range(0.0, 6.0) = 4.25;                 // Inward spiral curl angle (radians)
uniform float jet_shear_speed : hint_range(0.0, 4.0) = 1.4;            // Counter-flowing jet drift

group_uniforms Vortex;
uniform float vortex_lat : hint_range(0.22, 0.78) = 0.56;
uniform vec2 vortex_radius = vec2(0.125, 0.068);
uniform float vortex_arms : hint_range(2.0, 24.0, 1.0) = 2.5;
uniform float vortex_swirl : hint_range(2.0, 24.0) = 20.5;
uniform float vortex_spin_speed : hint_range(-2.0, 2.0, 0.05) = 0.2;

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

float fbm2(vec2 p) {
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	float v = value_noise(p) * 0.65;
	p = rot * p * 2.05 + vec2(9.7, 19.3);
	v += value_noise(p) * 0.35;
	return v;
}

vec2 rot2(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, -s), vec2(s, c)) * v;
}

// Alternating bright zones & dark belts so every churning border has high contrast
float band_tone(float idx) {
	float parity = mod(idx, 2.0);
	float jitter = rand(vec2(idx, 19.3));
	return (parity < 0.5) ? mix(0.74, 0.98, jitter) : mix(0.12, 0.36, jitter);
}

vec2 rotate_uv(vec2 coord, float angle) {
	return rot2(coord - 0.5, angle) + 0.5;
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
		c0 = vec4(0.941, 0.980, 0.451, 1.0); // #f0fa73
		c1 = vec4(0.514, 0.871, 0.353, 1.0); // #83de5a
		c2 = vec4(0.165, 0.659, 0.451, 1.0); // #2aa873
		c3 = vec4(0.106, 0.369, 0.380, 1.0); // #1b5e61
		c4 = vec4(0.055, 0.145, 0.212, 1.0); // #0e2536
		o0 = vec4(0.969, 0.992, 0.588, 1.0); // #f7fd96
		o1 = vec4(0.247, 0.722, 0.463, 1.0); // #3fb876
		o2 = vec4(0.043, 0.118, 0.180, 1.0); // #0b1e2e
	} else if (palette_preset == 2) {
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

		// Seamless slow-panning longitude for the Great Vortex center
		float lon = fract(uv_s.x + scroll + fract(seed * 0.37));
		vec2 d_vortex = vec2(lon - 0.5, uv_s.y - vortex_lat);
		if (d_vortex.x > 0.5) d_vortex.x -= 1.0;
		if (d_vortex.x < -0.5) d_vortex.x += 1.0;

		vec2 vn = d_vortex / max(vortex_radius, vec2(0.02));
		float vr = length(vn);

		// 1. Smooth C2 streamline deflection around the Great Vortex
		float smooth_y_dir = d_vortex.y / sqrt(d_vortex.y * d_vortex.y + 0.004);
		float deflect_env = smoothstep(2.4, 0.75, vr) * smoothstep(0.0, 0.85, vr);
		float y_deflect = smooth_y_dir * deflect_env * vortex_radius.y * 0.60;

		// Strong inward swirl pulls surrounding bands directly into the storm eye
		float swirl_w = smoothstep(1.90, 0.0, vr);
		float twist = pow(swirl_w, 1.65) * (vortex_swirl * 0.45) - TIME * vortex_spin_speed * swirl_w;
		vec2 vn_rot = rot2(vn, twist);

		vec2 flow_uv = vec2(uv_s.x + scroll, uv_s.y + y_deflect) + (vn_rot - vn) * vortex_radius * 0.92;

		// 2. True 2D Inward-Curling Kelvin-Helmholtz Vortex Street along Band Borders
		float band_coord = flow_uv.y * stripe_freq;
		float border_idx = floor(band_coord + 0.5);
		float y_rel = band_coord - border_idx; // 0.0 on band border, +-0.5 at calm band centers

		// Alternating counter-flowing jet direction per band interface
		float shear_sign = (mod(border_idx, 2.0) < 0.5) ? 1.0 : -1.0;
		float border_phase = rand(vec2(border_idx, 11.7)) * 6.0;
		float border_k = kh_wave_freq * (0.86 + 0.28 * rand(vec2(border_idx, 23.1)));
		float x_shear = flow_uv.x + scroll * jet_shear_speed * shear_sign * 0.50;

		float u_x = x_shear * border_k + border_phase;
		float eddy_base_cell = floor(u_x);

		// Suppress KH border waves smoothly inside the Great Vortex eye so the storm stays clean
		float vortex_calm = smoothstep(0.55, 1.35, vr);
		// Border mask drops identically to 0 before |y_rel| = 0.5 (zero seam between bands)
		float border_env = smoothstep(0.49, 0.14, abs(y_rel)) * vortex_calm;

		// Gentle long-wavelength undulation before local billow curl
		float macro_wave = fbm2(vec2(x_shear * 2.6, border_idx * 3.7));
		vec2 p_kh = vec2(u_x, y_rel);

		// Apply 2D leaning rotational swirls at each periodic KH billow crest/trough
		// Pulling the interface through a localized 2D vortex curls wave tips inward into spirals
		vec2 total_curl_delta = vec2(0.0);
		float eddy_churn = 0.0;
		float base_rad = clamp(0.24 + kh_amplitude * 0.52, 0.16, 0.44);

		for (int i = -1; i <= 1; i++) {
			float cid = eddy_base_cell + float(i);
			float r1 = rand(vec2(cid, border_idx * 3.1 + 1.7));
			float r2 = rand(vec2(cid, border_idx * 5.7 + 4.3));
			float r3 = rand(vec2(cid, border_idx * 7.3 + 2.9));
			float r4 = rand(vec2(cid, border_idx * 11.1 + 8.1));

			// Organic spacing & gentle vertical stagger along the shear interface
			float cx = cid + 0.5 + (r1 - 0.5) * 0.30;
			float cy = (r2 - 0.5) * 0.10;
			float e_rad = base_rad * mix(0.82, 1.12, r3);
			float e_curl = kh_rollup * mix(0.75, 1.28, r4) * (0.72 + 0.52 * macro_wave);

			vec2 d_raw = vec2(p_kh.x - cx, p_kh.y - cy);
			// Shear-lean transforms circular eddies into breaking waves leaning into the jet flow
			float lean = 0.52 * shear_sign;
			vec2 d_iso = vec2((d_raw.x + d_raw.y * lean) * 0.78, d_raw.y);
			float r = length(d_iso) / max(e_rad, 0.05);

			if (r < 1.0) {
				// C1-smooth falloff peaking at center so wave tips spiral tightly inward
				float w = 1.0 - r;
				float ang = shear_sign * e_curl * pow(w, 1.55) * vortex_calm;
				vec2 d_rot = rot2(d_iso, ang);
				vec2 d_back = vec2(d_rot.x / 0.78 - d_rot.y * lean, d_rot.y);

				total_curl_delta += (d_back - d_raw);
				eddy_churn = max(eddy_churn, smoothstep(1.0, 0.18, r) * vortex_calm);
			}
		}

		// Apply 2D inward-curling eddy displacement + secondary fluid turbulence in the mixing zone
		vec2 p_swirled = p_kh + total_curl_delta * border_env;
		float fine_turb = (fbm2(vec2(p_swirled.x * 1.45, p_swirled.y * 2.8 + border_idx * 5.3)) - 0.5)
			* (border_thickness * 0.72) * (0.45 + 0.85 * eddy_churn) * border_env;
		float wave_lift = sin(p_swirled.x * 6.283185) * (kh_amplitude * 0.22) * border_env;

		float y_warped = border_idx + p_swirled.y + wave_lift + fine_turb;

		// 3. Evaluate churned fluid bands + silky internal zonal currents
		float b_idx = floor(y_warped);
		float b_frac = fract(y_warped);

		float tone_curr = band_tone(b_idx);
		float tone_prev = band_tone(b_idx - 1.0);
		float tone_next = band_tone(b_idx + 1.0);

		// Crisp fluid boundary with subtle edge mixing so interlocked spirals stay razor-clear
		float stripe_val = tone_curr;
		stripe_val = mix(mix(tone_prev, tone_curr, 0.5), stripe_val, smoothstep(0.0, 0.08, b_frac));
		stripe_val = mix(stripe_val, mix(tone_curr, tone_next, 0.5), smoothstep(0.92, 1.0, b_frac));

		// Subtle elongated fluid streaks inside each band that get dragged into the KH curls
		float inner_streaks = fbm2(vec2(p_swirled.x * 0.65, y_warped * 3.4 + seed * 0.3));
		stripe_val = clamp(stripe_val + (inner_streaks - 0.5) * 0.16, 0.05, 0.98);

		// 4. Cohesive Great Vortex: reinforces the swirled fluid bands with crisp eyewall arms
		float ang = atan(vn.y, vn.x);
		float arms = max(round(vortex_arms), 2.0);
		float radial_arc = pow(max(vr, 0.001), 0.78) * (vortex_swirl * 1.15);
		float spiral_n = fbm2(vn_rot * 2.4 + vec2(3.1, 7.7));
		float spiral_arms = 0.5 + 0.5 * sin(radial_arc - ang * arms - TIME * vortex_spin_speed * 2.0 + (spiral_n - 0.5) * 2.2);

		float eyewall_mask = smoothstep(1.25, 0.25, vr) * smoothstep(0.08, 0.34, vr);
		float eye_core = smoothstep(0.32, 0.06, vr);
		// Blend spiral eyewall smoothly into the already-swirled atmospheric bands
		float vortex_val = mix(stripe_val, mix(0.20, 0.92, spiral_arms), eyewall_mask * 0.52);
		vortex_val = mix(vortex_val, 0.90, eye_core * 0.72);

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