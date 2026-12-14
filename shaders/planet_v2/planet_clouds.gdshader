shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Planet V2 - 2.5D/3D Protruding Puffy Cumulus Clouds Overlay Shader
// Expands slightly beyond the planet surface sphere via cloud_altitude_scale
// so billowy 3D cumulus cloud banks protrude cleanly past the planet outline.
// True 3D Y-axis rotation, rounded Worley puff silhouettes, 3D cloud-top
// lighting, Y-axis rolling dither breakup, and subtle surface drop shadows.
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 180.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 9.3;
uniform float outline_width_px : hint_range(1.0, 12.0, 0.5) = 3.0;
uniform float cloud_altitude_scale : hint_range(1.0, 1.16, 0.005) = 1.045; // Bigger than surface sphere so clouds protrude
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.026;

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.62;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.28;
uniform float light_border_3 : hint_range(-0.5, 1.0) = 0.02;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.2) = 0.055;
uniform float dither_noise_strength : hint_range(0.0, 0.30, 0.01) = 0.12;

group_uniforms Puffy_Cumulus_Clouds;
uniform float size : hint_range(1.5, 8.0, 0.1) = 3.0;                     // Macro cloud-bank scale
uniform float puff_scale : hint_range(2.5, 10.0, 0.1) = 5.4;              // Individual cumulus dome puff size
uniform float stretch : hint_range(0.8, 3.0, 0.05) = 1.45;                // Slight zonal stretching of cloud banks
uniform float puff_relief : hint_range(0.0, 1.4, 0.02) = 0.88;            // 3D volumetric shading on billowing tops
uniform float cloud_cover : hint_range(0.25, 0.80, 0.01) = 0.54;          // Higher = fewer, more isolated cloud banks
uniform float cloud_opacity : hint_range(0.1, 1.0, 0.02) = 0.94;
uniform float cast_shadow_opacity : hint_range(0.0, 0.45, 0.02) = 0.22;   // Subtle shadow cast onto planet below
uniform float shadow_offset_px : hint_range(0.5, 8.0, 0.25) = 2.5;

group_uniforms Palette_Clouds;
uniform vec4 cloud_lit : source_color = vec4(0.976, 0.984, 1.000, 1.0);   // #f9fbff sunlit puffy tops
uniform vec4 cloud_mid : source_color = vec4(0.753, 0.800, 0.890, 1.0);   // #c0cce3 soft cloud flanks
uniform vec4 cloud_dark : source_color = vec4(0.365, 0.420, 0.580, 1.0);  // #5d6b94 shaded undersides
uniform vec4 cloud_deep : source_color = vec4(0.145, 0.180, 0.302, 1.0);  // #252e4d night-side cloud silhouette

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

float fbm3d(vec3 p) {
	float val = 0.0;
	float amp = 0.56;
	for (int i = 0; i < 3; i++) {
		val += noise3d(p) * amp;
		p = OCT_ROT * p * 2.03 + vec3(11.1, 23.7, 7.3);
		amp *= 0.44;
	}
	return val;
}

// Rounded 3D cellular domes create bulbous cumulus cauliflower puffs
float billow_worley3d(vec3 p) {
	vec3 n = floor(p);
	vec3 f = fract(p);
	float d1 = 8.0;

	for (int k = -1; k <= 1; k++) {
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec3 g = vec3(float(i), float(j), float(k));
				vec3 o = 0.14 + 0.72 * hash33(n + g);
				vec3 r = g + o - f;
				d1 = min(d1, dot(r, r));
			}
		}
	}

	float dist = sqrt(d1);
	return 1.0 - smoothstep(0.0, 0.88, dist);
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

float eval_puffy_density(vec3 pos, vec3 s_off) {
	// Slight zonal wind stretch so cloud banks feel planetary yet keep bulbous silhouettes
	vec3 sp = vec3(pos.x, pos.y * stretch, pos.z);

	vec3 warp = vec3(
		noise3d(sp * 1.9 + s_off) - 0.5,
		noise3d(sp * 1.9 + s_off + vec3(6.7, 13.1, 4.3)) - 0.5,
		noise3d(sp * 1.9 + s_off + vec3(14.2, 3.8, 9.7)) - 0.5
	) * 0.52;

	float macro = fbm3d(sp * size + warp + s_off * 0.45);
	float big_puffs = billow_worley3d(pos * puff_scale + warp * 0.75 + s_off * 0.3);
	float fine_puffs = billow_worley3d(pos * (puff_scale * 1.95) - warp * 0.45 + s_off * 0.8 + vec3(5.2, 9.1, 2.7));

	// Rounded cumulus dome profile: broad banks sculpted into plump puffy clusters
	float density = macro * 0.56 + big_puffs * 0.34 + fine_puffs * 0.16;
	return density;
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

	vec2 p = (uv - 0.5) / cloud_r;
	float z = sqrt(max(0.0, 1.0 - dot(p, p)));
	vec3 screen_normal = normalize(vec3(p, z));

	float spin = TIME * roll_speed;
	vec3 tilted_pos = vec3(rot2(screen_normal.xy, rotation), screen_normal.z);
	vec3 pos = rotate_y(tilted_pos, spin);

	vec3 tilted_light = vec3(rot2(light_dir.xy, rotation), light_dir.z);
	vec3 local_light = rotate_y(tilted_light, spin);

	vec3 s_off = vec3(seed * 3.7, seed * 5.9, seed * 2.3);
	float c0 = eval_puffy_density(pos, s_off);
	float base_ndotl = dot(pos, local_light);

	if (c0 < cloud_cover) {
		// Optional soft cloud shadow projected onto the sunlit planet surface below
		float planet_inner_r = max((0.495 - outline_width_px / pixels) / max(cloud_altitude_scale, 1.0), 0.05);
		if (cast_shadow_opacity > 0.005 && d_circle <= planet_inner_r && base_ndotl > 0.04) {
			vec2 s_uv = uv + light_2d * (shadow_offset_px / eff_pixels);
			vec2 sp_s = (s_uv - 0.5) / cloud_r;
			float sr2 = dot(sp_s, sp_s);
			if (sr2 < 1.0) {
				vec3 sn_s = normalize(vec3(sp_s, sqrt(1.0 - sr2)));
				vec3 pos_s = rotate_y(vec3(rot2(sn_s.xy, rotation), sn_s.z), spin);
				if (eval_puffy_density(pos_s, s_off) >= cloud_cover) {
					float sun_vis = smoothstep(0.04, 0.36, base_ndotl);
					COLOR = vec4(0.04, 0.06, 0.14, cast_shadow_opacity * sun_vis);
				} else {
					discard;
				}
			} else {
				discard;
			}
		} else {
			discard;
		}
	} else {
		// 3D tangent-space puff dome normals for tactile puffy cloud lighting
		vec3 up_ref = (abs(pos.y) < 0.9) ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
		vec3 t1 = normalize(cross(up_ref, pos));
		vec3 t2 = cross(pos, t1);
		float eps = 0.015;

		float c1 = eval_puffy_density(normalize(pos + t1 * eps), s_off);
		float c2 = eval_puffy_density(normalize(pos + t2 * eps), s_off);
		vec3 g_puff = ((c1 - c0) * t1 + (c2 - c0) * t2) / eps;
		vec3 puff_slope = clamp(-g_puff * 0.32, vec3(-1.15), vec3(1.15)) * puff_relief;

		float lit_mask = smoothstep(-0.26, 0.22, base_ndotl);
		vec3 p_norm = normalize(pos + puff_slope * lit_mask);
		float lit = dot(p_norm, local_light);

		// Puff crown thickness lifts sunlit cloud tops into crisp bright white
		float thickness = clamp((c0 - cloud_cover) / max(1.0 - cloud_cover, 0.08), 0.0, 1.0);
		lit += smoothstep(0.0, 0.72, thickness) * 0.22 * smoothstep(-0.18, 0.55, base_ndotl);

		// Y-axis rolling noise + Bayer dithering eliminates hard circular shade rings
		vec3 y_band_p = vec3(pos.x * 2.5, pos.y * 5.6, pos.z * 2.5) + s_off * 0.65;
		float roll_n = (noise3d(y_band_p) - 0.5) * dither_noise_strength;
		float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;
		lit += roll_n + dith;

		vec4 col = cloud_deep;
		if (lit > light_border_1) {
			col = cloud_lit;
		} else if (lit > light_border_2) {
			col = cloud_mid;
		} else if (lit > light_border_3) {
			col = cloud_dark;
		}

		COLOR = vec4(col.rgb, col.a * cloud_opacity);
	}
}