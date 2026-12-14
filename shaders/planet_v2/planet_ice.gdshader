shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Planet V2 - 2.5D/3D Tectonic Ice Planet Shader
// True 3D spherical rotation & analytical 3D Voronoi cliff-bevel normals
// matching planet_moon.gdshader: organic warped glacial plates, recessed
// shadowed canyons, sunlit beveled ice rims, subtle per-plate 3D facet tilts,
// and 3-shade glacial pixel outline.
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 180.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 8.6;
uniform float outline_width_px : hint_range(1.0, 12.0, 0.5) = 3.0;
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.015;

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.74;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.44;
uniform float light_border_3 : hint_range(-0.5, 1.0) = 0.16;
uniform float light_border_4 : hint_range(-0.5, 1.0) = -0.06;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.2) = 0.055;

group_uniforms Tectonic_Ice_Fissures;
uniform float plate_scale : hint_range(1.5, 10.0) = 2.6;
uniform float edge_curve : hint_range(0.1, 1.8) = 0.72;
uniform float fissure_width_min : hint_range(0.0, 0.10) = 0.018;
uniform float fissure_width_max : hint_range(0.04, 0.28) = 0.145;
uniform float bevel_depth : hint_range(0.0, 1.0) = 0.52;           // 3D carved cliff relief along plate edges
uniform float plate_tilt_strength : hint_range(0.0, 0.35) = 0.14;  // Subtle 3D facet angle per tectonic plate
uniform float plate_tone_variation : hint_range(0.0, 0.25) = 0.11;
uniform int octaves : hint_range(1, 5) = 3;

group_uniforms Palette_Ice;
// Glacial turquoise / mint-aqua palette (distinct from pure white clouds)
uniform vec4 ice_highlight : source_color = vec4(0.753, 0.988, 0.961, 1.0); // #c0fcf5 sunlit beveled ice glint
uniform vec4 ice_lit : source_color = vec4(0.545, 0.941, 0.902, 1.0);       // #8bf0e6 bright glacial aqua
uniform vec4 ice_mid : source_color = vec4(0.286, 0.722, 0.800, 1.0);       // #49b8cc glacier turquoise
uniform vec4 ice_dark : source_color = vec4(0.161, 0.427, 0.580, 1.0);      // #296d94 deep glacial blue
uniform vec4 ice_deep : source_color = vec4(0.075, 0.204, 0.349, 1.0);      // #133459 deep terminator glacier

group_uniforms Palette_Fissures;
uniform vec4 fissure_lit : source_color = vec4(0.157, 0.408, 0.620, 1.0);   // #28689e sunlit canyon wall
uniform vec4 fissure_mid : source_color = vec4(0.098, 0.220, 0.412, 1.0);   // #193869 abyssal glacier
uniform vec4 fissure_dark : source_color = vec4(0.051, 0.098, 0.220, 1.0);  // #0d1938 midnight ice chasm

group_uniforms Palette_Outline;
uniform vec4 outline_light : source_color = vec4(0.612, 0.969, 0.941, 1.0); // #9cf7f0
uniform vec4 outline_mid : source_color = vec4(0.216, 0.580, 0.722, 1.0);   // #3794b8
uniform vec4 outline_dark : source_color = vec4(0.047, 0.090, 0.200, 1.0);  // #0c1733
uniform float outline_light_border : hint_range(0.0, 1.0) = 0.64;
uniform float outline_shadow_border : hint_range(0.0, 1.0) = 0.30;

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
	vec3 u = f * f * (3.0 - 2.0 * f);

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
		val += amp * noise3d(p);
		p = p * 2.04 + vec3(11.7, 6.3, 15.1);
		amp *= 0.45;
	}
	return val;
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

// Exact 2-pass 3D Voronoi returning:
//   out_edge_dist : Euclidean distance to nearest tectonic fissure
//   out_wall_dir  : Unit 3D vector pointing from plate interior toward the fissure wall
//   out_plate_rnd : Random 3D seed unique to the tectonic plate (for tone & 3D tilt)
void voronoi_plates_3d(
	vec3 x,
	float seed_offset,
	out float out_edge_dist,
	out vec3 out_wall_dir,
	out vec3 out_plate_rnd
) {
	vec3 n = floor(x);
	vec3 f = fract(x);

	vec3 mg = vec3(0.0);
	vec3 mr = vec3(0.0);
	float md = 8.0;
	vec3 best_id = vec3(0.0);

	for (int k = -1; k <= 1; k++) {
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec3 g = vec3(float(i), float(j), float(k));
				vec3 o = hash33(n + g + vec3(seed_offset)) * 0.86 + 0.07;
				vec3 r = g + o - f;
				float d = dot(r, r);
				if (d < md) {
					md = d;
					mr = r;
					mg = g;
					best_id = n + g;
				}
			}
		}
	}

	float edge_d = 8.0;
	vec3 wall_dir = vec3(0.0);
	for (int k = -1; k <= 1; k++) {
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec3 g = mg + vec3(float(i), float(j), float(k));
				vec3 o = hash33(n + g + vec3(seed_offset)) * 0.86 + 0.07;
				vec3 r = g + o - f;
				vec3 diff = r - mr;
				float diff_len = length(diff);
				if (diff_len > 0.0001) {
					vec3 dir = diff / diff_len;
					float plane_d = dot(0.5 * (mr + r), dir);
					if (plane_d < edge_d) {
						edge_d = plane_d;
						wall_dir = dir;
					}
				}
			}
		}
	}

	out_edge_dist = edge_d;
	out_wall_dir = wall_dir;
	out_plate_rnd = hash33(best_id + vec3(seed_offset + 19.3));
}

// Fast 1-pass 3D Voronoi for regional secondary sub-fractures
void voronoi_sub_3d(vec3 x, float seed_offset, out float out_edge_dist, out vec3 out_wall_dir) {
	vec3 n = floor(x);
	vec3 f = fract(x);

	float d1 = 8.0;
	float d2 = 8.0;
	vec3 r1 = vec3(0.0);
	vec3 r2 = vec3(0.0);

	for (int k = -1; k <= 1; k++) {
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec3 g = vec3(float(i), float(j), float(k));
				vec3 o = hash33(n + g + vec3(seed_offset)) * 0.86 + 0.07;
				vec3 r = g + o - f;
				float d = dot(r, r);
				if (d < d1) {
					d2 = d1;
					r2 = r1;
					d1 = d;
					r1 = r;
				} else if (d < d2) {
					d2 = d;
					r2 = r;
				}
			}
		}
	}

	vec3 diff = r2 - r1;
	float diff_len = length(diff);
	if (diff_len > 0.0001) {
		out_wall_dir = diff / diff_len;
		out_edge_dist = dot(0.5 * (r1 + r2), out_wall_dir);
	} else {
		out_wall_dir = vec3(0.0);
		out_edge_dist = 1.0;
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

		// True 3D axial tilt & Y-axis spin (matches planet_moon.gdshader)
		float spin = TIME * roll_speed;
		vec3 tilted_pos = vec3(rot2(screen_normal.xy, rotation), screen_normal.z);
		vec3 pos = rotate_y(tilted_pos, spin);

		vec3 tilted_light = vec3(rot2(light_dir.xy, rotation), light_dir.z);
		vec3 local_light = rotate_y(tilted_light, spin);

		vec3 s_off = vec3(seed * 3.7, seed * 6.1, seed * 2.3);

		// Two-scale 3D curved domain warp breaks all regular polygonal patterns
		vec3 warp_broad = vec3(
			fbm3d(pos * 1.65 + s_off, min(octaves, 3)) - 0.5,
			fbm3d(pos * 1.65 + s_off + vec3(7.3, 13.1, 4.9), min(octaves, 3)) - 0.5,
			fbm3d(pos * 1.65 + s_off + vec3(19.4, 2.7, 9.2), min(octaves, 3)) - 0.5
		) * edge_curve;
		vec3 warp_fine = vec3(
			noise3d(pos * 4.4 + s_off + vec3(3.1, 9.4, 1.8)) - 0.5,
			noise3d(pos * 4.4 + s_off + vec3(14.2, 5.1, 8.6)) - 0.5,
			noise3d(pos * 4.4 + s_off + vec3(6.8, 17.3, 12.1)) - 0.5
		) * (edge_curve * 0.28);

		vec3 warped_p = pos * plate_scale + warp_broad + warp_fine;

		// Primary 3D tectonic ice plates
		float main_d;
		vec3 main_wall;
		vec3 plate_rnd;
		voronoi_plates_3d(warped_p, seed * 11.3, main_d, main_wall, plate_rnd);

		// Dramatic 3D noise gradient varies fissure width from hairline cracks to wide glacial chasms
		float width_grad = smoothstep(0.24, 0.76, fbm3d(pos * 2.2 + s_off + vec3(5.4, 1.9, 8.2), min(octaves, 3)));
		float edge_detail = noise3d(pos * 6.2 + s_off + vec3(2.8, 11.4, 4.7));
		float main_w = mix(fissure_width_min, fissure_width_max, width_grad) * mix(0.68, 1.32, edge_detail);

		// Regional secondary sub-fractures in high-stress zones
		float sub_zone = smoothstep(0.46, 0.74, fbm3d(pos * 1.8 + s_off + vec3(12.6, 4.2, 7.5), 2));
		float sub_w = main_w * 0.48 * sub_zone;
		float sub_d = 1.0;
		vec3 sub_wall = vec3(0.0);
		if (sub_w > 0.008) {
			voronoi_sub_3d(warped_p * 1.85 + vec3(6.3, 2.9, 11.4), seed * 29.7, sub_d, sub_wall);
		}

		bool in_main_fissure = (main_d < main_w);
		bool in_sub_fissure = (sub_w > 0.008) && (sub_d < sub_w);
		bool in_fissure = in_main_fissure || in_sub_fissure;

		// Project Voronoi wall direction onto sphere tangent plane for crisp 3D cliff bevels
		vec3 main_tan = main_wall - pos * dot(main_wall, pos);
		float main_tlen = length(main_tan);
		main_tan = (main_tlen > 0.0001) ? (main_tan / main_tlen) : vec3(0.0);

		vec3 sub_tan = sub_wall - pos * dot(sub_wall, pos);
		float sub_tlen = length(sub_tan);
		sub_tan = (sub_tlen > 0.0001) ? (sub_tan / sub_tlen) : vec3(0.0);

		// Bevel profile: slopes sharply downward at the lip of each plate into the fissure
		float main_bevel_w = max(main_w * 1.15, 0.075);
		float main_bevel = smoothstep(main_w + main_bevel_w, main_w, main_d) * smoothstep(main_w * 0.15, main_w * 0.92, main_d);

		float sub_bevel = 0.0;
		if (sub_w > 0.008) {
			float sub_bevel_w = max(sub_w * 1.25, 0.055);
			sub_bevel = smoothstep(sub_w + sub_bevel_w, sub_w, sub_d) * smoothstep(sub_w * 0.15, sub_w * 0.92, sub_d) * 0.65;
		}

		// Subtle random 3D facet tilt per tectonic ice sheet
		vec3 rand_vec = (plate_rnd - vec3(0.5)) * 2.0;
		vec3 plate_tilt = (rand_vec - pos * dot(rand_vec, pos)) * plate_tilt_strength;

		float base_ndotl = dot(pos, local_light);
		float lit_mask = smoothstep(-0.28, 0.20, base_ndotl);

		vec3 slope_vec = (main_tan * main_bevel + sub_tan * sub_bevel) * bevel_depth;
		if (!in_fissure) {
			slope_vec += plate_tilt;
		} else {
			// Steeper recessed canyon wall shading inside the crack
			slope_vec *= 1.18;
		}

		vec3 perturbed_normal = normalize(pos + slope_vec * lit_mask);
		float lit = dot(perturbed_normal, local_light);

		// Subtle glacial frost texture + per-plate albedo shift
		float frost = (edge_detail - 0.5) * 0.07;
		float plate_sheen = (plate_rnd.x - 0.5) * plate_tone_variation;

		vec4 final_col;
		if (in_fissure) {
			// Deepen chasm floor away from the sunlit canyon wall
			float wall_ao = in_main_fissure
				? smoothstep(main_w, 0.0, main_d) * 0.18
				: smoothstep(sub_w, 0.0, sub_d) * 0.14;
			float f_shade = lit - wall_ao + dith;

			if (f_shade > light_border_2 + 0.06) {
				final_col = fissure_lit;
			} else if (f_shade > light_border_3 - 0.02) {
				final_col = fissure_mid;
			} else {
				final_col = fissure_dark;
			}
		} else {
			// Crisp icy rim catch-light where sun strikes the beveled plate edge
			float rim_glint = max(main_bevel, sub_bevel) * max(0.0, dot(main_tan, local_light)) * 0.22 * lit_mask;
			float i_shade = lit + plate_sheen + frost + rim_glint + dith;

			if (i_shade > light_border_1) {
				final_col = ice_highlight;
			} else if (i_shade > light_border_2) {
				final_col = ice_lit;
			} else if (i_shade > light_border_3) {
				final_col = ice_mid;
			} else if (i_shade > light_border_4) {
				final_col = ice_dark;
			} else {
				final_col = ice_deep;
			}
		}

		COLOR = final_col;
	}
}