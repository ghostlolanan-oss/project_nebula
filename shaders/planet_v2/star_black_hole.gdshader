shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Planet V2 - True 3D Geodesic Interstellar Black Hole (Yellow-White + Surges)
// Single-pass 3D Schwarzschild null-geodesic raymarcher (Velocity Verlet):
//   - Warm yellow-white 3D accretion disk with front bar & upper/lower lensed arches
//   - Staggered pure-white highlights race along 6 warped orbital lanes through
//     both the front disk and gravitational lenses (like the pulsar/magnetar arcs)
//   - Grazing-angle anti-blink width floor keeps thin highlights solid at 240 px
//   - Matching traveling white surges around the relativistic photon ring
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(32.0, 1024.0, 2.0) = 240.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.14;
uniform float seed : hint_range(1.0, 100.0) = 15.9;
uniform float canvas_scale : hint_range(1.0, 2.0, 0.05) = 1.0;        // Expand > 1.0 for ultra-wide disks at 1:1 pixel size
uniform float view_scale : hint_range(16.0, 32.0, 0.5) = 22.0;        // Higher = smaller core + more outer margin

group_uniforms Black_Hole_3D_Geometry;
uniform float disk_tilt : hint_range(0.04, 0.55, 0.01) = 0.17;        // Viewing elevation above equatorial plane (rad)
uniform float disk_inner_radius : hint_range(1.80, 3.40, 0.05) = 2.20;// Inner glowing edge (outside R_s = 1.0)
uniform float disk_outer_radius : hint_range(5.50, 12.50, 0.1) = 9.40;// Outer disk reach (fits cleanly inside 0.495)
uniform float spin_speed : hint_range(-2.5, 2.5, 0.02) = 0.48;        // Base orbital plasma swirl velocity
uniform float spiral_tightness : hint_range(0.5, 5.0, 0.05) = 2.35;   // Fixed logarithmic spiral shear
uniform float ring_density : hint_range(1.5, 6.0, 0.1) = 3.2;         // Concentric orbital filament lanes
uniform float disk_turbulence : hint_range(0.0, 1.5, 0.05) = 0.72;    // Plasma streak breakup
uniform float doppler_beaming : hint_range(0.0, 0.55, 0.02) = 0.24;   // Brightens approaching side, cools receding side
uniform float photon_ring_width_px : hint_range(1.0, 3.5, 0.1) = 1.75;// Guaranteed anti-blink photon ring width
uniform float outer_glow_strength : hint_range(0.0, 0.8, 0.02) = 0.28;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.14, 0.005) = 0.05;

group_uniforms Traveling_White_Highlights;
uniform float highlight_frequency : hint_range(0.2, 2.5, 0.05) = 1.05; // How often white surges fire through disk & lenses
uniform float highlight_speed : hint_range(0.4, 3.0, 0.05) = 1.25;     // Speed of traveling orbital highlight bolts
uniform float highlight_width_px : hint_range(1.0, 4.0, 0.1) = 1.85;   // Anti-blink screen thickness across front & arches
uniform float highlight_length : hint_range(0.3, 1.8, 0.05) = 0.95;    // Angular tail length of each racing white streak
uniform float lens_surge_strength : hint_range(0.0, 1.2, 0.05) = 0.90; // White pulses racing around the photon ring lens

group_uniforms Palette_Yellow_White_And_Surges;
uniform vec4 horizon_col : source_color = vec4(0.000, 0.000, 0.000, 1.0);    // #000000 opaque event horizon shadow
uniform vec4 highlight_core : source_color = vec4(1.000, 1.000, 1.000, 1.0); // #ffffff blazing traveling highlight core
uniform vec4 highlight_edge : source_color = vec4(1.000, 0.984, 0.878, 1.0); // #fffbe0 hot white-cream highlight wake
uniform vec4 disk_core : source_color = vec4(1.000, 0.965, 0.800, 1.0);      // #fff6cc warm cream-white inner disk
uniform vec4 disk_hot : source_color = vec4(1.000, 0.910, 0.478, 1.0);       // #ffe87a radiant pale yellow
uniform vec4 disk_mid : source_color = vec4(1.000, 0.784, 0.220, 1.0);       // #ffc838 vivid solar yellow-gold
uniform vec4 disk_cool : source_color = vec4(0.902, 0.557, 0.110, 1.0);      // #e68e1c warm golden-amber stream
uniform vec4 disk_outer : source_color = vec4(0.620, 0.267, 0.063, 1.0);     // #9e4410 deep amber-ochre outer edge

const float PI_VAL = 3.14159265;
const float TWO_PI = 6.28318530;
const float R_HORIZON = 1.04;
const float B_CRIT = 2.598076;
const float CAM_DIST = 20.0;

void vertex() {
	vec2 tex_size = 1.0 / TEXTURE_PIXEL_SIZE;
	VERTEX += (UV - vec2(0.5)) * tex_size * (canvas_scale - 1.0);
}

vec2 rot2(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, -s), vec2(s, c)) * v;
}

vec3 rotate_x(vec3 v, float a) {
	float s = sin(a);
	float c = cos(a);
	return vec3(v.x, v.y * c - v.z * s, v.y * s + v.z * c);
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
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);

	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));

	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2d(vec2 p) {
	float val = 0.0;
	float amp = 0.56;
	mat2 r = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 3; i++) {
		val += noise2d(p) * amp;
		p = r * p * 2.04 + vec2(11.7, 23.4);
		amp *= 0.44;
	}
	return val;
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

// Evaluates 6 staggered pure-white orbital highlight streaks running through the 3D disk
// (automatically gravitationally lensed into both upper & lower arches + front bar).
// Uses grazing-angle `graze = |v_hat.y|` so streaks never blink out on the thin front bar.
float eval_orbital_highlights(
	float r,
	float cur_ang,
	float warp_r,
	float graze,
	float world_px,
	float spin_dir,
	float t_now
) {
	// Convert desired screen pixel thickness into world radial half-width at this ray's angle
	float r_px_world = world_px / max(graze, 0.22);
	float base_hw = max(0.11, r_px_world * (highlight_width_px * 0.52));

	// Subtle weave binds each white highlight into the turbulent golden plasma lanes
	float r_warped = r + warp_r * 0.36;
	float best_hi = 0.0;

	for (int k = 0; k < 6; k++) {
		float kf = float(k);
		float lane_t = (kf + 0.45) / 6.0;
		float r_lane = mix(disk_inner_radius + 0.32, disk_outer_radius - 0.85, lane_t);

		float r_dist = abs(r_warped - r_lane);
		if (r_dist > base_hw * 2.15) {
			continue;
		}

		// Unique staggered surge timer per orbital lane (matches pulsar/magnetar arc logic)
		float h_in = kf * 23.7 + seed * 3.1;
		float r1 = hash11(h_in);
		float r2 = hash11(h_in + 17.3);
		float r3 = hash11(h_in + 41.9);

		// Inner orbits cycle faster than outer orbits (Keplerian feel)
		float kepler_mult = mix(1.32, 0.74, lane_t);
		float period = mix(3.4, 6.4, r1) / max(highlight_frequency * kepler_mult, 0.12);
		float active_frac = clamp(0.46 / max(highlight_speed * 0.62, 0.30), 0.24, 0.64);

		float t_cycle = t_now / period + r3;
		float cycle_id = floor(t_cycle);
		float cycle_f = fract(t_cycle);

		if (cycle_f >= active_frac) {
			continue;
		}

		float u = cycle_f / active_frac;
		float life_env = smoothstep(0.0, 0.14, u) * smoothstep(1.0, 0.78, u);

		// Each surge spawns at a fresh azimuth and zips ~1.6-2.4 orbits through front & lensed arches
		float start_ang = hash11(h_in + cycle_id * 19.7) * TWO_PI;
		float sweep_rad = mix(1.55, 2.35, r2) * PI_VAL;
		float bolt_ang = start_ang + spin_dir * u * sweep_rad;

		// Seam-free wrapped angular distance behind the blazing head (zero atan cut)
		float delta = mod((bolt_ang - cur_ang) * spin_dir + PI_VAL, TWO_PI) - PI_VAL;
		float wake_len = highlight_length * mix(1.15, 0.72, lane_t);

		if (delta > -0.10 && delta < wake_len) {
			float head = exp(-pow(delta / 0.085, 2.0));
			float wake = smoothstep(wake_len, 0.0, delta) * smoothstep(-0.10, 0.025, delta);
			float crackle = 0.86 + 0.14 * sin(delta * 20.0 - t_now * 18.0 + r2 * 11.0);
			float along = max(head, wake * 0.80) * crackle * life_env;

			// Slightly fuller head tapering cleanly along the trailing white tail
			float eff_hw = base_hw * mix(0.48, 1.15, along);
			float rad_mask = 1.0 - smoothstep(eff_hw * 0.22, eff_hw * 1.12, r_dist);
			best_hi = max(best_hi, rad_mask * along);
		}
	}

	return best_hi;
}

// Samples the 3D equatorial accretion disk at an exact y=0 plane intersection.
// Returns vec3(local_alpha, local_heat, white_highlight_mask)
vec3 sample_accretion_disk(vec3 hit_p, float graze, float world_px, float t_now, vec2 s_off) {
	float r = length(hit_p.xz);
	if (r < disk_inner_radius || r > disk_outer_radius) {
		return vec3(0.0);
	}

	float r_span = max(disk_outer_radius - disk_inner_radius, 0.5);
	float r_t = clamp((r - disk_inner_radius) / r_span, 0.0, 1.0);
	float spin_dir = (spin_speed >= 0.0) ? 1.0 : -1.0;

	float inner_env = smoothstep(0.0, 0.075, r_t);
	float outer_env = smoothstep(1.0, 0.62, r_t);
	float radial_env = inner_env * outer_env;

	// Dual differential Keplerian layers (100% seam-free, zero long-runtime windup)
	float log_r = log(max(r, 0.5));
	float ang_fast = t_now * (spin_speed * 1.45) - spin_dir * spiral_tightness * log_r;
	float ang_slow = t_now * (spin_speed * 0.62) - spin_dir * (spiral_tightness * 0.72) * log_r + 2.3;

	vec2 dir_xz = hit_p.xz / max(r, 0.0001);
	vec2 p_fast = rot2(dir_xz, ang_fast);
	vec2 p_slow = rot2(dir_xz, ang_slow);

	float streak_fast = fbm2d(p_fast * 2.15 + vec2(r * 0.42, -r * 0.28) + s_off);
	float streak_slow = fbm2d(p_slow * 2.65 + vec2(-r * 0.35, r * 0.48) + s_off + vec2(17.3, 9.1));
	float speed_mix = smoothstep(0.10, 0.85, r_t);
	float streak = mix(streak_fast, streak_slow, speed_mix);

	float warp_r = (streak - 0.5) * disk_turbulence * 1.45;
	float lane_a = 0.5 + 0.5 * sin((r * ring_density + warp_r * 2.2) * 2.4 + seed * 1.3);
	float lane_b = 0.5 + 0.5 * sin((r * ring_density * 1.95 - warp_r * 2.8) * 2.4 + 1.9);

	float filaments = mix(0.45, 1.0, pow(lane_a, 1.35) * 0.68 + pow(lane_b, 1.70) * 0.46);
	float density = radial_env * filaments * mix(0.65, 1.25, streak);

	float inner_heat = pow(1.0 - r_t, 1.25);
	float doppler = clamp((-hit_p.x / max(r, 0.001)) * spin_dir, -1.0, 1.0);
	float beam = 1.0 + doppler * doppler_beaming * (1.0 - r_t * 0.40);

	float heat = (inner_heat * 0.70 + filaments * 0.34 + (streak - 0.5) * 0.22) * beam;

	// Traveling pure-white energy highlights racing along the 3D orbital tracks
	float cur_ang = atan(hit_p.z, hit_p.x);
	float hi_raw = eval_orbital_highlights(r, cur_ang, warp_r, graze, world_px, spin_dir, t_now);
	float highlight = hi_raw * smoothstep(0.0, 0.09, r_t) * smoothstep(1.0, 0.74, r_t);

	// Reinforce opacity slightly along an active white surge so it stays crisp over outer bands
	float alpha = clamp(max(smoothstep(0.06, 0.58, density) * (0.45 + 0.55 * inner_env), highlight * 0.94), 0.0, 0.98);

	return vec3(alpha, clamp(heat, 0.0, 1.30), highlight);
}

void fragment() {
	float eff_pixels = max(round(pixels * canvas_scale * 0.5) * 2.0, 32.0);
	vec2 cell = floor(UV * eff_pixels);
	vec2 uv = (cell + 0.5) / eff_pixels;

	vec2 rel_screen = vec2(uv.x - 0.5, -(uv.y - 0.5)) * canvas_scale;
	vec2 rel = rot2(rel_screen, rotation);

	float edge_box = max(abs(uv.x - 0.5), abs(uv.y - 0.5));
	if (edge_box > 0.495) {
		discard;
	}
	float quad_fade = smoothstep(0.495, 0.445, edge_box);

	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;
	float world_px = view_scale / max(pixels, 32.0);
	vec2 s_off = vec2(seed * 3.7, seed * 6.1);

	vec3 ro_cam = vec3(0.0, 0.0, CAM_DIST);
	vec3 rd_cam = normalize(vec3(rel * view_scale, -CAM_DIST));

	vec3 p = rotate_x(ro_cam, -disk_tilt);
	vec3 v = rotate_x(rd_cam, -disk_tilt);

	vec3 h_vec = cross(p, v);
	float h2 = dot(h_vec, h_vec);
	float impact_b = sqrt(max(h2, 0.0));

	float escape_r = max(CAM_DIST + 2.0, disk_outer_radius * 1.45);
	float min_r = length(p);
	bool hit_horizon = false;

	float trans = 1.0;
	float heat_accum = 0.0;
	float hi_accum = 0.0;
	float weight_accum = 0.0;
	float min_disk_gap = 100.0;

	const int MAX_STEPS = 88;
	for (int i = 0; i < MAX_STEPS; i++) {
		float r2 = dot(p, p);
		float r = sqrt(max(r2, 0.0001));
		min_r = min(min_r, r);

		if (r <= R_HORIZON) {
			hit_horizon = true;
			break;
		}
		if (r > escape_r && dot(p, v) > 0.0) {
			break;
		}

		float dt = clamp(r * 0.082, 0.045, 0.85);
		if (r < disk_outer_radius * 1.15 && abs(p.y) < 1.2) {
			dt = min(dt, max(0.045, abs(p.y) * 0.65 + 0.06));
		}

		vec3 acc = (-1.5 * h2 / (r2 * r2 * r)) * p;
		vec3 v_half = v + (0.5 * dt) * acc;
		vec3 p_next = p + dt * v_half;

		// Exact zero-seam equatorial plane crossing (captures front bar, upper/lower lensed arches & secondary image)
		if ((p.y > 0.0) != (p_next.y > 0.0)) {
			float denom = p.y - p_next.y;
			float t_c = (abs(denom) > 1e-6) ? clamp(p.y / denom, 0.0, 1.0) : 0.5;
			vec3 hit_p = mix(p, p_next, t_c);
			float r_hit = length(hit_p);

			if (r_hit > R_HORIZON && r_hit >= disk_inner_radius && r_hit <= disk_outer_radius) {
				float graze = abs(v_half.y) / max(length(v_half), 0.0001);
				vec3 d_samp = sample_accretion_disk(hit_p, graze, world_px, TIME, s_off);
				if (d_samp.x > 0.01) {
					float contrib = trans * d_samp.x;
					heat_accum += contrib * d_samp.y;
					hi_accum = max(hi_accum, d_samp.z * trans);
					weight_accum += contrib;
					trans *= (1.0 - d_samp.x);
					if (trans < 0.025) {
						break;
					}
				}
			}
		}

		if (r > disk_inner_radius * 0.92 && r < disk_outer_radius * 1.02) {
			min_disk_gap = min(min_disk_gap, abs(p.y));
		}

		float r2_n = dot(p_next, p_next);
		float r_n = sqrt(max(r2_n, 0.0001));
		if (r_n <= R_HORIZON) {
			hit_horizon = true;
			min_r = min(min_r, r_n);
			break;
		}

		vec3 acc_n = (-1.5 * h2 / (r2_n * r2_n * r_n)) * p_next;
		v = v_half + (0.5 * dt) * acc_n;
		p = p_next;

		if (i == MAX_STEPS - 1 && r_n < 1.85) {
			hit_horizon = true;
		}
	}

	// Anti-blink relativistic photon ring + traveling white lens surges around the Einstein rim
	float spin_dir = (spin_speed >= 0.0) ? 1.0 : -1.0;
	float rim_doppler = 1.0 + clamp((-rel.x / max(length(rel), 0.001)) * spin_dir, -1.0, 1.0) * (doppler_beaming * 0.65);

	float photon_ring = 0.0;
	float photon_surge = 0.0;
	if (!hit_horizon) {
		float b_dist_px = max(0.0, impact_b - B_CRIT) / max(world_px, 0.001);
		float ring_core = 1.0 - smoothstep(0.0, photon_ring_width_px, b_dist_px);
		float ring_halo = exp(-b_dist_px / max(photon_ring_width_px * 2.6, 1.5)) * 0.42;
		float graze_boost = smoothstep(2.05, 1.52, min_r);
		photon_ring = clamp(max(ring_core, ring_halo * graze_boost) * rim_doppler, 0.0, 1.0);

		// Two staggered white energy surges whipping around the gravitationally lensed photon ring
		if (lens_surge_strength > 0.01 && b_dist_px < photon_ring_width_px * 2.2) {
			float ring_ang = atan(rel.y, rel.x);
			float ring_band = 1.0 - smoothstep(0.0, photon_ring_width_px * 1.45, b_dist_px);

			for (int j = 0; j < 2; j++) {
				float jf = float(j);
				float sh = jf * 43.1 + seed * 5.7;
				float r1 = hash11(sh);
				float r2 = hash11(sh + 13.9);
				float period = mix(3.2, 5.6, r1) / max(highlight_frequency, 0.12);
				float active_frac = clamp(0.40 / max(highlight_speed * 0.65, 0.30), 0.20, 0.56);

				float tc = TIME / period + r2;
				float cid = floor(tc);
				float cf = fract(tc);
				if (cf < active_frac) {
					float u = cf / active_frac;
					float life = smoothstep(0.0, 0.14, u) * smoothstep(1.0, 0.76, u);
					float start_a = hash11(sh + cid * 29.3) * TWO_PI;
					float p_ang = start_a - spin_dir * u * (1.85 * PI_VAL);
					float d_ang = mod((ring_ang - p_ang) * spin_dir + PI_VAL, TWO_PI) - PI_VAL;
					float w_len = highlight_length * 0.95;

					if (d_ang > -0.10 && d_ang < w_len) {
						float hd = exp(-pow(d_ang / 0.09, 2.0));
						float wk = smoothstep(w_len, 0.0, d_ang) * smoothstep(-0.10, 0.025, d_ang);
						photon_surge = max(photon_surge, max(hd, wk * 0.78) * life * ring_band * lens_surge_strength);
					}
				}
			}
		}
	}

	float soft_skin = exp(-min_disk_gap * 2.6) * outer_glow_strength * 0.45 * quad_fade;
	float halo_aura = (!hit_horizon)
		? exp(-max(0.0, impact_b - B_CRIT) / 2.2) * outer_glow_strength * 0.55 * quad_fade
		: 0.0;

	float disk_alpha = (1.0 - trans) * quad_fade;
	float avg_heat = (weight_accum > 0.0001) ? (heat_accum / weight_accum) : 0.0;

	float back_ring = photon_ring * trans * quad_fade;
	float total_light = max(avg_heat * clamp(disk_alpha * 1.35, 0.0, 1.0), back_ring * 1.12);
	total_light = max(total_light, (soft_skin + halo_aura) * trans);

	// 1. Resting 5-band warm yellow-gold accretion disk quantization
	float q_val = total_light + dith;
	vec3 plasma_rgb = disk_outer.rgb;
	if (q_val > 0.88) {
		plasma_rgb = disk_core.rgb;
	} else if (q_val > 0.64) {
		plasma_rgb = disk_hot.rgb;
	} else if (q_val > 0.42) {
		plasma_rgb = disk_mid.rgb;
	} else if (q_val > 0.22) {
		plasma_rgb = disk_cool.rgb;
	}

	// 2. Blazing pure-white traveling highlights across the disk, lensed arches & photon ring
	float total_hi = max(hi_accum * quad_fade, photon_surge * trans * quad_fade);
	float q_hi = total_hi + dith * 0.50;
	if (q_hi > 0.54) {
		plasma_rgb = highlight_core.rgb;
	} else if (q_hi > 0.24) {
		plasma_rgb = highlight_edge.rgb;
	}

	if (hit_horizon) {
		// Opaque pitch-black shadow; front disk & front white highlights composite cleanly over it
		float front_vis = smoothstep(0.08, 0.28, max(disk_alpha, hi_accum * quad_fade) + dith * 0.65);
		vec3 final_rgb = mix(horizon_col.rgb, plasma_rgb, front_vis);
		COLOR = vec4(final_rgb, 1.0);
	} else {
		float final_a = clamp(max(max(disk_alpha, total_hi), max(back_ring, (soft_skin + halo_aura) * trans)), 0.0, 1.0);
		if (final_a + dith * 0.65 < 0.14) {
			discard;
		}
		float out_alpha = (final_a > 0.42 || q_hi > 0.24) ? 1.0 : smoothstep(0.12, 0.44, final_a);
		COLOR = vec4(plasma_rgb, out_alpha);
	}
}