shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Planet V2 - Single-Layer 2.5D/3D Mega-Vortex Gas Giant Shader
// Builds directly on planet_gas_giant.gdshader (keeping the exact 3D billowing
// circleNoise + FBM cloud textures, swirling gradients, cast shadows & 4 presets):
//   - Giant oval 3D surface vortex rotating naturally around the Y-axis
//   - Physically bends & deflects surrounding zonal cloud bands around its rim
//   - Pulls billowing cloud textures spirally into raised 3D eyewall arms
//   - Carves a recessed swirling storm eye with live internal rotation (zero windup)
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 240.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.25;
uniform float seed : hint_range(1.0, 100.0) = 7.4;
uniform float outline_width_px : hint_range(1.0, 14.0, 0.5) = 4.0;
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.025;
uniform float billow_drift_speed : hint_range(-0.3, 0.3, 0.005) = 0.014;

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.64;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.32;
uniform float light_border_3 : hint_range(-0.5, 1.0) = 0.04;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.15) = 0.05;
uniform float dither_noise_strength : hint_range(0.0, 0.30, 0.01) = 0.10;

group_uniforms Hero_Surface_Vortex;
uniform float vortex_latitude : hint_range(-1.05, 1.05, 0.02) = -0.18;    // North/South position on sphere (rad)
uniform float vortex_longitude : hint_range(-3.1415, 3.1415, 0.05) = -0.10; // Starting front-facing offset at TIME=0
uniform float vortex_radius : hint_range(0.16, 0.52, 0.01) = 0.34;        // North/South radius of the giant storm (rad)
uniform float vortex_aspect : hint_range(1.0, 1.8, 0.02) = 1.34;          // >1.0 = Jupiter-like oval; 1.0 = circular
uniform float vortex_band_bend : hint_range(0.0, 1.0, 0.02) = 0.85;       // How strongly surrounding clouds bow around it
uniform float vortex_swirl_twist : hint_range(0.0, 4.5, 0.05) = 4.5;     // Spiral warp pulling clouds into the rim
uniform float vortex_arms : hint_range(2.0, 5.0, 1.0) = 2;              // Coiling billowing cloud arms inside storm
uniform float vortex_spiral_tightness : hint_range(1.5, 7.0, 0.1) = 6.2;  // Tightness of the inner cloud coils
uniform float vortex_spin_speed : hint_range(-2.0, 2.0, 0.02) = 0.45;     // Live internal vortex churn (sign = direction)
uniform float vortex_eye_size : hint_range(0.08, 0.42, 0.01) = 0.24;      // Size of dark recessed eye in vortex center
uniform float vortex_wall_lift : hint_range(0.0, 0.45, 0.02) = 0.32;      // Extra 3D cloud-wall prominence around rim

group_uniforms Gas_Bands_3D;
uniform float size : hint_range(2.0, 14.0, 0.2) = 5.4;
uniform float stretch : hint_range(1.0, 3.5, 0.05) = 1.75;
uniform float band_strength : hint_range(0.0, 0.6, 0.02) = 0.28;
uniform float billow_strength : hint_range(0.0, 1.5, 0.05) = 0.80;
uniform float cloud_cover : hint_range(0.25, 0.75, 0.01) = 0.48;
uniform float cloud_relief : hint_range(0.0, 1.4, 0.02) = 0.86;
uniform float cloud_shadow_strength : hint_range(0.0, 0.5, 0.02) = 0.26;
uniform int octaves : hint_range(1, 5) = 4;

group_uniforms Background_Turbulence;
uniform float small_vortex_twist : hint_range(0.0, 3.5, 0.05) = 1.35;     // Secondary smaller eddies away from hero storm
uniform float small_vortex_size : hint_range(0.5, 1.5, 0.05) = 0.90;
uniform float jet_shear_strength : hint_range(0.0, 0.8, 0.02) = 0.30;
uniform float swirl_turbulence : hint_range(0.0, 1.8, 0.05) = 0.90;
uniform float swirl_gradient_contrast : hint_range(0.0, 0.7, 0.02) = 0.38;
uniform float swirl_anim_speed : hint_range(0.0, 0.6, 0.01) = 0.12;

group_uniforms Palette_Preset;
// 0 = Custom / Default (Punchy Pink-Purple)
// 1 = Punchy Green-Yellow
// 2 = Electric Cyan-Violet
// 3 = Warm Coral-Magenta
uniform int palette_preset : hint_range(0, 3) = 0;

group_uniforms Palette_Custom_Bands;
uniform vec4 band_col_0 : source_color = vec4(1.000, 0.580, 0.788, 1.0); // #ff94c9 sunlit bright pink cloud tops
uniform vec4 band_col_1 : source_color = vec4(0.886, 0.302, 0.580, 1.0); // #e24d94 punchy magenta cloud band
uniform vec4 band_col_2 : source_color = vec4(0.549, 0.208, 0.584, 1.0); // #8c3595 shaded purple cloud flank
uniform vec4 band_col_3 : source_color = vec4(0.275, 0.110, 0.392, 1.0); // #461c64 deep night violet cloud

group_uniforms Palette_Custom_Under;
uniform vec4 base_col_0 : source_color = vec4(0.376, 0.153, 0.451, 1.0); // #602773
uniform vec4 base_col_1 : source_color = vec4(0.239, 0.094, 0.329, 1.0); // #3d1854
uniform vec4 base_col_2 : source_color = vec4(0.118, 0.051, 0.196, 1.0); // #1e0d32

group_uniforms Palette_Custom_Outline;
uniform vec4 outline_light : source_color = vec4(1.000, 0.678, 0.847, 1.0); // #ffadd8
uniform vec4 outline_mid : source_color = vec4(0.659, 0.235, 0.592, 1.0);   // #a83c97
uniform vec4 outline_dark : source_color = vec4(0.106, 0.043, 0.180, 1.0);  // #1b0b2e
uniform float outline_light_border : hint_range(0.0, 1.0) = 0.64;
uniform float outline_shadow_border : hint_range(0.0, 1.0) = 0.30;

const mat3 OCT_ROT = mat3(
	vec3(0.80, 0.48, 0.36),
	vec3(-0.60, 0.64, 0.48),
	vec3(0.00, -0.60, 0.80)
);

vec2 rot2(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, -s), vec2(s, c)) * v;
}

vec3 rotate_y(vec3 v, float a) {
	float s = sin(a);
	float c = cos(a);
	return vec3(v.x * c + v.z * s, v.y, -v.x * s + v.z * c);
}

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

vec3 hash33(vec3 p3) {
	p3 = fract(p3 * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yxz + 33.33);
	return fract((p3.xxy + p3.yxx) * p3.zyx);
}

float noise3d(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);

	float n000 = hash13(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash13(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash13(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash13(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash13(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash13(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash13(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash13(i + vec3(1.0, 1.0, 1.0));

	float nx00 = mix(n000, n100, u.x);
	float nx10 = mix(n010, n110, u.x);
	float nx01 = mix(n001, n101, u.x);
	float nx11 = mix(n011, n111, u.x);

	return mix(mix(nx00, nx10, u.y), mix(nx01, nx11, u.y), u.z);
}

float fbm3d(vec3 p, int octs) {
	float val = 0.0;
	float amp = 0.55;
	for (int i = 0; i < 5; i++) {
		if (i >= octs) break;
		val += noise3d(p) * amp;
		p = OCT_ROT * p * 2.02 + vec3(11.3, 19.7, 7.1);
		amp *= 0.45;
	}
	return val;
}

// Seam-free 3D analogue of PixelPlanets circleNoise
float circle_noise3d(vec3 p) {
	float row_y = floor(p.y);
	p.x += row_y * 0.31;
	p.z += row_y * 0.19;
	vec3 cid = floor(p);
	vec3 f = fract(p);
	vec3 h = hash33(cid);
	vec3 center = vec3(0.32) + 0.36 * h;
	float r = mix(0.22, 0.315, h.y);
	return 1.0 - smoothstep(0.0, r, length(f - center));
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

// Secondary smaller cyclonic eddies across the globe (suppressed inside hero vortex footprint)
vec3 apply_small_vortices(vec3 pos, float t_swirl, float allow_mask, out float out_spiral_streak) {
	vec3 p_out = pos;
	out_spiral_streak = 0.0;

	if (small_vortex_twist <= 0.005 || allow_mask <= 0.01) {
		return p_out;
	}

	for (int k = 0; k < 6; k++) {
		float fk = float(k);
		float h1 = hash11(fk * 17.3 + seed * 3.1);
		float h2 = hash11(fk * 29.7 + seed * 5.7);
		float h3 = hash11(fk * 43.1 + seed * 8.3);

		float y_c = mix(-0.72, 0.72, (fk + 0.25 + 0.50 * h1) / 6.0);
		float r_xz = sqrt(max(0.0, 1.0 - y_c * y_c));
		float lon_c = (fk * 2.39996 + h2 * 1.65 + seed * 1.13);
		vec3 c_dir = vec3(cos(lon_c) * r_xz, y_c, sin(lon_c) * r_xz);

		float rad = mix(0.22, 0.38, h3) * small_vortex_size;
		float d = length(p_out - c_dir);
		if (d >= rad) {
			continue;
		}

		float t_v = 1.0 - d / rad;
		float falloff = t_v * t_v * (3.0 - 2.0 * t_v) * allow_mask;
		float spin_sign = (mod(fk, 2.0) < 0.5) ? 1.0 : -1.0;

		float tw = spin_sign * small_vortex_twist * falloff * (1.0 + 0.12 * sin(t_swirl * 1.1 + fk * 1.9));
		float ct = cos(tw);
		float st = sin(tw);
		p_out = p_out * ct + cross(c_dir, p_out) * st + c_dir * (dot(c_dir, p_out) * (1.0 - ct));

		vec3 up_c = (abs(c_dir.y) < 0.9) ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
		vec3 e1 = normalize(cross(up_c, c_dir));
		vec3 e2 = cross(c_dir, e1);
		vec2 loc_xy = vec2(dot(p_out, e1), dot(p_out, e2));
		float ang = atan(loc_xy.y, (abs(loc_xy.x) + abs(loc_xy.y) > 0.0001) ? loc_xy.x : 0.0001);

		float d_norm = d / rad;
		float arm_wave = sin(2.0 * ang - spin_sign * d_norm * 9.0 + t_swirl * 1.5 + fk * 2.3);
		float eye_clean = smoothstep(0.05, 0.25, d_norm) * smoothstep(1.0, 0.25, d_norm);
		out_spiral_streak += arm_wave * eye_clean * 0.38 * allow_mask;
	}

	return normalize(p_out);
}

// Evaluates vec2(cloud_height, turbulent_swirl_gradient) on the 3D unit sphere,
// including streamline band bending & coiling cloud arms around the giant hero vortex.
vec2 eval_gas_surface(
	vec3 pos,
	vec3 v_center,
	vec3 e_east,
	vec3 e_north,
	float drift_ang,
	float t_swirl,
	float t_vortex,
	vec3 s_off
) {
	// 1. Giant Hero Surface Vortex: geodesic oval coordinates + streamline bowing + spiral twist
	vec3 pos_hero = pos;
	float r_ell = 10.0;
	vec2 q_ell = vec2(0.0);
	float spin_dir = (vortex_spin_speed >= 0.0) ? 1.0 : -1.0;

	float cos_d = dot(pos, v_center);
	if (cos_d > -0.15) {
		float ang_d = acos(clamp(cos_d, -1.0, 1.0));
		vec2 proj_xy = vec2(dot(pos, e_east), dot(pos, e_north));
		float proj_len = length(proj_xy);
		vec2 geo_xy = (proj_len > 0.0001) ? (proj_xy / proj_len) * ang_d : vec2(0.0);

		float b_ax = max(vortex_radius, 0.08);
		float a_ax = b_ax * max(vortex_aspect, 1.0);
		q_ell = vec2(geo_xy.x / a_ax, geo_xy.y / b_ax);
		r_ell = length(q_ell);

		if (r_ell < 2.85) {
			// A. Monotonic streamline deflection: bows surrounding cloud bands cleanly north & south around the oval
			float bow_prof = exp(-pow(max(r_ell - 0.85, 0.0) / 0.88, 2.0)) * smoothstep(2.85, 1.85, r_ell);
			float bow_k = clamp(vortex_band_bend * 0.60, 0.0, 0.62);
			vec2 q_bow = vec2(
				q_ell.x * (1.0 + bow_k * 0.16 * bow_prof),
				q_ell.y * (1.0 - bow_k * bow_prof)
			);

			// B. Bounded elliptical swirl pulls approaching clouds spirally around the vortex perimeter (zero windup)
			float swirl_env = exp(-pow(r_ell / 1.06, 2.15)) * smoothstep(2.35, 1.35, r_ell);
			float theta_sw = spin_dir * vortex_swirl_twist * swirl_env * (1.0 + 0.06 * sin(t_swirl * 1.25));
			vec2 q_swirl = rot2(q_bow, theta_sw);

			vec2 geo_warped = vec2(q_swirl.x * a_ax, q_swirl.y * b_ax);
			float gw_len = length(geo_warped);
			if (gw_len > 0.0001) {
				vec2 gw_dir = geo_warped / gw_len;
				pos_hero = normalize(
					v_center * cos(gw_len)
					+ (e_east * gw_dir.x + e_north * gw_dir.y) * sin(gw_len)
				);
			} else {
				pos_hero = v_center;
			}
		}
	}

	// 2. Secondary smaller eddies across the rest of the globe (faded out inside hero storm)
	float allow_small = smoothstep(0.95, 1.55, r_ell);
	float small_streak;
	vec3 pos_v = apply_small_vortices(pos_hero, t_swirl, allow_small, small_streak);

	// 3. Kelvin-Helmholtz alternating east/west jet-stream shear
	float band_freq = size * stretch * 1.15;
	float jet_wave = sin(pos_v.y * band_freq + seed * 1.7);
	vec3 pos_jet = rotate_y(pos_v, jet_wave * jet_shear_strength);
	vec3 pos_billow = rotate_y(pos_jet, drift_ang);

	vec3 sp_jet = vec3(pos_jet.x, pos_jet.y * stretch, pos_jet.z);
	vec3 sp_billow = vec3(pos_billow.x, pos_billow.y * stretch, pos_billow.z);

	// 4. 2-stage curled FBM domain warp for fluid turbulence
	vec3 w_p = sp_jet * (size * 0.48) + s_off;
	float w1 = fbm3d(w_p + vec3(t_swirl * 0.22, -t_swirl * 0.14, 0.0), 2);
	float w2 = fbm3d(w_p + vec3(7.3, 13.1, 4.9) + vec3(-t_swirl * 0.18, 0.0, t_swirl * 0.16), 2);
	vec3 curl_warp = vec3(w1 - 0.5, (w2 - 0.5) * 0.65, (w1 - w2) * 0.72) * swirl_turbulence;

	// 5. Same 7-iteration 3D circular billows (warped seamlessly around the giant vortex!)
	float c_noise = 0.0;
	vec3 b_base = sp_billow * (size * 0.44) + curl_warp * 0.35 + s_off * 0.45;
	for (int i = 0; i < 7; i++) {
		float fi = float(i);
		c_noise += circle_noise3d(b_base + vec3(fi * 3.71 + 4.0, fi * 2.13 + 7.0, fi * 4.29 + 2.0));
	}
	float billow_warp = c_noise * 0.44 * billow_strength;

	// 6. Base turbulent cloud deck + swirling internal color gradient
	vec3 fbm_p = sp_jet * (size * 0.74) + curl_warp * 1.10 + vec3(billow_warp, -billow_warp * 0.55, billow_warp * 0.75) + s_off;
	float f_cloud = fbm3d(fbm_p, octaves);

	float band_wave = 0.5 + 0.5 * sin(pos_v.y * band_freq + (f_cloud - 0.5) * 3.4 + curl_warp.y * 2.4 + seed * 1.7);
	float fine_ribbon = 0.5 + 0.5 * sin(pos_v.y * (band_freq * 2.15) - (f_cloud - 0.5) * 4.8 + curl_warp.x * 3.2 + seed * 3.1);

	float puff_lift = clamp(c_noise * 0.16 * billow_strength, 0.0, 0.24);
	float cloud_h = mix(f_cloud, band_wave, band_strength) + puff_lift * 0.42;
	float swirl_grad = clamp(
		band_wave * 0.40 + f_cloud * 0.38 + fine_ribbon * 0.22 + small_streak * 0.34,
		0.0, 1.0
	);

	// 7. Coiling Hero Vortex Structure (active spinning billowing cloud arms + recessed dark eye)
	if (r_ell < 1.38) {
		float arms_int = max(round(vortex_arms), 2.0);
		float v_ang = atan(q_ell.y, (abs(q_ell.x) + abs(q_ell.y) > 0.0001) ? q_ell.x : 0.0001);

		// Rigidly rotating billowing cloud detail inside the storm (zero windup, matches planet texture)
		vec2 q_spin = rot2(q_ell, -spin_dir * t_vortex * 0.55);
		vec3 v_tex_p = vec3(q_spin * 2.6, r_ell * 2.0) + s_off * 0.7;
		float v_fbm = fbm3d(v_tex_p, 3);
		float v_puff = circle_noise3d(v_tex_p * 1.25 + vec3(2.3, 5.1, 1.7))
			+ circle_noise3d(v_tex_p * 1.65 + vec3(7.4, 1.9, 6.2)) * 0.75;

		// Seam-free logarithmic spiral cloud arms coiling smoothly into the eye
		float log_r = log(max(r_ell, 0.06));
		float arm_phase = arms_int * v_ang
			- spin_dir * (vortex_spiral_tightness * log_r + t_vortex * 1.45)
			+ (v_fbm - 0.5) * 2.75
			+ v_puff * 0.72 * billow_strength;

		float spiral_arm = 0.5 + 0.5 * cos(arm_phase);
		float spiral_fine = 0.5 + 0.5 * cos(arm_phase * 2.0 + 0.85);
		// Billowy arm crest + carved swirling dark troughs between arms
		float arm_cloud = pow(spiral_arm, 0.90) * 0.68 + v_fbm * 0.28 + v_puff * 0.14 * billow_strength;

		// Blend seamlessly from deflected outer clouds -> raised spiraling eyewall -> dark recessed eye
		float storm_blend = smoothstep(1.24, 0.72, r_ell);
		float eye_open = smoothstep(vortex_eye_size * 0.65, vortex_eye_size * 1.35, r_ell);
		float wall_ring = smoothstep(vortex_eye_size * 0.75, vortex_eye_size * 1.40, r_ell)
			* smoothstep(1.20, 0.74, r_ell);

		// Slight collar buildup right where exterior bands wrap around the storm rim
		float rim_collar = exp(-pow((r_ell - 1.00) / 0.22, 2.0)) * (vortex_wall_lift * 0.45);

		float storm_h = (arm_cloud + wall_ring * vortex_wall_lift) * eye_open;
		// Deep dark eye drops strictly below cloud_cover so raised eyewall casts a 3D shadow inside it
		float eye_pit = (1.0 - eye_open) * (cloud_cover * 0.48 + spiral_fine * 0.12);
		float hero_cloud_h = mix(eye_pit, storm_h, eye_open);

		cloud_h = mix(cloud_h + rim_collar, hero_cloud_h, storm_blend);

		// Swirling internal gradient bands follow the giant spiral arms & dark eye vortex
		float hero_grad = clamp(
			spiral_arm * 0.52 + spiral_fine * 0.24 + v_fbm * 0.28 + wall_ring * 0.12 - (1.0 - eye_open) * 0.30,
			0.0, 1.0
		);
		swirl_grad = mix(swirl_grad, hero_grad, storm_blend * 0.90);
	}

	return vec2(cloud_h, swirl_grad);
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
	vec3 light_dir = normalize(vec3(light_2d, light_elevation));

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
		// ---- True 3D Y-Axis Mega-Vortex Gas Giant Sphere ----
		vec2 p = (uv - 0.5) / inner_r;
		float z = sqrt(max(0.0, 1.0 - dot(p, p)));
		vec3 screen_normal = normalize(vec3(p, z));

		float spin = TIME * roll_speed;
		float drift_ang = TIME * billow_drift_speed;
		float t_swirl = TIME * swirl_anim_speed;
		float t_vortex = TIME * abs(vortex_spin_speed);

		vec3 tilted_pos = vec3(rot2(screen_normal.xy, rotation), screen_normal.z);
		vec3 pos = rotate_y(tilted_pos, spin);

		vec3 tilted_light = vec3(rot2(light_dir.xy, rotation), light_dir.z);
		vec3 local_light = rotate_y(tilted_light, spin);

		// Precompute exact orthonormal 3D tangent basis for the hero surface vortex
		float cos_lat = cos(vortex_latitude);
		vec3 v_center = normalize(vec3(
			sin(vortex_longitude) * cos_lat,
			sin(vortex_latitude),
			cos(vortex_longitude) * cos_lat
		));
		vec3 e_east = normalize(cross(vec3(0.0, 1.0, 0.0), v_center));
		vec3 e_north = cross(v_center, e_east);

		vec3 s_off = vec3(seed * 3.7, seed * 6.1, seed * 2.9);
		vec2 g0 = eval_gas_surface(pos, v_center, e_east, e_north, drift_ang, t_swirl, t_vortex, s_off);
		float c0 = g0.x;
		float swirl_grad = g0.y;

		// Y-axis rolling noise breaks rigid circular terminator/dither bands
		vec3 y_band_p = vec3(pos.x * 2.4, pos.y * 5.8, pos.z * 2.4) + s_off * 0.65;
		float roll_n = (noise3d(y_band_p) - 0.5) * dither_noise_strength;

		float base_ndotl = dot(pos, local_light);
		float lit_mask = smoothstep(-0.28, 0.22, base_ndotl);

		vec4 final_col;
		if (c0 >= cloud_cover) {
			// Raised lighter surface clouds & spiraling vortex eyewall with 3D tangent-space normals
			vec3 up_ref = (abs(pos.y) < 0.9) ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
			vec3 t1 = normalize(cross(up_ref, pos));
			vec3 t2 = cross(pos, t1);
			float eps = 0.015;

			vec2 g1 = eval_gas_surface(normalize(pos + t1 * eps), v_center, e_east, e_north, drift_ang, t_swirl, t_vortex, s_off);
			vec2 g2 = eval_gas_surface(normalize(pos + t2 * eps), v_center, e_east, e_north, drift_ang, t_swirl, t_vortex, s_off);

			float h0 = smoothstep(cloud_cover, cloud_cover + 0.24, c0);
			float h1 = smoothstep(cloud_cover, cloud_cover + 0.24, g1.x);
			float h2 = smoothstep(cloud_cover, cloud_cover + 0.24, g2.x);

			vec3 g_cloud = ((h1 - h0) * t1 + (h2 - h0) * t2) / eps;
			vec3 g_swirl = ((g1.y - swirl_grad) * t1 + (g2.y - swirl_grad) * t2) / eps;

			vec3 cloud_slope = clamp((-g_cloud * 0.17 - g_swirl * 0.08), vec3(-1.25), vec3(1.25)) * cloud_relief;
			vec3 perturbed_n = normalize(pos + cloud_slope * lit_mask);
			float lit = dot(perturbed_n, local_light);

			float swirl_tone = (swirl_grad - 0.5) * swirl_gradient_contrast;
			float crown_lift = h0 * 0.15 * smoothstep(-0.18, 0.55, base_ndotl);
			float rim_step = (1.0 - smoothstep(cloud_cover, cloud_cover + 0.036, c0)) * 0.12;

			lit = lit + swirl_tone + crown_lift - rim_step + roll_n + dith;

			final_col = b3;
			if (lit > light_border_1) {
				final_col = b0;
			} else if (lit > light_border_2) {
				final_col = b1;
			} else if (lit > light_border_3) {
				final_col = b2;
			}
		} else {
			// Deeper recessed under-atmosphere & dark swirling vortex eye (catches eyewall cast shadow!)
			float cast_shadow = 0.0;
			if (cloud_shadow_strength > 0.005 && base_ndotl > -0.05) {
				vec3 light_tan = local_light - pos * base_ndotl;
				float lt_len = length(light_tan);
				if (lt_len > 0.001) {
					vec3 pos_sh = normalize(pos + (light_tan / lt_len) * 0.034);
					float c_sh = eval_gas_surface(pos_sh, v_center, e_east, e_north, drift_ang, t_swirl, t_vortex, s_off).x;
					float shadow_hit = smoothstep(cloud_cover - 0.01, cloud_cover + 0.03, c_sh);
					cast_shadow = shadow_hit * cloud_shadow_strength * smoothstep(-0.05, 0.35, base_ndotl);
				}
			}

			float swirl_under = (swirl_grad - 0.5) * (swirl_gradient_contrast * 0.90);
			float depth_t = (c0 - cloud_cover) * 0.30;
			float u_lit = base_ndotl + swirl_under + depth_t - cast_shadow + roll_n + dith;

			final_col = u2;
			if (u_lit > light_border_2 + 0.08) {
				final_col = u0;
			} else if (u_lit > light_border_3) {
				final_col = u1;
			}
		}

		COLOR = final_col;
	}
}