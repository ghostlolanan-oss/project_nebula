shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Planet V2 - Pulsar 2.5D Fixed Magnetic Arcs & Plasma Jets (Overlay, z_index = -1)
// Place on a synced Sprite2D BEHIND star_neutron_pulsar.gdshader:
//   - Expands canvas via fx_canvas_scale at exact 1:1 pixel density so wide
//     dipole loops & twin relativistic jets never clip at the star quad edge
//   - 3 fixed 2.5D projected dipole meridian planes (0 deg, +48 deg, -48 deg)
//     with exact singularity-free pixel width & ZERO dark outline
//   - Occasional staggered bright white-cyan highlights zip along individual
//     arcs from pole to pole to signal active, dangerous magnetic fields
//   - Strictly masked outside star_radius so NO arcs obstruct the center star
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(32.0, 1024.0, 2.0) = 240.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.38;
uniform float seed : hint_range(1.0, 100.0) = 7.4;
uniform float star_radius : hint_range(0.10, 0.36, 0.005) = 0.16;
uniform float fx_canvas_scale : hint_range(1.0, 2.8, 0.05) = 1.65;      // Expands reach of jets & outer arcs

group_uniforms Magnetic_Arcs_25D;
uniform float axis_tilt : hint_range(-0.55, 0.55, 0.02) = 0.24;         // Fixed 2.5D perspective pitch of dipole loops
uniform float arc_span : hint_range(0.6, 1.8, 0.05) = 1.05;             // Overall scale of nested dipole loops
uniform float arc_spacing : hint_range(1.22, 1.65, 0.02) = 1.40;        // Ratio between successive nested loops
uniform float arc_width_px : hint_range(1.0, 3.5, 0.1) = 1.45;          // Crisp thin luminous arc thickness
uniform float arc_base_alpha : hint_range(0.15, 0.90, 0.02) = 0.44;     // Translucent resting field-line visibility
uniform float surge_frequency : hint_range(0.2, 2.5, 0.05) = 0.85;      // How often highlights race through arcs
uniform float surge_speed : hint_range(0.4, 3.0, 0.05) = 1.25;          // Speed of traveling magnetic pulses
uniform float surge_boost_px : hint_range(0.0, 1.5, 0.05) = 0.55;       // Extra thickness when a surge zips past
uniform bool should_dither = true;

group_uniforms Relativistic_Plasma_Jets;
uniform float jet_speed : hint_range(0.5, 8.0, 0.1) = 3.4;              // Outward plasma spew velocity
uniform float jet_base_width_px : hint_range(1.0, 6.0, 0.25) = 2.0;     // Tight collimated root at each pole
uniform float jet_spread : hint_range(0.01, 0.14, 0.005) = 0.036;       // Subtle outward cone flare
uniform float jet_turbulence : hint_range(0.0, 1.0, 0.02) = 0.42;       // Rushing plasma knots & edge wisps
uniform float polar_halo_strength : hint_range(0.0, 1.0, 0.02) = 0.55;  // Soft cyan glow hugging the pulsar & poles

group_uniforms Palette_Arcs_And_Jets;
// Pure light-emitting cyan/blue/white palette (NO dark outlines)
uniform vec4 arc_dim_col : source_color = vec4(0.259, 0.569, 0.961, 1.0);   // #4291f5 soft resting magnetic blue
uniform vec4 arc_mid_col : source_color = vec4(0.529, 0.863, 1.000, 1.0);   // #87dcff luminous cyan arc
uniform vec4 arc_surge_col : source_color = vec4(0.953, 0.992, 1.000, 1.0); // #f3fdff blazing active-surge highlight
uniform vec4 jet_core_col : source_color = vec4(0.969, 0.996, 1.000, 1.0);  // #f7feff incandescent white jet spine
uniform vec4 jet_mid_col : source_color = vec4(0.251, 0.886, 1.000, 1.0);   // #40e2ff electric cyan jet sheath
uniform vec4 jet_outer_col : source_color = vec4(0.118, 0.529, 0.969, 1.0); // #1e87f7 ionized blue outer spray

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

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

// Evaluates 5 nested fixed dipole arcs on one 2.5D meridian plane (both left & right sides).
// Returns vec3(arc_alpha, arc_energy_0_to_1, surge_amount_0_to_1).
vec3 eval_dipole_plane(
	vec2 rel,
	float phi_az,
	float plane_id,
	float c_a,
	float s_a,
	float px_step,
	float max_r,
	float t_now
) {
	float c_p = cos(phi_az);
	float s_p = sin(phi_az);

	// Exact 2x2 inverse projection from screen space into the tilted 2.5D meridian plane
	float u_signed = rel.x / c_p;
	float v = (rel.y + u_signed * s_p * s_a) / c_a;
	float u = abs(u_signed);
	float side = (u_signed >= 0.0) ? 1.0 : -1.0;

	// True 3D depth along the tilted meridian for subtle 2.5D brightness depth cue
	float z_depth = u_signed * s_p * c_a + v * s_a;
	float depth_shade = clamp(0.76 + 0.32 * (z_depth / max(max_r * 0.55, 0.05)), 0.56, 1.08);

	float r2 = u * u + v * v;
	float r = sqrt(max(r2, 0.00001));
	float r_sqrt = r * sqrt(r);

	// Singularity-free dipole flux coordinate: Phi = |u| / r^(3/2) == 1 / sqrt(L) along each arc
	float phi_val = u / max(r_sqrt, 0.00001);
	float inv_r35 = 1.0 / max(r2 * r_sqrt, 0.00001);

	float dphi_du = (v * v - 0.5 * u * u) * inv_r35;
	float dphi_dv = (-1.5 * u * v) * inv_r35;

	float dphi_dx = dphi_du * (side / c_p) + dphi_dv * (s_p * s_a) / (c_p * c_a);
	float dphi_dy = dphi_dv / c_a;
	float grad_px = max(length(vec2(dphi_dx, dphi_dy)) * px_step, 0.00001);

	// Normalized pole-to-pole progress along the dipole arc [0.0 = north pole .. 1.0 = south pole]
	float s_pole = acos(clamp(v / r, -1.0, 1.0)) / PI_VAL;

	// Clean polar convergence fade right where loops enter the star rim
	float pole_bright = smoothstep(0.32, 0.04, min(s_pole, 1.0 - s_pole));

	float best_alpha = 0.0;
	float best_energy = 0.0;
	float best_surge = 0.0;

	// 5 nested dipole loops (inner closed ovals + wide sweeping outer magnetic field lines)
	for (int k = 0; k < 5; k++) {
		float kf = float(k);
		// Slight azimuth offset keeps the 3 planes visually braided rather than overlapping
		float plane_scale = (plane_id < 0.5) ? 1.00 : ((plane_id < 1.5) ? 1.08 : 0.94);
		float L_eq = star_radius * (2.05 * arc_span * plane_scale) * pow(arc_spacing, kf);
		float target_phi = 1.0 / sqrt(max(L_eq, 0.01));

		float dist_px = abs(phi_val - target_phi) / grad_px;
		// Quick reject well outside the max possible arc + surge halo width
		if (dist_px > arc_width_px + surge_boost_px + 2.5) {
			continue;
		}

		// Unique staggered surge timer per individual arc (occasionally fires a hot electric highlight)
		float arc_hash_in = plane_id * 37.1 + kf * 13.7 + side * 7.3 + seed * 3.1;
		float r1 = hash11(arc_hash_in);
		float r2 = hash11(arc_hash_in + 19.4);
		float r3 = hash11(arc_hash_in + 47.9);

		float period = mix(4.6, 8.8, r1) / max(surge_frequency, 0.1);
		float active_frac = clamp(0.24 / max(surge_speed * 0.72, 0.25), 0.10, 0.34);
		float cycle_t = fract(t_now / period + r3);

		float surge = 0.0;
		if (cycle_t < active_frac) {
			float bolt_u = mix(-0.18, 1.18, cycle_t / active_frac);
			float pos_s = (r2 > 0.5) ? s_pole : (1.0 - s_pole);
			float delta = bolt_u - pos_s;

			if (delta > -0.05 && delta < 0.30) {
				float head = exp(-pow(delta / 0.042, 2.0));
				float wake = smoothstep(0.30, 0.0, delta) * smoothstep(-0.05, 0.012, delta);
				float crackle = 0.82 + 0.18 * sin(pos_s * 42.0 - t_now * 26.0 + r1 * 12.0);
				surge = max(head, wake * 0.72) * crackle;
			}
		}

		// Crisp luminous core + soft outer glow (zero dark outline!)
		float eff_hw = (arc_width_px * 0.5) + surge * (surge_boost_px * 0.65);
		float line_core = 1.0 - smoothstep(eff_hw * 0.35, eff_hw + 0.65, dist_px);
		float line_glow = (1.0 - smoothstep(eff_hw * 0.5, eff_hw + 1.85 + surge * 1.1, dist_px)) * (0.32 + 0.55 * surge);

		// Outer field lines stay slightly more ethereal than tight inner loops
		float loop_atten = mix(1.0, 0.62, kf / 4.0);
		float a = clamp(max(line_core, line_glow) * (arc_base_alpha * loop_atten * depth_shade + surge * 0.62), 0.0, 1.0);
		float e = clamp(line_core * (0.36 + 0.24 * pole_bright) * depth_shade + surge * 0.92, 0.0, 1.0);

		if (a > best_alpha) {
			best_alpha = a;
		}
		if (e > best_energy) {
			best_energy = e;
		}
		if (surge * max(line_core, line_glow) > best_surge) {
			best_surge = surge * max(line_core, line_glow);
		}
	}

	return vec3(best_alpha, best_energy, best_surge);
}

void fragment() {
	float eff_pixels = max(round(pixels * fx_canvas_scale * 0.5) * 2.0, 32.0);
	vec2 cell = floor(UV * eff_pixels);
	vec2 uv = (cell + 0.5) / eff_pixels;

	// World-space offset in star-sprite UV units (1:1 match with star_neutron_pulsar.gdshader)
	vec2 rel_world = (uv - vec2(0.5)) * fx_canvas_scale;
	vec2 rel = rot2(rel_world, rotation);

	float max_r = 0.492 * fx_canvas_scale;
	float d = length(rel);

	// Strictly guarantee NO arcs or jets ever obstruct the center star
	if (d > max_r || d < star_radius * 0.96) {
		discard;
	}

	float px_step = 1.0 / pixels;
	float dith = should_dither ? bayer_2x2(cell) * 0.045 : 0.0;

	// Smooth radial edge fade prevents outer sweeping arcs or jet tips from clipping at the quad edge
	float outer_fade = smoothstep(max_r, max_r * 0.78, d);
	// Crisp exclusion right at the star rim so arcs & jets emerge cleanly from behind the star
	float star_clear = smoothstep(star_radius * 0.97, star_radius * 1.02, d);

	// ------------------------------------------------------------------------
	// 1. Soft Ambient Blue-Cyan Star Glow & Polar Eruption Crowns
	// ------------------------------------------------------------------------
	float rim_d = max(0.0, d - star_radius);
	float amb_glow = exp(-rim_d / max(star_radius * 0.62, 0.02)) * 0.42 * polar_halo_strength;

	// Polar magnetic tufts right where dipole arcs & jets burst from both poles
	float pole_align = abs(rel.y) / max(d, 0.0001);
	float tuft_ang = atan(rel.x, abs(rel.y) + 0.0001);
	float tuft_n = noise2d(vec2(tuft_ang * 10.0 + seed * 2.1, rim_d * 24.0 - TIME * jet_speed * 1.3));
	float polar_crown = pow(pole_align, 9.0) * exp(-rim_d / max(star_radius * 0.52, 0.02))
		* (0.55 + 0.65 * tuft_n) * polar_halo_strength;

	// ------------------------------------------------------------------------
	// 2. Fixed 2.5D Projected Dipole Magnetic Arcs (3 Meridian Planes)
	// ------------------------------------------------------------------------
	float c_a = cos(axis_tilt);
	float s_a = sin(axis_tilt);

	vec3 p0 = eval_dipole_plane(rel, 0.0,   0.0, c_a, s_a, px_step, max_r, TIME);
	vec3 p1 = eval_dipole_plane(rel, 0.84,  1.0, c_a, s_a, px_step, max_r, TIME);
	vec3 p2 = eval_dipole_plane(rel, -0.84, 2.0, c_a, s_a, px_step, max_r, TIME);

	// Softly combine overlapping 2.5D arcs without darkening
	float arc_alpha = clamp(max(p0.x, max(p1.x, p2.x)) + (p0.x + p1.x + p2.x) * 0.16, 0.0, 1.0) * outer_fade * star_clear;
	float arc_energy = clamp(max(p0.y, max(p1.y, p2.y)), 0.0, 1.0);
	float arc_surge = clamp(max(p0.z, max(p1.z, p2.z)), 0.0, 1.0);

	// Colorize purely in luminous blue -> cyan -> blazing white (NO dark outline)
	vec3 arc_rgb = mix(arc_dim_col.rgb, arc_mid_col.rgb, smoothstep(0.18, 0.72, arc_energy + dith));
	arc_rgb = mix(arc_rgb, arc_surge_col.rgb, smoothstep(0.28, 0.88, arc_surge + dith * 0.5));

	// ------------------------------------------------------------------------
	// 3. Relativistic Bipolar Plasma Jets Spewing From Both Poles
	// ------------------------------------------------------------------------
	float jet_dist = abs(rel.y) - star_radius * 0.97;
	float jet_alpha = 0.0;
	vec3 jet_rgb = jet_outer_col.rgb;

	if (jet_dist > 0.0) {
		float max_jet_len = max(max_r - star_radius, 0.05);
		float jet_t = clamp(jet_dist / max_jet_len, 0.0, 1.0);

		// Subtle high-energy flutter & outward-rushing shock knots along the jet axis
		float flow_y = jet_dist * 18.0 - TIME * jet_speed * 4.2;
		float knot_fast = noise2d(vec2(rel.x * 36.0 + seed * 3.7, flow_y));
		float knot_fine = noise2d(vec2(rel.x * 70.0 - seed * 1.9, flow_y * 1.85 - TIME * jet_speed * 2.0));
		float stream_var = mix(1.0, 0.62 + 0.68 * (knot_fast * 0.65 + knot_fine * 0.35), jet_turbulence);

		// Tightly collimated beam widening smoothly with distance (matching reference pulsar beam)
		float base_w = jet_base_width_px * px_step;
		float half_w = (base_w + jet_dist * jet_spread) * mix(0.88, 1.16, knot_fast * jet_turbulence);
		float lateral = abs(rel.x) / max(half_w, 0.0001);

		// Crisp white core spine + electric cyan sheath + wispy ionized spray
		float core_beam = exp(-pow(lateral / 0.52, 2.0));
		float mid_beam = exp(-pow(lateral / 1.18, 2.0)) * (0.76 + 0.32 * knot_fast);
		float spray_beam = exp(-pow(lateral / 2.25, 2.0)) * (0.28 + 0.50 * knot_fine) * (0.45 + 0.55 * jet_t);

		// Continuous bright beam tapering smoothly into space near the canvas boundary
		float len_fade = smoothstep(1.0, 0.72, jet_t) * (1.0 - jet_t * 0.22);
		float jet_val = (core_beam * 1.12 + mid_beam * 0.64 + spray_beam * 0.32) * stream_var * len_fade;

		// Crisp pixel-art quantized bands inside the relativistic jet
		float q_jet = jet_val + dith * 0.75;
		if (q_jet > 0.14) {
			jet_alpha = clamp(smoothstep(0.14, 0.52, q_jet) * len_fade, 0.0, 1.0);
			if (q_jet > 0.92) {
				jet_rgb = jet_core_col.rgb;
			} else if (q_jet > 0.46) {
				jet_rgb = jet_mid_col.rgb;
			} else {
				jet_rgb = jet_outer_col.rgb;
			}
		}
	}

	// ------------------------------------------------------------------------
	// 4. Screen/Additive-Style Luminous Composite (Clean Light Over Dark Space)
	// ------------------------------------------------------------------------
	float halo_alpha = clamp((amb_glow + polar_crown) * outer_fade * star_clear, 0.0, 0.85);
	vec3 halo_rgb = mix(jet_outer_col.rgb, jet_mid_col.rgb, clamp(polar_crown * 1.4, 0.0, 1.0));

	// Layer order: ambient polar glow -> fixed 2.5D magnetic arcs -> blazing relativistic jets
	vec3 final_rgb = halo_rgb * halo_alpha;
	float final_a = halo_alpha;

	final_rgb = mix(final_rgb, arc_rgb, clamp(arc_alpha * 1.15, 0.0, 1.0));
	final_a = max(final_a, arc_alpha);

	// Bright traveling magnetic surges cut cleanly over ambient haze
	if (arc_surge > 0.12) {
		final_rgb = max(final_rgb, arc_surge_col.rgb * arc_surge);
	}

	// Relativistic plasma jets dominate along the polar axis
	if (jet_alpha > 0.01) {
		final_rgb = mix(final_rgb, jet_rgb, clamp(jet_alpha * 1.1, 0.0, 1.0));
		final_a = max(final_a, jet_alpha);
	}

	// Keep the outer dark space clean (no muddy near-zero alpha halo pixels)
	if (final_a < 0.04) {
		discard;
	}

	COLOR = vec4(clamp(final_rgb, vec3(0.0), vec3(1.0)), clamp(final_a, 0.0, 1.0));
}