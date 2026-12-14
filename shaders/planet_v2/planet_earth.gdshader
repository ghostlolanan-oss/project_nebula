shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Planet V2 - 2.5D/3D Earth-Like Planet Shader (Worley Water + Rolling Dither)
// True 3D spherical rotation & tangent-space normal perturbation matching
// planet_moon / planet_mercury / planet_ice:
//   - Animated 3D circular Worley ocean ripples running faster than planet roll
//   - Crisp white water caustic highlights across sunlit ocean & coastal shoals
//   - Y-axis rolling noise breaking up rigid circular light-band & dither edges
//   - Raised 3D continents, ridged mountain spines, polar caps & 3-shade outline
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
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.72;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.44;
uniform float light_border_3 : hint_range(-0.5, 1.0) = 0.16;
uniform float light_border_4 : hint_range(-0.5, 1.0) = -0.06;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.2) = 0.06;
uniform float dither_noise_strength : hint_range(0.0, 0.35, 0.01) = 0.15; // Breaks circular dither edge along Y-axis

group_uniforms Continents_Mountains_And_Poles;
uniform float continent_scale : hint_range(1.2, 6.0, 0.1) = 2.3;
uniform float coast_warp : hint_range(0.0, 1.5, 0.05) = 0.62;
uniform float land_cutoff : hint_range(0.32, 0.68, 0.01) = 0.51;
uniform float highland_cutoff : hint_range(0.45, 0.85, 0.01) = 0.63;
uniform float mountain_scale : hint_range(2.0, 10.0, 0.1) = 5.4;
uniform float land_relief : hint_range(0.0, 1.4, 0.02) = 0.78;
uniform float polar_cap_size : hint_range(0.0, 0.40, 0.01) = 0.16;
uniform int octaves : hint_range(1, 5) = 4;

group_uniforms Worley_Ocean_Water;
uniform float water_scale : hint_range(3.0, 14.0, 0.2) = 7.4;             // Size of circular Worley cells
uniform float water_anim_speed : hint_range(0.0, 4.0, 0.05) = 0.5;       // Cell shimmer speed (faster than roll)
uniform float water_flow_speed : hint_range(-0.4, 0.4, 0.005) = 0.003;    // Extra ocean current drift over roll_speed
uniform float water_wave_contrast : hint_range(0.0, 0.35, 0.01) = 0.26;   // How strongly waves bend shade bands
uniform float water_highlight_amount : hint_range(0.0, 1.0, 0.02) = 0.30; // Density of crisp white water highlights
uniform float ocean_specular : hint_range(0.0, 0.5, 0.02) = 0.24;

group_uniforms Palette_Ocean;
uniform vec4 ocean_highlight : source_color = vec4(0.976, 0.996, 1.000, 1.0); // #f9feff crisp white water crests
uniform vec4 ocean_shallow : source_color = vec4(0.396, 0.788, 0.749, 1.0);   // #65c9bf coastal shoals
uniform vec4 ocean_lit : source_color = vec4(0.247, 0.580, 0.722, 1.0);       // #3f94b8 open lit sea
uniform vec4 ocean_mid : source_color = vec4(0.165, 0.369, 0.561, 1.0);       // #2a5e8f deep azure ocean
uniform vec4 ocean_dark : source_color = vec4(0.106, 0.161, 0.294, 1.0);      // #1b294b shaded twilight sea
uniform vec4 ocean_deep : source_color = vec4(0.059, 0.086, 0.173, 1.0);      // #0f162c night ocean

group_uniforms Palette_Land;
uniform vec4 land_peak : source_color = vec4(0.878, 0.894, 0.569, 1.0);     // #e0e491 sunlit mountain spine
uniform vec4 land_highland : source_color = vec4(0.753, 0.812, 0.373, 1.0); // #c0cf5f bright highland savanna
uniform vec4 land_lit : source_color = vec4(0.365, 0.671, 0.298, 1.0);      // #5dab4c lush sunlit plains
uniform vec4 land_mid : source_color = vec4(0.196, 0.420, 0.349, 1.0);      // #326b59 forested slopes
uniform vec4 land_dark : source_color = vec4(0.125, 0.200, 0.251, 1.0);     // #203340 shaded landmass
uniform vec4 land_deep : source_color = vec4(0.067, 0.102, 0.153, 1.0);     // #111a27 night continent

group_uniforms Palette_Poles;
uniform vec4 ice_peak : source_color = vec4(0.969, 0.992, 1.000, 1.0);      // #f7fdff sunlit polar crest
uniform vec4 ice_lit : source_color = vec4(0.863, 0.941, 0.992, 1.0);       // #dcf0fd bright polar shelf
uniform vec4 ice_mid : source_color = vec4(0.620, 0.753, 0.875, 1.0);       // #9ec0df mid glacial ice
uniform vec4 ice_dark : source_color = vec4(0.329, 0.420, 0.580, 1.0);      // #546b94 shaded polar ice
uniform vec4 ice_deep : source_color = vec4(0.153, 0.204, 0.337, 1.0);      // #273456 night ice cap

group_uniforms Palette_Outline;
uniform vec4 outline_light : source_color = vec4(0.490, 0.886, 0.961, 1.0); // #7de2f5
uniform vec4 outline_mid : source_color = vec4(0.212, 0.498, 0.722, 1.0);   // #367fb8
uniform vec4 outline_dark : source_color = vec4(0.086, 0.125, 0.235, 1.0);  // #16203c
uniform float outline_light_border : hint_range(0.0, 1.0) = 0.64;
uniform float outline_shadow_border : hint_range(0.0, 1.0) = 0.30;

const mat3 OCT_ROT_A = mat3(
	vec3(0.80, 0.48, 0.36),
	vec3(-0.60, 0.64, 0.48),
	vec3(0.00, -0.60, 0.80)
);
const mat3 OCT_ROT_B = mat3(
	vec3(0.60, 0.48, 0.64),
	vec3(0.00, 0.80, -0.60),
	vec3(-0.80, 0.36, 0.48)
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
		p = OCT_ROT_A * p * 2.02 + vec3(11.3, 17.7, 6.1);
		amp *= 0.45;
	}
	return val;
}

float ridged_fbm3d(vec3 p, int octs) {
	float val = 0.0;
	float amp = 0.56;
	float weight = 1.0;
	for (int i = 0; i < 5; i++) {
		if (i >= octs) break;
		float n = noise3d(p);
		float r = 1.0 - abs(n * 2.0 - 1.0);
		r = r * r * weight;
		weight = clamp(r * 1.8, 0.15, 1.0);
		val += r * amp;
		p = OCT_ROT_B * p * 2.10 + vec3(7.9, 13.4, 19.2);
		amp *= 0.48;
	}
	return val;
}

// Animated 3D circular Worley cellular water returning vec2(f1_radius, f2_minus_f1_seam)
vec2 worley3d(vec3 p, float t_anim) {
	vec3 n = floor(p);
	vec3 f = fract(p);

	float d1 = 8.0;
	float d2 = 8.0;

	for (int k = -1; k <= 1; k++) {
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec3 g = vec3(float(i), float(j), float(k));
				vec3 rnd = hash33(n + g);
				// Smooth circular orbital drift keeps Worley bubbles churning cleanly
				vec3 o = 0.5 + 0.34 * sin(t_anim + 6.283185 * rnd);
				vec3 r = g + o - f;
				float d = dot(r, r);
				if (d < d1) {
					d2 = d1;
					d1 = d;
				} else if (d < d2) {
					d2 = d;
				}
			}
		}
	}

	float f1 = sqrt(d1);
	float f2 = sqrt(d2);
	return vec2(f1, f2 - f1);
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

// Evaluates vec4(continent_elev, land_3d_height, mountain_ridge, pole_height) on 3D unit sphere
vec4 eval_earth_terrain(vec3 pos, vec3 s_off) {
	vec3 w_q = pos * (continent_scale * 0.85) + s_off;
	vec3 warp = vec3(
		fbm3d(w_q, 2) - 0.5,
		fbm3d(w_q + vec3(7.3, 13.1, 4.9), 2) - 0.5,
		fbm3d(w_q + vec3(15.2, 3.8, 11.4), 2) - 0.5
	) * coast_warp;

	float elev = fbm3d(pos * continent_scale + warp + s_off * 0.45, octaves);

	float coast_step = smoothstep(land_cutoff - 0.012, land_cutoff + 0.028, elev);
	float inland = smoothstep(land_cutoff + 0.025, land_cutoff + 0.16, elev);

	float range_mask = smoothstep(0.36, 0.68, fbm3d(pos * 2.1 + s_off + vec3(9.4, 4.1, 13.7), 2));
	float ridges = ridged_fbm3d(pos * mountain_scale + warp * 0.7 + s_off * 0.7, min(octaves, 4));
	float mtn = pow(clamp(ridges, 0.0, 1.0), 1.40) * inland * (0.35 + 0.65 * range_mask);

	float land_h = coast_step * 0.24 + max(0.0, elev - land_cutoff) * 0.90 + mtn * 0.85;

	float pole_lat = abs(pos.y) + (elev - 0.5) * 0.24 + (noise3d(pos * 6.5 + s_off) - 0.5) * 0.06;
	float pole_thresh = 1.0 - polar_cap_size;
	float pole_h = smoothstep(pole_thresh - 0.025, pole_thresh + 0.030, pole_lat) * 0.34
		+ smoothstep(pole_thresh + 0.02, pole_thresh + 0.18, pole_lat) * 0.18;

	return vec4(elev, land_h, mtn, pole_h);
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
		vec3 screen_normal = normalize(vec3(p, z));

		// True 3D axial tilt & Y-axis spin
		float spin = TIME * roll_speed;
		vec3 tilted_pos = vec3(rot2(screen_normal.xy, rotation), screen_normal.z);
		vec3 pos = rotate_y(tilted_pos, spin);

		vec3 tilted_light = vec3(rot2(light_dir.xy, rotation), light_dir.z);
		vec3 local_light = rotate_y(tilted_light, spin);
		vec3 local_view = rotate_y(vec3(0.0, 0.0, 1.0), spin);

		vec3 s_off = vec3(seed * 3.7, seed * 6.1, seed * 2.9);
		vec4 e0 = eval_earth_terrain(pos, s_off);
		float elev = e0.x;
		float mtn = e0.z;
		float pole_h = e0.w;

		// Y-axis-stretched rolling 3D noise breaks up circular shading & dither band edges
		vec3 y_band_p = vec3(pos.x * 2.6, pos.y * 5.8, pos.z * 2.6) + s_off * 0.72;
		float roll_n = fbm3d(y_band_p, 2);
		float shade_roll = (roll_n - 0.5) * dither_noise_strength;
		float dith_mod = dith * mix(0.70, 1.45, noise3d(y_band_p * 1.55 + vec3(3.1, 7.4, 2.2)));

		float base_ndotl = dot(pos, local_light);
		float lit_mask = smoothstep(-0.28, 0.22, base_ndotl);

		bool is_pole = (polar_cap_size > 0.005) && (pole_h > 0.16);
		bool is_land = elev > land_cutoff;

		vec4 final_col;
		if (is_pole || is_land) {
			// Compute 3D tangent-space relief normals only on land & polar caps
			vec3 up_ref = (abs(pos.y) < 0.9) ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
			vec3 t1 = normalize(cross(up_ref, pos));
			vec3 t2 = cross(pos, t1);
			float eps = 0.014;

			vec4 e1 = eval_earth_terrain(normalize(pos + t1 * eps), s_off);
			vec4 e2 = eval_earth_terrain(normalize(pos + t2 * eps), s_off);

			if (is_pole) {
				vec3 g_pole = ((e1.w - e0.w) * t1 + (e2.w - e0.w) * t2) / eps;
				vec3 pole_slope = clamp(-g_pole * 0.20, vec3(-1.0), vec3(1.0)) * (land_relief * 0.72);
				vec3 p_norm = normalize(pos + pole_slope * lit_mask);
				float lit = dot(p_norm, local_light) + pole_h * 0.12 + shade_roll * 0.75 + dith_mod;

				final_col = ice_deep;
				if (lit > light_border_1 + 0.04) {
					final_col = ice_peak;
				} else if (lit > light_border_2) {
					final_col = ice_lit;
				} else if (lit > light_border_3) {
					final_col = ice_mid;
				} else if (lit > light_border_4) {
					final_col = ice_dark;
				}
			} else {
				vec3 g_land = ((e1.y - e0.y) * t1 + (e2.y - e0.y) * t2) / eps;
				vec3 land_slope = clamp(-g_land * 0.22, vec3(-1.25), vec3(1.25)) * land_relief;
				vec3 l_norm = normalize(pos + land_slope * lit_mask);
				float lit = dot(l_norm, local_light);

				float elev_lift = (max(0.0, elev - land_cutoff) * 0.26 + mtn * 0.24) * smoothstep(-0.18, 0.55, base_ndotl);
				lit += elev_lift + shade_roll * 0.85 + dith_mod;

				bool is_highland = (elev > highland_cutoff) || (mtn > 0.26);

				final_col = land_deep;
				if (lit > light_border_1 + 0.04 && mtn > 0.20) {
					final_col = land_peak;
				} else if (lit > light_border_1 - 0.06 && is_highland) {
					final_col = land_highland;
				} else if (lit > light_border_2) {
					final_col = land_lit;
				} else if (lit > light_border_3) {
					final_col = land_mid;
				} else if (lit > light_border_4) {
					final_col = land_dark;
				}
			}
		} else {
			// Faster-drifting 3D circular Worley water texture (flows faster than planet spin)
			vec3 water_pos = rotate_y(pos, TIME * water_flow_speed);
			float t_water = TIME * water_anim_speed;

			// Gently curl Worley coordinates along Y-axis currents for organic sea swells
			vec3 w_warp = vec3(
				noise3d(water_pos * 3.1 + s_off + vec3(0.0, t_water * 0.14, 0.0)) - 0.5,
				noise3d(water_pos * 3.1 + s_off + vec3(7.4, -t_water * 0.12, 4.1)) - 0.5,
				noise3d(water_pos * 3.1 + s_off + vec3(13.2, 5.1, t_water * 0.10)) - 0.5
			) * 0.42;

			vec2 worl = worley3d(water_pos * water_scale + w_warp + s_off * 0.35, t_water);

			// Circular cell rims + smooth lacy foam connections between water cells
			float circ_rim = smoothstep(0.36, 0.78, worl.x);
			float cell_web = 1.0 - smoothstep(0.02, 0.24, worl.y);
			float caustic = clamp(circ_rim * 0.62 + cell_web * 0.55, 0.0, 1.0);

			// Sun specular reflection lobe + faster rolling swell breakup on ocean dither bands
			vec3 half_vec = normalize(local_light + local_view);
			float spec = pow(max(0.0, dot(pos, half_vec)), 14.0) * ocean_specular * smoothstep(0.05, 0.45, base_ndotl);

			float ocean_swell = (fbm3d(vec3(water_pos.x * 2.9, water_pos.y * 6.4, water_pos.z * 2.9) + s_off * 0.5, 2) - 0.5)
				* (dither_noise_strength * 1.15);
			float lit = base_ndotl + ocean_swell + (caustic - 0.46) * water_wave_contrast + spec + dith_mod;

			bool is_shallow = elev > (land_cutoff - 0.052);

			// Crisp white circular water highlights concentrated on sunlit crests, specular sheen & shallow surf
			float sun_gate = smoothstep(light_border_2 - 0.06, light_border_1 + 0.05, lit);
			float coast_foam = is_shallow ? 0.14 : 0.0;
			float crest_signal = caustic * (0.65 + 0.45 * sun_gate) + spec * 1.25 + coast_foam + dith_mod * 0.55;
			float highlight_thresh = mix(1.06, 0.64, water_highlight_amount);
			bool is_white_crest = (water_highlight_amount > 0.01) && (lit > light_border_2 + 0.02) && (crest_signal > highlight_thresh);

			final_col = ocean_deep;
			if (is_white_crest) {
				final_col = ocean_highlight;
			} else if (is_shallow && lit > light_border_3 + 0.05) {
				final_col = (lit > light_border_2) ? ocean_shallow : ocean_lit;
			} else if (lit > light_border_2) {
				final_col = ocean_lit;
			} else if (lit > light_border_3) {
				final_col = ocean_mid;
			} else if (lit > light_border_4) {
				final_col = ocean_dark;
			}
		}

		COLOR = final_col;
	}
}