shader_type canvas_item;
render_mode unshaded;

uniform float canvas_pixels : hint_range(32.0, 128.0, 1.0) = 80.0;
uniform float projectile_diameter_px : hint_range(8.0, 32.0, 1.0) = 16.0;

uniform float pulse_speed : hint_range(1.0, 25.0) = 11.0;
uniform float pulse_amount : hint_range(0.0, 0.35) = 0.16;

// --- Projectile Shrink & Fadeout Controls ---
// Fraction of impact_progress when the projectile core finishes shrinking to 0 px (lower = vanishes faster)
uniform float projectile_fade_end : hint_range(0.05, 1.0) = 0.22;
// Easing curve for how rapidly the radius collapses (higher = snappier shrink)
uniform float projectile_shrink_curve : hint_range(0.5, 4.0) = 1.6;

// --- Impact Particle Controls ---
uniform int particle_count : hint_range(1, 20) = 12;
uniform float particle_spread_deg : hint_range(10.0, 180.0) = 58.0;
uniform float particle_min_dist : hint_range(4.0, 36.0) = 14.0;
uniform float particle_max_dist : hint_range(8.0, 38.0) = 28.0;
uniform float particle_wave_amp : hint_range(0.0, 10.0) = 3.8;
uniform float particle_wave_freq : hint_range(2.0, 40.0) = 18.0;
// Normalized lifetime (0..1) where sparks begin fading out
uniform float particle_fade_start : hint_range(0.1, 0.95) = 0.55;

// Driven by enemy_projectile.gd: 0.0 = in flight, > 0.0 to 1.0 = impact sequence
uniform float impact_progress : hint_range(0.0, 1.0) = 0.0;
uniform vec2 rebound_dir = vec2(-1.0, 0.0);
uniform float seed = 0.0;

uniform vec4 core_color : source_color = vec4(1.0, 0.98, 0.78, 1.0);
uniform vec4 yellow_color : source_color = vec4(1.0, 0.80, 0.16, 1.0);
uniform vec4 orange_color : source_color = vec4(1.0, 0.40, 0.04, 1.0);
uniform vec4 rim_color : source_color = vec4(0.80, 0.14, 0.0, 0.75);

const int MAX_SPARKS = 20;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

vec4 sample_plasma_orb(vec2 px, float half_radius, float pulse_val) {
	if (half_radius <= 0.25) {
		return vec4(0.0);
	}

	vec2 centered = px / half_radius;
	float dist = length(centered);
	float angle = atan(centered.y, centered.x);

	float ripple = sin(angle * 4.0 + TIME * (pulse_speed * 0.75)) * 0.05;
	float r = dist - (pulse_val - 0.5) * pulse_amount + ripple;

	if (r > 0.96) {
		return vec4(0.0);
	}

	vec4 col;
	if (r < 0.32) {
		col = core_color;
	} else if (r < 0.56) {
		col = yellow_color;
	} else if (r < 0.78) {
		col = orange_color;
	} else {
		col = rim_color;
		col.a *= 0.65 + 0.35 * step(0.35, sin(TIME * 24.0 + angle * 3.0) * 0.5 + 0.5);
	}

	col.rgb *= 1.0 + pulse_val * 0.25;
	return col;
}

vec2 eval_spark_pixel(
	float t,
	vec2 dir,
	vec2 perp,
	float max_dist,
	float amp,
	float freq,
	float phase,
	float side_sign
) {
	float eased_t = 1.0 - pow(1.0 - t, 2.2);
	float forward_dist = eased_t * max_dist;

	float envelope = smoothstep(0.0, 0.18, t) * (1.0 - t * 0.25);
	float lateral = sin(t * freq + phase) * amp * side_sign * envelope;

	vec2 pos = dir * forward_dist + perp * lateral;
	return floor(pos) + 0.5;
}

void fragment() {
	vec2 px = floor(UV * canvas_pixels) + 0.5 - (canvas_pixels * 0.5);
	float pulse = sin(TIME * pulse_speed) * 0.5 + 0.5;

	// -------------------------------------------------------------------------
	// STATE 1: IN-FLIGHT 16 PX PULSING BOLT
	// -------------------------------------------------------------------------
	if (impact_progress <= 0.001) {
		vec4 bolt = sample_plasma_orb(px, projectile_diameter_px * 0.5, pulse);
		if (bolt.a <= 0.01) {
			discard;
		}
		COLOR = bolt;
	}
	// -------------------------------------------------------------------------
	// STATE 2: FAST PROJECTILE SHRINK-FADEOUT + SLOWER SINUSOIDAL SPARKS
	// -------------------------------------------------------------------------
	else {
		vec4 final_col = vec4(0.0);

		// 1. Projectile body shrinks down to 0 px and fades out quickly
		if (impact_progress < projectile_fade_end) {
			float p_t = clamp(impact_progress / max(projectile_fade_end, 0.001), 0.0, 1.0);
			float shrink = pow(1.0 - p_t, projectile_shrink_curve);
			float current_radius = (projectile_diameter_px * 0.5) * shrink;

			vec4 orb = sample_plasma_orb(px, current_radius, 1.0);
			if (orb.a > 0.01) {
				// Brief white-hot compression flash as the bolt collapses
				orb.rgb = mix(orb.rgb, core_color.rgb * 1.35, (1.0 - p_t) * 0.55);
				orb.a *= 1.0 - smoothstep(0.35, 1.0, p_t);
				final_col = orb;
			}
		}

		// 2. Impact sparks spreading opposite to impact along sinusoidal paths
		vec2 base_dir = length(rebound_dir) > 0.001 ? normalize(rebound_dir) : vec2(-1.0, 0.0);
		float base_angle = atan(base_dir.y, base_dir.x);
		float half_spread_rad = radians(particle_spread_deg);

		for (int i = 0; i < MAX_SPARKS; i++) {
			if (i >= particle_count) {
				break;
			}

			float fi = float(i);
			float h1 = hash11(fi * 13.7 + seed);
			float h2 = hash11(fi * 29.3 + seed + 7.1);
			float h3 = hash11(fi * 47.9 + seed + 19.4);

			float delay = h1 * 0.10;
			float life_span = mix(0.72, 1.0, h2) - delay;
			float local_t = (impact_progress - delay) / max(life_span, 0.1);

			if (local_t < 0.0 || local_t > 1.0) {
				continue;
			}

			float ang = base_angle + (h1 - 0.5) * 2.0 * half_spread_rad;
			vec2 s_dir = vec2(cos(ang), sin(ang));
			vec2 s_perp = vec2(-s_dir.y, s_dir.x);

			float max_dist = mix(particle_min_dist, particle_max_dist, h2);
			float amp = mix(particle_wave_amp * 0.55, particle_wave_amp * 1.25, h3);
			float freq = mix(particle_wave_freq * 0.8, particle_wave_freq * 1.25, h1);
			float phase = h2 * 6.28318;
			float side_sign = h3 >= 0.5 ? 1.0 : -1.0;

			float spark_alpha = 1.0 - smoothstep(particle_fade_start, 1.0, local_t);

			// Spark head pixel (2x2 early, 1x1 as it cools)
			vec2 head_px = eval_spark_pixel(local_t, s_dir, s_perp, max_dist, amp, freq, phase, side_sign);
			vec2 delta_head = abs(px - head_px);
			float half_box = local_t < 0.30 ? 1.0 : 0.1;

			if (delta_head.x <= half_box && delta_head.y <= half_box) {
				vec4 spark_col = local_t < 0.28
					? core_color
					: (local_t < 0.65 ? yellow_color : orange_color);
				spark_col.a *= spark_alpha;
				if (spark_col.a > final_col.a) {
					final_col = spark_col;
				}
			}

			// 2 trailing pixel dots along the wave path
			for (int tr = 1; tr <= 2; tr++) {
				float trail_t = local_t - float(tr) * 0.07;
				if (trail_t <= 0.0) {
					continue;
				}
				vec2 trail_px = eval_spark_pixel(trail_t, s_dir, s_perp, max_dist, amp, freq, phase, side_sign);
				if (all(lessThan(abs(px - trail_px), vec2(0.1)))) {
					vec4 t_col = tr == 1 ? yellow_color : orange_color;
					t_col.a *= spark_alpha * (tr == 1 ? 0.65 : 0.35);
					if (t_col.a > final_col.a) {
						final_col = t_col;
					}
				}
			}
		}

		if (final_col.a <= 0.01) {
			discard;
		}
		COLOR = final_col;
	}
}