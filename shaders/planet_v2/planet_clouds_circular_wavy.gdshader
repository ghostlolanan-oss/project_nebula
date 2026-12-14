shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Planet V2 - 2.5D/3D Protruding Solid Wavy-Path-Into-Swirl Clouds Shader
// Expands beyond the surface sphere via cloud_altitude_scale so solid cloud
// streams protrude past the planet outline at the limb.
// Sleek, non-blobby solid smoke ribbons (crisp leading head + long tapering
// tail + parallel companion filament) track continuously along predetermined
// wavy circular paths that coil smoothly inward into clear swirl eyes.
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 180.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 27.3;
uniform float outline_width_px : hint_range(1.0, 12.0, 0.5) = 3.0;
uniform float cloud_altitude_scale : hint_range(1.0, 1.16, 0.005) = 1.045; // Protrudes past surface sphere
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.015;           // Slow global rotation of the swirls

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.60;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.26;
uniform float light_border_3 : hint_range(-0.5, 1.0) = 0.00;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.2) = 0.055;
uniform float dither_noise_strength : hint_range(0.0, 0.30, 0.01) = 0.12;

group_uniforms Wavy_Swirl_Tracks;
uniform float swirl_scale : hint_range(1.4, 4.0, 0.1) = 2.05;             // Size of main wavy-swirl systems
uniform float swirl_density : hint_range(0.25, 1.0, 0.02) = 0.72;         // Coverage of swirl systems on the globe
uniform float swirl_tightness : hint_range(2.5, 9.0, 0.1) = 5.4;          // How tightly wavy paths coil into the eye
uniform float path_waviness : hint_range(0.0, 0.10, 0.005) = 0.048;       // Wavy S-curve amplitude along each spiral track
uniform float stream_speed : hint_range(-0.8, 0.8, 0.01) = 0.16;          // Positive = solid ribbons track inward into swirl
uniform float ribbon_thickness : hint_range(0.05, 0.24, 0.005) = 0.125;   // Sleek non-blobby ribbon half-width
uniform float min_line_width_px : hint_range(1.0, 3.5, 0.25) = 1.70;      // Prevents thin inward tails blinking out
uniform float stream_length : hint_range(0.25, 0.88, 0.02) = 0.64;        // Length of each tracking smoke ribbon
uniform float companion_filament : hint_range(0.0, 1.0, 0.05) = 0.62;     // Slender parallel side-wisp along same spiral
uniform float secondary_swirl_strength : hint_range(0.0, 1.0, 0.05) = 0.55; // Smaller companion swirls in open gaps
uniform float cloud_opacity : hint_range(0.1, 1.0, 0.02) = 1.0;           // 1.0 = solid opaque clouds
uniform float cast_shadow_opacity : hint_range(0.0, 0.40, 0.02) = 0.20;
uniform float shadow_offset_px : hint_range(0.5, 8.0, 0.25) = 2.25;

group_uniforms Palette_Clouds;
uniform vec4 cloud_lit : source_color = vec4(0.984, 0.961, 1.000, 1.0);   // #fbf5ff solid lilac-white highlight
uniform vec4 cloud_mid : source_color = vec4(0.831, 0.769, 0.922, 1.0);   // #d4c4eb solid lavender midtone
uniform vec4 cloud_dark : source_color = vec4(0.400, 0.329, 0.541, 1.0);  // #66548a solid twilight violet cloud
uniform vec4 cloud_deep : source_color = vec4(0.176, 0.133, 0.294, 1.0);  // #2d224b solid night violet cloud

const float TWO_PI = 6.28318530;

void vertex() {
	vec2 tex_size = 1.0 / TEXTURE_PIXEL_SIZE;
	VERTEX += (UV - vec2(0.5)) * tex_size * (cloud_altitude_scale - 1.0);
}

vec2 rot2(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, -s), vec2(s, c)) * v;
}

vec3 rotate_y(vec3 v, float a) {
	float s = sin(a);
	float c = cos(a);
	return vec3(v.x * c + v.z * s, v.y, -v.x * s + v.z * c);
}

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

vec4 hash43(vec3 p) {
	vec4 p4 = fract(p.xyzx * vec4(0.1031, 0.1030, 0.0973, 0.1099));
	p4 += dot(p4, p4.wzxy + 33.33);
	return fract((p4.xxyz + p4.yzzw) * p4.zywx);
}

float noise3d(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);

	float n000 = hash13(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash13(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash13(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash13(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash13(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash13(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash13(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash13(i + vec3(1.0, 1.0, 1.0));

	float nx00 = mix(n000, n100, u.x);
	float nx10 = mix(n010, n110, u.x);
	float nx01 = mix(n001, n101, u.x);
	float nx11 = mix(n011, n111, u.x);

	return mix(mix(nx00, nx10, u.y), mix(nx01, nx11, u.y), u.z);
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

// Evaluates one sleek tapered solid ribbon tracking inward along a wavy spiral lane.
// Returns vec2(is_solid_hit, ridge_center_0_to_1)
vec2 eval_swirl_ribbon(
	float d_lane,
	float grad_px,
	float u_phase,
	float seg_len,
	float max_hw_lane,
	float radial_env,
	float flutter_seed,
	float t_now
) {
	float tail_start = 0.06;
	if (u_phase < tail_start || u_phase > tail_start + seg_len) {
		return vec2(0.0);
	}

	// Normalized position along the stream: 1.0 = leading inward head, 0.0 = trailing outer tail
	float t_seg = (u_phase - tail_start) / max(seg_len, 0.05);

	// Crisp rounded leading head + long slender trailing tail, tapered smoothly at rim & eye
	float head = smoothstep(1.0, 0.74, t_seg);
	float tail = pow(smoothstep(0.0, 0.82, t_seg), 0.90);
	float pinch = 0.85 + 0.15 * sin(t_seg * 9.5 + flutter_seed * TWO_PI);
	float profile = head * tail * pinch * radial_env;

	if (profile < 0.06) {
		return vec2(0.0);
	}

	// Subtle trailing flutter strictly inside the lane keeps the tail lively without blobbing
	float tail_flutter = sin(t_seg * 8.5 - t_now * 1.4 + flutter_seed * 11.0) * 0.024 * (1.0 - t_seg);
	float dist_px = abs(d_lane - tail_flutter) / grad_px;

	float tip_taper = smoothstep(0.06, 0.22, profile);
	float nat_hw_px = (max_hw_lane * profile) / grad_px;
	float floor_hw_px = min_line_width_px * 0.50 * tip_taper;
	// Clamp to 38% of physical lane width so adjacent spiral arms stay cleanly separated near the eye
	float max_lane_hw_px = 0.38 / grad_px;
	float hw_px = min(max(nat_hw_px, floor_hw_px), max_lane_hw_px);

	if (dist_px <= hw_px && hw_px > 0.32) {
		float ridge = 1.0 - clamp(dist_px / max(hw_px, 0.001), 0.0, 1.0);
		return vec2(1.0, ridge * (0.45 + 0.55 * profile));
	}
	return vec2(0.0);
}

// Evaluates predetermined wavy circular paths curving into 3D swirls across a voxel shell.
vec2 eval_swirl_layer(
	vec3 pos,
	vec3 dp_x,
	vec3 dp_y,
	float scale,
	float density,
	float seed_off,
	float speed_mult,
	float width_mult,
	float t_now
) {
	vec3 sp = pos * scale;
	vec3 cell = floor(sp);

	vec2 best_hit = vec2(0.0);
	float best_age = -1.0;

	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			for (int z = -1; z <= 1; z++) {
				vec3 id = cell + vec3(float(x), float(y), float(z));
				vec4 rnd = hash43(id + vec3(seed_off));
				if (rnd.w > density) {
					continue;
				}

				// Keep centers strictly inside [0.22..0.78] & close to shell so swirls never clip
				vec3 voxel_pt = id + 0.22 + 0.56 * rnd.xyz;
				float r_vox = length(voxel_pt);
				if (r_vox < 0.001 || abs(r_vox - scale) > 0.65) {
					continue;
				}

				vec3 c_dir = voxel_pt / r_vox;
				float cos_ang = dot(pos, c_dir);
				if (cos_ang <= 0.22) {
					continue;
				}

				vec4 rnd2 = hash43(id + vec3(seed_off + 23.7));
				float rad_world = mix(0.46, 0.72, rnd2.x);
				float ang_rad = rad_world / scale;

				// Constant tangent basis per swirl eliminates any polar seam inside the vortex
				vec3 up_c = (abs(c_dir.y) < 0.9) ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
				vec3 e1 = normalize(cross(up_c, c_dir));
				vec3 e2 = cross(c_dir, e1);

				vec2 local_xy = vec2(dot(pos, e1), dot(pos, e2));
				float r = length(local_xy);
				float d = r / max(ang_rad, 0.001);
				if (d >= 1.06 || d <= 0.10) {
					continue;
				}

				float theta = atan(local_xy.y, (abs(local_xy.x) + abs(local_xy.y) > 0.0001) ? local_xy.x : 0.0001);
				float spin = (rnd2.y > 0.5) ? 1.0 : -1.0;
				float p1 = rnd2.z * TWO_PI;
				float p2 = rnd2.w * TWO_PI;
				float arm_count = (rnd2.x > 0.56) ? 3.0 : 2.0;

				// Predetermined wavy radial undulation (integer theta harmonics = 100% seam-free)
				float wave_env = smoothstep(0.14, 0.40, d) * smoothstep(1.06, 0.78, d);
				float d_wave = (0.65 * sin(3.0 * theta + p1) + 0.35 * sin(5.0 * theta + p2)) * path_waviness * wave_env;
				float d_w = clamp(d + d_wave, 0.08, 1.12);

				// Logarithmic inward progress: wide wavy circular arcs outside -> tight coil around eye
				float s_raw = -log(d_w + 0.05);
				float s_norm = clamp((s_raw + 0.06) / 1.84, 0.0, 1.0);

				// Seam-free predetermined wavy spiral lanes
				float arm_coord = (arm_count * theta - spin * swirl_tightness * s_raw) / TWO_PI + rnd2.z;
				float arm_idx = mod(floor(arm_coord), arm_count);
				if (arm_idx >= arm_count - 0.5) {
					arm_idx = 0.0;
				}
				float d_lane = fract(arm_coord) - 0.5;

				// Exact analytical screen-space pixel gradient of the wavy spiral lane
				vec2 ur = local_xy / max(r, 0.0001);
				vec2 ut = vec2(-ur.y, ur.x);
				float dw_dt = (1.95 * cos(3.0 * theta + p1) + 1.75 * cos(5.0 * theta + p2)) * path_waviness * wave_env;
				float d_arm_dr = (spin * swirl_tightness / max(ang_rad * (d_w + 0.05), 0.001)) / TWO_PI;
				float d_arm_dt = (arm_count + spin * swirl_tightness * dw_dt / max(d_w + 0.05, 0.05)) / max(r * TWO_PI, 0.001);
				vec2 g_2d = ur * d_arm_dr + ut * d_arm_dt;
				vec3 g_3d = e1 * g_2d.x + e2 * g_2d.y;
				float grad_px = clamp(length(vec2(dot(g_3d, dp_x), dot(g_3d, dp_y))), 0.003, 0.45);

				// Per-arm seeded ribbon timing & companion filament
				float arm_seed = arm_idx * 19.7 + rnd2.z * 73.1 + seed_off;
				float r_ph  = hash11(arm_seed + 5.3);
				float r_spd = hash11(arm_seed + 13.7);
				float r_len = hash11(arm_seed + 29.1);
				float r_off = hash11(arm_seed + 43.9);
				float r_sub = hash11(arm_seed + 61.3);

				float seg_count = (r_len > 0.42) ? 2.0 : 1.0;
				float arm_spd = stream_speed * speed_mult * mix(0.80, 1.25, r_spd);
				float u_main = fract(s_norm * seg_count - t_now * arm_spd + r_ph);

				// Smooth taper at outer entry & right around the hollow central eye
				float radial_env = smoothstep(1.06, 0.80, d) * smoothstep(0.13, 0.30, d);
				float center_off = (r_off - 0.5) * 0.10;
				float main_len = clamp(stream_length * mix(0.80, 1.15, r_len), 0.24, 0.86);
				float main_hw = ribbon_thickness * width_mult * mix(0.82, 1.14, r_len);

				vec2 hit = eval_swirl_ribbon(
					d_lane - center_off,
					grad_px,
					u_main,
					main_len,
					main_hw,
					radial_env,
					r_ph,
					t_now
				);

				// Optional slender parallel companion filament drafting inward along the same wavy swirl
				if (companion_filament > 0.01 && r_sub < companion_filament) {
					float side = (r_off > 0.5) ? -1.0 : 1.0;
					float sub_off = center_off + side * clamp(main_hw * 1.65, 0.14, 0.24);
					float u_sub = fract(u_main + 0.18 + r_sub * 0.28);
					float sub_len = clamp(main_len * 0.72, 0.20, 0.72);
					float sub_hw = main_hw * 0.54;

					vec2 sub_hit = eval_swirl_ribbon(
						d_lane - sub_off,
						grad_px,
						u_sub,
						sub_len,
						sub_hw,
						radial_env,
						r_sub,
						t_now
					);
					if (sub_hit.x > 0.5 && (hit.x < 0.5 || sub_hit.y > hit.y)) {
						hit = sub_hit;
					}
				}

				if (hit.x > 0.5 && rnd.w > best_age) {
					best_age = rnd.w;
					best_hit = hit;
				}
			}
		}
	}

	return best_hit;
}

vec2 sample_all_swirls(vec3 pos, vec3 dp_x, vec3 dp_y, float t_now) {
	vec2 main_h = eval_swirl_layer(pos, dp_x, dp_y, swirl_scale, swirl_density, seed * 13.7, 1.0, 1.0, t_now);
	if (main_h.x > 0.5) {
		return main_h;
	}
	if (secondary_swirl_strength > 0.01) {
		vec2 sub_h = eval_swirl_layer(
			pos, dp_x, dp_y,
			swirl_scale * 1.62,
			swirl_density * 0.62 * secondary_swirl_strength,
			seed * 37.9 + 11.3,
			1.25,
			0.88,
			t_now
		);
		return sub_h;
	}
	return vec2(0.0);
}

void fragment() {
	float eff_pixels = max(round(pixels * cloud_altitude_scale * 0.5) * 2.0, 16.0);
	vec2 cell = floor(UV * eff_pixels);
	vec2 uv = (cell + 0.5) / eff_pixels;

	float cloud_r = 0.495;
	float d_circle = distance(uv, vec2(0.5));
	if (d_circle > cloud_r) {
		discard;
	}

	vec2 raw_light = light_origin - vec2(0.5);
	vec2 light_2d = (length(raw_light) > 0.0001) ? normalize(raw_light) : vec2(-0.7071, -0.7071);
	vec3 light_dir = normalize(vec3(light_2d, light_elevation));

	vec2 p = (uv - 0.5) / cloud_r;
	float z = sqrt(max(0.0, 1.0 - dot(p, p)));
	vec3 screen_normal = normalize(vec3(p, z));

	float spin = TIME * roll_speed;
	vec3 tilted_pos = vec3(rot2(screen_normal.xy, rotation), screen_normal.z);
	vec3 pos = rotate_y(tilted_pos, spin);

	vec3 tilted_light = vec3(rot2(light_dir.xy, rotation), light_dir.z);
	vec3 local_light = rotate_y(tilted_light, spin);

	// 1-pixel inward screen steps in 3D sphere space for exact anti-blink ribbon widths
	float px_p = 1.0 / max(eff_pixels * cloud_r, 8.0);
	vec2 p_dx = p + vec2((p.x > 0.0) ? -px_p : px_p, 0.0);
	vec2 p_dy = p + vec2(0.0, (p.y > 0.0) ? -px_p : px_p);
	vec3 sn_dx = normalize(vec3(p_dx, sqrt(max(0.0, 1.0 - dot(p_dx, p_dx)))));
	vec3 sn_dy = normalize(vec3(p_dy, sqrt(max(0.0, 1.0 - dot(p_dy, p_dy)))));
	vec3 dp_x = rotate_y(vec3(rot2(sn_dx.xy, rotation), sn_dx.z), spin) - pos;
	vec3 dp_y = rotate_y(vec3(rot2(sn_dy.xy, rotation), sn_dy.z), spin) - pos;

	vec2 hit = sample_all_swirls(pos, dp_x, dp_y, TIME);
	float base_ndotl = dot(pos, local_light);

	if (hit.x < 0.5) {
		// Subtle drop shadow cast onto the planet surface below (clipped cleanly inside planet rim)
		float planet_inner_r = max((0.495 - outline_width_px / pixels) / max(cloud_altitude_scale, 1.0), 0.05);
		if (cast_shadow_opacity > 0.005 && d_circle <= planet_inner_r && base_ndotl > 0.04) {
			vec2 s_uv = uv + light_2d * (shadow_offset_px / eff_pixels);
			vec2 sp_s = (s_uv - 0.5) / cloud_r;
			float sr2 = dot(sp_s, sp_s);
			if (sr2 < 1.0) {
				vec3 sn_s = normalize(vec3(sp_s, sqrt(1.0 - sr2)));
				vec3 pos_s = rotate_y(vec3(rot2(sn_s.xy, rotation), sn_s.z), spin);
				if (sample_all_swirls(pos_s, dp_x, dp_y, TIME).x > 0.5) {
					float sun_vis = smoothstep(0.04, 0.36, base_ndotl);
					COLOR = vec4(0.06, 0.03, 0.14, cast_shadow_opacity * sun_vis);
				} else {
					discard;
				}
			} else {
				discard;
			}
		} else {
			discard;
		}
	} else {
		// Solid 3D shaded ribbon with crisp ridge highlight along its spine
		float lit = base_ndotl + hit.y * 0.16 * smoothstep(-0.18, 0.55, base_ndotl);

		// Y-axis rolling noise + Bayer dithering breaks circular shade rings
		vec3 y_band_p = vec3(pos.x * 2.5, pos.y * 5.6, pos.z * 2.5) + vec3(seed * 3.1, seed * 5.3, seed * 2.1);
		float roll_n = (noise3d(y_band_p) - 0.5) * dither_noise_strength;
		float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;
		lit += roll_n + dith;

		vec4 col = cloud_deep;
		if (lit > light_border_1) {
			col = cloud_lit;
		} else if (lit > light_border_2) {
			col = cloud_mid;
		} else if (lit > light_border_3) {
			col = cloud_dark;
		}

		COLOR = vec4(col.rgb, col.a * cloud_opacity);
	}
}