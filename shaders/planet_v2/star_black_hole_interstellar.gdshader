shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Planet V2 - True 3D Geodesic Interstellar Black Hole Shader (Classic White)
// Single-pass 3D Schwarzschild null-geodesic raymarcher (Velocity Verlet):
//   - Front equatorial disk passes cleanly in front of the opaque black shadow
//   - Far side bends naturally into top & bottom gravitationally lensed arches
//   - Anti-blink photon ring hugs the exact shadow boundary without flickering
//   - Zero y=0 center-line seam, zero atan swirl seam, zero quad-edge clipping
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(32.0, 1024.0, 2.0) = 240.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.14;
uniform float seed : hint_range(1.0, 100.0) = 8.3;
uniform float canvas_scale : hint_range(1.0, 2.0, 0.05) = 1.0;        // Expand > 1.0 for ultra-wide disks at 1:1 pixel size
uniform float view_scale : hint_range(16.0, 32.0, 0.5) = 22.0;        // Higher = smaller core + more outer margin

group_uniforms Black_Hole_3D_Geometry;
uniform float disk_tilt : hint_range(0.04, 0.55, 0.01) = 0.17;        // Viewing elevation above equatorial plane (rad)
uniform float disk_inner_radius : hint_range(1.80, 3.40, 0.05) = 2.20;// Inner glowing edge (outside R_s = 1.0)
uniform float disk_outer_radius : hint_range(5.50, 12.50, 0.1) = 9.40;// Outer disk reach (9.4 / 22.0 = 0.427 < 0.495)
uniform float spin_speed : hint_range(-2.5, 2.5, 0.02) = 0.48;        // Orbital plasma swirl velocity
uniform float spiral_tightness : hint_range(0.5, 5.0, 0.05) = 2.35;   // Fixed logarithmic spiral shear (never winds up)
uniform float ring_density : hint_range(1.5, 6.0, 0.1) = 3.2;         // Concentric orbital filament lanes
uniform float disk_turbulence : hint_range(0.0, 1.5, 0.05) = 0.72;    // Plasma streak breakup
uniform float doppler_beaming : hint_range(0.0, 0.55, 0.02) = 0.24;   // Brightens approaching side, cools receding side
uniform float photon_ring_width_px : hint_range(1.0, 3.5, 0.1) = 1.75;// Guaranteed anti-blink photon ring width
uniform float outer_glow_strength : hint_range(0.0, 0.8, 0.02) = 0.28;// Subtle gravitational lensing halo
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.14, 0.005) = 0.05;

group_uniforms Palette_Interstellar_White;
uniform vec4 horizon_col : source_color = vec4(0.000, 0.000, 0.000, 1.0); // #000000 opaque event horizon shadow
uniform vec4 disk_core : source_color = vec4(1.000, 1.000, 1.000, 1.0);   // #ffffff blazing white core & photon ring
uniform vec4 disk_hot : source_color = vec4(0.894, 0.937, 0.992, 1.0);    // #e4effd crisp ice-white plasma streak
uniform vec4 disk_mid : source_color = vec4(0.620, 0.690, 0.800, 1.0);    // #9eb0cc luminous silver-slate band
uniform vec4 disk_cool : source_color = vec4(0.329, 0.384, 0.486, 1.0);   // #54627c cool ash-blue mid outer stream
uniform vec4 disk_outer : source_color = vec4(0.141, 0.169, 0.231, 1.0);  // #242b3b faint receding edge filament

const float R_HORIZON = 1.04;
const float B_CRIT = 2.598076; // Exact Schwarzschild shadow impact parameter (3*sqrt(3)/2)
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

// Samples the 3D equatorial accretion disk at an exact y=0 plane intersection.
// Uses two constant-speed sheared Cartesian frames -> zero atan seam & zero long-time windup.
// Returns vec2(local_alpha, local_heat)
vec2 sample_accretion_disk(vec3 hit_p, float t_now, vec2 s_off) {
	float r = length(hit_p.xz);
	if (r < disk_inner_radius || r > disk_outer_radius) {
		return vec2(0.0);
	}

	float r_span = max(disk_outer_radius - disk_inner_radius, 0.5);
	float r_t = clamp((r - disk_inner_radius) / r_span, 0.0, 1.0);
	float spin_dir = (spin_speed >= 0.0) ? 1.0 : -1.0;

	// Smooth inner ramp & feathered outer radial envelope (no hard circular edge clip)
	float inner_env = smoothstep(0.0, 0.075, r_t);
	float outer_env = smoothstep(1.0, 0.62, r_t);
	float radial_env = inner_env * outer_env;

	// Dual differential Keplerian layers: inner layer orbits faster than outer layer
	// Fixed log(r) spiral pitch guarantees crisp streaks even after hours of runtime
	float log_r = log(max(r, 0.5));
	float ang_fast = t_now * (spin_speed * 1.45) - spin_dir * spiral_tightness * log_r;
	float ang_slow = t_now * (spin_speed * 0.62) - spin_dir * (spiral_tightness * 0.72) * log_r + 2.3;

	vec2 dir_xz = hit_p.xz / max(r, 0.0001);
	vec2 p_fast = rot2(dir_xz, ang_fast);
	vec2 p_slow = rot2(dir_xz, ang_slow);

	// Seamless orbital streak noise (evaluated on unit circle + radial coord = zero atan cut)
	float streak_fast = fbm2d(p_fast * 2.15 + vec2(r * 0.42, -r * 0.28) + s_off);
	float streak_slow = fbm2d(p_slow * 2.65 + vec2(-r * 0.35, r * 0.48) + s_off + vec2(17.3, 9.1));
	float speed_mix = smoothstep(0.10, 0.85, r_t);
	float streak = mix(streak_fast, streak_slow, speed_mix);

	// Sharp concentric orbital plasma lanes bent gently by turbulence
	float warp_r = (streak - 0.5) * disk_turbulence * 1.45;
	float lane_a = 0.5 + 0.5 * sin((r * ring_density + warp_r * 2.2) * 2.4 + seed * 1.3);
	float lane_b = 0.5 + 0.5 * sin((r * ring_density * 1.95 - warp_r * 2.8) * 2.4 + 1.9);

	float filaments = mix(0.45, 1.0, pow(lane_a, 1.35) * 0.68 + pow(lane_b, 1.70) * 0.46);
	float density = radial_env * filaments * mix(0.65, 1.25, streak);

	// Thermal profile: incandescent inner ISCO edge cooling smoothly outward
	float inner_heat = pow(1.0 - r_t, 1.25);

	// Relativistic Doppler beaming: approaching side (-x for +spin_speed) beams brighter
	float doppler = clamp((-hit_p.x / max(r, 0.001)) * spin_dir, -1.0, 1.0);
	float beam = 1.0 + doppler * doppler_beaming * (1.0 - r_t * 0.40);

	float heat = (inner_heat * 0.72 + filaments * 0.36 + (streak - 0.5) * 0.22) * beam;
	float alpha = clamp(smoothstep(0.06, 0.58, density) * (0.45 + 0.55 * inner_env), 0.0, 0.96);

	return vec2(alpha, clamp(heat, 0.0, 1.35));
}

void fragment() {
	float eff_pixels = max(round(pixels * canvas_scale * 0.5) * 2.0, 32.0);
	vec2 cell = floor(UV * eff_pixels);
	vec2 uv = (cell + 0.5) / eff_pixels;

	// Flip Y so +Y is screen-up; front disk dips slightly below center, tall lensed arch rises above
	vec2 rel_screen = vec2(uv.x - 0.5, -(uv.y - 0.5)) * canvas_scale;
	vec2 rel = rot2(rel_screen, rotation);

	// Soft quad-edge guard ensures zero hard square clipping even if disk_outer_radius is pushed high
	float edge_box = max(abs(uv.x - 0.5), abs(uv.y - 0.5));
	if (edge_box > 0.495) {
		discard;
	}
	float quad_fade = smoothstep(0.495, 0.445, edge_box);

	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;
	vec2 s_off = vec2(seed * 3.7, seed * 6.1);

	// Construct 3D perspective camera ray tilted above the equatorial accretion disk (y = 0)
	vec3 ro_cam = vec3(0.0, 0.0, CAM_DIST);
	vec3 rd_cam = normalize(vec3(rel * view_scale, -CAM_DIST));

	vec3 p = rotate_x(ro_cam, -disk_tilt);
	vec3 v = rotate_x(rd_cam, -disk_tilt);

	// Conserved specific angular momentum h^2 = |p x v|^2 for exact Schwarzschild null geodesics
	vec3 h_vec = cross(p, v);
	float h2 = dot(h_vec, h_vec);
	float impact_b = sqrt(max(h2, 0.0));

	float escape_r = max(CAM_DIST + 2.0, disk_outer_radius * 1.45);
	float min_r = length(p);
	bool hit_horizon = false;

	// Front-to-back transmittance accumulator (handles front bar, lensed arches & secondary ring)
	float trans = 1.0;
	float heat_accum = 0.0;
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

		// Adaptive step: tiny near the photon sphere (r ~ 1.5), large in far flat space
		float dt = clamp(r * 0.082, 0.045, 0.85);
		// Tighten step slightly right near the equatorial plane for ultra-clean intersection accuracy
		if (r < disk_outer_radius * 1.15 && abs(p.y) < 1.2) {
			dt = min(dt, max(0.045, abs(p.y) * 0.65 + 0.06));
		}

		// Symplectic 2nd-order Velocity Verlet step for exact GR geodesic: a = -1.5 * h^2 * p / r^5
		vec3 acc = (-1.5 * h2 / (r2 * r2 * r)) * p;
		vec3 v_half = v + (0.5 * dt) * acc;
		vec3 p_next = p + dt * v_half;

		// Exact zero-seam equatorial plane crossing: (p.y > 0) != (p_next.y > 0) triggers ONCE even at y == 0
		if ((p.y > 0.0) != (p_next.y > 0.0)) {
			float denom = p.y - p_next.y;
			float t_c = (abs(denom) > 1e-6) ? clamp(p.y / denom, 0.0, 1.0) : 0.5;
			vec3 hit_p = mix(p, p_next, t_c);
			float r_hit = length(hit_p);

			if (r_hit > R_HORIZON && r_hit >= disk_inner_radius && r_hit <= disk_outer_radius) {
				vec2 d_samp = sample_accretion_disk(hit_p, TIME, s_off);
				if (d_samp.x > 0.01) {
					float contrib = trans * d_samp.x;
					heat_accum += contrib * d_samp.y;
					weight_accum += contrib;
					trans *= (1.0 - d_samp.x);
					if (trans < 0.025) {
						break;
					}
				}
			}
		}

		// Track closest graze over the disk annulus for a soft, banding-free 3D atmospheric sheen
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

		// Rays trapped orbiting the photon sphere at MAX_STEPS belong to the capture boundary
		if (i == MAX_STEPS - 1 && r_n < 1.85) {
			hit_horizon = true;
		}
	}

	// Anti-blink relativistic photon ring hugging the exact outside of the black hole shadow
	// Attenuated by remaining `trans` so the front equatorial disk naturally passes IN FRONT of it
	float world_px = view_scale / max(pixels, 32.0);
	float spin_dir = (spin_speed >= 0.0) ? 1.0 : -1.0;
	float rim_doppler = 1.0 + clamp((-rel.x / max(length(rel), 0.001)) * spin_dir, -1.0, 1.0) * (doppler_beaming * 0.65);

	float photon_ring = 0.0;
	if (!hit_horizon) {
		float b_dist_px = max(0.0, impact_b - B_CRIT) / max(world_px, 0.001);
		float ring_core = 1.0 - smoothstep(0.0, photon_ring_width_px, b_dist_px);
		float ring_halo = exp(-b_dist_px / max(photon_ring_width_px * 2.6, 1.5)) * 0.42;
		float graze_boost = smoothstep(2.05, 1.52, min_r);
		photon_ring = clamp(max(ring_core, ring_halo * graze_boost) * rim_doppler, 0.0, 1.0);
	}

	// Subtle 3D volumetric atmospheric glow right around the lensed disk & shadow
	float soft_skin = exp(-min_disk_gap * 2.6) * outer_glow_strength * 0.45 * quad_fade;
	float halo_aura = (!hit_horizon)
		? exp(-max(0.0, impact_b - B_CRIT) / 2.2) * outer_glow_strength * 0.55 * quad_fade
		: 0.0;

	// Combine front-to-back disk light + behind-disk photon ring + soft lensing halo
	float disk_alpha = (1.0 - trans) * quad_fade;
	float avg_heat = (weight_accum > 0.0001) ? (heat_accum / weight_accum) : 0.0;

	float back_ring = photon_ring * trans * quad_fade;
	float total_light = max(avg_heat * clamp(disk_alpha * 1.35, 0.0, 1.0), back_ring * 1.15);
	total_light = max(total_light, (soft_skin + halo_aura) * trans);

	// Quantize luminous plasma into crisp 5-band Interstellar white-silver pixel art
	float q_val = total_light + dith;
	vec3 plasma_rgb = disk_outer.rgb;
	if (q_val > 0.86) {
		plasma_rgb = disk_core.rgb;
	} else if (q_val > 0.64) {
		plasma_rgb = disk_hot.rgb;
	} else if (q_val > 0.42) {
		plasma_rgb = disk_mid.rgb;
	} else if (q_val > 0.22) {
		plasma_rgb = disk_cool.rgb;
	}

	if (hit_horizon) {
		// Event horizon is ALWAYS 100% opaque pitch black; front disk composites cleanly over it
		float front_vis = smoothstep(0.08, 0.28, disk_alpha + dith * 0.65);
		vec3 final_rgb = mix(horizon_col.rgb, plasma_rgb, front_vis);
		COLOR = vec4(final_rgb, 1.0);
	} else {
		// Outside the shadow: crisp pixel-art cutoff over transparent space (zero muddy edge halo)
		float final_a = clamp(max(disk_alpha, max(back_ring, (soft_skin + halo_aura) * trans)), 0.0, 1.0);
		if (final_a + dith * 0.65 < 0.14) {
			discard;
		}
		// Keep outer wisps cleanly quantized in alpha as well so pixel silhouettes stay razor sharp
		float out_alpha = (final_a > 0.42) ? 1.0 : smoothstep(0.12, 0.44, final_a);
		COLOR = vec4(plasma_rgb, out_alpha);
	}
}