shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Planet V2 - 2.5D/3D Red Dwarf Star Shader
// True 3D spherical Y-axis rotation & analytical convective dome shading:
//   - Boiling 3D Worley supergranules with fiery sinking intergranular lanes
//     and churning dark crimson magnetic sunspots (zero polar pinching/seams)
//   - Organic boiling chromospheric limb brightening into a crisp white outline
//   - Seam-free 3D radially erupting outer plasma flares & circular corona puffs
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(32.0, 1024.0, 2.0) = 220.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 4.2;
uniform float star_radius : hint_range(0.20, 0.44, 0.01) = 0.34;
uniform float outline_width_px : hint_range(1.0, 14.0, 0.5) = 3.5;

group_uniforms Animation_And_Photosphere;
uniform float anim_speed : hint_range(0.0, 0.5, 0.005) = 0.035;
uniform float roll_speed : hint_range(-0.3, 0.3, 0.005) = 0.022;
uniform float blob_scale : hint_range(3.0, 14.0, 0.2) = 5.4;          // 3D convective supergranule density
uniform float granule_relief : hint_range(0.0, 1.2, 0.02) = 0.65;     // 3D bubbling dome depth on plasma cells
uniform float sunspot_amount : hint_range(0.0, 0.6, 0.02) = 0.24;     // Churning dark magnetic cool pockets
uniform int octaves : hint_range(1, 4) = 3;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.15) = 0.055;

group_uniforms Outer_Corona_Ejections;
uniform float corona_reach : hint_range(0.04, 0.20, 0.005) = 0.14;
uniform float corona_density : hint_range(3.0, 14.0, 1.0) = 6.0;
uniform float flare_intensity : hint_range(0.0, 1.5, 0.05) = 0.96;

group_uniforms Palette_Body;
uniform vec4 col_0 : source_color = vec4(1.000, 0.965, 0.678, 1.0);   // #fff6ad pale yellow-white hot core
uniform vec4 col_1 : source_color = vec4(1.000, 0.824, 0.298, 1.0);   // #ffd24c bright solar yellow
uniform vec4 col_2 : source_color = vec4(1.000, 0.549, 0.141, 1.0);   // #ff8c24 vivid fiery orange
uniform vec4 col_3 : source_color = vec4(0.851, 0.282, 0.078, 1.0);   // #d94814 deep burnt orange
uniform vec4 col_4 : source_color = vec4(0.541, 0.122, 0.043, 1.0);   // #8a1f0b dark crimson trough / sunspot

group_uniforms Palette_Outline_And_Corona;
uniform vec4 outline_col : source_color = vec4(1.000, 0.988, 0.945, 1.0);  // #fffcf1 crisp hot white
uniform vec4 corona_hot : source_color = vec4(1.000, 0.902, 0.451, 1.0);   // #ffe673 yellow corona core
uniform vec4 corona_mid : source_color = vec4(1.000, 0.502, 0.125, 1.0);   // #ff8020 orange corona puff
uniform vec4 corona_outer : source_color = vec4(0.820, 0.220, 0.063, 1.0); // #d13810 outer red-orange flare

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
		p = OCT_ROT * p * 2.02 + vec3(11.7, 23.4, 7.1);
		amp *= 0.45;
	}
	return val;
}

// Single-pass animated 3D Worley convective cells returning:
//   out_f1   : distance to bubbling granule center (0 = hot rising dome peak)
//   out_seam : distance to intergranular lane (0 = dark sinking plasma boundary)
//   out_r1   : vector from sample to granule center (gives free 3D dome slope)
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

// Seamless 3D outward-drifting circular corona puffs (zero polar/atan seam)
float corona_puffs(vec2 dir, float radial_t, float t, vec3 s_off) {
	float acc = 0.0;
	float base_scale = max(corona_density * 0.48, 1.5);

	for (int layer = 0; layer < 3; layer++) {
		float lf = float(layer);
		float speed_m = 1.45 + lf * 0.42;
		float rad_m = base_scale * (0.95 + lf * 0.34);

		// Sample along a circular ring extruded radially outward in 3D space
		vec3 p = vec3(dir * rad_m, radial_t * (2.1 + lf * 0.65) - t * speed_m + lf * 3.7) + s_off * (0.4 + lf * 0.2);
		vec3 id = floor(p);
		vec3 f = fract(p);

		// Soft 3x3 angular-radial neighborhood in XY/Z for smooth unbroken circular blobs
		vec3 rnd = hash33(id + vec3(lf * 13.7));
		vec3 center = 0.24 + 0.52 * rnd;
		float d_blob = length(f - center);
		float r_blob = mix(0.24, 0.44, hash13(id + vec3(lf * 29.1 + 4.3)));
		acc += smoothstep(r_blob + 0.16, r_blob * 0.30, d_blob) * (0.72 + 0.28 * rnd.z);
	}
	return acc * 0.52;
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
	float max_r = min(star_radius + corona_reach, 0.495);

	if (d > max_r) {
		discard;
	}

	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;
	float t = TIME * anim_speed;
	vec3 s_off = vec3(seed * 3.7, seed * 6.1, seed * 2.9);

	if (d <= inner_r) {
		// True 3D spherical photosphere rotating seamlessly around the Y-axis
		vec2 p = rel / inner_r;
		float z = sqrt(max(0.0, 1.0 - dot(p, p)));
		vec3 screen_normal = normalize(vec3(p, z));

		float spin = TIME * roll_speed;
		vec3 pos = rotate_y(screen_normal, spin);
		vec3 local_view = rotate_y(vec3(0.0, 0.0, 1.0), spin);

		// Slow churning 3D convective warp
		float t_boil = t * 8.5;
		vec3 w_q = pos * 2.8 + s_off + vec3(0.0, t * 0.65, -t * 0.55);
		vec3 warp = vec3(
			fbm3d(w_q, 2) - 0.5,
			fbm3d(w_q + vec3(7.3, 13.1, 4.9), 2) - 0.5,
			fbm3d(w_q + vec3(15.2, 3.8, 11.4), 2) - 0.5
		) * 0.58;

		// Primary 3D bubbling Worley supergranules + fine boiling sub-granulation
		float f1, seam;
		vec3 r1;
		worley_convection3d(pos * blob_scale + warp + s_off * 0.4, t_boil, f1, seam, r1);
		float fine_boil = fbm3d(pos * (blob_scale * 1.95) - warp * 0.75 + s_off * 0.8 + vec3(t * 0.9, -t * 0.7, 0.0), octaves);

		// Convective dome heat: blazing rising centers + crisp sinking intergranular lanes
		float dome = 1.0 - smoothstep(0.05, 0.92, f1);
		float lane_mask = smoothstep(0.0, 0.24, seam);
		float plasma = clamp(dome * 0.72 + fine_boil * 0.34, 0.0, 1.0) * mix(0.62, 1.05, lane_mask);

		// Tactile 2.5D/3D bubbling dome depth using view-angle shading against the cell slope
		vec3 dome_tan = -(r1 - pos * dot(r1, pos));
		float dt_len = length(dome_tan);
		vec3 bubble_slope = (dt_len > 0.0001) ? (dome_tan / dt_len) * smoothstep(0.05, 0.75, f1) * granule_relief : vec3(0.0);
		vec3 perturbed_n = normalize(pos + bubble_slope * 0.55);
		float dome_3d = dot(perturbed_n, local_view);
		float sphere_depth = (dome_3d - z) * 0.30;

		// Churning dark crimson magnetic sunspot pockets
		float spot_n = fbm3d(pos * 2.35 + warp * 0.55 + s_off + vec3(19.4, 5.1, 11.2), 2);
		float sunspot = smoothstep(0.64, 0.84, spot_n) * sunspot_amount;

		// Organic boiling chromospheric rim (broken by 3D noise so there is no flat circular band)
		float rim_n = (fine_boil - 0.5) * 0.24;
		float limb_curve = smoothstep(0.68, 0.06, z + rim_n * 0.35);
		float limb_glow = limb_curve * 0.26 * (1.0 - sunspot * 0.6);

		float val = plasma * 0.88 + sphere_depth + limb_glow - sunspot + dith;

		vec4 col = col_4;
		if (val > 0.78) {
			col = col_0;
		} else if (val > 0.60) {
			col = col_1;
		} else if (val > 0.42) {
			col = col_2;
		} else if (val > 0.25) {
			col = col_3;
		}
		COLOR = col;
	} else if (d <= star_radius) {
		// Crisp hot-white star outline (Power of Ten style)
		COLOR = outline_col;
	} else {
		// Seam-free outward-erupting plasma flares & circular corona puffs outside the white rim
		vec2 dir = rel / max(d, 0.0001);
		float radial_t = clamp((d - star_radius) / max(corona_reach, 0.001), 0.0, 1.0);

		// Seamless 3D directional flare plumes flowing radially outward
		vec3 flare_p = vec3(dir * 3.4, radial_t * 2.2 - t * 3.0) + s_off * 0.45;
		float flare_warp = fbm3d(flare_p * 0.85 + vec3(0.0, 0.0, t * 1.1), 2);
		float flare_plumes = fbm3d(flare_p + vec3(flare_warp - 0.5, (flare_warp - 0.5) * 0.6, -t * 1.2), octaves);
		float puffs = corona_puffs(dir, radial_t, t, s_off);

		// Smooth radial falloff lets boiling flares peel off the outline into crisp detached puffs
		float falloff = 1.0 - smoothstep(0.0, 1.0, radial_t);
		float edge_fade = smoothstep(1.0, 0.84, radial_t);
		float field = ((puffs * 0.82 + flare_plumes * 0.56) * flare_intensity * (0.34 + 0.86 * falloff) - radial_t * 0.38) * edge_fade + dith;

		if (field < 0.24) {
			discard;
		}

		vec4 c_col = corona_outer;
		if (field > 0.62) {
			c_col = corona_hot;
		} else if (field > 0.41) {
			c_col = corona_mid;
		}
		COLOR = c_col;
	}
}