shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Planet V2 - 2.5D/3D Rocky Planet Shader (Warm Bronze + Red Mars Presets)
// True 3D spherical rotation & tangent-space normal perturbation: recessed
// bowls + raised crater rims, 3D carved rilles & scarps, 3-shade outline.
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 150.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 5.2;
uniform float outline_width_px : hint_range(1.0, 12.0, 0.5) = 3.0;
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.015;

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.70;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.42;
uniform float light_border_3 : hint_range(-0.5, 1.0) = 0.16;
uniform float light_border_4 : hint_range(-0.5, 1.0) = -0.06;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.2) = 0.06;

group_uniforms Surface_Features;
uniform float rille_scale : hint_range(1.5, 12.0) = 3.4;
uniform float rille_warp : hint_range(0.2, 3.0) = 1.45;
uniform float rille_cutoff : hint_range(0.35, 0.80) = 0.58;
uniform float rille_depth : hint_range(0.0, 1.0) = 0.42;
uniform float crater_scale : hint_range(2.0, 12.0) = 4.9;
uniform float crater_density : hint_range(0.1, 1.0) = 0.56;
uniform float crater_strength : hint_range(0.0, 1.0) = 0.48;
uniform float crater_rim_height : hint_range(0.0, 1.0) = 0.58;
uniform float micro_crater_strength : hint_range(0.0, 1.0) = 0.45;
uniform int octaves : hint_range(1, 5) = 3;

group_uniforms Palette_Preset;
// 0 = Custom / Default (Warm Bronze-Sand Rocky)
// 1 = Red Mars (Dusty Iron-Oxide Terracotta)
uniform int palette_preset : hint_range(0, 1) = 0;

group_uniforms Palette_Surface;
uniform vec4 rock_highlight : source_color = vec4(0.914, 0.788, 0.604, 1.0); // #e9c99a sunlit bronze-sand
uniform vec4 rock_lit : source_color = vec4(0.737, 0.533, 0.369, 1.0);       // #bc885e warm iron-ochre
uniform vec4 rock_mid : source_color = vec4(0.467, 0.306, 0.263, 1.0);       // #774e43 scorched copper-umber
uniform vec4 rock_dark : source_color = vec4(0.231, 0.149, 0.180, 1.0);      // #3b262e deep plum-charcoal
uniform vec4 rock_deep : source_color = vec4(0.114, 0.071, 0.098, 1.0);      // #1d1219 deep terminator shadow

group_uniforms Palette_Outline;
uniform vec4 outline_light : source_color = vec4(0.941, 0.824, 0.651, 1.0);  // #f0d2a6
uniform vec4 outline_mid : source_color = vec4(0.549, 0.353, 0.278, 1.0);    // #8c5a47
uniform vec4 outline_dark : source_color = vec4(0.145, 0.090, 0.122, 1.0);   // #25171f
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

float fbm3d(vec3 p, int octs) {
	float val = 0.0;
	float amp = 0.55;
	for (int i = 0; i < 5; i++) {
		if (i >= octs) break;
		val += amp * noise3d(p);
		p = p * 2.06 + vec3(13.1, 7.4, 5.9);
		amp *= 0.45;
	}
	return val;
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

void get_rocky_palette(
	out vec4 r0, out vec4 r1, out vec4 r2, out vec4 r3, out vec4 r4,
	out vec4 o0, out vec4 o1, out vec4 o2
) {
	if (palette_preset == 1) {
		// Red Mars (rusty terracotta / dusty Martian iron-oxide highlands)
		r0 = vec4(0.929, 0.545, 0.369, 1.0); // #ed8b5e sunlit Martian dust peak
		r1 = vec4(0.769, 0.329, 0.216, 1.0); // #c45437 warm iron-oxide red
		r2 = vec4(0.525, 0.188, 0.157, 1.0); // #863028 rust canyon umber
		r3 = vec4(0.271, 0.102, 0.118, 1.0); // #451a1e deep Martian shadow
		r4 = vec4(0.125, 0.047, 0.071, 1.0); // #200c12 nightside basalt
		o0 = vec4(0.961, 0.620, 0.435, 1.0); // #f59e6f warm Martian rim
		o1 = vec4(0.612, 0.239, 0.184, 1.0); // #9c3d2f mid rust rim
		o2 = vec4(0.145, 0.055, 0.082, 1.0); // #250e15 dark rim
	} else {
		// 0 = Default Warm Bronze-Sand
		r0 = rock_highlight; r1 = rock_lit; r2 = rock_mid; r3 = rock_dark; r4 = rock_deep;
		o0 = outline_light; o1 = outline_mid; o2 = outline_dark;
	}
}

float eval_rille_height(vec3 pos, out float in_rille_out) {
	vec3 s_off = vec3(seed * 4.3, seed * 7.1, seed * 2.9);
	vec3 q = pos * rille_scale + s_off;
	float w1 = fbm3d(q, min(octaves, 3));
	float w2 = noise3d(q * 1.35 + vec3(8.3, 4.1, 11.7));

	vec3 warped = pos * (rille_scale * 0.58) + vec3(w1 - 0.5, w2 - 0.5, (w1 - w2) * 0.6) * rille_warp + s_off * 0.5;
	float r_n = fbm3d(warped, octaves);

	float trough = smoothstep(rille_cutoff - 0.08, rille_cutoff + 0.07, r_n);
	in_rille_out = trough;

	return (w1 - 0.5) * 0.22 - trough * 0.65;
}

void eval_mercury_craters(
	vec3 pos,
	float scale,
	float density,
	float rim_amp,
	float seed_offset,
	out vec3 out_slope,
	out float out_ao,
	out float out_rim_lift
) {
	vec3 sp = pos * scale;
	vec3 cell = floor(sp);

	out_slope = vec3(0.0);
	out_ao = 0.0;
	out_rim_lift = 0.0;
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
				float radius = mix(0.22, 0.52, hash13(id + vec3(seed_offset + 19.7)));

				vec3 diff = sp - center;
				float dist = length(diff);
				if (dist >= radius * 1.28) {
					continue;
				}

				if (rnd.w > best_age) {
					best_age = rnd.w;
					float d = dist / radius;

					vec3 tangent = diff - pos * dot(diff, pos);
					float t_len = length(tangent);
					vec3 slope_dir = t_len > 0.0001 ? tangent / t_len : vec3(0.0);

					float inner_wall = smoothstep(0.45, 0.84, d) * smoothstep(1.02, 0.90, d);
					float outer_rim = smoothstep(0.94, 1.06, d) * smoothstep(1.28, 1.06, d) * rim_amp;

					out_slope = slope_dir * (outer_rim - inner_wall);
					out_ao = smoothstep(1.00, 0.80, d) * (0.52 + 0.48 * smoothstep(0.25, 0.82, d));
					out_rim_lift = smoothstep(0.84, 1.00, d) * smoothstep(1.18, 1.00, d) * rim_amp;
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

	vec4 r0, r1, r2, r3, r4;
	vec4 o0, o1, o2;
	get_rocky_palette(r0, r1, r2, r3, r4, o0, o1, o2);

	vec2 raw_light = light_origin - vec2(0.5);
	vec2 light_2d = (length(raw_light) > 0.0001) ? normalize(raw_light) : vec2(-0.7071, -0.7071);
	vec3 light_dir = normalize(vec3(light_2d, light_elevation));

	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;

	if (d_circle > inner_r) {
		vec2 rim_dir = normalize(uv - vec2(0.5) + vec2(0.0001));
		float rim_lit = dot(rim_dir, light_2d) * 0.5 + 0.5 + dith * 0.6;
		vec4 out_col = o2;
		if (rim_lit > outline_light_border) {
			out_col = o0;
		} else if (rim_lit > outline_shadow_border) {
			out_col = o1;
		}
		COLOR = out_col;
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
		float rim_main;
		eval_mercury_craters(pos, crater_scale, crater_density, crater_rim_height, seed * 17.31, slope_main, ao_main, rim_main);

		vec3 slope_micro = vec3(0.0);
		float ao_micro = 0.0;
		float rim_micro = 0.0;
		if (micro_crater_strength > 0.01) {
			eval_mercury_craters(pos, crater_scale * 2.15, crater_density * 0.46, crater_rim_height * 0.45, seed * 43.17 + 7.1, slope_micro, ao_micro, rim_micro);
		}

		vec3 up_ref = (abs(pos.y) < 0.9) ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
		vec3 t1 = normalize(cross(up_ref, pos));
		vec3 t2 = cross(pos, t1);
		float eps = 0.018;

		float in_rille;
		float dummy_r;
		float h0 = eval_rille_height(pos, in_rille);
		float h1 = eval_rille_height(normalize(pos + t1 * eps), dummy_r);
		float h2 = eval_rille_height(normalize(pos + t2 * eps), dummy_r);
		vec3 slope_rille = clamp(-((h1 - h0) * t1 + (h2 - h0) * t2) / max(eps * 2.8, 0.01), vec3(-1.0), vec3(1.0));

		float base_ndotl = dot(pos, local_light);
		float lit_mask = smoothstep(-0.28, 0.22, base_ndotl);

		vec3 crater_slope = (slope_main + slope_micro * (0.55 * micro_crater_strength)) * crater_strength;
		vec3 total_slope = (crater_slope + slope_rille * rille_depth) * lit_mask;
		vec3 perturbed_normal = normalize(pos + total_slope);
		float lit = dot(perturbed_normal, local_light);

		float regolith = fbm3d(pos * 2.4 + vec3(seed * 6.7), 3);
		lit += (regolith - 0.5) * 0.14;

		float total_ao = max(ao_main, ao_micro * 0.60 * micro_crater_strength);
		lit -= total_ao * (crater_strength * 0.22);
		lit -= in_rille * (rille_depth * 0.26);
		lit += max(rim_main, rim_micro * 0.5) * 0.07 * smoothstep(0.10, 0.75, base_ndotl);

		lit += dith;

		vec4 final_col = r4;
		if (lit > light_border_1) {
			final_col = r0;
		} else if (lit > light_border_2) {
			final_col = r1;
		} else if (lit > light_border_3) {
			final_col = r2;
		} else if (lit > light_border_4) {
			final_col = r3;
		}

		COLOR = final_col;
	}
}