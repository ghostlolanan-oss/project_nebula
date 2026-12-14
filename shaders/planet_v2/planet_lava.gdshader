shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Planet V2 - 2.5D/3D Rugged Volcanic Fissures Planet Shader (Jagged Variant)
// True 3D spherical rotation & tangent-space normal perturbation matching
// planet_moon / planet_mercury / planet_ice: craggy angular volcanic rock,
// steep carved cliff walls dropping into jagged lightning-branching magma
// fissures, anti-blink pixel width floor, and 3-shade pixel outline.
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 180.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 6.8;
uniform float outline_width_px : hint_range(1.0, 12.0, 0.5) = 3.0;
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.015;
uniform float pulse_speed : hint_range(0.0, 2.0, 0.05) = 0.30;

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.72;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.44;
uniform float light_border_3 : hint_range(-0.5, 1.0) = 0.16;
uniform float light_border_4 : hint_range(-0.5, 1.0) = -0.06;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.2) = 0.055;

group_uniforms Jagged_Lava_Fissures;
uniform float bolt_scale : hint_range(1.2, 6.0, 0.1) = 2.1;
uniform float bolt_jaggedness : hint_range(0.2, 2.2, 0.05) = 0.95;
uniform float vein_width : hint_range(0.02, 0.16, 0.004) = 0.072;
uniform float min_line_width_px : hint_range(1.0, 5.0, 0.25) = 1.85; // Prevents 0.5-1px blinking cracks
uniform float branch_reach : hint_range(0.2, 1.2, 0.05) = 0.80;
uniform float cliff_bevel_depth : hint_range(0.0, 1.0, 0.02) = 0.62;  // Steep 3D chasm walls
uniform float crust_scale : hint_range(2.0, 14.0, 0.5) = 4.6;
uniform float crust_ruggedness : hint_range(0.0, 1.0, 0.02) = 0.48;  // Craggy basalt relief
uniform float ember_rim_glow : hint_range(0.0, 0.5, 0.02) = 0.22;    // Warm glow on carved chasm lips
uniform int octaves : hint_range(1, 4) = 3;

group_uniforms Palette_Crust;
uniform vec4 crust_highlight : source_color = vec4(0.510, 0.306, 0.329, 1.0); // #824e54 sunlit jagged ridge
uniform vec4 crust_light : source_color = vec4(0.369, 0.220, 0.263, 1.0);     // #5e3843 lit volcanic rock
uniform vec4 crust_mid : source_color = vec4(0.231, 0.141, 0.188, 1.0);       // #3b2430 mid basalt
uniform vec4 crust_dark : source_color = vec4(0.133, 0.086, 0.129, 1.0);      // #221621 shaded obsidian
uniform vec4 crust_deep : source_color = vec4(0.071, 0.043, 0.078, 1.0);      // #120b14 deep terminator

group_uniforms Palette_Lava;
uniform vec4 lava_core : source_color = vec4(1.000, 0.969, 0.745, 1.0); // #fff7be incandescent heart
uniform vec4 lava_hot : source_color = vec4(1.000, 0.859, 0.380, 1.0);  // #ffdb61 bright molten gold
uniform vec4 lava_mid : source_color = vec4(0.980, 0.396, 0.173, 1.0);  // #fa652c vivid magma orange
uniform vec4 lava_cool : source_color = vec4(0.678, 0.153, 0.235, 1.0); // #ad273c cooling crimson edge

group_uniforms Palette_Outline;
uniform vec4 outline_light : source_color = vec4(0.961, 0.486, 0.224, 1.0); // #f57c39
uniform vec4 outline_mid : source_color = vec4(0.498, 0.173, 0.227, 1.0);   // #7f2c3a
uniform vec4 outline_dark : source_color = vec4(0.098, 0.055, 0.098, 1.0);  // #190e19
uniform float outline_light_border : hint_range(0.0, 1.0) = 0.64;
uniform float outline_shadow_border : hint_range(0.0, 1.0) = 0.30;

// Exact orthonormal 3D rotations for angular branching directions
const mat3 FORK_ROT_1 = mat3(
	vec3(0.80, 0.48, 0.36),
	vec3(-0.60, 0.64, 0.48),
	vec3(0.00, -0.60, 0.80)
);
const mat3 FORK_ROT_2 = mat3(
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

// Sharp linear 3D value noise produces jagged, faceted volcanic kinks
float jagged_noise3d(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);

	float n000 = hash13(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash13(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash13(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash13(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash13(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash13(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash13(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash13(i + vec3(1.0, 1.0, 1.0));

	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);

	return mix(mix(nx00, nx10, f.y), mix(nx01, nx11, f.y), f.z);
}

float lightning_field3d(vec3 p, int octs) {
	float val = 0.0;
	float amp = 0.56;
	for (int i = 0; i < 4; i++) {
		if (i >= octs) break;
		val += (jagged_noise3d(p) - 0.5) * amp;
		p = FORK_ROT_1 * p * 2.12 + vec3(13.7, 7.3, 19.1);
		amp *= 0.50;
	}
	return val;
}

// Craggy ridged volcanic basalt heightfield
float rugged_crust3d(vec3 p) {
	float v = 0.0;
	float amp = 0.58;
	for (int i = 0; i < 3; i++) {
		float n = jagged_noise3d(p);
		float ridge = 1.0 - abs(n * 2.0 - 1.0);
		v += ridge * ridge * amp;
		p = FORK_ROT_2 * p * 2.15 + vec3(9.1, 14.3, 5.7);
		amp *= 0.48;
	}
	return v;
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

// Evaluates (trunk_field, fork1_field, fork2_field, rugged_rock_height) at a 3D sphere point
vec4 eval_lava_fields(vec3 pos, vec3 s_off) {
	vec3 wq = pos * (bolt_scale * 1.35) + s_off;
	vec3 warp = vec3(
		lightning_field3d(wq, 2),
		lightning_field3d(wq + vec3(9.4, 5.2, 3.1), 2),
		lightning_field3d(wq + vec3(3.7, 14.1, 8.6), 2)
	) * bolt_jaggedness;

	vec3 bp = pos * bolt_scale + warp + s_off * 0.35;

	float f_trunk = lightning_field3d(bp, octaves);
	float f_b1 = lightning_field3d(FORK_ROT_1 * (bp * 2.05) + vec3(4.7, 11.3, 6.2), min(octaves, 3));
	float f_b2 = lightning_field3d(FORK_ROT_2 * (bp * 3.65) + vec3(15.2, 6.8, 12.4), 2);
	float h_rock = rugged_crust3d(pos * crust_scale + s_off * 0.6);

	return vec4(f_trunk, f_b1, f_b2, h_rock);
}

// Converts a signed 3D fissure field + tangent gradient into an anti-blink mask and bevel slope
void process_branch(
	float f_val, vec3 g_3d, vec3 dp_x, vec3 dp_y,
	float val_width, float min_px_w, float gate,
	out float out_mask, out vec3 out_bevel_slope, out float out_bevel_amt
) {
	float f_abs = abs(f_val);
	float grad_px = clamp(length(vec2(dot(g_3d, dp_x), dot(g_3d, dp_y))), 0.004, 0.55);
	float dist_px = f_abs / grad_px;

	float hw_px = max(val_width / grad_px, min_px_w * 0.72);
	out_mask = (1.0 - smoothstep(0.0, hw_px, dist_px)) * gate;

	// Steep carved cliff bevel just outside the molten edge
	float bevel_inner = hw_px * 0.72;
	float bevel_outer = hw_px + max(2.8, hw_px * 1.15);
	float b_profile = smoothstep(bevel_outer, hw_px, dist_px) * smoothstep(bevel_inner * 0.2, hw_px * 0.95, dist_px) * gate;

	float g_len = length(g_3d);
	vec3 g_dir = (g_len > 0.0001) ? (g_3d / g_len) : vec3(0.0);
	float sgn = (f_val >= 0.0) ? 1.0 : -1.0;

	// Tilt cliff normal inward toward the fissure chasm
	out_bevel_slope = -g_dir * sgn * b_profile;
	out_bevel_amt = b_profile;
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

		// Orthogonal tangent frame on the sphere for clean 3D finite differences
		vec3 up_ref = (abs(pos.y) < 0.9) ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
		vec3 t1 = normalize(cross(up_ref, pos));
		vec3 t2 = cross(pos, t1);
		float eps = 0.014;

		vec3 s_off = vec3(seed * 3.7, seed * 6.1, seed * 2.9);
		vec4 f0 = eval_lava_fields(pos, s_off);
		vec4 f1 = eval_lava_fields(normalize(pos + t1 * eps), s_off);
		vec4 f2 = eval_lava_fields(normalize(pos + t2 * eps), s_off);

		// Exact 1-pixel inward screen displacements in 3D sphere space (for anti-blink width)
		float px_p = 1.0 / max(pixels * inner_r, 8.0);
		vec2 p_dx = p + vec2((p.x > 0.0) ? -px_p : px_p, 0.0);
		vec2 p_dy = p + vec2(0.0, (p.y > 0.0) ? -px_p : px_p);
		vec3 sn_dx = normalize(vec3(p_dx, sqrt(max(0.0, 1.0 - dot(p_dx, p_dx)))));
		vec3 sn_dy = normalize(vec3(p_dy, sqrt(max(0.0, 1.0 - dot(p_dy, p_dy)))));
		vec3 dp_x = rotate_y(vec3(rot2(sn_dx.xy, rotation), sn_dx.z), spin) - pos;
		vec3 dp_y = rotate_y(vec3(rot2(sn_dy.xy, rotation), sn_dy.z), spin) - pos;

		// Tangent gradients for primary trunk, secondary forks, tertiary cracks, and rugged crust
		vec3 g_trunk = ((f1.x - f0.x) * t1 + (f2.x - f0.x) * t2) / eps;
		vec3 g_b1    = ((f1.y - f0.y) * t1 + (f2.y - f0.y) * t2) / eps;
		vec3 g_b2    = ((f1.z - f0.z) * t1 + (f2.z - f0.z) * t2) / eps;
		vec3 g_rock  = ((f1.w - f0.w) * t1 + (f2.w - f0.w) * t2) / eps;

		float trunk_halo = 1.0 - smoothstep(0.0, 0.28 * branch_reach, abs(f0.x));
		float b1_gate = smoothstep(0.08, 0.32, trunk_halo);
		float b1_halo = (1.0 - smoothstep(0.0, 0.22 * branch_reach, abs(f0.y))) * trunk_halo;
		float parent_halo = max(trunk_halo * 0.88, b1_halo);
		float b2_gate = smoothstep(0.14, 0.38, parent_halo);

		float trunk_mask, b1_mask, b2_mask;
		vec3 trunk_slope, b1_slope, b2_slope;
		float trunk_bev, b1_bev, b2_bev;

		process_branch(f0.x, g_trunk, dp_x, dp_y, vein_width * 0.72, min_line_width_px * 1.25, 1.0, trunk_mask, trunk_slope, trunk_bev);
		process_branch(f0.y, g_b1, dp_x, dp_y, vein_width * 0.52 * (0.45 + 0.55 * trunk_halo), min_line_width_px * 1.05, b1_gate, b1_mask, b1_slope, b1_bev);
		process_branch(f0.z, g_b2, dp_x, dp_y, vein_width * 0.38 * (0.50 + 0.50 * parent_halo), min_line_width_px, b2_gate, b2_mask, b2_slope, b2_bev);

		float bolt = max(trunk_mask, max(b1_mask * 0.84, b2_mask * 0.68));
		float bevel_amt = max(trunk_bev, max(b1_bev * 0.75, b2_bev * 0.55));

		float base_ndotl = dot(pos, local_light);
		float lit_mask = smoothstep(-0.28, 0.22, base_ndotl);

		vec4 final_col;
		if (bolt > 0.16) {
			// Self-luminous molten fissures with subtle thermal pulsing
			float pulse = 0.06 * sin(TIME * pulse_speed * 3.0 + pos.x * 9.0 + pos.y * 7.0 + pos.z * 5.0);
			float heat = bolt * mix(0.84, 1.14, clamp(base_ndotl, 0.0, 1.0)) + pulse + dith * 0.45;

			if (heat > 0.82) {
				final_col = lava_core;
			} else if (heat > 0.56) {
				final_col = lava_hot;
			} else if (heat > 0.28) {
				final_col = lava_mid;
			} else {
				final_col = lava_cool;
			}
		} else {
			// Rugged jagged volcanic crust + steep carved chasm bevel normals
			vec3 cliff_slope = (trunk_slope + b1_slope * 0.70 + b2_slope * 0.45) * cliff_bevel_depth;
			vec3 rock_slope = clamp(-g_rock * 0.28, vec3(-0.85), vec3(0.85)) * crust_ruggedness;

			vec3 perturbed_normal = normalize(pos + (cliff_slope + rock_slope) * lit_mask);
			float lit = dot(perturbed_normal, local_light);

			// Height-based cavity shading accentuates jagged volcanic crags
			lit += (f0.w - 0.52) * (0.26 * crust_ruggedness);
			// Warm molten underglow bouncing off the immediate carved fissure walls
			lit += bevel_amt * ember_rim_glow * (0.55 + 0.45 * (1.0 - clamp(base_ndotl, 0.0, 1.0)));
			lit += dith;

			if (lit > light_border_1) {
				final_col = crust_highlight;
			} else if (lit > light_border_2) {
				final_col = crust_light;
			} else if (lit > light_border_3) {
				final_col = crust_mid;
			} else if (lit > light_border_4) {
				final_col = crust_dark;
			} else {
				final_col = crust_deep;
			}
		}

		COLOR = final_col;
	}
}