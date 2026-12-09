shader_type canvas_item;

// ============================================================================
// Chunk-Based Soft-Poly Asteroid Shader with UV Specular Cracks & Craters
// - Soft-edged polyhedral chunk facets baked in TEXTURE (no soccer-ball grid)
// - Progressive fault-line cracks + perpendicular crack-wall UV normals in crack_map
// - Specular light reflections along fracture lips + Godot 4 NORMAL_MAP support
// - Origin-locked craters & 1x1 PixelPlanets dithering (100% consistent after split)
// ============================================================================

group_uniforms Color_Ramp_And_Dither;
uniform bool use_color_ramp = false;
uniform sampler2D color_ramp : source_color, filter_nearest, repeat_disable;
uniform int color_steps : hint_range(2, 8) = 3;

// Default 3-tone screenshot palette (active when use_color_ramp is OFF)
uniform vec4 color_shadow : source_color = vec4(0.208, 0.133, 0.149, 1.0);    // #352226
uniform vec4 color_mid : source_color = vec4(0.498, 0.220, 0.196, 1.0);       // #7F3832
uniform vec4 color_highlight : source_color = vec4(0.871, 0.631, 0.400, 1.0); // #DEA166

uniform float shadow_border : hint_range(0.05, 0.55) = 0.27;
uniform float highlight_border : hint_range(0.45, 0.98) = 0.79;
uniform float dither_band_width : hint_range(0.0, 0.45) = 0.22;

group_uniforms Soft_Poly_And_UV_Craters;
uniform float facet_normal_strength : hint_range(0.3, 2.0) = 1.15;
uniform float hill_scale : hint_range(0.008, 0.05) = 0.020;
uniform float hill_bump : hint_range(0.0, 2.0) = 0.55;
uniform float crater_chance : hint_range(0.0, 1.0) = 0.46;
uniform float crater_cell_size : hint_range(24.0, 96.0) = 52.0;
uniform float crater_depth : hint_range(0.0, 2.5) = 1.35;
uniform float crater_rim_strength : hint_range(0.0, 1.2) = 0.45;
uniform float crater_cavity_ao : hint_range(0.0, 0.6) = 0.26;
uniform float light_elevation : hint_range(0.15, 1.5) = 0.55;

group_uniforms Progressive_Specular_Cracks;
uniform bool has_crack_map = false;
uniform sampler2D crack_map : filter_nearest, repeat_disable;
uniform vec4 crack_trough_color : source_color = vec4(0.09, 0.05, 0.07, 1.0);
uniform vec4 crack_specular_color : source_color = vec4(1.0, 0.89, 0.72, 1.0);
// How strongly crack wall UVs tilt the surface normal to catch light
uniform float crack_bevel_strength : hint_range(0.2, 3.0) = 1.65;
// Specular gleam intensity & tightness on sunlit fractured rock lips
uniform float crack_specular_strength : hint_range(0.0, 2.0) = 0.95;
uniform float crack_shininess : hint_range(4.0, 48.0) = 16.0;

// Driven per-asteroid on its duplicated ShaderMaterial by asteroid.gd
uniform float seed = 1.0;
uniform float render_half_size = 128.0;
uniform float art_pixel_world = 4.0;
uniform vec2 pattern_origin_offset = vec2(0.0, 0.0);
uniform float light_angle = -0.785398;

varying vec2 v_light_dir_local;
varying vec4 v_modulate;

mat2 rot2d(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, s), vec2(-s, c));
}

float hash12(vec2 p, float s) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031 + vec3(s * 0.137, s * 0.293, s * 0.419));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p, float s) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973) + vec3(s * 0.173, s * 0.311, s * 0.487));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float value_noise(vec2 p, float s) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float a = hash12(i, s);
	float b = hash12(i + vec2(1.0, 0.0), s);
	float c = hash12(i + vec2(0.0, 1.0), s);
	float d = hash12(i + vec2(1.0, 1.0), s);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(a, b, u.x) + (c - a) * u.y * (1.0 - u.x) + (d - b) * u.x * u.y;
}

float rock_hills(vec2 p, float s) {
	vec2 q = rot2d(0.73 + s * 0.41) * p;
	float n1 = value_noise(q, s + 2.1);
	float n2 = value_noise(rot2d(1.1) * (q * 1.95), s + 7.3);
	return n1 * 0.68 + n2 * 0.32;
}

vec3 eval_craters_uv(vec2 pat_pos, float s, float edge_height) {
	float c_size = max(crater_cell_size, 18.0);
	mat2 c_rot = rot2d(s * 1.83 + 0.55);
	mat2 c_rot_inv = rot2d(-(s * 1.83 + 0.55));

	vec2 p = c_rot * (pat_pos / c_size);
	vec2 n = floor(p);

	vec2 best_n = vec2(0.0);
	float best_ao = 0.0;
	float best_u = 99.0;

	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 cell_id = n + vec2(float(i), float(j));
			if (hash12(cell_id + vec2(17.3, 41.9), s + 31.0) > crater_chance) {
				continue;
			}

			vec2 pt = 0.22 + 0.56 * hash22(cell_id, s + 31.0);
			vec2 center_local = c_rot_inv * ((cell_id + pt) * c_size);
			float r_world = mix(0.24, 0.40, hash12(cell_id + vec2(63.1, 13.7), s + 31.0)) * c_size;

			float ell = mix(0.82, 1.0, hash12(cell_id + vec2(9.2, 55.4), s + 31.0));
			vec2 rel = c_rot * (pat_pos - center_local);
			vec2 crater_uv = vec2(rel.x, rel.y / ell) / max(r_world, 1.0);
			float u = length(crater_uv);

			if (u < 1.28 && u < best_u) {
				best_u = u;
				vec2 uv_dir_rot = (u > 0.0001) ? (crater_uv / u) : vec2(0.0);
				vec2 uv_dir = c_rot_inv * uv_dir_rot;

				if (u < 1.0) {
					float slope = smoothstep(0.12, 0.90, u) * crater_depth;
					best_n = -uv_dir * slope;
					best_ao = (1.0 - u * u) * crater_cavity_ao;
				} else {
					float rt = (u - 1.0) / 0.28;
					float rim_slope = sin(rt * 3.14159) * (1.0 - rt) * crater_rim_strength;
					best_n = uv_dir * rim_slope;
					best_ao = 0.0;
				}
			}
		}
	}

	float mask = smoothstep(0.16, 0.48, edge_height);
	return vec3(best_n * mask, best_ao * mask);
}

vec3 sample_fallback_palette(float t) {
	if (t < 0.34) {
		return color_shadow.rgb;
	} else if (t < 0.67) {
		return color_mid.rgb;
	}
	return color_highlight.rgb;
}

void vertex() {
	v_modulate = COLOR;

	vec2 axis_x = normalize(MODEL_MATRIX[0].xy);
	vec2 axis_y = normalize(MODEL_MATRIX[1].xy);

	vec2 l_world = vec2(cos(light_angle), sin(light_angle));
	v_light_dir_local = normalize(vec2(dot(l_world, axis_x), dot(l_world, axis_y)));
}

void fragment() {
	// 1. Snap strictly to baked art-pixel centers
	vec2 tex_res = vec2(textureSize(TEXTURE, 0));
	vec2 q_cell = floor(UV * tex_res);
	vec2 q_uv = (q_cell + 0.5) / tex_res;

	vec4 shape_data = texture(TEXTURE, q_uv);
	if (shape_data.a < 0.5) {
		discard;
	}

	float texel_world = max(art_pixel_world, 1.0);
	// Offset into original parent coordinate frame so craters, hills & dither never jump after breaking!
	vec2 q_pos = (q_uv - 0.5) * (render_half_size * 2.0);
	vec2 pat_pos = q_pos + pattern_origin_offset;
	vec2 dither_cell = floor(pat_pos / texel_world);

	// 2. Soft Polyhedral Chunk Normal + Broad Rolling Hills + UV Craters
	vec2 poly_n = (shape_data.rg * 2.0 - 1.0) * facet_normal_strength;
	float edge_height = shape_data.b;

	float h_c = rock_hills(pat_pos * hill_scale, seed);
	float h_x = rock_hills((pat_pos + vec2(texel_world, 0.0)) * hill_scale, seed);
	float h_y = rock_hills((pat_pos + vec2(0.0, texel_world)) * hill_scale, seed);
	vec2 hill_n = -vec2(h_x - h_c, h_y - h_c) * (hill_bump * 10.0);

	vec3 crater = eval_craters_uv(pat_pos, seed, edge_height);

	// 3. Sample Progressive Crack Map (depth, crack-wall UV normal, per-chunk albedo bias)
	float crack_val = 0.0;
	vec2 crack_wall_n = vec2(0.0);
	float chunk_albedo_bias = 0.0;

	if (has_crack_map) {
		vec4 cdata = texture(crack_map, q_uv);
		crack_val = cdata.r;
		crack_wall_n = cdata.gb * 2.0 - 1.0;
		chunk_albedo_bias = cdata.a - 0.5;
	}

	// Tilt surface normal sharply along cracked walls so fractured lips reflect starlight & Light2D
	float wall_mask = smoothstep(0.10, 0.50, crack_val) * (1.0 - smoothstep(0.68, 0.88, crack_val));
	vec3 normal = normalize(vec3(
		poly_n.x + hill_n.x + crater.x + crack_wall_n.x * crack_bevel_strength * smoothstep(0.08, 0.45, crack_val),
		poly_n.y + hill_n.y + crater.y + crack_wall_n.y * crack_bevel_strength * smoothstep(0.08, 0.45, crack_val),
		1.0
	));

	// Output full 3D normal (facets + craters + crack lips) for Godot PointLight2D / DirectionalLight2D
	NORMAL_MAP = vec3(normal.x, -normal.y, max(normal.z, 0.15)) * 0.5 + 0.5;

	// 4. Directional UV Starlight + Specular Reflection on Cracked Rock Walls
	vec3 light_dir = normalize(vec3(v_light_dir_local, light_elevation));
	float ndotl = clamp((dot(normal, light_dir) + 0.14) / 1.14, 0.0, 1.0);

	vec3 half_vec = normalize(light_dir + vec3(0.0, 0.0, 1.0));
	float crack_spec = pow(max(dot(normal, half_vec), 0.0), crack_shininess) * crack_specular_strength * wall_mask;

	float shade = ndotl + (h_c - 0.5) * 0.14 + chunk_albedo_bias - crater.z + crack_spec * 0.45;
	shade = clamp((shade - shadow_border) / max(highlight_border - shadow_border, 0.05), 0.0, 0.9999);

	// 5. Localized PixelPlanets 1x1 Checkerboard Dithering across Color Ramp Bands
	int steps = use_color_ramp ? color_steps : 3;
	float bands = float(steps - 1);
	float scaled = shade * bands;
	float base_idx = floor(scaled);
	float frac = fract(scaled);

	float checker = mod(dither_cell.x + dither_cell.y, 2.0);
	float half_d = dither_band_width * 0.5;

	float final_idx = base_idx;
	if (frac > 0.5 + half_d) {
		final_idx = base_idx + 1.0;
	} else if (frac > 0.5 - half_d) {
		final_idx = base_idx + checker;
	}
	final_idx = clamp(final_idx, 0.0, bands);

	float ramp_u = (final_idx + 0.5) / float(steps);
	vec3 base_rgb = use_color_ramp
		? texture(color_ramp, vec2(ramp_u, 0.5)).rgb
		: sample_fallback_palette(ramp_u);

	// 6. Composite Deep Fracture Trough + Specular Glint on Sunlit Crack Lips
	float trough_mask = step(0.68, crack_val);
	vec3 final_rgb = mix(base_rgb, crack_trough_color.rgb, trough_mask);
	final_rgb = mix(final_rgb, crack_specular_color.rgb, clamp(crack_spec * 0.65, 0.0, 0.85) * (1.0 - trough_mask));

	COLOR = vec4(final_rgb * v_modulate.rgb, v_modulate.a);
}