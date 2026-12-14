shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Planet V2 - 2.5D/3D Protruding Thin Separated Wispy Clouds (Gas-Giant Texture)
// Expands beyond the surface sphere via cloud_altitude_scale so solid wispy
// cloud streams protrude past the planet outline at the limb.
// Uses the exact 3D swirling & billowing texture formatting of planet_gas_giant:
//   - 3D cyclonic vortices + Rossby jet-stream waves + 2-stage curled FBM +
//     wind-stretched 7-iteration 3D circleNoise billows
//   - Sharpened into thinner, cleanly separated streams with clear sky gaps
//   - Tangent-space 3D puff & swirl-streak shading + surface-clipped shadows
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 180.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 14.7;
uniform float outline_width_px : hint_range(1.0, 12.0, 0.5) = 3.0;
uniform float cloud_altitude_scale : hint_range(1.0, 1.16, 0.005) = 1.045; // Protrudes past surface sphere
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.020;
uniform float billow_drift_speed : hint_range(-0.3, 0.3, 0.005) = 0.016;   // Differential wind-stream drift

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.62;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.28;
uniform float light_border_3 : hint_range(-0.5, 1.0) = 0.02;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.2) = 0.055;
uniform float dither_noise_strength : hint_range(0.0, 0.30, 0.01) = 0.11;

group_uniforms Thin_Separated_Wispy_Clouds;
uniform float size : hint_range(2.0, 14.0, 0.2) = 6.0;                     // 3D wispy stream frequency
uniform float stretch : hint_range(1.2, 4.5, 0.05) = 2.85;                 // High elongation keeps streams thin & sleek
uniform float band_strength : hint_range(0.0, 0.75, 0.02) = 0.42;          // Sweeping zonal jet-stream cohesion
uniform float ribbon_sharpness : hint_range(1.0, 4.0, 0.05) = 2.15;        // Higher = thinner, narrower cloud ribbons
uniform float cloud_separation : hint_range(0.0, 1.0, 0.02) = 0.54;        // Carves clean gaps between cloud streams
uniform float wisp_waviness : hint_range(0.0, 1.5, 0.05) = 0.65;           // Gentle planetary Rossby wave undulation
uniform float billow_strength : hint_range(0.0, 1.5, 0.05) = 0.72;         // Stretched 3D circleNoise billow texture
uniform float cloud_cover : hint_range(0.20, 0.80, 0.01) = 0.52;           // Higher = thinner, more separated clouds
uniform float wisp_fill : hint_range(0.0, 0.35, 0.01) = 0.09;              // Fine parallel side-wisps
uniform float cloud_relief : hint_range(0.0, 1.4, 0.02) = 0.80;            // 3D tangent-space puff & streak shading
uniform float cloud_opacity : hint_range(0.1, 1.0, 0.02) = 1.0;            // 1.0 = solid opaque clouds
uniform float cast_shadow_opacity : hint_range(0.0, 0.50, 0.02) = 0.24;    // Drop shadow darkness on planet below
uniform float shadow_offset_px : hint_range(0.5, 8.0, 0.25) = 2.50;
uniform int octaves : hint_range(1, 5) = 4;

group_uniforms Turbulent_Swirl_Gradient;
uniform float vortex_twist : hint_range(0.0, 3.5, 0.05) = 1.45;            // 3D cyclonic swirls bending wispy streams
uniform float vortex_size : hint_range(0.5, 1.6, 0.05) = 0.95;
uniform float jet_shear_strength : hint_range(0.0, 0.9, 0.02) = 0.38;      // Alternating east/west wispy jet shear
uniform float swirl_turbulence : hint_range(0.0, 1.8, 0.05) = 0.96;        // 2-stage curled FBM fluid turbulence
uniform float swirl_gradient_contrast : hint_range(0.0, 0.7, 0.02) = 0.34; // Swirling multi-tone shade variation
uniform float swirl_anim_speed : hint_range(0.0, 0.6, 0.01) = 0.14;        // Live internal stream churn

group_uniforms Palette_Preset;
// 0 = Custom / Default (Crisp White-Silver Wispy Clouds)
// 1 = Lilac-Violet (Purple Earth / Alien Atmosphere)
// 2 = Warm Cream-Ochre (Desert / Arid Dust Streams)
// 3 = Pale Toxic Mint (Acid / Uranium Haze)
uniform int palette_preset : hint_range(0, 3) = 0;

group_uniforms Palette_Clouds;
uniform vec4 cloud_lit : source_color = vec4(0.980, 0.988, 1.000, 1.0);    // #fafcff solid sunlit white cloud
uniform vec4 cloud_mid : source_color = vec4(0.761, 0.812, 0.902, 1.0);    // #c2cfe6 solid silver-blue midtone
uniform vec4 cloud_dark : source_color = vec4(0.349, 0.412, 0.576, 1.0);   // #596993 solid twilight cloud
uniform vec4 cloud_deep : source_color = vec4(0.141, 0.176, 0.302, 1.0);   // #242d4d solid night cloud
uniform vec4 shadow_col : source_color = vec4(0.039, 0.055, 0.137, 1.0);   // #0a0e23 cast drop shadow tint

const mat3 OCT_ROT = mat3(
	vec3(0.80, 0.48, 0.36),
	vec3(-0.60, 0.64, 0.48),
	vec3(0.00, -0.60, 0.80)
);

void vertex() {
	vec2 tex_size = 1.0 / TEXTURE_PIXEL_SIZE;
	VERTEX += (UV - vec2(0.5)) * tex_size * (cloud_altitude_scale - 1.0);
}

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
		// Lilac-Violet
		c0 = vec4(0.961, 0.898, 1.000, 1.0); // #f5e5ff
		c1 = vec4(0.816, 0.678, 0.941, 1.0); // #d0adf0
		c2 = vec4(0.514, 0.369, 0.690, 1.0); // #835eb0
		c3 = vec4(0.227, 0.141, 0.369, 1.0); // #3a245e
		sh = vec4(0.075, 0.031, 0.145, 1.0); // #130825
	} else if (palette_preset == 2) {
		// Warm Cream-Ochre
		c0 = vec4(1.000, 0.945, 0.816, 1.0); // #fff1d0
		c1 = vec4(0.922, 0.788, 0.569, 1.0); // #ebc991
		c2 = vec4(0.659, 0.478, 0.314, 1.0); // #a87a50
		c3 = vec4(0.329, 0.204, 0.149, 1.0); // #543426
		sh = vec4(0.118, 0.055, 0.039, 1.0); // #1e0e0a
	} else if (palette_preset == 3) {
		// Pale Toxic Mint
		c0 = vec4(0.886, 1.000, 0.878, 1.0); // #e2ffe0
		c1 = vec4(0.608, 0.902, 0.678, 1.0); // #9be6ad
		c2 = vec4(0.251, 0.569, 0.420, 1.0); // #40916b
		c3 = vec4(0.098, 0.259, 0.227, 1.0); // #19423a
		sh = vec4(0.024, 0.082, 0.071, 1.0); // #061512
	} else {
		// 0 = Custom Inspector colors (default: Crisp White-Silver)
		c0 = cloud_lit; c1 = cloud_mid; c2 = cloud_dark; c3 = cloud_deep; sh = shadow_col;
	}
}

// 8 seam-free 3D Rodrigues cyclonic swirls matching planet_gas_giant.gdshader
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

		float rad = mix(0.24, 0.42, h3) * vortex_size;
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
		out_spiral_streak += arm_wave * eye_clean * 0.42;
	}

	return normalize(p_out);
}

// Evaluates thinner, cleanly separated wispy clouds using the exact gas-giant 3D texture format
vec2 eval_wispy_clouds(vec3 pos, float drift_ang, float t_swirl, vec3 s_off) {
	float spiral_streak;
	vec3 pos_v = apply_3d_vortices(pos, t_swirl, spiral_streak);

	// Gentle Rossby wave undulation bends wispy bands seamlessly around the 360-deg sphere
	float lon = atan(pos_v.z, (abs(pos_v.x) + abs(pos_v.z) > 0.0001) ? pos_v.x : 0.0001);
	float polar_calm = smoothstep(0.95, 0.70, abs(pos_v.y));
	float rossby = (0.62 * sin(2.0 * lon + seed * 1.73) + 0.38 * sin(3.0 * lon + seed * 3.19 + 1.1))
		* (0.14 * wisp_waviness * polar_calm);
	float y_wavy = pos_v.y + rossby;

	// Alternating east/west jet-stream shear elongates puffs into sweeping wispy ribbons
	float band_freq = size * stretch * 0.90;
	float jet_wave = sin(y_wavy * band_freq + seed * 1.7);
	vec3 pos_jet = rotate_y(pos_v, jet_wave * jet_shear_strength);
	vec3 pos_billow = rotate_y(pos_jet, drift_ang);

	vec3 sp_jet = vec3(pos_jet.x, y_wavy * stretch, pos_jet.z);
	vec3 sp_billow = vec3(pos_billow.x, y_wavy * stretch, pos_billow.z);

	// 2-stage curled FBM domain warp
	vec3 w_p = sp_jet * (size * 0.46) + s_off;
	float w1 = fbm3d(w_p + vec3(t_swirl * 0.24, -t_swirl * 0.14, 0.0), 2);
	float w2 = fbm3d(w_p + vec3(7.3, 13.1, 4.9) + vec3(-t_swirl * 0.20, 0.0, t_swirl * 0.18), 2);
	vec3 curl_warp = vec3(w1 - 0.5, (w2 - 0.5) * 0.55, (w1 - w2) * 0.72) * swirl_turbulence;

	// 7-iteration wind-stretched 3D circleNoise billows (exact gas-giant texture)
	float c_noise = 0.0;
	vec3 b_base = sp_billow * (size * 0.42) + curl_warp * 0.34 + s_off * 0.45;
	for (int i = 0; i < 7; i++) {
		float fi = float(i);
		c_noise += circle_noise3d(b_base + vec3(fi * 3.71 + 4.0, fi * 2.13 + 7.0, fi * 4.29 + 2.0));
	}
	float billow_warp = c_noise * 0.42 * billow_strength;

	// Primary billowing FBM deck
	vec3 fbm_p = sp_jet * (size * 0.72) + curl_warp * 1.12 + vec3(billow_warp, -billow_warp * 0.48, billow_warp * 0.72) + s_off;
	float f_cloud = fbm3d(fbm_p, octaves);

	// Sharpened jet-stream ribbons narrow the bands into sleek, thin wispy tracks
	float band_wave = 0.5 + 0.5 * sin(y_wavy * band_freq + (f_cloud - 0.5) * 3.5 + curl_warp.y * 2.4 + seed * 1.7);
	float thin_band = pow(band_wave, ribbon_sharpness);

	float fine_ribbon = 0.5 + 0.5 * sin(y_wavy * (band_freq * 2.10) - (f_cloud - 0.5) * 4.6 + curl_warp.x * 3.0 + seed * 3.1);
	float fine_wisp = pow(fine_ribbon, ribbon_sharpness + 0.65) * smoothstep(0.38, 0.78, f_cloud) * wisp_fill;

	// Low-frequency 3D separation mask carves clean open gaps along the streams
	float sep_n = fbm3d(vec3(pos_jet.x, y_wavy * 1.45, pos_jet.z) * 2.65 + s_off * 0.8 + vec3(9.4, 3.1, 14.2), 2);
	float sep_gate = mix(1.0, smoothstep(0.26, 0.72, sep_n), cloud_separation);

	float puff_lift = clamp(c_noise * 0.14 * billow_strength, 0.0, 0.22);
	float raw_cloud = mix(f_cloud * 0.92, thin_band, band_strength) + puff_lift * 0.34 + fine_wisp;
	float cloud_h = raw_cloud * mix(0.45, 1.18, sep_gate);

	float swirl_grad = clamp(
		band_wave * 0.40 + f_cloud * 0.36 + fine_ribbon * 0.24 + spiral_streak * 0.34,
		0.0, 1.0
	);

	return vec2(cloud_h, swirl_grad);
}

void fragment() {
	float eff_pixels = max(round(pixels * cloud_altitude_scale * 0.5) * 2.0, 16.0);
	vec2 cell = floor(UV * eff_pixels);
	vec2 uv = (cell + 0.5) / eff_pixels;

	float cloud_r = 0.495;
	float d_circle = distance(uv, vec2(0.5));
	if (d_circle > cloud_r) {
		discard;
	}

	vec2 raw_light = light_origin - vec2(0.5);
	vec2 light_2d = (length(raw_light) > 0.0001) ? normalize(raw_light) : vec2(-0.7071, -0.7071);
	vec3 light_dir = normalize(vec3(light_2d, light_elevation));
	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;

	vec2 p = (uv - 0.5) / cloud_r;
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
	vec2 g0 = eval_wispy_clouds(pos, drift_ang, t_swirl, s_off);
	float c0 = g0.x;
	float swirl_grad = g0.y;

	vec4 c_col0, c_col1, c_col2, c_col3, sh_col;
	get_cloud_palette(c_col0, c_col1, c_col2, c_col3, sh_col);

	float base_ndotl = dot(pos, local_light);

	if (c0 >= cloud_cover) {
		// ---- Raised Protruding 3D Thin Wispy Cloud Deck ----
		vec3 up_ref = (abs(pos.y) < 0.9) ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
		vec3 t1 = normalize(cross(up_ref, pos));
		vec3 t2 = cross(pos, t1);
		float eps = 0.015;

		vec2 g1 = eval_wispy_clouds(normalize(pos + t1 * eps), drift_ang, t_swirl, s_off);
		vec2 g2 = eval_wispy_clouds(normalize(pos + t2 * eps), drift_ang, t_swirl, s_off);

		float h0 = smoothstep(cloud_cover, cloud_cover + 0.20, c0);
		float h1 = smoothstep(cloud_cover, cloud_cover + 0.20, g1.x);
		float h2 = smoothstep(cloud_cover, cloud_cover + 0.20, g2.x);

		vec3 g_cloud = ((h1 - h0) * t1 + (h2 - h0) * t2) / eps;
		vec3 g_swirl = ((g1.y - swirl_grad) * t1 + (g2.y - swirl_grad) * t2) / eps;

		float lit_mask = smoothstep(-0.28, 0.22, base_ndotl);
		vec3 cloud_slope = clamp((-g_cloud * 0.16 - g_swirl * 0.075), vec3(-1.15), vec3(1.15)) * cloud_relief;
		vec3 perturbed_n = normalize(pos + cloud_slope * lit_mask);
		float lit = dot(perturbed_n, local_light);

		// Y-axis rolling noise + Bayer dithering breaks rigid circular terminator lines
		vec3 y_band_p = vec3(pos.x * 2.4, pos.y * 5.8, pos.z * 2.4) + s_off * 0.65;
		float roll_n = (noise3d(y_band_p) - 0.5) * dither_noise_strength;

		float swirl_tone = (swirl_grad - 0.5) * swirl_gradient_contrast;
		float crown_lift = h0 * 0.14 * smoothstep(-0.18, 0.55, base_ndotl);
		float rim_step = (1.0 - smoothstep(cloud_cover, cloud_cover + 0.032, c0)) * 0.12;

		lit = lit + swirl_tone + crown_lift - rim_step + roll_n + dith;

		vec4 col = c_col3;
		if (lit > light_border_1) {
			col = c_col0;
		} else if (lit > light_border_2) {
			col = c_col1;
		} else if (lit > light_border_3) {
			col = c_col2;
		}

		COLOR = vec4(col.rgb, col.a * cloud_opacity);
	} else {
		// ---- Transparent Sky + Surface-Clipped Directional Cast Cloud Shadow ----
		float planet_inner_r = max((0.495 - outline_width_px / pixels) / max(cloud_altitude_scale, 1.0), 0.05);
		if (cast_shadow_opacity <= 0.005 || d_circle > planet_inner_r || base_ndotl <= 0.02) {
			discard;
		}

		vec2 s_uv = uv + light_2d * (shadow_offset_px / eff_pixels);
		vec2 sp_s = (s_uv - 0.5) / cloud_r;
		float sr2 = dot(sp_s, sp_s);
		if (sr2 >= 1.0) {
			discard;
		}

		vec3 sn_s = normalize(vec3(sp_s, sqrt(1.0 - sr2)));
		vec3 pos_s = rotate_y(vec3(rot2(sn_s.xy, rotation), sn_s.z), spin);
		float c_sh = eval_wispy_clouds(pos_s, drift_ang, t_swirl, s_off).x;

		if (c_sh + dith * 0.35 < cloud_cover) {
			discard;
		}

		float sun_vis = smoothstep(0.02, 0.34, base_ndotl);
		float sh_a = cast_shadow_opacity * sun_vis * cloud_opacity;
		if (sh_a < 0.03) {
			discard;
		}

		COLOR = vec4(sh_col.rgb, sh_a);
	}
}