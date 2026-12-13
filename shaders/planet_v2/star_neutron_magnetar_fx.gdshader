shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Neutron Star Version 2 (Magnetar) - Oblong Oval Coils + Thin White Arcs
// Draws IN FRONT of star_neutron_magnetar.gdshader (z_index = 2):
//   - Vertically protruding oblong 3D oval arches anchored at North & South Poles
//   - Main coils: taut oval outer boundary + undulating wavy inner boundary,
//     thicker from the side, 2-shade blazing white & light indigo (no dark tones)
//   - Secondary arcs: thinner, crisp pure-white oblong field lines revolving
//     alongside the main coils for layered depth
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(32.0, 1024.0, 2.0) = 300.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.22;
uniform float seed : hint_range(1.0, 100.0) = 19.3;
uniform float star_radius : hint_range(0.10, 0.28, 0.01) = 0.18;

group_uniforms Revolving_Oblong_Coils;
uniform float revolve_speed : hint_range(-0.4, 0.4, 0.005) = 0.055;
uniform float axis_tilt : hint_range(0.08, 0.55, 0.01) = 0.24;
uniform float polar_stretch : hint_range(1.0, 2.0, 0.05) = 1.50;
uniform float coil_thickness : hint_range(0.003, 0.016, 0.0005) = 0.0068;
uniform float thin_arc_scale : hint_range(0.20, 0.70, 0.02) = 0.40;
uniform float side_thickness_boost : hint_range(0.0, 1.5, 0.05) = 0.85;
uniform float wave_speed : hint_range(0.0, 1.5, 0.02) = 0.20;
uniform float inner_wave_depth : hint_range(0.0, 3.5, 0.05) = 1.85;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.14) = 0.06;

group_uniforms Palette_Two_Light_Shades;
uniform vec4 col_pole_white : source_color = vec4(0.980, 0.996, 1.000, 0.98);   // #faffff blazing white
uniform vec4 col_light_indigo : source_color = vec4(0.545, 0.580, 1.000, 0.90); // #8b94ff bright light indigo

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

// Analytical smooth 3D oblong oval arch anchored at North (0, -pole_y) & South (0, +pole_y).
// polar_stretch > 1 elongates the oval vertically out of the poles for tall magnetic lobes.
vec2 eval_oblong_coil(
	vec2 rel, float d, float phi0, float u_c, float pole_y,
	float t_rev, float t_wave, float cos_t, float sin_t,
	float n_spatial, float n_detail, float phase_id, bool is_thin_white
) {
	float inv_s = 1.0 / polar_stretch;
	float py_s = pole_y * inv_s;
	float R_u = sqrt(u_c * u_c + py_s * py_s);
	float R_y = R_u * polar_stretch;

	if (d > u_c + max(R_u, R_y) + 0.035) {
		return vec2(0.0);
	}

	float phi = phi0 + t_rev;
	float s_phi = sin(phi);
	float c_phi = cos(phi);

	// 2D screen projection of the 3D oblong meridian oval: p(th) = C + A*cos(th) + B*sin(th)
	vec2 C = vec2(u_c * s_phi, u_c * c_phi * sin_t);
	vec2 A = vec2(R_u * s_phi, R_u * c_phi * sin_t);
	vec2 B = vec2(0.0, R_y * cos_t);

	float theta_max = PI_VAL - atan(py_s, u_c);
	vec2 q = rel - C;

	// Singularity-free initial angle estimate
	float th = 0.0;
	if (abs(s_phi) > 0.05) {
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

	// 2 Newton-Raphson iterations for exact Euclidean closest point on the oblong oval
	for (int iter = 0; iter < 2; iter++) {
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

	// Guarantee N always points OUTWARD away from the oval center C
	if (dot(N, offset) < 0.0) {
		N = -N;
	}

	vec2 diff = rel - p;
	float sd = dot(diff, N); // > 0 outside the oval, < 0 inside toward the star
	float td = dot(diff, T);

	float norm_th = abs(th) / theta_max; // 0 at equator, 1 at poles
	float pole_pin = smoothstep(0.0, 0.28, 1.0 - norm_th);
	float pole_factor = smoothstep(0.18, 1.0, norm_th);

	float side_boost = 1.0 + side_thickness_boost * abs(s_phi);
	float base_thick = coil_thickness * side_boost * (0.76 + 0.28 * (1.0 - pole_factor));

	float outer_half;
	float inner_half;
	if (is_thin_white) {
		// Thinner crisp white filament with only a delicate inner ripple
		base_thick *= thin_arc_scale;
		outer_half = base_thick * 0.85;
		float w_thin = 0.5 + 0.5 * sin(th * 7.0 - t_wave * 2.1 + phase_id);
		inner_half = base_thick * (0.75 + 0.45 * w_thin * pole_pin);
	} else {
		// Main structural oblong coil: taut outer oval + undulating wavy inner boundary
		outer_half = base_thick * (0.64 + 0.06 * sin(th * 3.0 - t_wave * 1.4 + phase_id));
		float w1 = 0.5 + 0.5 * sin(th * 6.0 - t_wave * 2.4 + phase_id);
		float w2 = 0.5 + 0.5 * sin(th * 11.0 + t_wave * 1.7 + phase_id * 1.9);
		float inner_wave = clamp(w1 * 0.45 + w2 * 0.25 + n_spatial * 0.35 + (n_detail - 0.5) * 0.25, 0.0, 1.0);
		inner_half = base_thick * (0.48 + inner_wave_depth * inner_wave * pole_pin);
	}

	float radial_norm = (sd >= 0.0) ? (sd / outer_half) : (-sd / inner_half);
	float nd = length(vec2(radial_norm, td / max(base_thick, 0.0001)));
	float mask = smoothstep(1.0, 0.18, nd);

	// True 3D occlusion against the magnetar sphere
	float u = u_c + R_u * c_th;
	float y3 = R_y * s_th;
	float z_view = -y3 * sin_t + (u * c_phi) * cos_t;
	if (d < star_radius * 0.99) {
		float z_front = smoothstep(-0.025, 0.035, z_view);
		mask *= z_front;
	}

	float grad_val = 1.0;
	if (!is_thin_white) {
		float outer_rim = smoothstep(-0.45, 0.55, sd / max(base_thick, 0.0001)) * 0.18;
		grad_val = clamp(pole_factor * 0.80 + outer_rim + (n_detail - 0.5) * 0.12, 0.0, 1.0);
	}

	return vec2(mask, grad_val);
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

	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;
	float t_rev = TIME * revolve_speed;
	float t_rev_thin = TIME * (revolve_speed * 1.18);
	float t_wave = TIME * wave_speed;
	float cos_t = cos(axis_tilt);
	float sin_t = sin(axis_tilt);
	float pole_y = star_radius * 0.95;

	// Lightweight spatial noise fields for smooth inner-edge undulation
	float n_spatial = value_noise(rel * 9.0 + vec2(t_wave * 0.45, -t_wave * 0.55));
	float n_detail = value_noise(rel * 16.0 + vec2(-t_wave * 0.60, t_wave * 0.40) + vec2(n_spatial * 1.2));

	float best_mask = 0.0;
	float best_grad = 0.0;
	vec2 res;

	// --- Main oblong oval coils (white poles + light indigo middle, wavy inner edge) ---
	// Inner oblong arches
	res = eval_oblong_coil(rel, d, 0.30, 0.055, pole_y, t_rev, t_wave, cos_t, sin_t, n_spatial, n_detail, 1.1, false);
	if (res.x > best_mask) { best_mask = res.x; best_grad = res.y; }
	res = eval_oblong_coil(rel, d, 2.40, 0.065, pole_y, t_rev, t_wave, cos_t, sin_t, n_spatial, n_detail, 2.3, false);
	if (res.x > best_mask) { best_mask = res.x; best_grad = res.y; }
	res = eval_oblong_coil(rel, d, 4.50, 0.050, pole_y, t_rev, t_wave, cos_t, sin_t, n_spatial, n_detail, 3.7, false);
	if (res.x > best_mask) { best_mask = res.x; best_grad = res.y; }

	// Medium oblong arches
	res = eval_oblong_coil(rel, d, 1.05, 0.115, pole_y, t_rev, t_wave, cos_t, sin_t, n_spatial, n_detail, 4.9, false);
	if (res.x > best_mask) { best_mask = res.x; best_grad = res.y; }
	res = eval_oblong_coil(rel, d, 3.15, 0.128, pole_y, t_rev, t_wave, cos_t, sin_t, n_spatial, n_detail, 6.1, false);
	if (res.x > best_mask) { best_mask = res.x; best_grad = res.y; }
	res = eval_oblong_coil(rel, d, 5.25, 0.105, pole_y, t_rev, t_wave, cos_t, sin_t, n_spatial, n_detail, 7.4, false);
	if (res.x > best_mask) { best_mask = res.x; best_grad = res.y; }

	// Wide outer oblong arches
	res = eval_oblong_coil(rel, d, 0.65, 0.170, pole_y, t_rev, t_wave, cos_t, sin_t, n_spatial, n_detail, 10.2, false);
	if (res.x > best_mask) { best_mask = res.x; best_grad = res.y; }
	res = eval_oblong_coil(rel, d, 2.75, 0.182, pole_y, t_rev, t_wave, cos_t, sin_t, n_spatial, n_detail, 11.6, false);
	if (res.x > best_mask) { best_mask = res.x; best_grad = res.y; }
	res = eval_oblong_coil(rel, d, 4.85, 0.160, pole_y, t_rev, t_wave, cos_t, sin_t, n_spatial, n_detail, 13.1, false);
	if (res.x > best_mask) { best_mask = res.x; best_grad = res.y; }

	// --- Thinner pure-white revolving oblong arcs ---
	res = eval_oblong_coil(rel, d, 0.00, 0.088, pole_y, t_rev_thin, t_wave, cos_t, sin_t, n_spatial, n_detail, 15.3, true);
	if (res.x > 0.42) { best_mask = max(best_mask, res.x); best_grad = 1.0; }
	res = eval_oblong_coil(rel, d, 1.55, 0.145, pole_y, t_rev_thin, t_wave, cos_t, sin_t, n_spatial, n_detail, 16.7, true);
	if (res.x > 0.42) { best_mask = max(best_mask, res.x); best_grad = 1.0; }
	res = eval_oblong_coil(rel, d, 2.95, 0.098, pole_y, t_rev_thin, t_wave, cos_t, sin_t, n_spatial, n_detail, 18.1, true);
	if (res.x > 0.42) { best_mask = max(best_mask, res.x); best_grad = 1.0; }
	res = eval_oblong_coil(rel, d, 4.15, 0.195, pole_y, t_rev_thin, t_wave, cos_t, sin_t, n_spatial, n_detail, 19.6, true);
	if (res.x > 0.42) { best_mask = max(best_mask, res.x); best_grad = 1.0; }
	res = eval_oblong_coil(rel, d, 5.60, 0.140, pole_y, t_rev_thin, t_wave, cos_t, sin_t, n_spatial, n_detail, 21.2, true);
	if (res.x > 0.42) { best_mask = max(best_mask, res.x); best_grad = 1.0; }

	float edge_fade = 1.0 - smoothstep(0.45, 0.495, d);
	if (best_mask * edge_fade < 0.35) {
		discard;
	}

	// Only the two lightest shades: blazing white & bright light indigo
	float g = clamp(best_grad + dith, 0.0, 1.0);
	COLOR = (g > 0.56) ? col_pole_white : col_light_indigo;
}