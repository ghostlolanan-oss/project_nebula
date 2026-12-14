shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Planet V2 - 2.5D/3D Desert Planet: Craggy Mountains & Sandy Dune Blobs
// True 3D spherical rotation & tangent-space normal perturbation matching
// planet_moon / planet_mercury / planet_ice:
//   - Sculpted, wind-skewed organic sand-dune blobs (smooth metaball mounds
//     pooling across open desert basins and foothills)
//   - Jagged 3D ridged desert mountain ranges with weathered sandstone shading
//   - Unified 5-band terminator lighting, Bayer 2x2 dithering & 3-shade outline
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 180.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 2.9;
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
uniform float dither_strength : hint_range(0.0, 0.2) = 0.055;

group_uniforms Sandy_Dune_Blobs;
uniform float dune_blob_scale : hint_range(2.0, 8.0, 0.1) = 8;       // Size of primary sandy dune blobs
uniform float dune_blob_density : hint_range(0.15, 1.0, 0.02) = 0.78;  // Coverage of dune mounds across plains
uniform float dune_blob_relief : hint_range(0.0, 1.5, 0.02) = 0.92;    // 3D mound shadow/highlight depth
uniform float small_dune_strength : hint_range(0.0, 1.0, 0.02) = 0.52; // Secondary smaller sand-drift blobs
uniform float dune_skew : hint_range(0.0, 0.45, 0.02) = 0.34;          // Windward ramp vs steeper slip-face

group_uniforms Desert_Mountains;
uniform float mountain_scale : hint_range(2.0, 9.0, 0.1) = 3;        // Ridged desert peak density
uniform float mountain_coverage : hint_range(0.25, 0.75, 0.01) = 0.35; // Lower = wider mountain chains
uniform float mountain_relief : hint_range(0.0, 1.5, 0.02) = 1.5;     // 3D craggy ridge contrast
uniform int octaves : hint_range(1, 5) = 4;

group_uniforms Palette_Desert_Sand;
uniform vec4 sand_highlight : source_color = vec4(0.980, 0.690, 0.365, 1.0); // #fab05d sunlit dune mound top
uniform vec4 sand_lit : source_color = vec4(0.890, 0.435, 0.263, 1.0);       // #e36f43 warm sunlit sand
uniform vec4 sand_mid : source_color = vec4(0.659, 0.243, 0.243, 1.0);       // #a83e3e terracotta midtone
uniform vec4 sand_dark : source_color = vec4(0.325, 0.165, 0.212, 1.0);      // #532a36 shadowed dune flank
uniform vec4 sand_deep : source_color = vec4(0.173, 0.098, 0.149, 1.0);      // #2c1926 deep terminator

group_uniforms Palette_Desert_Mountains;
uniform vec4 rock_highlight : source_color = vec4(0.835, 0.514, 0.345, 1.0); // #d58358 sunlit sandstone peak
uniform vec4 rock_lit : source_color = vec4(0.635, 0.329, 0.271, 1.0);       // #a25445 weathered red rock
uniform vec4 rock_mid : source_color = vec4(0.416, 0.200, 0.227, 1.0);       // #6a333a canyon ridge umber
uniform vec4 rock_dark : source_color = vec4(0.227, 0.114, 0.165, 1.0);      // #3a1d2a shadowed crag
uniform vec4 rock_deep : source_color = vec4(0.118, 0.063, 0.110, 1.0);      // #1e101c deep mountain shadow

group_uniforms Palette_Outline;
uniform vec4 outline_light : source_color = vec4(1.000, 0.776, 0.471, 1.0); // #ffc678
uniform vec4 outline_mid : source_color = vec4(0.702, 0.275, 0.243, 1.0);   // #b3463e
uniform vec4 outline_dark : source_color = vec4(0.133, 0.071, 0.114, 1.0);  // #22121d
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
const vec3 WIND_DIR = vec3(0.818, 0.364, 0.445);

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

vec4 hash43(vec3 p) {
	vec4 p4 = fract(p.xyzx * vec4(0.1031, 0.1030, 0.0973, 0.1099));
	p4 += dot(p4, p4.wzxy + 33.33);
	return fract((p4.xxyz + p4.yzzw) * p4.zywx);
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
		p = OCT_ROT_A * p * 2.02 + vec3(9.2, 17.6, 5.4);
		amp *= 0.45;
	}
	return val;
}

// Sharp ridged multifractal for rocky desert mountain spines & crags
float ridged_fbm3d(vec3 p, int octs) {
	float val = 0.0;
	float amp = 0.56;
	float weight = 1.0;
	for (int i = 0; i < 5; i++) {
		if (i >= octs) break;
		float n = noise3d(p);
		float r = 1.0 - abs(n * 2.0 - 1.0);
		r = r * r * weight;
		weight = clamp(r * 1.85, 0.14, 1.0);
		val += r * amp;
		p = OCT_ROT_B * p * 2.12 + vec3(7.9, 13.4, 19.2);
		amp *= 0.48;
	}
	return val;
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

// Analytical 3D sphere-shell sand-dune blobs: smooth, wind-curved organic mounds
// with exact C1-continuous tangent gradients (zero cell seams or extra passes)
void eval_dune_blobs(
	vec3 pos,
	float scale,
	float density,
	float seed_offset,
	out float out_height,
	out vec3 out_grad
) {
	vec3 sp = pos * scale;
	vec3 cell = floor(sp);

	// Smooth tangent wind frame; relaxes to symmetric round dome dunes near wind poles
	float wind_dot = dot(pos, WIND_DIR);
	float pole_blend = smoothstep(0.95, 0.72, abs(wind_dot));
	vec3 w_raw = WIND_DIR - pos * wind_dot;
	vec3 up_ref = (abs(pos.y) < 0.9) ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 w_tan = (length(w_raw) > 0.02) ? normalize(w_raw) : normalize(cross(up_ref, pos));
	vec3 w_perp = cross(pos, w_tan);

	float h_sum = 0.0;
	vec3 g_sum = vec3(0.0);

	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			for (int z = -1; z <= 1; z++) {
				vec3 id = cell + vec3(float(x), float(y), float(z));
				vec4 rnd = hash43(id + vec3(seed_offset));
				if (rnd.w > density) {
					continue;
				}

				vec3 voxel_pt = id + 0.15 + 0.70 * rnd.xyz;
				float radial_dist = length(voxel_pt);
				if (radial_dist < 0.001 || abs(radial_dist - scale) > 0.78) {
					continue;
				}

				vec3 center = (voxel_pt / radial_dist) * scale;
				vec3 diff = sp - center;

				vec4 rnd2 = hash43(id + vec3(seed_offset + 27.3));
				float radius = mix(0.32, 0.58, rnd2.x);
				float max_r = radius * 1.68;
				if (dot(diff, diff) >= max_r * max_r) {
					continue;
				}

				// Project offset onto local sphere tangent plane
				vec3 tan_diff = diff - pos * dot(diff, pos);
				float u = dot(tan_diff, w_tan);
				float v = dot(tan_diff, w_perp);

				// Organic slight rotation + wind-elongated crescent/pillowy dune blob shape
				float jitter_ang = (rnd2.y - 0.5) * 0.65 * pole_blend;
				float ca = cos(jitter_ang);
				float sa = sin(jitter_ang);
				float ur = ca * u - sa * v;
				float vr = sa * u + ca * v;

				float a = radius * mix(1.0, mix(0.76, 0.98, rnd2.z), pole_blend);
				float b = radius * mix(1.0, mix(1.06, 1.34, rnd2.w), pole_blend);
				float kappa = 0.22 * pole_blend;
				float skew = dune_skew * pole_blend;

				float qu = ur / a;
				float qv = vr / b;
				float qu_p = qu - kappa * qv * qv;
				float d2 = qu_p * qu_p + qv * qv;
				if (d2 >= 1.0) {
					continue;
				}

				// C1-smooth asymmetric dome profile: h = (1 - d^2)^2 * (1 + skew * qu_p)
				float B = 1.0 - d2;
				float W = 1.0 + skew * qu_p;
				float amp = mix(0.65, 1.15, hash13(id + vec3(seed_offset + 51.9)));

				float h = B * B * W * amp;
				float dh_dqup = B * (skew * B - 4.0 * qu_p * W) * amp;
				float dh_dqv = (-4.0 * B * qv * W) * amp;

				float dh_dur = dh_dqup / a;
				float dh_dvr = (dh_dqv - 2.0 * kappa * qv * dh_dqup) / b;

				// Rotate gradient back into (w_tan, w_perp) basis
				float dh_du = ca * dh_dur + sa * dh_dvr;
				float dh_dv = -sa * dh_dur + ca * dh_dvr;

				h_sum += h;
				g_sum += w_tan * dh_du + w_perp * dh_dv;
			}
		}
	}

	// Soft metaball compression merges overlapping dune blobs smoothly without spikes
	float denom = 1.0 + h_sum * 0.58;
	out_height = h_sum / denom;
	out_grad = g_sum / (denom * denom);
}

// Evaluates vec2(mountain_height, desert_basin_tone) on the 3D sphere
vec2 eval_desert_mountains(vec3 pos, vec3 s_off) {
	// Regional tectonic belts so rocky ranges cluster naturally with open sand seas between
	float range_env = fbm3d(pos * 1.95 + s_off + vec3(14.2, 6.7, 9.8), 2);
	float range_mask = smoothstep(mountain_coverage - 0.08, mountain_coverage + 0.18, range_env);

	vec3 w_q = pos * 2.1 + s_off;
	vec3 warp = vec3(
		noise3d(w_q) - 0.5,
		noise3d(w_q + vec3(7.3, 13.1, 4.9)) - 0.5,
		noise3d(w_q + vec3(15.2, 3.8, 11.4)) - 0.5
	) * 0.45;

	float ridges = ridged_fbm3d(pos * mountain_scale + warp + s_off * 0.65, octaves);
	float mtn_h = pow(clamp(ridges, 0.0, 1.0), 1.32) * range_mask;

	// Subtle underlying sand-sea & rocky basin albedo variation
	float basin = fbm3d(pos * 2.3 + s_off * 0.4 + vec3(3.1, 8.4, 12.2), 3);

	return vec2(mtn_h, basin);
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

		// 1. Desert Mountains (tangent-plane finite-difference normal)
		vec3 up_ref = (abs(pos.y) < 0.9) ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
		vec3 t1 = normalize(cross(up_ref, pos));
		vec3 t2 = cross(pos, t1);
		float eps = 0.015;

		vec3 s_off = vec3(seed * 3.1, seed * 6.7, seed * 4.3);
		vec2 m0 = eval_desert_mountains(pos, s_off);
		vec2 m1 = eval_desert_mountains(normalize(pos + t1 * eps), s_off);
		vec2 m2 = eval_desert_mountains(normalize(pos + t2 * eps), s_off);

		vec3 g_mtn = ((m1.x - m0.x) * t1 + (m2.x - m0.x) * t2) / eps;
		vec3 slope_mtn = clamp(-g_mtn * 0.25, vec3(-1.25), vec3(1.25)) * mountain_relief;

		// 2. Sandy Dune Blobs (primary drifting mounds + smaller companion sand blobs)
		float dune_h1;
		vec3 dune_g1;
		eval_dune_blobs(pos, dune_blob_scale, dune_blob_density, seed * 17.31, dune_h1, dune_g1);

		float dune_h2 = 0.0;
		vec3 dune_g2 = vec3(0.0);
		if (small_dune_strength > 0.01) {
			eval_dune_blobs(pos, dune_blob_scale * 1.85, dune_blob_density * 0.50, seed * 41.19 + 9.3, dune_h2, dune_g2);
		}

		// Keep sandy dune blobs pooling in valleys & foothills rather than on top of sharp mountain peaks
		float dune_zone = 1.0 - smoothstep(0.10, 0.36, m0.x);
		float dune_h = (dune_h1 + dune_h2 * 0.45 * small_dune_strength) * dune_zone;
		vec3 dune_grad = (dune_g1 + dune_g2 * 0.55 * small_dune_strength) * dune_zone;
		vec3 slope_dune = clamp(-dune_grad * 0.28, vec3(-1.15), vec3(1.15)) * dune_blob_relief;

		// 3. Combined 3D Lighting
		float base_ndotl = dot(pos, local_light);
		float lit_mask = smoothstep(-0.28, 0.22, base_ndotl);

		vec3 perturbed_normal = normalize(pos + (slope_mtn + slope_dune) * lit_mask);
		float lit = dot(perturbed_normal, local_light);

		// Subtle elevation lift on sunlit sand blobs & rocky peaks keeps shapes readable head-on
		float elev_lift = (dune_h * 0.14 + m0.x * 0.18) * smoothstep(-0.18, 0.55, base_ndotl);
		float basin_tone = (m0.y - 0.5) * 0.10;
		lit = lit + elev_lift + basin_tone + dith;

		// Rocky sandstone palette takes over on tall desert mountains; warm golden palette on sandy blobs & plains
		bool is_mountain_rock = (m0.x + dith * 0.35) > 0.22;

		vec4 final_col;
		if (is_mountain_rock) {
			final_col = rock_deep;
			if (lit > light_border_1) {
				final_col = rock_highlight;
			} else if (lit > light_border_2) {
				final_col = rock_lit;
			} else if (lit > light_border_3) {
				final_col = rock_mid;
			} else if (lit > light_border_4) {
				final_col = rock_dark;
			}
		} else {
			final_col = sand_deep;
			if (lit > light_border_1) {
				final_col = sand_highlight;
			} else if (lit > light_border_2) {
				final_col = sand_lit;
			} else if (lit > light_border_3) {
				final_col = sand_mid;
			} else if (lit > light_border_4) {
				final_col = sand_dark;
			}
		}

		COLOR = final_col;
	}
}