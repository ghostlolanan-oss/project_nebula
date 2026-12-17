shader_type canvas_item;
render_mode unshaded;

// Pixel canvas dimensions (ColorRect centered on projectile origin; +X = forward, -X = tail)
uniform vec2 canvas_size = vec2(72.0, 48.0);
uniform float pixel_size : hint_range(1.0, 4.0, 1.0) = 1.0;

// --- Short Red Laser Pulse Geometry ---
uniform float bolt_length : hint_range(10.0, 44.0, 1.0) = 26.0;
uniform float bolt_half_width : hint_range(1.0, 6.0, 0.5) = 2.5;
uniform float tail_length : hint_range(2.0, 24.0, 1.0) = 12.0;
uniform float shimmer_speed : hint_range(4.0, 60.0, 1.0) = 32.0;

// --- Impact Animation Controls (driven by burst_laser_projectile.gd) ---
uniform float impact_progress : hint_range(0.0, 1.0) = 0.0;
uniform vec2 rebound_dir = vec2(-1.0, 0.0);
uniform float seed = 1.0;
uniform int spark_count : hint_range(0, 14) = 8;
uniform float spark_max_dist : hint_range(8.0, 32.0) = 20.0;

// --- Stepped Crimson / Red Pulse Palette ---
uniform vec4 col_core : source_color = vec4(1.00, 0.96, 0.92, 1.0);
uniform vec4 col_hot_red : source_color = vec4(1.00, 0.30, 0.22, 1.0);
uniform vec4 col_mid_red : source_color = vec4(0.92, 0.08, 0.12, 1.0);
uniform vec4 col_dark_red : source_color = vec4(0.45, 0.02, 0.07, 1.0);

const int MAX_SPARKS = 14;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

// Array-free 4x4 ordered Bayer matrix [0..1) (GL Compatibility safe)
float bayer4(vec2 p) {
	vec2 c = floor(mod(p, 4.0));
	float b0 = mod(floor(c.x * 0.5), 2.0);
	float b1 = mod(floor(c.y * 0.5), 2.0);
	float b2 = mod(c.x, 2.0);
	float b3 = mod(c.y, 2.0);
	float v = mod(b2 + b3, 2.0) * 8.0 + b3 * 4.0 + mod(b0 + b1, 2.0) * 2.0 + b1;
	return (v + 0.5) / 16.0;
}

void fragment() {
	float ps = max(pixel_size, 1.0);
	vec2 cell = floor((UV * canvas_size) / ps);
	vec2 px = (cell + 0.5) * ps - canvas_size * 0.5;
	float bayer = bayer4(cell);
	float t_time = TIME + seed * 2.31;

	vec4 final_col = vec4(0.0);

	// =========================================================================
	// STATE 1: IN-FLIGHT FAST SHORT RED LASER PULSE (+X is nose, -X is tail)
	// =========================================================================
	if (impact_progress <= 0.001) {
		float nose_x = bolt_length * 0.45;
		float rear_x = nose_x - bolt_length;
		float tail_end_x = rear_x - tail_length;

		// 1. Solid stepped laser bolt body (rear_x .. nose_x)
		if (px.x >= rear_x && px.x <= nose_x) {
			float along = clamp((px.x - rear_x) / max(bolt_length, 1.0), 0.0, 1.0); // 0 = rear, 1 = nose
			// Crisp beveled needle nose & gentle taper at the back
			float nose_taper = 1.0 - smoothstep(0.76, 1.0, along) * 0.55;
			float rear_taper = mix(0.65, 1.0, smoothstep(0.0, 0.28, along));
			float shimmer = 1.0 + sin(px.x * 0.45 - t_time * shimmer_speed) * 0.08;
			float cur_hw = max(bolt_half_width * nose_taper * rear_taper * shimmer, 0.65);

			float rn = abs(px.y) / cur_hw;
			if (rn <= 1.25) {
				if (rn < 0.36 && along > 0.14) {
					final_col = col_core;
				} else if (rn < 0.72) {
					final_col = (along > 0.80 && rn < 0.55) ? col_core : col_hot_red;
				} else if (rn <= 1.02) {
					final_col = col_mid_red;
				} else if (bayer < (1.26 - rn) * 2.4) {
					final_col = col_dark_red;
				}
			}
		}
		// 2. Crisp Bayer-dithered crimson wake behind the short pulse
		else if (px.x >= tail_end_x && px.x < rear_x) {
			float tn = clamp((px.x - tail_end_x) / max(tail_length, 1.0), 0.0, 1.0); // 0 = far tail, 1 = bolt rear
			float tail_hw = max(bolt_half_width * 0.65 * tn, 0.5);
			float rn = abs(px.y) / tail_hw;
			if (rn <= 1.05) {
				float keep = tn * (1.05 - rn) * 1.15;
				if (bayer < keep) {
					final_col = (tn > 0.55 && rn < 0.45) ? col_hot_red : col_mid_red;
					if (tn < 0.38) {
						final_col = col_dark_red;
					}
				}
			}
		}
	}
	// =========================================================================
	// STATE 2: SNAPPY LASER IMPACT FLASH + DIRECTIONAL CRIMSON SPARKS
	// =========================================================================
	else {
		float ip = clamp(impact_progress, 0.0, 1.0);

		// 1. Tight diamond flash at impact origin (fades in first 35%)
		if (ip < 0.38) {
			float ft = 1.0 - (ip / 0.38);
			float diam = abs(px.x) + abs(px.y);
			float rad = mix(2.0, 10.0, ft);
			if (diam <= rad) {
				float r = diam / max(rad, 0.5);
				if (r < 0.35) {
					final_col = col_core;
				} else if (r < 0.72) {
					final_col = col_hot_red;
				} else if (bayer < ft * 1.4) {
					final_col = col_mid_red;
				}
			}
		}

		// 2. Short directional red sparks kicking back along rebound_dir
		vec2 base_dir = length(rebound_dir) > 0.01 ? normalize(rebound_dir) : vec2(-1.0, 0.0);
		float base_ang = atan(base_dir.y, base_dir.x);
		float spread_rad = radians(68.0);
		int count = clamp(spark_count, 0, MAX_SPARKS);

		for (int i = 0; i < MAX_SPARKS; i++) {
			if (i >= count) {
				break;
			}
			float fi = float(i);
			float h1 = hash11(fi * 13.7 + seed * 3.1);
			float h2 = hash11(fi * 29.3 + seed * 7.7);
			float ang = base_ang + (h1 - 0.5) * 2.0 * spread_rad;
			vec2 sdir = vec2(cos(ang), sin(ang));

			float dist_max = mix(spark_max_dist * 0.45, spark_max_dist, h2);
			float eased = 1.0 - pow(max(1.0 - ip, 0.0001), 2.2);
			vec2 sp = floor(sdir * (dist_max * eased)) + 0.5;
			float d = length(px - sp);

			if (d <= 1.35 * ps) {
				float life_keep = 1.0 - smoothstep(0.45, 1.0, ip);
				if (bayer < life_keep * 1.25) {
					vec4 scol = ip < 0.28 ? col_core : (ip < 0.62 ? col_hot_red : col_mid_red);
					final_col = scol;
				}
			}
		}
	}

	if (final_col.a <= 0.01) {
		discard;
	}
	COLOR = final_col;
}
