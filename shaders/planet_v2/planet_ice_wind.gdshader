shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Planet V2 - 2.5D/3D Glacial Plateaus & Ice Mountains Planet Shader
// Completely covered in solid ice & snow (zero ocean or dark fissures):
// true 3D spherical rotation with steep-walled flat-top ice plateaus,
// sharp ridged alpine ice mountain ranges, tangent-space 3D cliff & ridge
// lighting, frosted sky-ice palette, and 3-shade pixel outline.
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 180.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 12.4;
uniform float outline_width_px : hint_range(1.0, 12.0, 0.5) = 3.0;
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.015;

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.72;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.44;
uniform float light_border_3 : hint_range(-0.5, 1.0) = 0.18;
uniform float light_border_4 : hint_range(-0.5, 1.0) = -0.06;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.2) = 0.055;

group_uniforms Ice_Plateaus_And_Mountains;
uniform float plateau_scale : hint_range(1.2, 6.0, 0.1) = 2.4;        // Size of flat-top ice plateaus
uniform float plateau_cutoff : hint_range(0.35, 0.70, 0.01) = 0.50;   // Lower = broader ice tablelands
uniform float plateau_cliff_sharpness : hint_range(0.015, 0.12, 0.005) = 0.038; // Smaller = steeper cliff walls
uniform float plateau_relief : hint_range(0.0, 1.2, 0.02) = 0.58;     // 3D cliff wall lighting contrast
uniform float mountain_scale : hint_range(2.0, 10.0, 0.1) = 4.6;      // Ridged alpine peak density
uniform float mountain_coverage : hint_range(0.25, 0.75, 0.01) = 0.48;// Lower = more widespread ranges
uniform float mountain_relief : hint_range(0.0, 1.4, 0.02) = 0.76;    // 3D peak & ridge slope contrast
uniform float frost_drift_strength : hint_range(0.0, 0.25, 0.01) = 0.06;
uniform int octaves : hint_range(1, 5) = 4;

group_uniforms Palette_Solid_Ice;
// Cool frosted sky-ice / periwinkle-glacier palette (distinct from turquoise cracked ice)
uniform vec4 ice_peak : source_color = vec4(0.878, 0.961, 1.000, 1.0); // #e0f5ff sunlit snow crest & cliff lip
uniform vec4 ice_lit : source_color = vec4(0.627, 0.882, 0.969, 1.0);  // #a0e1f7 bright frosted sky-ice
uniform vec4 ice_mid : source_color = vec4(0.380, 0.659, 0.851, 1.0);  // #61a8d9 glacier blue
uniform vec4 ice_dark : source_color = vec4(0.212, 0.388, 0.620, 1.0); // #36639e shaded ice slope
uniform vec4 ice_deep : source_color = vec4(0.102, 0.180, 0.365, 1.0); // #1a2e5d deep glacial shadow

group_uniforms Palette_Outline;
uniform vec4 outline_light : source_color = vec4(0.753, 0.941, 0.996, 1.0); // #c0f0fe
uniform vec4 outline_mid : source_color = vec4(0.294, 0.569, 0.788, 1.0);   // #4b91c9
uniform vec4 outline_dark : source_color = vec4(0.075, 0.125, 0.263, 1.0);  // #132043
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

// Sharp alpine ridged multifractal for glacial mountain peaks & spines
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

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

// Evaluates vec3(plateau_height, mountain_height, frost_grain) on the 3D sphere
vec3 eval_ice_terrain(vec3 pos, vec3 s_off) {
	// Gentle 3D domain warp for natural curved ice-shelf escarpments
	vec3 w_q = pos * 1.85 + s_off;
	vec3 warp = vec3(
		noise3d(w_q) - 0.5,
		noise3d(w_q + vec3(7.3, 13.1, 4.9)) - 0.5,
		noise3d(w_q + vec3(15.2, 3.8, 11.4)) - 0.5
	) * 0.55;

	// 1. Two-tier flat-top glacial plateaus (level tableland tops + steep cliff rims)
	float p_raw = fbm3d(pos * plateau_scale + warp + s_off * 0.45, min(octaves, 3));
	float w_edge = max(plateau_cliff_sharpness, 0.012);
	float tier1 = smoothstep(plateau_cutoff - w_edge, plateau_cutoff + w_edge, p_raw);
	float tier2 = smoothstep(plateau_cutoff + 0.14 - w_edge * 0.9, plateau_cutoff + 0.14 + w_edge * 0.9, p_raw);
	float plateau_h = tier1 * 0.58 + tier2 * 0.42;

	// 2. Sharp ridged alpine ice mountain chains (clustered in distinct ranges so plateaus stay flat)
	float range_env = fbm3d(pos * 1.95 + s_off + vec3(19.4, 5.7, 11.2), 2);
	float range_mask = smoothstep(mountain_coverage - 0.08, mountain_coverage + 0.18, range_env);

	// Keep the highest flat plateau mesas crisp and flat while letting peaks rise from plains & flanks
	float flat_keep = 1.0 - tier2 * 0.72 - tier1 * (1.0 - tier2) * 0.25;
	float mtn_ridges = ridged_fbm3d(pos * mountain_scale + warp * 0.65 + s_off * 0.7 + vec3(4.2, 9.8, 2.1), octaves);
	float mtn_h = pow(clamp(mtn_ridges, 0.0, 1.0), 1.35) * range_mask * clamp(flat_keep, 0.18, 1.0);

	// 3. Subtle wind-packed snow drift grain across flat plains & plateau tops
	float frost = fbm3d(pos * vec3(5.2, 9.5, 5.2) + warp * 0.4 + s_off * 0.2, 2);

	return vec3(plateau_h, mtn_h, frost);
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

		// Orthogonal 3D tangent frame for finite-difference cliff & peak normals
		vec3 up_ref = (abs(pos.y) < 0.9) ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
		vec3 t1 = normalize(cross(up_ref, pos));
		vec3 t2 = cross(pos, t1);
		float eps = 0.014;

		vec3 s_off = vec3(seed * 3.7, seed * 5.9, seed * 2.3);
		vec3 h0 = eval_ice_terrain(pos, s_off);
		vec3 h1 = eval_ice_terrain(normalize(pos + t1 * eps), s_off);
		vec3 h2 = eval_ice_terrain(normalize(pos + t2 * eps), s_off);

		// Separate plateau cliff slope & sharp mountain ridge slope so both read cleanly
		vec3 g_plateau = ((h1.x - h0.x) * t1 + (h2.x - h0.x) * t2) / eps;
		vec3 g_mtn     = ((h1.y - h0.y) * t1 + (h2.y - h0.y) * t2) / eps;
		vec3 g_frost   = ((h1.z - h0.z) * t1 + (h2.z - h0.z) * t2) / eps;

		vec3 slope_plateau = clamp(-g_plateau * 0.14, vec3(-1.15), vec3(1.15)) * plateau_relief;
		vec3 slope_mtn     = clamp(-g_mtn * 0.24, vec3(-1.15), vec3(1.15)) * mountain_relief;
		vec3 slope_frost   = clamp(-g_frost * 0.08, vec3(-0.30), vec3(0.30)) * frost_drift_strength;

		float base_ndotl = dot(pos, local_light);
		float lit_mask = smoothstep(-0.28, 0.22, base_ndotl);

		vec3 perturbed_normal = normalize(pos + (slope_plateau + slope_mtn + slope_frost) * lit_mask);
		float lit = dot(perturbed_normal, local_light);

		// Subtle elevation lift keeps sunlit flat plateau tops & high alpine peaks crisp
		float elev_lift = (h0.x * 0.08 + h0.y * 0.18) * smoothstep(-0.15, 0.55, base_ndotl);
		// Subtle frost drift variation across the flat ice plains
		float frost_tone = (h0.z - 0.5) * frost_drift_strength;

		// Slight contact darkening right at the foot of steep plateau cliffs
		float cliff_steepness = clamp(length(g_plateau) * 0.055, 0.0, 1.0);
		float cliff_foot_ao = cliff_steepness * (1.0 - smoothstep(0.05, 0.42, h0.x)) * 0.12;

		lit = lit + elev_lift + frost_tone - cliff_foot_ao + dith;

		vec4 final_col = ice_deep;
		if (lit > light_border_1) {
			final_col = ice_peak;
		} else if (lit > light_border_2) {
			final_col = ice_lit;
		} else if (lit > light_border_3) {
			final_col = ice_mid;
		} else if (lit > light_border_4) {
			final_col = ice_dark;
		}

		COLOR = final_col;
	}
}