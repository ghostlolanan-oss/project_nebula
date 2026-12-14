shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Neutron Star Version 2 (Magnetar) - Refined 3D Oblong Dipole Coils & Arcs
// Draws IN FRONT of star_neutron_magnetar.gdshader (z_index = 2):
//   - Balanced 6 main oblong dipole arches + 4 unbroken crisp white field lines
//   - Guaranteed minimum pixel thickness so no arc shatters or blinks at edge-on
//   - Proper 3D depth priority (front arcs clearly cross over rear arcs)
//   - Traveling pole-to-pole plasma surges + bright white & light-indigo shading
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(32.0, 1024.0, 2.0) = 300.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.22;
uniform float seed : hint_range(1.0, 100.0) = 19.3;
uniform float star_radius : hint_range(0.10, 0.28, 0.01) = 0.18;

group_uniforms Revolving_Oblong_Coils;
uniform float revolve_speed : hint_range(-0.4, 0.4, 0.005) = 0.055;
uniform float axis_tilt : hint_range(0.08, 0.55, 0.01) = 0.24;
uniform float polar_stretch : hint_range(1.0, 2.0, 0.05) = 1.52;
uniform float coil_thickness : hint_range(0.003, 0.016, 0.0005) = 0.0072;
uniform float thin_arc_scale : hint_range(0.25, 0.75, 0.02) = 0.52;
uniform float side_thickness_boost : hint_range(0.0, 1.5, 0.05) = 0.72;
uniform float wave_speed : hint_range(0.0, 1.5, 0.02) = 0.24;
uniform float inner_wave_depth : hint_range(0.0, 3.5, 0.05) = 1.45;
uniform float surge_strength : hint_range(0.0, 1.0, 0.05) = 0.45;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.14) = 0.055;

group_uniforms Palette_Two_Light_Shades;
uniform vec4 col_pole_white : source_color = vec4(0.980, 0.996, 1.000, 0.98);   // #faffff blazing white core & poles
uniform vec4 col_light_indigo : source_color = vec4(0.545, 0.580, 1.000, 0.92); // #8b94ff bright light indigo plasma

const float PI_VAL = 3.14159265;

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.49, seed * 2.27), vec2(127.1, 311.7))) * 43758.5453123);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);

	float a = rand(i);
	float b = rand(i + vec2(1.0, 0.0));
	float c = rand(i + vec2(0.0, 1.0));
	float d = rand(i + vec2(1.0, 1.0));

	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

vec2 rot2(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, -s), vec2(s, c)) * v;
}

vec2 rotate_uv(vec2 coord, float angle) {
	return rot2(coord - 0.5, angle) + 0.5;
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

// Returns vec3(mask, shade_grad, z_view) for depth-aware front-over-back compositing
vec3 eval_oblong_coil(
	vec2 rel, float d, float px, float phi0, float u_c, float pole_y,
	float t_rev, float t_wave, float cos_t, float sin_t,
	float n_spatial, float n_detail, float phase_id, bool is_thin_white
) {
	float inv_s = 1.0 / polar_stretch;
	float py_s = pole_y * inv_s;
	float R_u = sqrt(u_c * u_c + py_s * py_s);
	float R_y = R_u * polar_stretch;

	if (d > u_c + max(R_u, R_y) + 0.04) {
		return vec3(0.0, 0.0, -10.0);
	}

	float phi = phi0 + t_rev;
	float s_phi = sin(phi);
	float c_phi = cos(phi);

	vec2 C = vec2(u_c * s_phi, u_c * c_phi * sin_t);
	vec2 A = vec2(R_u * s_phi, R_u * c_phi * sin_t);
	vec2 B = vec2(0.0, R_y * cos_t);

	float theta_max = PI_VAL - atan(py_s, u_c);
	vec2 q = rel - C;

	// Singularity-free initial angle estimate
	float th = 0.0;
	if (abs(s_phi) > 0.06) {
		float ca = q.x / A.x;
		float sb = (q.y - ca * A.y) / B.y;
		th = clamp(atan(sb, ca), -theta_max, theta_max);
	} else {
		float sb = clamp(q.y / B.y, -1.0, 1.0);
		float t1 = asin(sb);
		float t2 = clamp((sb >= 0.0 ? PI_VAL - t1 : -PI_VAL - t1), -theta_max, theta_max);
		vec2 e1 = A * cos(t1) + B * sin(t1) - q;
		vec2 e2 = A * cos(t2) + B * sin(t2) - q;
		th = (dot(e1, e1) <= dot(e2, e2)) ? t1 : t2;
	}

	// 3 Newton-Raphson iterations for razor-smooth closest point along the curve
	for (int iter = 0; iter < 3; iter++) {
		float c_th = cos(th);
		float s_th = sin(th);
		vec2 offset = A * c_th + B * s_th;
		vec2 err = offset - q;
		vec2 dp = -A * s_th + B * c_th;
		float gp = dot(err, dp);
		float gpp = dot(dp, dp) - dot(err, offset);
		th = clamp(th - gp / max(gpp, 0.0001), -theta_max, theta_max);
	}

	float c_th = cos(th);
	float s_th = sin(th);
	vec2 offset = A * c_th + B * s_th;
	vec2 p = C + offset;
	vec2 dp = -A * s_th + B * c_th;
	vec2 T = dp / max(length(dp), 0.00001);
	vec2 N = vec2(T.y, -T.x);

	if (dot(N, offset) < 0.0) {
		N = -N;
	}

	vec2 diff = rel - p;
	float sd = dot(diff, N);
	float td = dot(diff, T);

	float norm_th = abs(th) / theta_max; // 0 at equator, 1 at poles
	float pole_pin = smoothstep(0.0, 0.30, 1.0 - norm_th);
	float pole_factor = smoothstep(0.24, 1.0, norm_th);

	// 3D depth for smooth occlusion & front-vs-back visual hierarchy
	float u = u_c + R_u * c_th;
	float y3 = R_y * s_th;
	float z_view = -y3 * sin_t + (u * c_phi) * cos_t;

	// Traveling plasma energy surge streaming from pole to pole
	float surge = pow(0.5 + 0.5 * sin(th * 2.2 - t_wave * 4.2 + phase_id), 3.0) * surge_strength;

	float side_boost = 1.0 + side_thickness_boost * abs(s_phi);
	float base_thick = coil_thickness * side_boost * (0.80 + 0.25 * (1.0 - pole_factor) + 0.20 * surge);

	float outer_half;
	float inner_half;
	if (is_thin_white) {
		// Guaranteed >= 1.15 px solid half-width floor so thin white arcs never shatter into dots
		base_thick = max(base_thick * thin_arc_scale, px * 1.10);
		outer_half = base_thick * 0.92;
		float w_thin = 0.5 + 0.5 * sin(th * 6.0 - t_wave * 2.2 + phase_id);
		inner_half = base_thick * (0.88 + 0.32 * w_thin * pole_pin);
	} else {
		base_thick = max(base_thick, px * 1.55);
		// Taut outer magnetic edge + graceful undulating inner plasma ribbon
		outer_half = max(base_thick * (0.68 + 0.06 * sin(th * 3.0 - t_wave * 1.4 + phase_id)), px * 1.05);
		float w1 = 0.5 + 0.5 * sin(th * 5.0 - t_wave * 2.3 + phase_id);
		float w2 = 0.5 + 0.5 * sin(th * 9.0 + t_wave * 1.6 + phase_id * 1.7);
		float inner_wave = clamp(w1 * 0.50 + w2 * 0.22 + n_spatial * 0.32 + (n_detail - 0.5) * 0.18, 0.0, 1.0);
		inner_half = max(base_thick * (0.58 + inner_wave_depth * inner_wave * pole_pin), px * 1.05);
	}

	float radial_norm = (sd >= 0.0) ? (sd / outer_half) : (-sd / inner_half);
	float nd = length(vec2(radial_norm, td / max(base_thick, px)));
	float mask = smoothstep(1.0, 0.22, nd);

	// True 3D occlusion against the magnetar sphere
	if (d < star_radius * 0.99) {
		float z_front = smoothstep(-0.02, 0.03, z_view);
		mask *= z_front;
	}

	float grad_val = 1.0;
	if (!is_thin_white) {
		// Crisp white core near poles, outer rim, front-facing segments, and active surges
		float core_stripe = smoothstep(0.65, 0.0, abs(sd) / max(outer_half, px));
		float depth_lit = smoothstep(-0.14, 0.16, z_view);
		grad_val = clamp(
			pole_factor * 0.72
			+ core_stripe * (0.28 + 0.22 * depth_lit)
			+ surge * 0.42
			+ (n_detail - 0.5) * 0.08,
			0.0,
			1.0
		);
		// Rear-half belly subtly favors bright light indigo for clean 3D layering
		grad_val *= mix(0.76, 1.0, depth_lit);
	} else {
		// Thin arcs blaze pure white on the front and dip lightly on the back side
		grad_val = mix(0.68, 1.0, smoothstep(-0.18, 0.08, z_view));
	}

	return vec3(mask, grad_val, z_view);
}

void combine_coil(vec3 res, inout float best_mask, inout float best_grad, inout float best_z) {
	if (res.x < 0.35) {
		return;
	}
	if (best_mask < 0.35 || res.z > best_z - 0.015) {
		best_mask = max(best_mask, res.x);
		best_grad = res.y;
		best_z = res.z;
	}
}

void fragment() {
	vec2 cell = floor(UV * pixels);
	vec2 uv = (cell + 0.5) / pixels;
	vec2 uv_rot = rotate_uv(uv, rotation);

	vec2 rel = uv_rot - vec2(0.5);
	float d = length(rel);
	if (d > 0.495) {
		discard;
	}

	float px = 1.0 / pixels;
	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;
	float t_rev = TIME * revolve_speed;
	float t_rev_thin = TIME * (revolve_speed * 1.15);
	float t_wave = TIME * wave_speed;
	float cos_t = cos(axis_tilt);
	float sin_t = sin(axis_tilt);
	float pole_y = star_radius * 0.95;

	float n_spatial = value_noise(rel * 8.5 + vec2(t_wave * 0.45, -t_wave * 0.55));
	float n_detail = value_noise(rel * 15.0 + vec2(-t_wave * 0.55, t_wave * 0.38) + vec2(n_spatial * 1.1));

	float best_mask = 0.0;
	float best_grad = 0.0;
	float best_z = -10.0;
	vec3 res;

	// --- 6 well-spaced main oblong dipole coils (3 inner/mid + 3 wide outer) ---
	res = eval_oblong_coil(rel, d, px, 0.25, 0.075, pole_y, t_rev, t_wave, cos_t, sin_t, n_spatial, n_detail, 1.1, false);
	combine_coil(res, best_mask, best_grad, best_z);
	res = eval_oblong_coil(rel, d, px, 2.35, 0.088, pole_y, t_rev, t_wave, cos_t, sin_t, n_spatial, n_detail, 2.6, false);
	combine_coil(res, best_mask, best_grad, best_z);
	res = eval_oblong_coil(rel, d, px, 4.45, 0.070, pole_y, t_rev, t_wave, cos_t, sin_t, n_spatial, n_detail, 4.2, false);
	combine_coil(res, best_mask, best_grad, best_z);

	res = eval_oblong_coil(rel, d, px, 1.25, 0.155, pole_y, t_rev, t_wave, cos_t, sin_t, n_spatial, n_detail, 6.4, false);
	combine_coil(res, best_mask, best_grad, best_z);
	res = eval_oblong_coil(rel, d, px, 3.35, 0.172, pole_y, t_rev, t_wave, cos_t, sin_t, n_spatial, n_detail, 8.1, false);
	combine_coil(res, best_mask, best_grad, best_z);
	res = eval_oblong_coil(rel, d, px, 5.45, 0.145, pole_y, t_rev, t_wave, cos_t, sin_t, n_spatial, n_detail, 9.8, false);
	combine_coil(res, best_mask, best_grad, best_z);

	// --- 4 unbroken thin pure-white outer/interleaved dipole field lines ---
	res = eval_oblong_coil(rel, d, px, 0.72, 0.118, pole_y, t_rev_thin, t_wave, cos_t, sin_t, n_spatial, n_detail, 12.3, true);
	combine_coil(res, best_mask, best_grad, best_z);
	res = eval_oblong_coil(rel, d, px, 2.28, 0.192, pole_y, t_rev_thin, t_wave, cos_t, sin_t, n_spatial, n_detail, 14.1, true);
	combine_coil(res, best_mask, best_grad, best_z);
	res = eval_oblong_coil(rel, d, px, 3.85, 0.125, pole_y, t_rev_thin, t_wave, cos_t, sin_t, n_spatial, n_detail, 16.5, true);
	combine_coil(res, best_mask, best_grad, best_z);
	res = eval_oblong_coil(rel, d, px, 5.40, 0.186, pole_y, t_rev_thin, t_wave, cos_t, sin_t, n_spatial, n_detail, 18.7, true);
	combine_coil(res, best_mask, best_grad, best_z);

	float edge_fade = 1.0 - smoothstep(0.455, 0.495, d);
	if (best_mask * edge_fade < 0.35) {
		discard;
	}

	float g = clamp(best_grad + dith, 0.0, 1.0);
	COLOR = (g > 0.56) ? col_pole_white : col_light_indigo;
}