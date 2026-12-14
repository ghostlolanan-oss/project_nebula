shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Single-Layer Brown Dwarf Shader (3D Convective Surface + 2D Radiation Halo)
// True 3D spherical Y-axis rotating Worley supergranules in dark ember/crimson,
// thick 3-shade golden-yellow outline, and the original 2D thin wavy radiation
// clouds in a single pass.
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(32.0, 1024.0, 2.0) = 240.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.15;
uniform float seed : hint_range(1.0, 100.0) = 11.4;
uniform float star_radius : hint_range(0.20, 0.44, 0.01) = 0.34;
uniform float outline_width_px : hint_range(1.0, 14.0, 0.5) = 3.5;

group_uniforms Surface_And_Radiation;
uniform float anim_speed : hint_range(0.0, 0.5, 0.005) = 0.03;
uniform float roll_speed : hint_range(-0.3, 0.3, 0.005) = 0.018;
uniform float blob_scale : hint_range(3.0, 14.0, 0.2) = 5.4;          // Matches Red Dwarf 3D supergranules
uniform float granule_relief : hint_range(0.0, 1.2, 0.02) = 0.68;     // 3D bubbling plasma dome depth
uniform float cool_spot_amount : hint_range(0.0, 0.6, 0.02) = 0.28;   // Dark smoldering convective cooling pockets
uniform float cloud_reach : hint_range(0.05, 0.20, 0.005) = 0.15;
uniform float cloud_thinness : hint_range(1.5, 5.0) = 3.0;
uniform float cloud_intensity : hint_range(0.0, 1.5) = 0.95;
uniform int octaves : hint_range(1, 4) = 3;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.15) = 0.055;

group_uniforms Lighting_Rim;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float outline_light_border : hint_range(0.0, 1.0) = 0.62;
uniform float outline_shadow_border : hint_range(0.0, 1.0) = 0.28;

group_uniforms Palette_Body;
uniform vec4 col_0 : source_color = vec4(1.000, 0.635, 0.239, 1.0);   // #ffa23d hot ember blob highlight
uniform vec4 col_1 : source_color = vec4(0.839, 0.286, 0.110, 1.0);   // #d6491c glowing rust-orange
uniform vec4 col_2 : source_color = vec4(0.549, 0.114, 0.094, 1.0);   // #8c1d18 deep crimson red
uniform vec4 col_3 : source_color = vec4(0.290, 0.059, 0.078, 1.0);   // #4a0f14 dark mahogany red
uniform vec4 col_4 : source_color = vec4(0.129, 0.027, 0.047, 1.0);   // #21070c smoldering maroon trough

group_uniforms Palette_Outline_And_Clouds;
uniform vec4 outline_light : source_color = vec4(1.000, 0.941, 0.478, 1.0); // #fff07a bright yellow rim
uniform vec4 outline_mid : source_color = vec4(0.961, 0.761, 0.212, 1.0);   // #f5c236 golden yellow rim
uniform vec4 outline_dark : source_color = vec4(0.722, 0.463, 0.078, 1.0);  // #b87614 warm amber-yellow rim
uniform vec4 rad_hot : source_color = vec4(0.961, 0.678, 0.220, 0.92);      // #f5ad38 inner radiation filament
uniform vec4 rad_mid : source_color = vec4(0.761, 0.239, 0.110, 0.82);      // #c23d1c mid orange-red wisp
uniform vec4 rad_outer : source_color = vec4(0.420, 0.094, 0.102, 0.72);    // #6b181a faint crimson radiation cloud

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

// --- 2D noise helpers (preserved verbatim for the outer radiation clouds) ---
float rand2d(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.53, seed * 2.37), vec2(127.1, 311.7))) * 43758.5453123);
}

float value_noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);

	float a = rand2d(i);
	float b = rand2d(i + vec2(1.0, 0.0));
	float c = rand2d(i + vec2(0.0, 1.0));
	float d = rand2d(i + vec2(1.0, 1.0));

	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2d(vec2 p) {
	float val = 0.0;
	float amp = 0.5;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		if (i >= octaves) break;
		val += value_noise2d(p) * amp;
		p = rot * p * 2.03 + vec2(13.1, 19.7);
		amp *= 0.5;
	}
	return val;
}

// --- 3D noise & Worley convection helpers (for the 3D rolling photosphere) ---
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
	for (int i = 0; i < 4; i++) {
		if (i >= octs) break;
		val += noise3d(p) * amp;
		p = OCT_ROT * p * 2.02 + vec3(13.1, 19.7, 7.1);
		amp *= 0.45;
	}
	return val;
}

void worley_convection3d(
	vec3 p, float t_boil,
	out float out_f1, out float out_seam, out vec3 out_r1
) {
	vec3 n = floor(p);
	vec3 f = fract(p);

	float d1 = 8.0;
	float d2 = 8.0;
	vec3 r1 = vec3(0.0);

	for (int k = -1; k <= 1; k++) {
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec3 g = vec3(float(i), float(j), float(k));
				vec3 rnd = hash33(n + g);
				vec3 o = 0.5 + 0.36 * sin(t_boil + 6.283185 * rnd);
				vec3 r = g + o - f;
				float d = dot(r, r);
				if (d < d1) {
					d2 = d1;
					d1 = d;
					r1 = r;
				} else if (d < d2) {
					d2 = d;
				}
			}
		}
	}

	out_f1 = sqrt(d1);
	out_seam = sqrt(d2) - out_f1;
	out_r1 = r1;
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

void fragment() {
	vec2 cell = floor(UV * pixels);
	vec2 uv = (cell + 0.5) / pixels;
	vec2 rel = rot2(uv - vec2(0.5), rotation);

	float outline_r = outline_width_px / pixels;
	float inner_r = max(star_radius - outline_r, 0.05);
	float d = length(rel);
	float max_r = min(star_radius + cloud_reach, 0.495);

	if (d > max_r) {
		discard;
	}

	vec2 raw_light = light_origin - vec2(0.5);
	vec2 light_2d = (length(raw_light) > 0.0001) ? normalize(raw_light) : vec2(-0.7071, -0.7071);
	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;
	float t = TIME * anim_speed;

	if (d <= inner_r) {
		// True 3D spherical convective photosphere rotating smoothly around the Y-axis
		vec2 p = rel / inner_r;
		float z = sqrt(max(0.0, 1.0 - dot(p, p)));
		vec3 screen_normal = normalize(vec3(p, z));

		float spin = TIME * roll_speed;
		vec3 pos = rotate_y(screen_normal, spin);
		vec3 local_view = rotate_y(vec3(0.0, 0.0, 1.0), spin);
		vec3 s_off = vec3(seed * 3.7, seed * 6.1, seed * 2.9);

		float t_boil = t * 7.5;
		vec3 w_q = pos * 2.8 + s_off + vec3(0.0, t * 0.60, -t * 0.50);
		vec3 warp = vec3(
			fbm3d(w_q, 2) - 0.5,
			fbm3d(w_q + vec3(7.3, 13.1, 4.9), 2) - 0.5,
			fbm3d(w_q + vec3(15.2, 3.8, 11.4), 2) - 0.5
		) * 0.58;

		float f1, seam;
		vec3 r1;
		worley_convection3d(pos * blob_scale + warp + s_off * 0.4, t_boil, f1, seam, r1);
		float fine_boil = fbm3d(pos * (blob_scale * 1.95) - warp * 0.75 + s_off * 0.8 + vec3(t * 0.85, -t * 0.65, 0.0), octaves);

		float dome = 1.0 - smoothstep(0.05, 0.92, f1);
		float lane_mask = smoothstep(0.0, 0.24, seam);
		float plasma = clamp(dome * 0.72 + fine_boil * 0.34, 0.0, 1.0) * mix(0.58, 1.04, lane_mask);

		// Tactile 2.5D/3D bubbling dome depth
		vec3 dome_tan = -(r1 - pos * dot(r1, pos));
		float dt_len = length(dome_tan);
		vec3 bubble_slope = (dt_len > 0.0001) ? (dome_tan / dt_len) * smoothstep(0.05, 0.75, f1) * granule_relief : vec3(0.0);
		vec3 perturbed_n = normalize(pos + bubble_slope * 0.55);
		float dome_3d = dot(perturbed_n, local_view);
		float sphere_depth = (dome_3d - z) * 0.32;

		// Darker cooling patches drifting across the brown dwarf's atmosphere
		float spot_n = fbm3d(pos * 2.35 + warp * 0.55 + s_off + vec3(19.4, 5.1, 11.2), 2);
		float cool_spot = smoothstep(0.60, 0.82, spot_n) * cool_spot_amount;

		// Organic warm core / cooler smoldering limb thermal darkening
		float core_warmth = smoothstep(0.08, 0.88, z + (fine_boil - 0.5) * 0.22) * 0.18;
		float val = plasma * 0.84 + sphere_depth + core_warmth - cool_spot + dith;

		vec4 col = col_4;
		if (val > 0.77) {
			col = col_0;
		} else if (val > 0.58) {
			col = col_1;
		} else if (val > 0.41) {
			col = col_2;
		} else if (val > 0.25) {
			col = col_3;
		}
		COLOR = col;
	} else if (d <= star_radius) {
		// Thick shaded yellow outline (Power of Ten style)
		vec2 rim_dir = normalize(uv - vec2(0.5) + vec2(0.0001));
		float rim_lit = dot(rim_dir, light_2d) * 0.5 + 0.5 + dith * 0.5;
		vec4 out_col = outline_dark;
		if (rim_lit > outline_light_border) {
			out_col = outline_light;
		} else if (rim_lit > outline_shadow_border) {
			out_col = outline_mid;
		}
		COLOR = out_col;
	} else {
		// Exact original 2D thin wavy radiation clouds drifting behind/around the brown dwarf
		vec2 dir = rel / max(d, 0.0001);
		float radial_t = clamp((d - star_radius) / max(max_r - star_radius, 0.001), 0.0, 1.0);

		float ang = atan(rel.y, rel.x);
		float warp_n = fbm2d(dir * 3.6 + vec2(radial_t * 2.4 - t * 2.2, t * 0.5));
		vec2 cloud_p = vec2(
			dir.x * 5.2 + dir.y * sin(radial_t * 5.0 - t * 2.5) * 1.4,
			dir.y * 5.2 - dir.x * cos(radial_t * 5.0 - t * 2.5) * 1.4
		) + vec2(warp_n * 1.8 - t * 1.5, radial_t * 3.2);

		float f_a = fbm2d(cloud_p);
		float f_b = fbm2d(cloud_p * 1.65 + vec2(8.4, -5.2));
		float wisp_a = pow(1.0 - abs(f_a * 2.0 - 1.0), cloud_thinness);
		float wisp_b = pow(1.0 - abs(f_b * 2.0 - 1.0), cloud_thinness + 0.6);

		float wave_mod = 0.72 + 0.28 * sin(ang * 5.0 + radial_t * 7.5 - t * 3.2 + warp_n * 3.0);
		float falloff = 1.0 - smoothstep(0.0, 1.0, radial_t);
		float density = (wisp_a * 0.72 + wisp_b * 0.45) * wave_mod * cloud_intensity * (0.25 + 0.90 * falloff) - radial_t * 0.24 + dith;

		if (density < 0.20) {
			discard;
		}

		vec4 r_col = rad_outer;
		if (density > 0.56) {
			r_col = rad_hot;
		} else if (density > 0.36) {
			r_col = rad_mid;
		}
		COLOR = r_col;
	}
}