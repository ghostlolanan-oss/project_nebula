shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Planet V2 - 2.5D/3D Protruding Solid Wispy Smoke-Track Clouds Shader
// Expands beyond the surface sphere via cloud_altitude_scale so solid cloud
// streams protrude past the planet outline at the limb.
// Sleek, non-blobby solid smoke ribbons track continuously along predetermined
// parallel wavy 3D jet-stream paths with tapered tails, anti-blink pixel width
// floor, Y-axis rolling dither breakup, and subtle surface drop shadows.
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 180.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 14.7;
uniform float outline_width_px : hint_range(1.0, 12.0, 0.5) = 3.0;
uniform float cloud_altitude_scale : hint_range(1.0, 1.16, 0.005) = 1.045; // Protrudes past surface sphere
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.015;           // Slow rotation of the wavy tracks

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.60;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.26;
uniform float light_border_3 : hint_range(-0.5, 1.0) = 0.00;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.2) = 0.055;
uniform float dither_noise_strength : hint_range(0.0, 0.30, 0.01) = 0.12;

group_uniforms Wavy_Path_Smoke_Streams;
uniform float wisp_band_count : hint_range(5.0, 18.0, 0.5) = 10.0;         // Parallel predetermined wavy lanes
uniform float wisp_waviness : hint_range(0.1, 2.0, 0.05) = 0.85;           // Amplitude of the wavy paths
uniform float stream_speed : hint_range(-0.4, 0.4, 0.005) = 0.055;         // Speed smoke glides along each path
uniform float wisp_thickness : hint_range(0.05, 0.24, 0.005) = 0.115;      // Sleek non-blobby ribbon half-width
uniform float min_line_width_px : hint_range(1.0, 3.5, 0.25) = 1.75;       // Prevents thin smoke tails blinking out
uniform float lane_density : hint_range(0.25, 1.0, 0.02) = 0.78;           // Fraction of parallel tracks populated
uniform float stream_length : hint_range(0.25, 0.88, 0.02) = 0.62;         // Length of each tracking smoke ribbon
uniform float companion_filament : hint_range(0.0, 1.0, 0.05) = 0.60;      // Thin parallel side-wisp drafting along path
uniform float cloud_opacity : hint_range(0.1, 1.0, 0.02) = 1.0;            // 1.0 = solid opaque clouds
uniform float cast_shadow_opacity : hint_range(0.0, 0.40, 0.02) = 0.20;
uniform float shadow_offset_px : hint_range(0.5, 8.0, 0.25) = 2.25;

group_uniforms Palette_Clouds;
uniform vec4 cloud_lit : source_color = vec4(0.980, 0.988, 1.000, 1.0);    // #fafcff solid sunlit white cloud
uniform vec4 cloud_mid : source_color = vec4(0.761, 0.812, 0.902, 1.0);    // #c2cfe6 solid silver-blue midtone
uniform vec4 cloud_dark : source_color = vec4(0.349, 0.412, 0.576, 1.0);   // #596993 solid twilight cloud
uniform vec4 cloud_deep : source_color = vec4(0.141, 0.176, 0.302, 1.0);   // #242d4d solid night cloud

const float PI_VAL = 3.14159265;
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

// Continuous predetermined parallel wavy jet-stream coordinate on the 3D sphere.
// Uses strictly integer longitude harmonics so every wavy track wraps seamlessly 360 deg.
float eval_lane_coord(vec3 pos, float p1, float p2, float p3, float p4) {
	float lat = asin(clamp(pos.y, -0.996, 0.996));
	float lon = atan(pos.z, (abs(pos.x) + abs(pos.z) > 0.0001) ? pos.x : 0.0001);

	// Calm wave amplitude smoothly near the exact poles so tracks never pinch
	float polar_calm = smoothstep(0.95, 0.70, abs(pos.y));

	// Shared planetary Rossby wave keeps all tracks cohesively parallel
	float global_wave = 0.56 * sin(2.0 * lon + p1)
		+ 0.29 * sin(3.0 * lon + p2)
		+ 0.15 * sin(5.0 * lon + p3);

	// Subtle latitude-dependent phase breathing makes tracks feel organic without ever crossing
	float local_breathe = 0.20 * sin(4.0 * lon + lat * 2.6 + p4);

	float lat_norm = lat / PI_VAL + 0.5;
	return lat_norm * wisp_band_count + (global_wave + local_breathe) * wisp_waviness * polar_calm;
}

// Evaluates one sleek tapered smoke ribbon tracking along a wavy path.
// Returns vec2(is_solid_hit, ridge_center_0_to_1)
vec2 eval_ribbon_segment(
	float d_lane,
	float grad_px,
	float u_phase,
	float seg_len,
	float max_hw_lane,
	float flutter_seed,
	float t_now
) {
	float tail_start = 0.08;
	if (u_phase < tail_start || u_phase > tail_start + seg_len) {
		return vec2(0.0);
	}

	// Normalized position along the stream: 1.0 = leading head, 0.0 = far trailing smoke tip
	float t_seg = (u_phase - tail_start) / max(seg_len, 0.05);

	// Sleek aerodynamic smoke profile: crisp rounded head + long, gradually tapering tail
	float head = smoothstep(1.0, 0.74, t_seg);
	float tail = pow(smoothstep(0.0, 0.80, t_seg), 0.90);
	float pinch = 0.84 + 0.16 * sin(t_seg * 10.5 + flutter_seed * 6.283185);
	float profile = head * tail * pinch;

	if (profile < 0.05) {
		return vec2(0.0);
	}

	// Very subtle trailing wave ripple strictly within the lane (keeps ribbons sleek & wispy)
	float tail_flutter = sin(t_seg * 9.4247 - t_now * 1.4 + flutter_seed * 12.0) * 0.028 * (1.0 - t_seg);
	float dist_px = abs(d_lane - tail_flutter) / grad_px;

	// Guaranteed minimum pixel thickness along the body & tail, pinching cleanly at exact tips
	float tip_taper = smoothstep(0.05, 0.18, profile);
	float nat_hw_px = (max_hw_lane * profile) / grad_px;
	float hw_px = max(nat_hw_px, min_line_width_px * 0.50 * tip_taper);

	if (dist_px <= hw_px) {
		float ridge = 1.0 - clamp(dist_px / max(hw_px, 0.001), 0.0, 1.0);
		return vec2(1.0, ridge * (0.45 + 0.55 * profile));
	}
	return vec2(0.0);
}

// Evaluates the active parallel wavy track & its tracking smoke ribbons at a 3D sphere point
vec2 eval_wisp_streams(
	vec3 pos,
	float grad_px,
	float p1, float p2, float p3, float p4,
	float t_now
) {
	// Keep the exact polar caps open to prevent polar pinching
	if (abs(pos.y) > 0.91) {
		return vec2(0.0);
	}

	float lane_coord = eval_lane_coord(pos, p1, p2, p3, p4);
	float lane_id = floor(lane_coord);
	float d_lane = fract(lane_coord) - 0.5; // 0.0 = exact centerline of this predetermined wavy path

	float r_act = hash11(lane_id * 17.3 + seed * 3.1);
	if (r_act > lane_density) {
		return vec2(0.0);
	}

	float r_cnt = hash11(lane_id * 29.7 + seed * 5.3);
	float r_spd = hash11(lane_id * 41.1 + seed * 7.9);
	float r_ph  = hash11(lane_id * 53.9 + seed * 11.3);
	float r_len = hash11(lane_id * 67.3 + seed * 13.7);
	float r_off = hash11(lane_id * 79.1 + seed * 17.1);
	float r_sub = hash11(lane_id * 97.7 + seed * 19.9);

	// Integer ribbon counts around the 360-degree path guarantee zero longitude seam
	float seg_count = (r_cnt < 0.30) ? 1.0 : ((r_cnt < 0.78) ? 2.0 : 3.0);
	float lon = atan(pos.z, (abs(pos.x) + abs(pos.z) > 0.0001) ? pos.x : 0.0001);
	float lon_norm = lon / TWO_PI + 0.5;

	float lane_spd = stream_speed * mix(0.76, 1.32, r_spd);
	float u_main = fract(lon_norm * seg_count - t_now * lane_spd + r_ph);

	// Keep ribbon centered comfortably inside its lane so it never clips or blobs across lanes
	float center_off = (r_off - 0.5) * 0.12;
	float polar_w_scale = smoothstep(0.91, 0.74, abs(pos.y));
	float main_len = clamp(stream_length * mix(0.78, 1.15, r_len), 0.22, 0.86);
	float main_hw = wisp_thickness * mix(0.78, 1.16, r_len) * polar_w_scale;

	vec2 hit = eval_ribbon_segment(
		d_lane - center_off,
		grad_px,
		u_main,
		main_len,
		main_hw,
		r_ph,
		t_now
	);

	// Optional slender companion filament drafting parallel along the same wavy track
	if (companion_filament > 0.01 && r_sub < companion_filament) {
		float side = (r_off > 0.5) ? -1.0 : 1.0;
		float sub_off = center_off + side * clamp(wisp_thickness * 1.65, 0.14, 0.24);
		float u_sub = fract(u_main + 0.16 + r_sub * 0.28);
		float sub_len = clamp(main_len * 0.72, 0.18, 0.72);
		float sub_hw = main_hw * 0.56;

		vec2 sub_hit = eval_ribbon_segment(
			d_lane - sub_off,
			grad_px,
			u_sub,
			sub_len,
			sub_hw,
			r_sub,
			t_now
		);
		if (sub_hit.x > 0.5 && (hit.x < 0.5 || sub_hit.y > hit.y)) {
			hit = sub_hit;
		}
	}

	return hit;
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

	// Seeded harmonic phases define the planet's predetermined wavy jet-stream tracks
	float p1 = seed * 1.73;
	float p2 = seed * 3.19 + 1.1;
	float p3 = seed * 5.41 + 2.7;
	float p4 = seed * 2.87 + 0.6;

	// 1-pixel inward screen steps in 3D sphere space for crisp anti-blink ribbon widths
	float px_p = 1.0 / max(eff_pixels * cloud_r, 8.0);
	vec2 p_dx = p + vec2((p.x > 0.0) ? -px_p : px_p, 0.0);
	vec2 p_dy = p + vec2(0.0, (p.y > 0.0) ? -px_p : px_p);
	vec3 sn_dx = normalize(vec3(p_dx, sqrt(max(0.0, 1.0 - dot(p_dx, p_dx)))));
	vec3 sn_dy = normalize(vec3(p_dy, sqrt(max(0.0, 1.0 - dot(p_dy, p_dy)))));
	vec3 pos_dx = rotate_y(vec3(rot2(sn_dx.xy, rotation), sn_dx.z), spin);
	vec3 pos_dy = rotate_y(vec3(rot2(sn_dy.xy, rotation), sn_dy.z), spin);

	float l0 = eval_lane_coord(pos, p1, p2, p3, p4);
	float lx = eval_lane_coord(pos_dx, p1, p2, p3, p4);
	float ly = eval_lane_coord(pos_dy, p1, p2, p3, p4);
	float grad_px = clamp(length(vec2(lx - l0, ly - l0)), 0.003, 0.40);

	vec2 hit = eval_wisp_streams(pos, grad_px, p1, p2, p3, p4, TIME);
	float base_ndotl = dot(pos, local_light);

	if (hit.x < 0.5) {
		// Subtle drop shadow cast onto the planet surface below (never past the planet rim)
		float planet_inner_r = max((0.495 - outline_width_px / pixels) / max(cloud_altitude_scale, 1.0), 0.05);
		if (cast_shadow_opacity > 0.005 && d_circle <= planet_inner_r && base_ndotl > 0.04) {
			vec2 s_uv = uv + light_2d * (shadow_offset_px / eff_pixels);
			vec2 sp_s = (s_uv - 0.5) / cloud_r;
			float sr2 = dot(sp_s, sp_s);
			if (sr2 < 1.0) {
				vec3 sn_s = normalize(vec3(sp_s, sqrt(1.0 - sr2)));
				vec3 pos_s = rotate_y(vec3(rot2(sn_s.xy, rotation), sn_s.z), spin);
				if (eval_wisp_streams(pos_s, grad_px, p1, p2, p3, p4, TIME).x > 0.5) {
					float sun_vis = smoothstep(0.04, 0.36, base_ndotl);
					COLOR = vec4(0.04, 0.06, 0.14, cast_shadow_opacity * sun_vis);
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
		// Solid 3D shaded smoke ribbon with subtle ridge highlight along its spine
		float lit = base_ndotl + hit.y * 0.15 * smoothstep(-0.18, 0.55, base_ndotl);

		// Y-axis rolling noise + Bayer dithering breaks circular lighting seams
		vec3 y_band_p = vec3(pos.x * 2.5, pos.y * 5.6, pos.z * 2.5) + vec3(seed * 3.5, seed * 6.3, seed * 2.7);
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