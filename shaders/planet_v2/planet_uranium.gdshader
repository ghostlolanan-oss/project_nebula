shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Planet V2 - 2.5D/3D Obsidian Uranium Planet (Glowing Cracked Veins + Peaks)
// True 3D spherical rotation & tangent-space normal perturbation:
//   - Sleek dark volcanic obsidian plains with cool glassy specular glints
//   - Jagged ridged 3D volcanic mountain ranges rising across tectonic belts
//   - Minimal, physically beveled cracks glowing with luminous emerald uranium
//     veins and a tight pixel-dithered green light spill onto adjacent obsidian
//   - Y-axis rolling dither breakup, 5-band shading & 3-shade obsidian outline
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 240.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 13.7;
uniform float outline_width_px : hint_range(1.0, 12.0, 0.5) = 3.0;
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.012;
uniform float pulse_speed : hint_range(0.0, 2.0, 0.05) = 0.30;

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.72;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.42;
uniform float light_border_3 : hint_range(-0.5, 1.0) = 0.14;
uniform float light_border_4 : hint_range(-0.5, 1.0) = -0.08;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.2) = 0.055;
uniform float dither_noise_strength : hint_range(0.0, 0.30, 0.01) = 0.10;

group_uniforms Obsidian_And_Volcanic_Mountains;
uniform float mountain_scale : hint_range(2.0, 9.0, 0.1) = 4.3;         // Ridged volcanic peak density
uniform float mountain_coverage : hint_range(0.25, 0.75, 0.01) = 0.49;  // Lower = broader mountain chains
uniform float mountain_relief : hint_range(0.0, 1.6, 0.02) = 0.96;      // 3D sunward/leeward mountain contrast
uniform float obsidian_flow_scale : hint_range(2.0, 10.0, 0.2) = 4.2;   // Subtle cooled-glass flow ripples on plains
uniform float obsidian_specular : hint_range(0.0, 0.75, 0.02) = 0.38;   // Cool glassy obsidian highlight sheen
uniform float crack_bevel_depth : hint_range(0.0, 1.2, 0.02) = 0.68;    // Carved 3D obsidian walls around cracks
uniform int octaves : hint_range(1, 5) = 4;

group_uniforms Minimal_Glowing_Uranium_Cracks;
uniform float crack_scale : hint_range(1.0, 4.5, 0.1) = 1.80;           // Lower = sparser, more minimal cracks
uniform float crack_jaggedness : hint_range(0.2, 2.0, 0.05) = 0.95;     // Angular lightning-like fracture bends
uniform float crack_width : hint_range(0.015, 0.10, 0.002) = 0.036;     // Slender fissure opening
uniform float min_line_width_px : hint_range(1.0, 4.0, 0.25) = 1.75;    // Floor preventing 0.5-1px blinking cracks
uniform float fork_sparsity : hint_range(0.0, 1.0, 0.02) = 0.42;        // Keeps branching minimal & clean
uniform float vein_intensity : hint_range(0.3, 1.5, 0.02) = 0.92;       // Overall brightness of glowing veins
uniform float vein_light_influence : hint_range(0.0, 1.0, 0.02) = 0.40; // Subtle darkening across the terminator
uniform float glow_spill_px : hint_range(0.0, 6.0, 0.25) = 2.75;        // Reach of green glow onto obsidian lips
uniform float glow_spill_strength : hint_range(0.0, 1.0, 0.02) = 0.62;  // Intensity of light bleeding onto crack walls
uniform float vein_hdr_boost : hint_range(1.0, 2.5, 0.05) = 1.0;        // Raise to 1.35+ if HDR 2D Glow is enabled

group_uniforms Palette_Obsidian_Surface;
// Deep volcanic glass: jet midnight-indigo base with crisp cool slate specular glints
uniform vec4 obsidian_glint : source_color = vec4(0.459, 0.525, 0.671, 1.0);     // #7586ab glassy obsidian sheen & sharp ridge
uniform vec4 obsidian_highlight : source_color = vec4(0.239, 0.275, 0.369, 1.0); // #3d465e sunlit volcanic peak & cliff lip
uniform vec4 obsidian_lit : source_color = vec4(0.145, 0.169, 0.239, 1.0);       // #252b3d lit smooth obsidian
uniform vec4 obsidian_mid : source_color = vec4(0.086, 0.102, 0.153, 1.0);       // #161a27 mid volcanic basalt
uniform vec4 obsidian_dark : source_color = vec4(0.047, 0.055, 0.090, 1.0);      // #0c0e17 shaded obsidian glass
uniform vec4 obsidian_deep : source_color = vec4(0.020, 0.024, 0.043, 1.0);      // #05060b pitch volcanic shadow

group_uniforms Palette_Glowing_Uranium;
// Luminous emerald-mint core radiating through dark obsidian crevices
uniform vec4 uranium_core : source_color = vec4(0.678, 1.000, 0.659, 1.0);   // #adffa8 hot luminous mint-green spark
uniform vec4 uranium_bright : source_color = vec4(0.322, 0.902, 0.400, 1.0); // #52e666 vivid glowing emerald
uniform vec4 uranium_mid : source_color = vec4(0.133, 0.631, 0.286, 1.0);    // #22a149 active radioactive green
uniform vec4 uranium_dim : source_color = vec4(0.059, 0.345, 0.180, 1.0);    // #0f582e deep crevice glow
uniform vec4 uranium_spill : source_color = vec4(0.043, 0.184, 0.125, 1.0);  // #0b2f20 green glow bleeding onto obsidian lip

group_uniforms Palette_Outline;
uniform vec4 outline_light : source_color = vec4(0.369, 0.451, 0.541, 1.0);  // #5e738a cool glassy obsidian rim
uniform vec4 outline_mid : source_color = vec4(0.125, 0.153, 0.220, 1.0);    // #202738 dark slate rim
uniform vec4 outline_dark : source_color = vec4(0.024, 0.027, 0.047, 1.0);   // #06070c jet obsidian shadow rim
uniform float outline_light_border : hint_range(0.0, 1.0) = 0.64;
uniform float outline_shadow_border : hint_range(0.0, 1.0) = 0.30;

const mat3 OCT_ROT_A = mat3(
	vec3(0.80, 0.48, 0.36),
	vec3(-0.60, 0.64, 0.48),
	vec3(0.00, -0.60, 0.80)
);
const mat3 OCT_ROT_B = mat3(
	vec3(0.60, 0.48, 0.64),
	vec3(0.00, 0.80, -0.60),
	vec3(-0.80, 0.36, 0.48)
);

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

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

// Sharp linear 3D noise creates angular lightning fractures & chiseled volcanic facets
float jagged_noise3d(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);

	float n000 = hash13(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash13(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash13(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash13(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash13(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash13(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash13(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash13(i + vec3(1.0, 1.0, 1.0));

	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);

	return mix(mix(nx00, nx10, f.y), mix(nx01, nx11, f.y), f.z);
}

// Quintic C2-smooth 3D noise for glassy cooled-obsidian flows & mountain belt envelopes
float smooth_noise3d(vec3 p) {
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

float fbm3d_smooth(vec3 p, int octs) {
	float val = 0.0;
	float amp = 0.56;
	for (int i = 0; i < 4; i++) {
		if (i >= octs) break;
		val += smooth_noise3d(p) * amp;
		p = OCT_ROT_A * p * 2.02 + vec3(11.3, 17.7, 6.1);
		amp *= 0.44;
	}
	return val;
}

// Sharp volcanic mountain spine multifractal
float ridged_volcanic_fbm(vec3 p, int octs) {
	float val = 0.0;
	float amp = 0.56;
	float weight = 1.0;
	for (int i = 0; i < 5; i++) {
		if (i >= octs) break;
		float n = smooth_noise3d(p);
		float r = 1.0 - abs(n * 2.0 - 1.0);
		r = r * r * weight;
		weight = clamp(r * 1.85, 0.14, 1.0);
		val += r * amp;
		p = OCT_ROT_B * p * 2.12 + vec3(7.9, 13.4, 19.2);
		amp *= 0.48;
	}
	return val;
}

float lightning_field3d(vec3 p, int octs) {
	float val = 0.0;
	float amp = 0.56;
	for (int i = 0; i < 4; i++) {
		if (i >= octs) break;
		val += (jagged_noise3d(p) - 0.5) * amp;
		p = OCT_ROT_A * p * 2.12 + vec3(13.7, 7.3, 19.1);
		amp *= 0.50;
	}
	return val;
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

// Evaluates vec4(primary_crack, sparse_fork, mountain_height, obsidian_flow_height) on 3D unit sphere
vec4 eval_obsidian_world(vec3 pos, vec3 s_off) {
	// 1. Volcanic mountain chains clustered in distinct tectonic belts across glassy obsidian flats
	float range_env = fbm3d_smooth(pos * 1.95 + s_off + vec3(14.2, 6.7, 9.8), 2);
	float range_mask = smoothstep(mountain_coverage - 0.07, mountain_coverage + 0.18, range_env);

	vec3 m_warp = vec3(
		smooth_noise3d(pos * 2.2 + s_off) - 0.5,
		smooth_noise3d(pos * 2.2 + s_off + vec3(7.3, 13.1, 4.9)) - 0.5,
		smooth_noise3d(pos * 2.2 + s_off + vec3(15.2, 3.8, 11.4)) - 0.5
	) * 0.42;

	float ridges = ridged_volcanic_fbm(pos * mountain_scale + m_warp + s_off * 0.65, octaves);
	float mtn_h = pow(clamp(ridges, 0.0, 1.0), 1.32) * range_mask;

	// 2. Smooth cooled-obsidian flow undulations across the dark volcanic plains
	float obs_h = fbm3d_smooth(pos * obsidian_flow_scale + m_warp * 0.55 + s_off * 0.35, 3);

	// 3. Sparse angular 3D crack network (primary rift lines + minimal branching forks)
	vec3 wq = pos * (crack_scale * 1.45) + s_off + vec3(4.1, 8.3, 2.7);
	vec3 c_warp = vec3(
		lightning_field3d(wq, 2),
		lightning_field3d(wq + vec3(9.4, 5.2, 3.1), 2),
		lightning_field3d(wq + vec3(3.7, 14.1, 8.6), 2)
	) * crack_jaggedness;

	vec3 bp = pos * crack_scale + c_warp + s_off * 0.4;
	float f_main = lightning_field3d(bp, min(octaves, 3));
	float f_fork = lightning_field3d(OCT_ROT_B * (bp * 2.15) + vec3(6.3, 12.1, 5.4), 2);

	return vec4(f_main, f_fork, mtn_h, obs_h);
}

// Evaluates a physically carved crack with guaranteed anti-blink screen pixel width + adjacent glow halo
void eval_crack_channel(
	float f_val, vec3 g_3d, vec3 dp_x, vec3 dp_y,
	float val_width, float min_px_w, float gate,
	out float out_crevice, out float out_vein_core, out float out_glow_halo, out vec3 out_bevel_slope
) {
	float f_abs = abs(f_val);
	float grad_px = clamp(length(vec2(dot(g_3d, dp_x), dot(g_3d, dp_y))), 0.004, 0.55);
	float dist_px = f_abs / grad_px;

	// Outer carved crevice width vs luminous uranium core inside
	float hw_crevice = max(val_width / grad_px, min_px_w * 0.78);
	float hw_core = max(hw_crevice * 0.72, min_px_w * 0.56);

	out_crevice = (1.0 - smoothstep(0.0, hw_crevice, dist_px)) * gate;
	out_vein_core = (1.0 - smoothstep(0.0, hw_core, dist_px)) * gate;

	// Tight glowing halo spilling light onto the adjacent carved obsidian walls
	out_glow_halo = (glow_spill_px > 0.05)
		? smoothstep(hw_crevice + glow_spill_px, hw_crevice * 0.72, dist_px) * gate
		: 0.0;

	// Crisp 3D beveled obsidian walls flanking the split crack
	float bevel_outer = hw_crevice + max(2.8, hw_crevice * 1.25);
	float bevel_prof = smoothstep(bevel_outer, hw_crevice * 0.85, dist_px)
		* smoothstep(hw_crevice * 0.20, hw_crevice * 0.95, dist_px) * gate;

	float g_len = length(g_3d);
	vec3 g_dir = (g_len > 0.0001) ? (g_3d / g_len) : vec3(0.0);
	float sgn = (f_val >= 0.0) ? 1.0 : -1.0;

	out_bevel_slope = -g_dir * sgn * bevel_prof;
}

void fragment() {
	vec2 cell = floor(UV * pixels);
	vec2 uv = (cell + 0.5) / pixels;

	float outer_r = 0.495;
	float outline_r = outline_width_px / pixels;
	float inner_r = max(outer_r - outline_r, 0.05);

	float d_circle = distance(uv, vec2(0.5));
	if (d_circle > outer_r) {
		discard;
	}

	vec2 raw_light = light_origin - vec2(0.5);
	vec2 light_2d = (length(raw_light) > 0.0001) ? normalize(raw_light) : vec2(-0.7071, -0.7071);
	vec3 light_dir = normalize(vec3(light_2d, light_elevation));

	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;

	if (d_circle > inner_r) {
		vec2 rim_dir = normalize(uv - vec2(0.5) + vec2(0.0001));
		float rim_lit = dot(rim_dir, light_2d) * 0.5 + 0.5 + dith * 0.6;
		vec4 out_col = outline_dark;
		if (rim_lit > outline_light_border) {
			out_col = outline_light;
		} else if (rim_lit > outline_shadow_border) {
			out_col = outline_mid;
		}
		COLOR = out_col;
	} else {
		vec2 p = (uv - 0.5) / inner_r;
		float z = sqrt(max(0.0, 1.0 - dot(p, p)));
		vec3 screen_normal = normalize(vec3(p, z));

		// True 3D axial tilt & Y-axis spin
		float spin = TIME * roll_speed;
		vec3 tilted_pos = vec3(rot2(screen_normal.xy, rotation), screen_normal.z);
		vec3 pos = rotate_y(tilted_pos, spin);

		vec3 tilted_light = vec3(rot2(light_dir.xy, rotation), light_dir.z);
		vec3 local_light = rotate_y(tilted_light, spin);
		vec3 local_view = rotate_y(vec3(0.0, 0.0, 1.0), spin);

		// Orthogonal 3D tangent frame on the sphere
		vec3 up_ref = (abs(pos.y) < 0.9) ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
		vec3 t1 = normalize(cross(up_ref, pos));
		vec3 t2 = cross(pos, t1);
		float eps = 0.014;

		vec3 s_off = vec3(seed * 3.7, seed * 6.1, seed * 2.9);
		vec4 w0 = eval_obsidian_world(pos, s_off);
		vec4 w1 = eval_obsidian_world(normalize(pos + t1 * eps), s_off);
		vec4 w2 = eval_obsidian_world(normalize(pos + t2 * eps), s_off);

		vec3 g_main = ((w1.x - w0.x) * t1 + (w2.x - w0.x) * t2) / eps;
		vec3 g_fork = ((w1.y - w0.y) * t1 + (w2.y - w0.y) * t2) / eps;
		vec3 g_mtn  = ((w1.z - w0.z) * t1 + (w2.z - w0.z) * t2) / eps;
		vec3 g_obs  = ((w1.w - w0.w) * t1 + (w2.w - w0.w) * t2) / eps;

		// 1-pixel inward screen steps in 3D sphere space (prevents thin cracks blinking out)
		float px_p = 1.0 / max(pixels * inner_r, 8.0);
		vec2 p_dx = p + vec2((p.x > 0.0) ? -px_p : px_p, 0.0);
		vec2 p_dy = p + vec2(0.0, (p.y > 0.0) ? -px_p : px_p);
		vec3 sn_dx = normalize(vec3(p_dx, sqrt(max(0.0, 1.0 - dot(p_dx, p_dx)))));
		vec3 sn_dy = normalize(vec3(p_dy, sqrt(max(0.0, 1.0 - dot(p_dy, p_dy)))));
		vec3 dp_x = rotate_y(vec3(rot2(sn_dx.xy, rotation), sn_dx.z), spin) - pos;
		vec3 dp_y = rotate_y(vec3(rot2(sn_dy.xy, rotation), sn_dy.z), spin) - pos;

		// Cracks cut mainly through obsidian plains & mountain foothills, thinning across tall peaks
		float mtn_h = w0.z;
		float peak_keep = 1.0 - smoothstep(0.28, 0.72, mtn_h) * 0.75;

		// Minimal branching: forks sprout only in sparse fracture pockets off primary cracks
		float main_halo = 1.0 - smoothstep(0.0, 0.24, abs(w0.x));
		float fork_pocket = smoothstep(0.92 - fork_sparsity * 0.58, 0.98 - fork_sparsity * 0.35, smooth_noise3d(pos * 3.4 + s_off + vec3(5.2, 11.4, 2.9)));
		float fork_gate = smoothstep(0.10, 0.36, main_halo) * fork_pocket * step(0.01, fork_sparsity);

		float main_crev, main_vein, main_glow;
		vec3 main_bev;
		eval_crack_channel(w0.x, g_main, dp_x, dp_y, crack_width * mix(0.65, 1.0, peak_keep), min_line_width_px * 1.05, 1.0, main_crev, main_vein, main_glow, main_bev);

		float fork_crev, fork_vein, fork_glow;
		vec3 fork_bev;
		eval_crack_channel(w0.y, g_fork, dp_x, dp_y, crack_width * 0.65, min_line_width_px * 0.92, fork_gate, fork_crev, fork_vein, fork_glow, fork_bev);

		float crevice = max(main_crev, fork_crev * 0.85);
		float vein_raw = max(main_vein, fork_vein * 0.82);
		float crack_halo = max(main_glow, fork_glow * 0.80);

		// Organic along-crack hotspots so glowing uranium pulses & varies naturally along the rifts
		float pocket_var = smooth_noise3d(pos * 4.8 + s_off + vec3(11.1, 3.4, 7.8));
		float vein_mod = mix(0.58, 1.15, smoothstep(0.20, 0.78, pocket_var)) * mix(0.70, 1.0, peak_keep);

		// Y-axis rolling noise breaks up rigid circular terminator lines
		vec3 y_band_p = vec3(pos.x * 2.5, pos.y * 5.6, pos.z * 2.5) + s_off * 0.65;
		float roll_n = (smooth_noise3d(y_band_p) - 0.5) * dither_noise_strength;

		float base_ndotl = dot(pos, local_light);
		float lit_mask = smoothstep(-0.28, 0.22, base_ndotl);
		float pulse = 0.06 * sin(TIME * pulse_speed * 3.0 + pos.x * 7.5 + pos.y * 6.0 + pos.z * 4.5);

		vec4 final_col;
		if (crevice > 0.20) {
			// Inside the carved obsidian crack: luminous subsurface emerald uranium vein
			float sun_grad = smoothstep(-0.40, 0.85, base_ndotl + roll_n * 0.65);
			float light_factor = mix(1.0, 0.52 + 0.58 * sun_grad, vein_light_influence);
			float vein_glow = vein_raw * vein_mod * vein_intensity * light_factor + pulse + dith * 0.45;

			if (vein_glow > 0.76) {
				final_col = uranium_core;
			} else if (vein_glow > 0.50) {
				final_col = uranium_bright;
			} else if (vein_glow > 0.26) {
				final_col = uranium_mid;
			} else if (vein_glow > 0.11) {
				final_col = uranium_dim;
			} else {
				final_col = uranium_spill;
			}
			final_col.rgb *= vein_hdr_boost;
		} else {
			// Solid obsidian plains + jagged ridged volcanic mountain ranges
			vec3 slope_mtn = clamp(-g_mtn * 0.26, vec3(-1.30), vec3(1.30)) * mountain_relief;
			vec3 slope_obs = clamp(-g_obs * 0.14, vec3(-0.35), vec3(0.35)) * (1.0 - smoothstep(0.08, 0.35, mtn_h));
			vec3 slope_crack = (main_bev + fork_bev * 0.72) * crack_bevel_depth;

			vec3 perturbed_normal = normalize(pos + (slope_mtn + slope_obs + slope_crack) * lit_mask);
			float lit = dot(perturbed_normal, local_light);

			// Cool glassy specular sheen on smooth obsidian plains & sharp volcanic cliff facets
			vec3 half_vec = normalize(local_light + local_view);
			float is_plain = 1.0 - smoothstep(0.14, 0.48, mtn_h);
			float spec_pow = mix(10.0, 24.0, is_plain);
			float spec = pow(max(0.0, dot(perturbed_normal, half_vec)), spec_pow)
				* obsidian_specular * mix(0.45, 1.0, is_plain) * smoothstep(-0.05, 0.35, base_ndotl);

			float ridge_lift = mtn_h * 0.22 * smoothstep(-0.18, 0.55, base_ndotl);
			float flow_tone = (w0.w - 0.5) * 0.08 * is_plain;

			lit = lit + spec + ridge_lift + flow_tone + roll_n + dith;

			final_col = obsidian_deep;
			if (lit > light_border_1 + 0.12 && (spec > 0.11 || mtn_h > 0.36)) {
				final_col = obsidian_glint;
			} else if (lit > light_border_1) {
				final_col = obsidian_highlight;
			} else if (lit > light_border_2) {
				final_col = obsidian_lit;
			} else if (lit > light_border_3) {
				final_col = obsidian_mid;
			} else if (lit > light_border_4) {
				final_col = obsidian_dark;
			}

			// Pixel-dithered green light spill radiating from glowing cracks onto adjacent obsidian lips
			float spill = crack_halo * vein_mod * glow_spill_strength * clamp(vein_intensity, 0.4, 1.2) + pulse * 0.4 + dith * 1.4;
			if (spill > 0.42) {
				// Stronger glow on dark shadow walls, subtler green sheen on sunlit obsidian lips
				float dark_weight = 1.0 - smoothstep(0.15, 0.75, base_ndotl);
				if (spill > 0.72 && lit < light_border_2) {
					final_col = uranium_dim;
				} else if (lit < light_border_2 + 0.08) {
					final_col = mix(final_col, uranium_spill, mix(0.55, 0.92, dark_weight));
				} else {
					final_col.rgb = mix(final_col.rgb, uranium_mid.rgb, 0.24);
				}
			}
		}

		COLOR = final_col;
	}
}