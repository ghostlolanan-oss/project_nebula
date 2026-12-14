shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Planet V2 - Silver-Gray Moon with Flush Craters & Crisp Pixel Outline
// Matches planet_v2 outline, lighting elevation, and TestGrid uniform conventions
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 180.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 11.4;
uniform float outline_width_px : hint_range(1.0, 12.0, 0.5) = 3.0;
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.012;

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.72;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.44;
uniform float light_border_3 : hint_range(-0.5, 1.0) = 0.18;
uniform float light_border_4 : hint_range(-0.5, 1.0) = -0.06;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.16) = 0.055;

group_uniforms Flush_Craters_And_Regolith;
uniform float crater_scale : hint_range(2.0, 12.0) = 4.6;
uniform float crater_density : hint_range(0.1, 1.0) = 0.55;
uniform float crater_depth : hint_range(0.0, 1.0) = 0.42;
uniform float crater_floor_darken : hint_range(0.0, 0.30) = 0.09;
uniform float micro_crater_strength : hint_range(0.0, 1.0) = 0.42;
uniform float maria_scale : hint_range(1.0, 8.0) = 2.6;
uniform float maria_amount : hint_range(0.0, 0.45) = 0.16;

group_uniforms Palette_Outline;
uniform vec4 outline_lit : source_color = vec4(0.290, 0.314, 0.376, 1.0);  // #4a5060 cool lit slate outline
uniform vec4 outline_dark : source_color = vec4(0.086, 0.094, 0.125, 1.0); // #161820 deep space outline

group_uniforms Palette_Moon;
uniform vec4 color1 : source_color = vec4(0.894, 0.914, 0.945, 1.0); // #e4e9f1 silver highlight
uniform vec4 color2 : source_color = vec4(0.690, 0.722, 0.773, 1.0); // #b0b8c5 bright regolith
uniform vec4 color3 : source_color = vec4(0.478, 0.510, 0.569, 1.0); // #7a8291 mid lunar gray
uniform vec4 color4 : source_color = vec4(0.282, 0.306, 0.365, 1.0); // #484e5d shaded slate
uniform vec4 color5 : source_color = vec4(0.129, 0.141, 0.184, 1.0); // #21242f deep terminator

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

float fbm3d(vec3 p) {
	float val = 0.0;
	float amp = 0.55;
	for (int i = 0; i < 3; i++) {
		val += amp * noise3d(p);
		p = p * 2.07 + vec3(13.1, 7.4, 5.9);
		amp *= 0.45;
	}
	return val;
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

void eval_craters(
	vec3 pos,
	float scale,
	float density,
	float seed_offset,
	out vec3 out_slope,
	out float out_ao
) {
	vec3 sp = pos * scale;
	vec3 cell = floor(sp);

	out_slope = vec3(0.0);
	out_ao = 0.0;
	float best_age = -1.0;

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
				if (radial_dist < 0.001 || abs(radial_dist - scale) > 0.72) {
					continue;
				}

				vec3 center = (voxel_pt / radial_dist) * scale;
				float radius = mix(0.24, 0.56, hash13(id + vec3(seed_offset + 19.7)));

				vec3 diff = sp - center;
				float dist = length(diff);
				if (dist >= radius) {
					continue;
				}

				if (rnd.w > best_age) {
					best_age = rnd.w;
					float d = dist / radius;

					vec3 tangent = diff - pos * dot(diff, pos);
					float t_len = length(tangent);
					vec3 slope_dir = t_len > 0.0001 ? tangent / t_len : vec3(0.0);

					// Flush profile: flat floor, crisp recessed inner wall, zero raised outer rim
					float wall_slope = smoothstep(0.54, 0.82, d) * smoothstep(1.0, 0.90, d);
					float floor_shade = smoothstep(1.0, 0.84, d) * (0.50 + 0.50 * smoothstep(0.35, 0.82, d));

					out_slope = -slope_dir * wall_slope;
					out_ao = floor_shade;
				}
			}
		}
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

	// Unified planet_v2 light direction
	vec2 raw_light = light_origin - vec2(0.5);
	vec2 light_2d = (length(raw_light) > 0.0001) ? normalize(raw_light) : vec2(-0.7071, -0.7071);
	vec3 light_dir = normalize(vec3(light_2d, light_elevation));

	// Crisp planet_v2 pixel outline ring
	if (d_circle > inner_r) {
		vec2 rim_dir = normalize(uv - vec2(0.5));
		float rim_lit = dot(rim_dir, light_2d);
		COLOR = (rim_lit > 0.15) ? outline_lit : outline_dark;
	} else {
		vec2 p = (uv - 0.5) / inner_r;
		float z = sqrt(max(0.0, 1.0 - dot(p, p)));
		vec3 screen_normal = normalize(vec3(p, z));

		float spin = TIME * roll_speed;
		vec3 tilted_pos = vec3(rot2(screen_normal.xy, rotation), screen_normal.z);
		vec3 pos = rotate_y(tilted_pos, spin);

		vec3 tilted_light = vec3(rot2(light_dir.xy, rotation), light_dir.z);
		vec3 local_light = rotate_y(tilted_light, spin);

		vec3 slope_main;
		float ao_main;
		eval_craters(pos, crater_scale, crater_density, seed * 17.31, slope_main, ao_main);

		vec3 slope_micro = vec3(0.0);
		float ao_micro = 0.0;
		if (micro_crater_strength > 0.01) {
			eval_craters(pos, crater_scale * 2.15, crater_density * 0.45, seed * 43.17 + 7.1, slope_micro, ao_micro);
		}

		float base_ndotl = dot(pos, local_light);
		float lit_mask = smoothstep(-0.28, 0.20, base_ndotl);

		vec3 total_slope = (slope_main + slope_micro * (0.55 * micro_crater_strength)) * crater_depth * lit_mask;
		vec3 perturbed_normal = normalize(pos + total_slope);
		float lit = dot(perturbed_normal, local_light);

		// Subtle dark lunar maria
		float maria_n = fbm3d(pos * maria_scale + vec3(seed * 9.7));
		float maria = smoothstep(0.48, 0.68, maria_n) * maria_amount;
		lit -= maria;

		// Subtle darkening inside flush crater basins so head-on craters stay readable
		float total_ao = max(ao_main, ao_micro * 0.65 * micro_crater_strength);
		lit -= total_ao * crater_floor_darken;

		if (should_dither) {
			lit += bayer_2x2(cell) * dither_strength;
		}

		vec4 col = color5;
		if (lit > light_border_1) {
			col = color1;
		} else if (lit > light_border_2) {
			col = color2;
		} else if (lit > light_border_3) {
			col = color3;
		} else if (lit > light_border_4) {
			col = color4;
		}

		COLOR = col;
	}
}