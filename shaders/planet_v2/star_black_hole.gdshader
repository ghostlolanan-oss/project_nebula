shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Single-Layer Black Hole Shader - Unified 3D Gravitationally Lensed Disk
// Uses exact Schwarzschild null-geodesic raybending against ONE flat circular
// accretion disk (y = 0) so the wings, front wrap, and top/bottom lensed arches
// are a single continuous entity with zero intersecting halo seams.
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(32.0, 1024.0, 2.0) = 240.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.24;
uniform float seed : hint_range(1.0, 100.0) = 9.1;
uniform float bh_radius : hint_range(0.10, 0.24, 0.005) = 0.14;
uniform float outline_width_px : hint_range(1.5, 10.0, 0.5) = 6;
uniform bool front_wraps_over_core = true; // true = front ribbon wraps across the horizon

group_uniforms Accretion_Disk;
uniform float disk_speed : hint_range(-0.5, 0.5, 0.005) = 0.055;
uniform float disk_outer_radius : hint_range(0.35, 0.495, 0.005) = 0.485;
uniform float disk_tilt : hint_range(1.8, 6.0, 0.05) = 6;
uniform float string_count : hint_range(2.5, 10.0, 0.5) = 3;
uniform float string_sharpness : hint_range(1.2, 4.0, 0.1) = 2.1;
uniform float min_line_width_px : hint_range(1.5, 6.0, 0.25) = 4;
uniform float debris_amount : hint_range(0.0, 1.0, 0.05) = 0.50;
uniform float disk_luminosity : hint_range(1.0, 2.5, 0.05) = 1.0; // Raise to 1.35+ with HDR 2D Glow
uniform int octaves : hint_range(1, 4) = 3;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.15) = 0.055;

group_uniforms Palette_Horizon;
uniform vec4 col_void : source_color = vec4(0.016, 0.008, 0.024, 1.0);            // #040206 pitch black core
uniform vec4 outline_inner_white : source_color = vec4(1.000, 0.980, 0.941, 1.0); // #fffaf0 inner white photon ring
uniform vec4 outline_outer_red : source_color = vec4(0.878, 0.165, 0.110, 1.0);   // #e02a1c outer red photon outline

group_uniforms Palette_Accretion_Disk;
uniform vec4 disk_white : source_color = vec4(1.000, 0.996, 0.960, 1.00);   // #fffef5 blazing white core
uniform vec4 disk_yellow : source_color = vec4(1.000, 0.937, 0.541, 1.00);  // #ffef8a pale solar gold
uniform vec4 disk_orange : source_color = vec4(1.000, 0.710, 0.290, 1.00);  // #ffb54a luminous amber
uniform vec4 disk_red : source_color = vec4(0.961, 0.451, 0.212, 0.98);     // #f57336 bright coral-orange
uniform vec4 disk_crimson : source_color = vec4(0.780, 0.282, 0.184, 0.92); // #c7482f glowing warm vermilion
uniform vec4 disk_bg : source_color = vec4(0.541, 0.188, 0.165, 0.82);      // #8a302a high-luminosity disk base

const float TWO_PI = 6.2831853;
const float B_CRIT = 2.5980762; // Exact Schwarzschild critical impact parameter (3*sqrt(3)/2 * r_s)

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.43, seed * 2.57), vec2(127.1, 311.7))) * 43758.5453123);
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

float fbm(vec2 p) {
	float val = 0.0;
	float amp = 0.5;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		if (i >= octaves) break;
		val += value_noise(p) * amp;
		p = rot * p * 2.02 + vec2(12.3, 21.1);
		amp *= 0.5;
	}
	return val;
}

vec2 rotate_uv(vec2 coord, float angle) {
	coord -= 0.5;
	float c = cos(angle);
	float s = sin(angle);
	coord = mat2(vec2(c, -s), vec2(s, c)) * coord;
	return coord + 0.5;
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

// Evaluates the single unified 3D equatorial accretion disk at a ray-plane crossing
// Returns vec2(body_mask, heat)
vec2 eval_disk_hit(
	vec3 hit, vec3 v_dir, float disk_r_in, float disk_r_out,
	float world_scale, float px, float t
) {
	float r_hit = length(hit.xz);
	if (r_hit <= disk_r_in || r_hit >= disk_r_out) {
		return vec2(0.0);
	}

	float span = max(disk_r_out - disk_r_in, 0.25);
	float radial_pos = clamp((r_hit - disk_r_in) / span, 0.0, 1.0);
	float ang = atan(hit.z, hit.x);

	// Smooth inner & outer radial silhouette of the single continuous ring
	float inner_fade = smoothstep(disk_r_in, disk_r_in + min(0.45, span * 0.10), r_hit);
	float outer_fade = smoothstep(disk_r_out, disk_r_out - max(0.85, span * 0.16), r_hit);
	float body = inner_fade * outer_fade;

	// Local foreshortening so even squashed front/arch strands respect min_line_width_px
	float z_frac = (hit.z * hit.z) / max(r_hit * r_hit, 0.001);
	float sin_inc = clamp(abs(v_dir.y) / max(length(v_dir), 0.001), 0.20, 1.0);
	float foreshorten = mix(1.0, 1.0 / sin_inc, z_frac);
	float dnorm_px = (world_scale * px * foreshorten) / span;

	// Seamless Keplerian shear (left approaches camera -> front -> right -> lensed back)
	float omega = 0.85 + (1.0 - radial_pos) * 1.55;
	float sa = ang + t * TWO_PI * omega;

	vec2 dir1 = vec2(cos(sa), sin(sa));
	vec2 dir2 = vec2(cos(sa * 2.0), sin(sa * 2.0));
	float warp = fbm(dir1 * 1.85 + vec2(radial_pos * 3.2, -t * 0.65));

	// Primary wide light strings
	float freq_a = string_count;
	float cyc_a = radial_pos * freq_a - sa / TWO_PI + warp * 0.52;
	float dcyc_px_a = max(freq_a * dnorm_px, 0.002);
	float dist_px_a = abs(fract(cyc_a) - 0.5) / dcyc_px_a;
	float hw_px_a = max((0.50 / max(string_sharpness, 1.0)) / dcyc_px_a, min_line_width_px * 0.58);
	float strands_a = smoothstep(hw_px_a * 1.15, hw_px_a * 0.15, dist_px_a);

	// Secondary interleaved strands floored above min_line_width_px
	float freq_b = string_count * 1.50;
	float cyc_b = radial_pos * freq_b - (2.0 * sa) / TWO_PI - warp * 0.38 + 0.37;
	float dcyc_px_b = max(freq_b * dnorm_px, 0.002);
	float dist_px_b = abs(fract(cyc_b) - 0.5) / dcyc_px_b;
	float hw_px_b = max((0.44 / max(string_sharpness, 1.0)) / dcyc_px_b, min_line_width_px * 0.50);
	float strands_b = smoothstep(hw_px_b * 1.15, hw_px_b * 0.15, dist_px_b);

	float arc_len_a = smoothstep(0.18, 0.74, fbm(dir1 * 1.45 + vec2(radial_pos * 5.2, 2.7)));
	float arc_len_b = smoothstep(0.24, 0.78, fbm(dir2 * 1.35 + vec2(radial_pos * 7.8, -4.1)));

	// Stretched orbital debris streaks
	vec2 deb_dir = vec2(cos(sa * 2.0), sin(sa * 2.0));
	float debris_raw = value_noise(deb_dir * 2.0 + vec2(radial_pos * 11.5 + warp * 2.0, t * 0.9));
	float debris = smoothstep(0.66, 0.90, debris_raw) * debris_amount;

	float inner_glue = smoothstep(0.26, 0.0, radial_pos) * 0.44;
	float strings = clamp(
		inner_glue
		+ max(strands_a * (0.34 + 0.86 * arc_len_a), strands_b * (0.28 + 0.82 * arc_len_b)) * 0.90
		+ debris * 0.42,
		0.0,
		1.25
	);

	// Relativistic Doppler beaming (approaching left side burns hotter)
	float doppler = clamp((-hit.x / max(r_hit, 0.1)) * (1.0 - radial_pos * 0.30) * 0.14, -0.09, 0.14);

	// High-luminosity lifted backdrop gradient + wide luminous filaments
	float heat = body * (1.0 - radial_pos * 0.36) * (0.34 + 0.86 * strings) + doppler * body;
	return vec2(body, heat);
}

vec4 disk_gradient_color(float heat) {
	if (heat > 0.74) {
		return disk_white;
	} else if (heat > 0.56) {
		return disk_yellow;
	} else if (heat > 0.40) {
		return disk_orange;
	} else if (heat > 0.27) {
		return disk_red;
	} else if (heat > 0.18) {
		return disk_crimson;
	}
	return disk_bg;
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
	float outline_r = outline_width_px / pixels;
	float photon_outer = bh_radius + outline_r;
	float photon_mid = bh_radius + outline_r * 0.52;
	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;
	float t = TIME * disk_speed;

	// Scale world coordinates so the Schwarzschild shadow matches bh_radius exactly
	float world_scale = B_CRIT / max(bh_radius, 0.02);
	float disk_r_in = 1.72;
	float disk_r_out = max(disk_outer_radius * world_scale - 0.55, disk_r_in + 1.2);
	float r_bound = max(disk_r_out + 2.2, 12.0);

	float b = d * world_scale;
	if (b >= r_bound) {
		discard;
	}

	// Tilted orthographic camera ray looking toward the black hole at (0, 0, 0)
	float sin_tilt = clamp(0.75 / max(disk_tilt, 1.0), 0.10, 0.55);
	float cos_tilt = sqrt(max(0.0, 1.0 - sin_tilt * sin_tilt));

	vec3 cam_fwd = vec3(0.0, -sin_tilt, -cos_tilt);
	vec3 cam_right = vec3(1.0, 0.0, 0.0);
	vec3 cam_up = vec3(0.0, cos_tilt, -sin_tilt);

	// Enter right at the bounding sphere to minimize raymarch steps
	float z_entry = sqrt(max(0.0, r_bound * r_bound - b * b));
	vec3 p = (rel.x * world_scale) * cam_right + (-rel.y * world_scale) * cam_up - z_entry * cam_fwd;
	vec3 v = cam_fwd;

	vec3 h_vec = cross(p, v);
	float h2 = dot(h_vec, h_vec);

	float r2 = dot(p, p);
	float r = sqrt(r2);
	vec3 acc = -1.5 * h2 * p / (r2 * r2 * r);

	float front_body = 0.0;
	float front_heat = 0.0;
	float back_body = 0.0;
	float back_heat = 0.0;

	// Velocity-Verlet geodesic raymarch against the single equatorial disk (y = 0)
	for (int i = 0; i < 52; i++) {
		float v_len = max(length(v), 1.0);
		float dt = clamp(r * 0.17 / v_len, 0.045, 0.65);

		vec3 prev_p = p;
		p = p + v * dt + 0.5 * acc * (dt * dt);

		// Check single equatorial plane crossing (y = 0)
		if ((prev_p.y > 0.0 && p.y <= 0.0) || (prev_p.y < 0.0 && p.y >= 0.0)) {
			float denom = prev_p.y - p.y;
			float frac = (abs(denom) > 0.00001) ? clamp(prev_p.y / denom, 0.0, 1.0) : 0.5;
			vec3 hit = mix(prev_p, p, frac);
			vec2 res = eval_disk_hit(hit, v, disk_r_in, disk_r_out, world_scale, px, t);

			if (res.x > 0.001) {
				// dot(hit, cam_fwd) < 0 => near side (in front of black hole)
				if (dot(hit, cam_fwd) < 0.0) {
					if (res.x > front_body) {
						front_body = res.x;
						front_heat = res.y;
					}
				} else {
					if (res.x > back_body) {
						back_body = res.x;
						back_heat = res.y;
					}
				}
			}
		}

		r2 = dot(p, p);
		if (r2 < 1.04) {
			break; // Captured by the event horizon
		}

		r = sqrt(r2);
		vec3 next_acc = -1.5 * h2 * p / (r2 * r2 * r);
		v = v + 0.5 * (acc + next_acc) * dt;
		acc = next_acc;

		if (r > r_bound && dot(p, v) > 0.0) {
			break;
		}
	}

	bool front_visible = front_wraps_over_core && (front_body + dith * 0.70 >= 0.16);

	// Front-to-back 3D compositing: Near Disk -> Event Horizon & Photon Ring -> Far Lensed Disk
	if (d <= photon_outer) {
		if (front_visible) {
			vec4 col = disk_gradient_color(clamp(front_heat + dith, 0.0, 1.0));
			COLOR = vec4(col.rgb * disk_luminosity, col.a);
		} else if (d <= bh_radius) {
			COLOR = col_void;
		} else if (d <= photon_mid) {
			COLOR = outline_inner_white;
		} else {
			COLOR = outline_outer_red;
		}
	} else {
		float combined_body = max(front_body, back_body);
		if (combined_body + dith * 0.70 < 0.16) {
			discard;
		}

		// Seamless merge on wings (only one side hits) + clean front-over-back where near rim crosses lower arch
		float combined_heat = (back_body > 0.001)
			? mix(back_heat, max(front_heat, back_heat * 0.45), smoothstep(0.14, 0.55, front_body))
			: front_heat;

		vec4 col = disk_gradient_color(clamp(combined_heat + dith, 0.0, 1.0));
		COLOR = vec4(col.rgb * disk_luminosity, col.a);
	}
}