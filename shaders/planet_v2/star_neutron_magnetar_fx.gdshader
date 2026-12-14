shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Planet V2 - Magnetar 3D Grouped Revolving Magnetic Arcs (Overlay, z_index = 2)
// Place on a synced Sprite2D IN FRONT of star_neutron_magnetar.gdshader:
//   - All arcs erupt from & converge into both poles at exact 90 degrees
//   - Thin, intensely glowing poles -> thicker, solid, less-glowy centers
//   - Traveling danger highlights adapt to the pole-to-center width/glow ramp
//   - 15 varied-size arcs across asymmetric planes organized into 3 rigid 3D
//     rotating groups (independent speeds) with real front/back star occlusion
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(32.0, 1024.0, 2.0) = 240.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.30;
uniform float seed : hint_range(1.0, 100.0) = 19.2;
uniform float star_radius : hint_range(0.10, 0.36, 0.005) = 0.17;
uniform float fx_canvas_scale : hint_range(1.0, 2.5, 0.05) = 1.65;      // Expands reach of wide outer coils
uniform bool wrap_in_front_of_star = true;                              // True = 3D front wrap; false = keep star clear

group_uniforms Rotating_Arc_Groups;
uniform float revolve_speed : hint_range(-2.0, 2.0, 0.02) = 0.42;       // Master 3D revolution speed
uniform float group_1_speed_mult : hint_range(-2.0, 2.0, 0.02) = 1.00;  // Group 1 (6 mixed arcs) speed multiplier
uniform float group_2_speed_mult : hint_range(-2.0, 2.0, 0.02) = 0.58;  // Group 2 (5 mixed arcs) speed multiplier
uniform float group_3_speed_mult : hint_range(-2.0, 2.0, 0.02) = 0.30;  // Group 3 (4 mixed arcs; negative = counter-spin)
uniform float axis_tilt : hint_range(-0.55, 0.55, 0.02) = 0.22;         // 2.5D perspective pitch of magnetic axis
uniform float arc_span : hint_range(0.6, 1.6, 0.05) = 1.00;             // Overall scale of all arc groups
uniform float arc_twist : hint_range(0.0, 1.5, 0.05) = 0.80;            // Subtle 3D magnetic helicity (0 = flat planes)

group_uniforms Pole_To_Center_Profile;
uniform float arc_pole_width_px : hint_range(0.75, 3.0, 0.05) = 1.20;   // Thin, sharp glowing lines near the poles
uniform float arc_center_width_px : hint_range(1.5, 5.5, 0.1) = 2.85;   // Thicker, denser solid ribbon near equator
uniform float pole_glow_strength : hint_range(0.0, 1.8, 0.05) = 1.05;   // Intense glow near poles fading toward center
uniform float arc_base_alpha : hint_range(0.30, 1.0, 0.02) = 0.88;      // Solid resting ribbon visibility (no dark rim)
uniform float back_arc_dim : hint_range(0.35, 1.0, 0.02) = 0.64;        // Far-side depth darkening for 3D readability
uniform float surge_frequency : hint_range(0.2, 2.5, 0.05) = 0.95;      // How often danger highlights fire along arcs
uniform float surge_speed : hint_range(0.4, 3.0, 0.05) = 1.30;          // Speed of traveling highlights
uniform float surge_boost_px : hint_range(0.0, 1.8, 0.05) = 0.60;       // Width swell as a highlight zips through
uniform float halo_strength : hint_range(0.0, 1.0, 0.02) = 0.40;        // Subtle magnetic rim & polar convergence glow
uniform bool should_dither = true;

group_uniforms Palette_Magnetar_Arcs;
// Luminous pole glow -> calmer solid indigo/periwinkle center (ZERO dark outlines)
uniform vec4 arc_pole_glow_col : source_color = vec4(0.941, 0.969, 1.000, 1.0); // #f0f7ff blazing white-ice polar glow
uniform vec4 arc_back_col : source_color = vec4(0.314, 0.369, 0.800, 1.0);      // #505ecc calmer far-side indigo center
uniform vec4 arc_mid_col : source_color = vec4(0.514, 0.600, 0.945, 1.0);       // #8399f1 solid less-glowy front center
uniform vec4 arc_center_spine : source_color = vec4(0.718, 0.784, 1.000, 1.0);  // #b7c8ff crisp subtle center core
uniform vec4 arc_surge_col : source_color = vec4(1.000, 1.000, 1.000, 1.0);     // #ffffff blazing danger surge core
uniform vec4 arc_surge_sheath : source_color = vec4(0.678, 0.886, 1.000, 1.0);  // #ade2ff electric surge shoulder in thick center
uniform vec4 halo_col : source_color = vec4(0.561, 0.643, 1.000, 1.0);          // #8fa4ff soft polar convergence aura

const float PI_VAL = 3.14159265;

void vertex() {
	vec2 tex_size = 1.0 / TEXTURE_PIXEL_SIZE;
	VERTEX += (UV - vec2(0.5)) * tex_size * (fx_canvas_scale - 1.0);
}

vec2 rot2(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, -s), vec2(s, c)) * v;
}

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

// Evaluates a point on a 90-degree pole-converging 3D magnetic arc at s in [0, 1]:
//   s = 0 -> North Pole (0, +star_radius), exiting vertically (+v) at exact 90 deg
//   s = 0.5 -> Equator (R_eq, 0), broadest & thickest ribbon belly
//   s = 1 -> South Pole (0, -star_radius), entering vertically (+v) at exact 90 deg
vec3 sample_arc_3d(float s, float R_eq, float H_arch, float phi_0, float twist, float c_a, float s_a) {
	float th = s * PI_VAL;
	float st = sin(th);
	float ct = cos(th);
	float st2 = st * st;

	float u = R_eq * st2;
	float v = star_radius * ct + H_arch * (2.0 * st * ct);

	// Azimuth twist vanishes smoothly (value & slope = 0) at both poles, preserving exact 90 deg entry
	float phi = phi_0 + twist * st2;
	float x0 = u * cos(phi);
	float z0 = u * sin(phi);

	float y_proj = v * c_a - z0 * s_a;
	float z_proj = v * s_a + z0 * c_a;
	return vec3(x0, y_proj, z_proj);
}

// Evaluates one 3D magnetic arc: bounding-box reject -> 14-segment search -> local refinement
// -> pole-to-center glow/thickness profile + adapted traveling danger highlight.
void eval_magnetic_arc(
	vec2 rel,
	float R_eq_mult,
	float H_mult,
	float phi_az,
	float raw_twist,
	float arc_id,
	float c_a,
	float s_a,
	float px_step,
	float d_screen,
	float max_r,
	float dith,
	float t_now,
	inout vec3 b_rgb, inout float b_a, inout float b_surge,
	inout vec3 f_rgb, inout float f_a, inout float f_surge
) {
	float R_eq = max(star_radius * 1.24, star_radius * R_eq_mult * arc_span);
	float H_arch = (R_eq - star_radius) * H_mult;
	float twist = raw_twist * arc_twist;

	// Conservative 2D screen bounding-box early reject (keeps 15-arc pass fast on any GPU)
	float max_reach_px = max(arc_center_width_px, arc_pole_width_px) * 0.5 + surge_boost_px + 3.8 * pole_glow_strength + 2.5;
	float bbox_pad = max_reach_px * px_step;

	float c_p = cos(phi_az);
	float twist_pad = abs(twist) * R_eq;
	float x_min = min(0.0, c_p * R_eq) - twist_pad - bbox_pad;
	float x_max = max(0.0, c_p * R_eq) + twist_pad + bbox_pad;
	if (rel.x < x_min || rel.x > x_max) {
		return;
	}

	float y_bound = (star_radius + H_arch) * abs(c_a) + R_eq * abs(s_a) + bbox_pad;
	if (abs(rel.y) > y_bound) {
		return;
	}

	// Stage 1: Coarse 14-segment polyline search along the exact 3D curve
	const int SEGS = 14;
	float inv_segs = 1.0 / float(SEGS);
	float best_d2 = 1e6;
	float best_s = 0.5;
	float best_z = 0.0;

	vec3 prev = sample_arc_3d(0.0, R_eq, H_arch, phi_az, twist, c_a, s_a);
	float prev_s = 0.0;

	for (int i = 1; i <= SEGS; i++) {
		float cur_s = float(i) * inv_segs;
		vec3 cur = sample_arc_3d(cur_s, R_eq, H_arch, phi_az, twist, c_a, s_a);

		vec2 seg = cur.xy - prev.xy;
		float seg_len2 = dot(seg, seg);
		float h = (seg_len2 > 1e-8) ? clamp(dot(rel - prev.xy, seg) / seg_len2, 0.0, 1.0) : 0.0;

		vec2 diff = rel - (prev.xy + seg * h);
		float d2 = dot(diff, diff);
		if (d2 < best_d2) {
			best_d2 = d2;
			best_s = mix(prev_s, cur_s, h);
			best_z = mix(prev.z, cur.z, h);
		}

		prev = cur;
		prev_s = cur_s;
	}

	// Quick reject before fine refinement if pixel is outside max possible arc + glow reach
	float coarse_px = sqrt(best_d2) / px_step;
	if (coarse_px > max_reach_px + 2.0) {
		return;
	}

	// Stage 2: Local 4-subsegment refinement around best_s eliminates all polyline faceting
	float s_lo = max(0.0, best_s - inv_segs);
	float s_hi = min(1.0, best_s + inv_segs);
	float ref_d2 = best_d2;
	float ref_s = best_s;
	float ref_z = best_z;

	vec3 r_prev = sample_arc_3d(s_lo, R_eq, H_arch, phi_az, twist, c_a, s_a);
	float r_prev_s = s_lo;
	for (int j = 1; j <= 4; j++) {
		float r_cur_s = mix(s_lo, s_hi, float(j) * 0.25);
		vec3 r_cur = sample_arc_3d(r_cur_s, R_eq, H_arch, phi_az, twist, c_a, s_a);

		vec2 seg = r_cur.xy - r_prev.xy;
		float seg_len2 = dot(seg, seg);
		float h = (seg_len2 > 1e-8) ? clamp(dot(rel - r_prev.xy, seg) / seg_len2, 0.0, 1.0) : 0.0;

		vec2 diff = rel - (r_prev.xy + seg * h);
		float d2 = dot(diff, diff);
		if (d2 < ref_d2) {
			ref_d2 = d2;
			ref_s = mix(r_prev_s, r_cur_s, h);
			ref_z = mix(r_prev.z, r_cur.z, h);
		}

		r_prev = r_cur;
		r_prev_s = r_cur_s;
	}

	float dist_px = sqrt(ref_d2) / px_step;
	bool is_front = (ref_z >= -0.002);

	// True 3D occlusion behind the magnetar sphere (and optional clear-star override)
	if (!is_front && d_screen < star_radius * 0.99) {
		return;
	}
	if (!wrap_in_front_of_star && d_screen < star_radius * 0.98) {
		return;
	}

	// ------------------------------------------------------------------------
	// Pole-to-Center Profile:
	//   poles (center_t = 0): thin, intensely glowing bright arcs
	//   center (center_t = 1): thicker, dense, less-glowy solid ribbons
	// ------------------------------------------------------------------------
	float eq_t = sin(ref_s * PI_VAL);
	float center_t = pow(clamp(eq_t, 0.0, 1.0), 1.15);
	float pole_t = pow(clamp(1.0 - eq_t, 0.0, 1.0), 1.50);

	// Staggered per-arc danger highlight racing from pole to pole
	float arc_hash_in = arc_id * 17.3 + seed * 3.1;
	float r1 = hash11(arc_hash_in);
	float r2 = hash11(arc_hash_in + 19.4);
	float r3 = hash11(arc_hash_in + 47.9);

	float period = mix(3.8, 7.8, r1) / max(surge_frequency, 0.1);
	float active_frac = clamp(0.26 / max(surge_speed * 0.72, 0.25), 0.11, 0.36);
	float cycle_t = fract(t_now / period + r3);

	float surge = 0.0;
	if (cycle_t < active_frac) {
		float bolt_u = mix(-0.18, 1.18, cycle_t / active_frac);
		float pos_s = (r2 > 0.5) ? ref_s : (1.0 - ref_s);
		float delta = bolt_u - pos_s;

		if (delta > -0.05 && delta < 0.34) {
			float head = exp(-pow(delta / 0.045, 2.0));
			float wake = smoothstep(0.34, 0.0, delta) * smoothstep(-0.05, 0.012, delta);
			float crackle = 0.85 + 0.15 * sin(pos_s * 42.0 - t_now * 26.0 + r1 * 12.0);
			surge = max(head, wake * 0.74) * crackle;
		}
	}

	// Width grows smoothly from sleek glowing pole line -> thicker solid equatorial ribbon
	float local_w = mix(arc_pole_width_px, arc_center_width_px, center_t);
	float eff_hw = (local_w * 0.5) + surge * mix(0.42, 0.82, center_t) * surge_boost_px;

	// Hard, solid ribbon core (gets crisper & denser toward center)
	float edge_soft = mix(0.50, 0.36, center_t);
	float line_core = 1.0 - smoothstep(eff_hw * 0.60, eff_hw + edge_soft, dist_px);

	// Outer glow halo: strong radiant bloom near the poles, fading tightly down in the center
	float base_glow_r = mix(3.3 * pole_glow_strength, 0.65, center_t);
	float surge_glow_r = surge * mix(2.3 * pole_glow_strength, 0.95, center_t);
	float glow_falloff = 1.0 - smoothstep(eff_hw * 0.45, eff_hw + base_glow_r + surge_glow_r, dist_px);

	float rest_glow_a = mix(0.76 * clamp(pole_glow_strength, 0.0, 1.3), 0.12, center_t);
	float surge_glow_a = surge * mix(0.88, 0.36, center_t);
	float line_glow = glow_falloff * glow_falloff * clamp(rest_glow_a + surge_glow_a, 0.0, 1.0);

	float shape = max(line_core, line_glow);
	if (shape < 0.025) {
		return;
	}

	// Depth cue & size weighting
	float depth_norm = clamp(ref_z / max(max_r * 0.52, 0.05), -1.0, 1.0);
	float depth_vis = is_front ? mix(0.88, 1.0, depth_norm) : mix(back_arc_dim, 0.84, depth_norm + 1.0);
	float size_atten = mix(1.0, 0.82, clamp((R_eq_mult - 1.4) / 1.8, 0.0, 1.0));

	// Alpha: strong solid ribbon body + bright polar halo, dropping cleanly to solid band in center
	float core_a = line_core * clamp(arc_base_alpha * size_atten * depth_vis + pole_t * 0.22 + surge * 0.32, 0.0, 1.0);
	float halo_a = line_glow * depth_vis * size_atten;
	float a = clamp(max(core_a, halo_a), 0.0, 1.0);

	// Resting Color: intensely bright incandescent glow at poles -> calmer solid indigo/periwinkle in center
	float spine_focus = 1.0 - smoothstep(0.0, max(eff_hw * 0.62, 0.35), dist_px);
	vec3 center_col = is_front
		? mix(arc_mid_col.rgb, arc_center_spine.rgb, clamp(spine_focus * 0.52 + dith, 0.0, 1.0))
		: mix(arc_back_col.rgb, arc_mid_col.rgb, clamp(spine_focus * 0.36 + dith, 0.0, 1.0));

	float pole_mix = clamp(pole_t * (0.85 + 0.30 * pole_glow_strength) + dith * 0.5, 0.0, 1.0);
	vec3 col = mix(center_col, arc_pole_glow_col.rgb, pole_mix);

	// Adapted Traveling Highlight:
	//   - Near poles: blinding white-hot surge with glowing bloom
	//   - Through thicker center: bold structured highlight (bright white inner core + electric sheath)
	//     that scales cleanly with the wider band without washing out into foggy bloom
	if (surge > 0.02) {
		float surge_spine = 1.0 - smoothstep(0.0, max(eff_hw * mix(0.95, 0.52, center_t), 0.4), dist_px);
		vec3 surge_band_col = mix(arc_surge_sheath.rgb, arc_surge_col.rgb, clamp(surge_spine * 1.15 + pole_t * 0.65, 0.0, 1.0));
		float surge_blend = smoothstep(0.14, 0.78, surge * mix(1.10, 0.92, center_t) + dith * 0.35);
		col = mix(col, surge_band_col, surge_blend);
	}

	float surge_vis = surge * mix(shape, max(line_core, line_glow * 0.65), center_t);
	if (is_front) {
		if (a > f_a) {
			f_rgb = mix(f_rgb, col, clamp(a * 1.15, 0.0, 1.0));
			f_a = a;
		} else {
			f_rgb = max(f_rgb, col * a);
			f_a = max(f_a, a);
		}
		f_surge = max(f_surge, surge_vis);
	} else {
		if (a > b_a) {
			b_rgb = mix(b_rgb, col, clamp(a * 1.15, 0.0, 1.0));
			b_a = a;
		} else {
			b_rgb = max(b_rgb, col * a);
			b_a = max(b_a, a);
		}
		b_surge = max(b_surge, surge_vis);
	}
}

void fragment() {
	float eff_pixels = max(round(pixels * fx_canvas_scale * 0.5) * 2.0, 32.0);
	vec2 cell = floor(UV * eff_pixels);
	vec2 uv = (cell + 0.5) / eff_pixels;

	vec2 rel_world = (uv - vec2(0.5)) * fx_canvas_scale;
	vec2 rel = rot2(rel_world, rotation);

	float max_r = 0.492 * fx_canvas_scale;
	float d = length(rel);
	if (d > max_r) {
		discard;
	}

	float px_step = 1.0 / pixels;
	float dith = should_dither ? bayer_2x2(cell) * 0.045 : 0.0;
	float outer_fade = smoothstep(max_r, max_r * 0.80, d);

	float c_a = cos(axis_tilt);
	float s_a = sin(axis_tilt);

	// 1. Subtle rim aura + energized 90-degree polar convergence glow at North & South poles
	float rim_d = max(0.0, d - star_radius);
	float rim_clear = smoothstep(star_radius * 0.96, star_radius * 1.02, d);
	float rim_halo = exp(-rim_d / max(star_radius * 0.52, 0.02)) * 0.36 * halo_strength * rim_clear;

	vec2 n_pole = vec2(0.0,  star_radius * c_a);
	vec2 s_pole = vec2(0.0, -star_radius * c_a);
	float d_np = length(rel - n_pole);
	float d_sp = length(rel - s_pole);
	float p_rad = max(star_radius * 0.42, 0.02);
	// North pole sits on front face (when axis_tilt >= 0), South pole emerges from behind rim
	float np_glow = exp(-pow(d_np / p_rad, 2.0)) * (wrap_in_front_of_star ? 1.0 : rim_clear);
	float sp_glow = exp(-pow(d_sp / p_rad, 2.0)) * rim_clear;
	float pole_aura = max(np_glow, sp_glow * 0.85) * 0.48 * halo_strength * clamp(pole_glow_strength, 0.0, 1.4);

	float halo_a = clamp((rim_halo + pole_aura) * outer_fade, 0.0, 0.82);
	vec3 halo_rgb = mix(halo_col.rgb, arc_pole_glow_col.rgb, clamp(pole_aura * 1.4, 0.0, 1.0));

	// 2. Three rigid 3D rotating groups of varied-size arcs across asymmetric azimuth planes
	float phi_g1 = TIME * revolve_speed * group_1_speed_mult + seed * 0.73;
	float phi_g2 = TIME * revolve_speed * group_2_speed_mult + seed * 1.91 + 1.15;
	float phi_g3 = TIME * revolve_speed * group_3_speed_mult + seed * 3.17 + 2.40;

	vec3 b_rgb = vec3(0.0);
	float b_a = 0.0;
	float b_surge = 0.0;

	vec3 f_rgb = vec3(0.0);
	float f_a = 0.0;
	float f_surge = 0.0;

	// --- Group 1: Fast primary cluster (6 varied sizes on 6 asymmetric planes) ---
	eval_magnetic_arc(rel, 1.56, 0.54, phi_g1 + 0.00,  0.18,  1.0, c_a, s_a, px_step, d, max_r, dith, TIME, b_rgb, b_a, b_surge, f_rgb, f_a, f_surge);
	eval_magnetic_arc(rel, 2.48, 0.56, phi_g1 + 0.98, -0.14,  2.0, c_a, s_a, px_step, d, max_r, dith, TIME, b_rgb, b_a, b_surge, f_rgb, f_a, f_surge);
	eval_magnetic_arc(rel, 1.94, 0.50, phi_g1 + 1.94,  0.22,  3.0, c_a, s_a, px_step, d, max_r, dith, TIME, b_rgb, b_a, b_surge, f_rgb, f_a, f_surge);
	eval_magnetic_arc(rel, 2.94, 0.58, phi_g1 + 3.06, -0.18,  4.0, c_a, s_a, px_step, d, max_r, dith, TIME, b_rgb, b_a, b_surge, f_rgb, f_a, f_surge);
	eval_magnetic_arc(rel, 1.72, 0.52, phi_g1 + 4.18,  0.15,  5.0, c_a, s_a, px_step, d, max_r, dith, TIME, b_rgb, b_a, b_surge, f_rgb, f_a, f_surge);
	eval_magnetic_arc(rel, 2.26, 0.55, phi_g1 + 5.24, -0.20,  6.0, c_a, s_a, px_step, d, max_r, dith, TIME, b_rgb, b_a, b_surge, f_rgb, f_a, f_surge);

	// --- Group 2: Mid-speed contrasting cluster (5 varied sizes rotating together) ---
	eval_magnetic_arc(rel, 2.74, 0.58, phi_g2 + 0.48, -0.16,  7.0, c_a, s_a, px_step, d, max_r, dith, TIME, b_rgb, b_a, b_surge, f_rgb, f_a, f_surge);
	eval_magnetic_arc(rel, 1.48, 0.52, phi_g2 + 1.58,  0.20,  8.0, c_a, s_a, px_step, d, max_r, dith, TIME, b_rgb, b_a, b_surge, f_rgb, f_a, f_surge);
	eval_magnetic_arc(rel, 2.16, 0.54, phi_g2 + 2.72, -0.12,  9.0, c_a, s_a, px_step, d, max_r, dith, TIME, b_rgb, b_a, b_surge, f_rgb, f_a, f_surge);
	eval_magnetic_arc(rel, 1.84, 0.50, phi_g2 + 3.86,  0.24, 10.0, c_a, s_a, px_step, d, max_r, dith, TIME, b_rgb, b_a, b_surge, f_rgb, f_a, f_surge);
	eval_magnetic_arc(rel, 3.12, 0.60, phi_g2 + 5.04, -0.15, 11.0, c_a, s_a, px_step, d, max_r, dith, TIME, b_rgb, b_a, b_surge, f_rgb, f_a, f_surge);

	// --- Group 3: Slow/drifting accent cluster (4 varied sizes rotating together) ---
	eval_magnetic_arc(rel, 2.04, 0.52, phi_g3 + 0.72,  0.14, 12.0, c_a, s_a, px_step, d, max_r, dith, TIME, b_rgb, b_a, b_surge, f_rgb, f_a, f_surge);
	eval_magnetic_arc(rel, 2.62, 0.57, phi_g3 + 2.30, -0.22, 13.0, c_a, s_a, px_step, d, max_r, dith, TIME, b_rgb, b_a, b_surge, f_rgb, f_a, f_surge);
	eval_magnetic_arc(rel, 1.60, 0.54, phi_g3 + 3.56,  0.18, 14.0, c_a, s_a, px_step, d, max_r, dith, TIME, b_rgb, b_a, b_surge, f_rgb, f_a, f_surge);
	eval_magnetic_arc(rel, 2.38, 0.55, phi_g3 + 4.78, -0.16, 15.0, c_a, s_a, px_step, d, max_r, dith, TIME, b_rgb, b_a, b_surge, f_rgb, f_a, f_surge);

	b_a *= outer_fade;
	f_a *= outer_fade;

	// 3. Back-to-front 3D composite: polar/rim aura -> far-side arcs -> front-side arcs
	vec3 final_rgb = halo_rgb;
	float final_a = halo_a;

	if (b_a > 0.01) {
		final_rgb = mix(final_rgb, b_rgb, clamp(b_a * 1.15, 0.0, 1.0));
		final_a = max(final_a, b_a);
		if (b_surge > 0.14) {
			final_rgb = max(final_rgb, arc_surge_col.rgb * b_surge * 0.85);
		}
	}

	if (f_a > 0.01) {
		final_rgb = mix(final_rgb, f_rgb, clamp(f_a * 1.25, 0.0, 1.0));
		final_a = max(final_a, f_a);
		if (f_surge > 0.12) {
			final_rgb = max(final_rgb, arc_surge_col.rgb * f_surge);
		}
	}

	if (final_a < 0.04) {
		discard;
	}

	COLOR = vec4(clamp(final_rgb, vec3(0.0), vec3(1.0)), clamp(final_a, 0.0, 1.0));
}