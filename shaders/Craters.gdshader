shader_type canvas_item;
render_mode blend_mix;

// --- Original PixelPlanets Uniforms (drop-in compatible) ---
uniform float pixels : hint_range(10, 100) = 100.0;
uniform float rotation : hint_range(0.0, 6.28) = 0.0;
uniform vec2 light_origin = vec2(0.39, 0.39);
uniform float time_speed : hint_range(0.0, 1.0) = 0.1;
uniform float light_border : hint_range(0.0, 1.0) = 0.4;
uniform vec4 colors[2] : source_color;
uniform float size = 50.0;
uniform float seed : hint_range(1, 10) = 1.0;
uniform float time = 0.0;

// --- Asteroid-Style Relief & Sparse Micro-Detail Controls ---
group_uniforms Relief_And_Details;
uniform float rim_height : hint_range(0.0, 0.8) = 0.38;
uniform float rim_width : hint_range(0.15, 0.50) = 0.38;
uniform float rim_roughness : hint_range(0.0, 0.30) = 0.12;
uniform float bump_strength : hint_range(0.5, 6.0) = 1.4;
uniform float light_elevation : hint_range(0.2, 1.5) = 0.60;
uniform float rim_highlight : hint_range(0.0, 0.6) = 0.28;
uniform float cavity_shadow : hint_range(0.0, 0.5) = 0.24;
uniform float dither_strength : hint_range(0.0, 0.25) = 0.08;
// Infrequent mini-craters & rocky bumps (set to 0.0 to disable)
uniform float mini_feature_density : hint_range(0.0, 0.35) = 0.14;
uniform float mini_bump_ratio : hint_range(0.0, 1.0) = 0.40;

float rand_tiled(vec2 coord, float wrap_n) {
	coord = mod(coord, vec2(wrap_n));
	return fract(sin(dot(coord.xy, vec2(12.9898, 78.233))) * 15.5453 * seed);
}

// Tiled cubic Value noise (matches asteroid grain, scrolls seamlessly with time)
float value_noise_tiled(vec2 p, float wrap_n) {
	vec2 i = floor(p);
	vec2 f = fract(p);

	float a = rand_tiled(i, wrap_n);
	float b = rand_tiled(i + vec2(1.0, 0.0), wrap_n);
	float c = rand_tiled(i + vec2(0.0, 1.0), wrap_n);
	float d = rand_tiled(i + vec2(1.0, 1.0), wrap_n);

	vec2 cubic = f * f * (3.0 - 2.0 * f);
	return mix(a, b, cubic.x)
		+ (c - a) * cubic.y * (1.0 - cubic.x)
		+ (d - b) * cubic.x * cubic.y;
}

// Preserves original circleNoise placement/frequency while evaluating a
// 3x3 neighborhood so raised ejecta rims never clip across cell edges.
// Returns vec3(height_delta, cavity_ao, rim_strength)
vec3 crater_pass(vec2 p, float wrap_n, float noise_jitter) {
	float base_row = floor(p.y);
	float best_h = 0.0;
	float best_cavity = 0.0;
	float best_rim = 0.0;

	for (int gy = -1; gy <= 1; gy++) {
		float row = base_row + float(gy);
		float row_x = p.x + row * 0.31;
		float base_col = floor(row_x);

		for (int gx = -1; gx <= 1; gx++) {
			float col = base_col + float(gx);
			float h = rand_tiled(vec2(col, row), wrap_n);
			float r = h * 0.25;
			if (r < 0.02) {
				continue;
			}

			vec2 center = vec2(col, row) + vec2(0.25 + h * 0.5);
			float dist = length(vec2(row_x, p.y) - center);
			// Mild rocky irregularity on the crater rim & bowl wall
			float u = (dist / r) * (1.0 + (noise_jitter - 0.5) * rim_roughness);

			if (u < 1.65) {
				float bowl = (u < 1.0) ? -(1.0 - u * u) : 0.0;
				float rim_d = (u - 1.0) / max(rim_width, 0.05);
				float rim = rim_height * exp(-(rim_d * rim_d)) * smoothstep(0.45, 0.85, u);
				float elev = bowl + rim;

				if (elev < best_h) {
					best_h = elev;
				} else if (elev > 0.0 && best_h >= -0.05) {
					best_h = max(best_h, elev);
				}
				best_cavity = max(best_cavity, clamp(-bowl, 0.0, 1.0));
				best_rim = max(best_rim, rim);
			}
		}
	}
	return vec3(best_h, best_cavity, best_rim);
}

// Infrequent mini-craters and small rocky bumps (kept sparse to avoid clutter)
// Returns vec3(height_delta, cavity_ao, feature_mask)
vec3 mini_feature_pass(vec2 p, float wrap_n) {
	if (mini_feature_density <= 0.001) {
		return vec3(0.0);
	}

	float base_row = floor(p.y);
	float best_h = 0.0;
	float best_cavity = 0.0;
	float best_mask = 0.0;

	for (int gy = -1; gy <= 1; gy++) {
		float row = base_row + float(gy);
		float row_x = p.x + row * 0.43;
		float base_col = floor(row_x);

		for (int gx = -1; gx <= 1; gx++) {
			float col = base_col + float(gx);
			vec2 cell_id = vec2(col, row);

			float spawn = rand_tiled(cell_id + vec2(37.0, 19.0), wrap_n);
			if (spawn > mini_feature_density) {
				continue;
			}

			float h = rand_tiled(cell_id + vec2(11.0, 53.0), wrap_n);
			float kind = rand_tiled(cell_id + vec2(71.0, 29.0), wrap_n);
			vec2 center = cell_id + vec2(0.28 + h * 0.44, 0.28 + fract(h * 7.13) * 0.44);
			float r = mix(0.14, 0.24, h);
			float u = length(vec2(row_x, p.y) - center) / r;

			if (u < 1.45) {
				if (kind < mini_bump_ratio) {
					// Isolated positive rocky bump / mound
					if (u < 1.0) {
						float mound = (1.0 - u * u) * (1.0 - u * u) * 0.65;
						best_h = max(best_h, mound);
						best_mask = max(best_mask, smoothstep(1.0, 0.35, u));
					}
				} else {
					// Tiny crisp mini-crater with subtle rim
					float bowl = (u < 1.0) ? -(1.0 - u * u) * 0.72 : 0.0;
					float rim_d = (u - 1.0) / 0.28;
					float rim = rim_height * 0.55 * exp(-(rim_d * rim_d)) * smoothstep(0.5, 0.85, u);
					float elev = bowl + rim;
					if (elev < best_h) {
						best_h = elev;
					} else if (elev > 0.0 && best_h >= -0.03) {
						best_h = max(best_h, elev);
					}
					best_cavity = max(best_cavity, clamp(-bowl, 0.0, 1.0));
					best_mask = max(best_mask, max(clamp(-bowl * 2.0, 0.0, 1.0), rim * 2.2));
				}
			}
		}
	}
	return vec3(best_h, best_cavity, best_mask);
}

// Evaluates the original 2 crater passes + optional sparse mini-features.
// Returns vec4(total_height, cavity_ao, rim_strength, mini_mask)
vec4 evaluate_craters(vec2 uv_s) {
	float wrap_main = max(round(size), 1.0);
	vec2 scroll = vec2(time * time_speed, 0.0);
	float rim_n = value_noise_tiled(uv_s * size * 3.0 + scroll * 3.0, wrap_main * 3.0);

	float total_h = 0.0;
	float total_cavity = 0.0;
	float total_rim = 0.0;

	// Exact 2 passes from original Craters.gdshader
	for (int i = 0; i < 2; i++) {
		vec2 p = (uv_s * size) + (float(i + 1) + 10.0) + scroll;
		vec3 cp = crater_pass(p, wrap_main, rim_n);

		// Deeper bowl overrides overlapping rims
		if (cp.x < total_h) {
			total_h = cp.x;
		} else if (cp.x > 0.0 && total_h >= -0.05) {
			total_h = max(total_h, cp.x);
		}
		total_cavity = max(total_cavity, cp.y);
		total_rim = max(total_rim, cp.z);
	}

	// Sparse mini-craters & bumps (suppressed inside main craters so bowls stay clean)
	float main_occupied = max(step(0.02, total_cavity), step(0.10, total_rim));
	float mini_mask = 0.0;
	if (main_occupied < 0.5 && mini_feature_density > 0.001) {
		float wrap_mini = max(round(size * 2.0), 2.0);
		vec2 p_mini = (uv_s * size * 2.0) + vec2(23.5, 14.2) + scroll * 2.0;
		vec3 mf = mini_feature_pass(p_mini, wrap_mini);
		total_h += mf.x;
		total_cavity = max(total_cavity, mf.y);
		mini_mask = mf.z;
	}

	return vec4(total_h, total_cavity, total_rim, mini_mask);
}

vec2 spherify(vec2 uv) {
	vec2 centered = uv * 2.0 - 1.0;
	float z = sqrt(max(0.0, 1.0 - dot(centered.xy, centered.xy)));
	vec2 sphere = centered / (z + 1.0);
	return sphere * 0.5 + 0.5;
}

vec2 rotate(vec2 coord, float ang) {
	coord -= 0.5;
	coord *= mat2(vec2(cos(ang), -sin(ang)), vec2(sin(ang), cos(ang)));
	return coord + 0.5;
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25;
}

void fragment() {
	// 1. Quantize onto the flat pixel grid before any spherical warp
	vec2 pixel_cell = floor(UV * pixels);
	vec2 uv_raw = pixel_cell / pixels;

	float d_circle = distance(uv_raw, vec2(0.5));
	float d_light = distance(uv_raw, light_origin);
	float a = step(d_circle, 0.49999);

	vec2 uv_s = spherify(rotate(uv_raw, rotation));

	// 2. Sample crater heightfield + centered finite-difference normals (scale-invariant)
	vec4 surf = evaluate_craters(uv_s);
	float eps_uv = 0.04 / max(size, 0.5);
	float h_px = evaluate_craters(uv_s + vec2(eps_uv, 0.0)).x;
	float h_nx = evaluate_craters(uv_s - vec2(eps_uv, 0.0)).x;
	float h_py = evaluate_craters(uv_s + vec2(0.0, eps_uv)).x;
	float h_ny = evaluate_craters(uv_s - vec2(0.0, eps_uv)).x;

	// Normalize slope to cell-space units so lighting works cleanly at any `size`
	vec2 grad = vec2(h_px - h_nx, h_py - h_ny) / (2.0 * eps_uv * max(size, 0.5));
	vec3 normal = normalize(vec3(-grad.x * bump_strength * 0.14, -grad.y * bump_strength * 0.14, 1.0));

	// 3. Rotate global light vector into the same rotated UV frame as the craters
	vec2 raw_light = light_origin - vec2(0.5);
	vec2 light_2d = (length(raw_light) > 0.0001) ? normalize(raw_light) : vec2(-0.7071, -0.7071);
	vec2 light_rot = rotate(light_2d + vec2(0.5), rotation) - vec2(0.5);
	vec3 light_dir = normalize(vec3(light_rot, light_elevation));

	float ndotl = clamp(dot(normal, light_dir), 0.0, 1.0);

	// 4. Clean overlay alpha mask:
	// - Full bowl interior is always visible
	// - Raised rims show as crisp lit/shadow crescents (avoids flat sticker outlines)
	// - Sparse mini-craters & bumps show cleanly where present
	float in_bowl = step(0.03, surf.y);
	float in_rim = step(0.14, surf.z) * step(0.10, abs(ndotl - 0.50) + surf.z * 0.25);
	float in_mini = step(0.25, surf.w);
	float feature_mask = clamp(max(max(in_bowl, in_rim), in_mini), 0.0, 1.0);
	a *= feature_mask;

	// 5. Compose shade with cavity AO + pre-spherify ordered dithering
	float shade = ndotl;
	shade -= surf.y * 0.28; // Recess deep bowl floor
	shade += surf.z * 0.22 * smoothstep(0.45, 0.85, ndotl); // Pop sunlit rim lip
	shade += (bayer_2x2(pixel_cell) - 0.375) * dither_strength;
	shade = clamp(shade, 0.0, 1.0);

	// 6. Auto-derive a 4-tone stepped palette from your existing colors[0] & colors[1]
	vec3 col_deep = colors[1].rgb * (1.0 - cavity_shadow);
	vec3 col_shadow = colors[1].rgb;
	vec3 col_lit = colors[0].rgb;
	vec3 col_rim = mix(colors[0].rgb, vec3(1.0), rim_highlight);

	vec3 final_rgb = col_lit;
	float base_alpha = colors[0].a;

	if (d_light > light_border) {
		// Night side: suppress bright highlights, keep subtle dark-side bowl/rim depth
		final_rgb = (shade < 0.42 && surf.y > 0.25) ? col_deep : col_shadow;
		base_alpha = colors[1].a;
	} else {
		// Day side: 4-band stepped crater shading
		if (shade > 0.72) {
			final_rgb = col_rim;
		} else if (shade > 0.46) {
			final_rgb = col_lit;
		} else if (shade > 0.24) {
			final_rgb = col_shadow;
			base_alpha = colors[1].a;
		} else {
			final_rgb = col_deep;
			base_alpha = colors[1].a;
		}
	}

	a *= step(d_circle, 0.5);
	COLOR = vec4(final_rgb, a * base_alpha);
}