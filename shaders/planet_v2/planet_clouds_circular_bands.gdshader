shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Planet V2 - 2.5D/3D Circular-Wavy Cloud Layer Overlay (z_index = 1)
// Reuses the exact 3D turbulent swirling texture of planet_gas_giant.gdshader:
//   - 8 seam-free 3D cyclonic vortices + Kelvin-Helmholtz jet-stream waves +
//     2-stage curled FBM + 7-iteration 3D billowing circleNoise puffs
//   - Clips cleanly inside inner_r so the host planet's outline stays intact
//   - Tangent-space 3D puff & swirl-streak lighting across 4 cloud shades
//   - Transparent gaps cast directional pixel-dithered shadows onto the planet
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 240.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.25;
uniform float seed : hint_range(1.0, 100.0) = 7.4;
uniform float outline_width_px : hint_range(1.0, 14.0, 0.5) = 3.0;       // Match host planet outline width
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.028;         // Slightly faster than surface for 3D parallax
uniform float billow_drift_speed : hint_range(-0.3, 0.3, 0.005) = 0.014; // Gentle differential billow & eddy churn

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.64;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.32;
uniform float light_border_3 : hint_range(-0.5, 1.0) = 0.04;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.15) = 0.05;
uniform float dither_noise_strength : hint_range(0.0, 0.30, 0.01) = 0.10;

group_uniforms Circular_Wavy_Clouds_3D;
uniform float size : hint_range(2.0, 14.0, 0.2) = 5.4;                    // 3D billowing cloud band frequency
uniform float stretch : hint_range(1.0, 3.5, 0.05) = 1.65;                // Horizontal zonal elongation (1.0 = rounder)
uniform float band_strength : hint_range(0.0, 0.6, 0.02) = 0.24;          // Wavy Y-axis zonal banding weight
uniform float billow_strength : hint_range(0.0, 1.5, 0.05) = 0.82;        // Circular billowing cloud-edge puffs
uniform float cloud_cover : hint_range(0.25, 0.82, 0.01) = 0.56;          // Higher = more open sky over planet surface
uniform float cloud_relief : hint_range(0.0, 1.4, 0.02) = 0.86;           // 3D volumetric shading on raised clouds
uniform float cloud_opacity : hint_range(0.2, 1.0, 0.02) = 1.0;           // Master cloud opacity
uniform float cloud_shadow_alpha : hint_range(0.0, 0.65, 0.02) = 0.34;    // Cast shadow darkness on planet below
uniform float cloud_shadow_offset : hint_range(0.01, 0.08, 0.002) = 0.034;// Apparent floating altitude of cloud deck
uniform int octaves : hint_range(1, 5) = 4;

group_uniforms Turbulent_Swirl_Gradient;
uniform float vortex_twist : hint_range(0.0, 3.5, 0.05) = 1.85;           // Strength of 3D cyclonic storm swirls
uniform float vortex_size : hint_range(0.5, 1.6, 0.05) = 1.00;            // Scale of swirling circular eddies
uniform float jet_shear_strength : hint_range(0.0, 0.8, 0.02) = 0.32;     // Wavy east/west jet-stream curl
uniform float swirl_turbulence : hint_range(0.0, 1.8, 0.05) = 0.95;       // 2-stage curled FBM turbulence
uniform float swirl_gradient_contrast : hint_range(0.0, 0.7, 0.02) = 0.34;// Swirling internal shade variation
uniform float swirl_anim_speed : hint_range(0.0, 0.6, 0.01) = 0.12;       // Live eddy & ribbon motion

group_uniforms Palette_Preset;
// 0 = Custom / Default (Crisp White-Blue Earth Clouds)
// 1 = Lilac-Violet (Purple Earth / Alien Atmosphere)
// 2 = Warm Cream-Ochre (Desert / Arid Dust Clouds)
// 3 = Pale Toxic Mint (Acid / Uranium Haze)
uniform int palette_preset : hint_range(0, 3) = 0;

group_uniforms Palette_Custom_Clouds;
uniform vec4 cloud_col_0 : source_color = vec4(0.953, 0.984, 1.000, 1.0); // #f3fbff sunlit cloud crests
uniform vec4 cloud_col_1 : source_color = vec4(0.796, 0.882, 0.961, 1.0); // #cbe1f5 lit cloud body
uniform vec4 cloud_col_2 : source_color = vec4(0.451, 0.569, 0.722, 1.0); // #7391b8 terminator cloud shade
uniform vec4 cloud_col_3 : source_color = vec4(0.184, 0.243, 0.369, 1.0); // #2f3e5e deep night-side cloud
uniform vec4 shadow_col : source_color = vec4(0.039, 0.055, 0.118, 1.0);  // #0a0e1e cast cloud shadow tint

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

// Exact seam-free 3D billowing circleNoise matching planet_gas_giant.gdshader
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

void get_cloud_palette(out vec4 c0, out vec4 c1, out vec4 c2, out vec4 c3, out vec4 sh) {
	if (palette_preset == 1) {
		// Lilac-Violet clouds
		c0 = vec4(0.961, 0.898, 1.000, 1.0); // #f5e5ff
		c1 = vec4(0.816, 0.678, 0.941, 1.0); // #d0adf0
		c2 = vec4(0.514, 0.369, 0.690, 1.0); // #835eb0
		c3 = vec4(0.227, 0.141, 0.369, 1.0); // #3a245e
		sh = vec4(0.075, 0.031, 0.145, 1.0); // #130825
	} else if (palette_preset == 2) {
		// Warm Cream-Ochre dust clouds
		c0 = vec4(1.000, 0.945, 0.816, 1.0); // #fff1d0
		c1 = vec4(0.922, 0.788, 0.569, 1.0); // #ebc991
		c2 = vec4(0.659, 0.478, 0.314, 1.0); // #a87a50
		c3 = vec4(0.329, 0.204, 0.149, 1.0); // #543426
		sh = vec4(0.118, 0.055, 0.039, 1.0); // #1e0e0a
	} else if (palette_preset == 3) {
		// Pale Toxic Mint clouds
		c0 = vec4(0.886, 1.000, 0.878, 1.0); // #e2ffe0
		c1 = vec4(0.608, 0.902, 0.678, 1.0); // #9be6ad
		c2 = vec4(0.251, 0.569, 0.420, 1.0); // #40916b
		c3 = vec4(0.098, 0.259, 0.227, 1.0); // #19423a
		sh = vec4(0.024, 0.082, 0.071, 1.0); // #061512
	} else {
		// 0 = Custom Inspector colors (default: Crisp White-Blue)
		c0 = cloud_col_0; c1 = cloud_col_1; c2 = cloud_col_2; c3 = cloud_col_3; sh = shadow_col;
	}
}

// Exact 8-vortex 3D Rodrigues cyclonic swirl from planet_gas_giant.gdshader
vec3 apply_3d_vortices(vec3 pos, float t_swirl, out float out_spiral_streak) {
	vec3 p_out = pos;
	out_spiral_streak = 0.0;

	if (vortex_twist <= 0.005) {
		return p_out;
	}

	for (int k = 0; k < 8; k++) {
		float fk = float(k);
		float h1 = hash11(fk * 17.3 + seed * 3.1);
		float h2 = hash11(fk * 29.7 + seed * 5.7);
		float h3 = hash11(fk * 43.1 + seed * 8.3);

		float y_c = mix(-0.70, 0.70, (fk + 0.25 + 0.50 * h1) / 8.0);
		float r_xz = sqrt(max(0.0, 1.0 - y_c * y_c));
		float lon_c = (fk * 2.39996 + h2 * 1.65 + seed * 1.13);
		vec3 c_dir = vec3(cos(lon_c) * r_xz, y_c, sin(lon_c) * r_xz);

		float rad = mix(0.26, 0.44, h3) * vortex_size;
		float d = length(p_out - c_dir);
		if (d >= rad) {
			continue;
		}

		float t_v = 1.0 - d / rad;
		float falloff = t_v * t_v * (3.0 - 2.0 * t_v);
		float spin_sign = (mod(fk, 2.0) < 0.5) ? 1.0 : -1.0;

		float tw = spin_sign * vortex_twist * falloff * (1.0 + 0.14 * sin(t_swirl * 1.1 + fk * 1.9));
		float ct = cos(tw);
		float st = sin(tw);
		p_out = p_out * ct + cross(c_dir, p_out) * st + c_dir * (dot(c_dir, p_out) * (1.0 - ct));

		vec3 up_c = (abs(c_dir.y) < 0.9) ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
		vec3 e1 = normalize(cross(up_c, c_dir));
		vec3 e2 = cross(c_dir, e1);
		vec2 loc_xy = vec2(dot(p_out, e1), dot(p_out, e2));
		float ang = atan(loc_xy.y, (abs(loc_xy.x) + abs(loc_xy.y) > 0.0001) ? loc_xy.x : 0.0001);

		float d_norm = d / rad;
		float arm_wave = sin(2.0 * ang - spin_sign * d_norm * 9.5 + t_swirl * 1.6 + fk * 2.3);
		float eye_clean = smoothstep(0.05, 0.25, d_norm) * smoothstep(1.0, 0.25, d_norm);
		out_spiral_streak += arm_wave * eye_clean * 0.45;
	}

	return normalize(p_out);
}

// Exact circular-wavy turbulent cloud field from planet_gas_giant.gdshader
vec2 eval_circular_wavy_clouds(vec3 pos, float drift_ang, float t_swirl, vec3 s_off) {
	float spiral_streak;
	vec3 pos_v = apply_3d_vortices(pos, t_swirl, spiral_streak);

	float band_freq = size * stretch * 1.15;
	float jet_wave = sin(pos_v.y * band_freq + seed * 1.7);
	vec3 pos_jet = rotate_y(pos_v, jet_wave * jet_shear_strength);
	vec3 pos_billow = rotate_y(pos_jet, drift_ang);

	vec3 sp_jet = vec3(pos_jet.x, pos_jet.y * stretch, pos_jet.z);
	vec3 sp_billow = vec3(pos_billow.x, pos_billow.y * stretch, pos_billow.z);

	vec3 w_p = sp_jet * (size * 0.48) + s_off;
	float w1 = fbm3d(w_p + vec3(t_swirl * 0.22, -t_swirl * 0.14, 0.0), 2);
	float w2 = fbm3d(w_p + vec3(7.3, 13.1, 4.9) + vec3(-t_swirl * 0.18, 0.0, t_swirl * 0.16), 2);
	vec3 curl_warp = vec3(w1 - 0.5, (w2 - 0.5) * 0.65, (w1 - w2) * 0.72) * swirl_turbulence;

	float c_noise = 0.0;
	vec3 b_base = sp_billow * (size * 0.44) + curl_warp * 0.35 + s_off * 0.45;
	for (int i = 0; i < 7; i++) {
		float fi = float(i);
		c_noise += circle_noise3d(b_base + vec3(fi * 3.71 + 4.0, fi * 2.13 + 7.0, fi * 4.29 + 2.0));
	}
	float billow_warp = c_noise * 0.44 * billow_strength;

	vec3 fbm_p = sp_jet * (size * 0.74) + curl_warp * 1.10 + vec3(billow_warp, -billow_warp * 0.55, billow_warp * 0.75) + s_off;
	float f_cloud = fbm3d(fbm_p, octaves);

	float band_wave = 0.5 + 0.5 * sin(pos_v.y * band_freq + (f_cloud - 0.5) * 3.4 + curl_warp.y * 2.4 + seed * 1.7);
	float fine_ribbon = 0.5 + 0.5 * sin(pos_v.y * (band_freq * 2.15) - (f_cloud - 0.5) * 4.8 + curl_warp.x * 3.2 + seed * 3.1);

	float puff_lift = clamp(c_noise * 0.16 * billow_strength, 0.0, 0.24);
	float cloud_h = mix(f_cloud, band_wave, band_strength) + puff_lift * 0.42;

	float swirl_grad = clamp(
		band_wave * 0.40 + f_cloud * 0.38 + fine_ribbon * 0.22 + spiral_streak * 0.34,
		0.0, 1.0
	);

	return vec2(cloud_h, swirl_grad);
}

void fragment() {
	vec2 cell = floor(UV * pixels);
	vec2 uv = (cell + 0.5) / pixels;

	float outer_r = 0.495;
	float outline_r = outline_width_px / pixels;
	float inner_r = max(outer_r - outline_r, 0.05);

	// Stay strictly inside the host planet's outline
	float d_circle = distance(uv, vec2(0.5));
	if (d_circle > inner_r) {
		discard;
	}

	vec2 raw_light = light_origin - vec2(0.5);
	vec2 light_2d = (length(raw_light) > 0.0001) ? normalize(raw_light) : vec2(-0.7071, -0.7071);
	vec3 light_dir = normalize(vec3(light_2d, light_elevation));
	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;

	vec2 p = (uv - 0.5) / inner_r;
	float z = sqrt(max(0.0, 1.0 - dot(p, p)));
	vec3 screen_normal = normalize(vec3(p, z));

	float spin = TIME * roll_speed;
	float drift_ang = TIME * billow_drift_speed;
	float t_swirl = TIME * swirl_anim_speed;

	vec3 tilted_pos = vec3(rot2(screen_normal.xy, rotation), screen_normal.z);
	vec3 pos = rotate_y(tilted_pos, spin);

	vec3 tilted_light = vec3(rot2(light_dir.xy, rotation), light_dir.z);
	vec3 local_light = rotate_y(tilted_light, spin);

	vec3 s_off = vec3(seed * 3.7, seed * 6.1, seed * 2.9);
	vec2 g0 = eval_circular_wavy_clouds(pos, drift_ang, t_swirl, s_off);
	float c0 = g0.x;
	float swirl_grad = g0.y;

	vec4 c_col0, c_col1, c_col2, c_col3, sh_col;
	get_cloud_palette(c_col0, c_col1, c_col2, c_col3, sh_col);

	float base_ndotl = dot(pos, local_light);

	if (c0 >= cloud_cover) {
		// ---- Raised 3D Circular-Wavy Cloud Deck ----
		vec3 up_ref = (abs(pos.y) < 0.9) ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
		vec3 t1 = normalize(cross(up_ref, pos));
		vec3 t2 = cross(pos, t1);
		float eps = 0.015;

		vec2 g1 = eval_circular_wavy_clouds(normalize(pos + t1 * eps), drift_ang, t_swirl, s_off);
		vec2 g2 = eval_circular_wavy_clouds(normalize(pos + t2 * eps), drift_ang, t_swirl, s_off);

		float h0 = smoothstep(cloud_cover, cloud_cover + 0.22, c0);
		float h1 = smoothstep(cloud_cover, cloud_cover + 0.22, g1.x);
		float h2 = smoothstep(cloud_cover, cloud_cover + 0.22, g2.x);

		vec3 g_cloud = ((h1 - h0) * t1 + (h2 - h0) * t2) / eps;
		vec3 g_swirl = ((g1.y - swirl_grad) * t1 + (g2.y - swirl_grad) * t2) / eps;

		float lit_mask = smoothstep(-0.28, 0.22, base_ndotl);
		vec3 cloud_slope = clamp((-g_cloud * 0.16 - g_swirl * 0.075), vec3(-1.20), vec3(1.20)) * cloud_relief;
		vec3 perturbed_n = normalize(pos + cloud_slope * lit_mask);
		float lit = dot(perturbed_n, local_light);

		// Y-axis rolling noise breaks rigid circular terminator bands
		vec3 y_band_p = vec3(pos.x * 2.4, pos.y * 5.8, pos.z * 2.4) + s_off * 0.65;
		float roll_n = (noise3d(y_band_p) - 0.5) * dither_noise_strength;

		float swirl_tone = (swirl_grad - 0.5) * swirl_gradient_contrast;
		float crown_lift = h0 * 0.14 * smoothstep(-0.18, 0.55, base_ndotl);
		float rim_step = (1.0 - smoothstep(cloud_cover, cloud_cover + 0.036, c0)) * 0.12;

		lit = lit + swirl_tone + crown_lift - rim_step + roll_n + dith;

		vec4 final_col = c_col3;
		if (lit > light_border_1) {
			final_col = c_col0;
		} else if (lit > light_border_2) {
			final_col = c_col1;
		} else if (lit > light_border_3) {
			final_col = c_col2;
		}

		COLOR = vec4(final_col.rgb, final_col.a * cloud_opacity);
	} else {
		// ---- Transparent Sky + Directional Cast Cloud Shadow on Host Planet ----
		if (cloud_shadow_alpha <= 0.005 || base_ndotl <= -0.06) {
			discard;
		}

		vec3 light_tan = local_light - pos * base_ndotl;
		float lt_len = length(light_tan);
		if (lt_len <= 0.001) {
			discard;
		}

		vec3 pos_sh = normalize(pos + (light_tan / lt_len) * cloud_shadow_offset);
		float c_sh = eval_circular_wavy_clouds(pos_sh, drift_ang, t_swirl, s_off).x;

		// Crisp pixel-dithered shadow edge projected onto the planet below
		if (c_sh + dith * 0.35 < cloud_cover) {
			discard;
		}

		float sun_fade = smoothstep(-0.06, 0.34, base_ndotl);
		float sh_a = cloud_shadow_alpha * sun_fade * cloud_opacity;
		if (sh_a < 0.03) {
			discard;
		}

		COLOR = vec4(sh_col.rgb, sh_a);
	}
}