shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Planet V2 - 2.5D/3D Smooth Lava Pools & Rivers Planet Shader (Smooth Variant)
// True 3D spherical rotation & tangent-space normal perturbation matching
// planet_moon / planet_mercury / planet_ice: smooth volcanic basalt domes,
// broad rounded caldera magma pools smoothly merged with sinuous lava rivers,
// sculpted rounded shorelines, slow magma convection, and 3-shade outline.
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(16.0, 1024.0, 2.0) = 180.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 6.8;
uniform float outline_width_px : hint_range(1.0, 12.0, 0.5) = 3.0;
uniform float roll_speed : hint_range(-0.5, 0.5, 0.005) = 0.015;
uniform float flow_speed : hint_range(0.0, 1.0, 0.01) = 0.08;

group_uniforms Lighting;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float light_elevation : hint_range(0.1, 1.5) = 0.55;
uniform float light_border_1 : hint_range(0.0, 1.0) = 0.72;
uniform float light_border_2 : hint_range(0.0, 1.0) = 0.44;
uniform float light_border_3 : hint_range(-0.5, 1.0) = 0.16;
uniform float light_border_4 : hint_range(-0.5, 1.0) = -0.06;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.2) = 0.055;

group_uniforms Lava_Pools_And_Rivers;
uniform float pool_scale : hint_range(1.2, 6.0, 0.1) = 5.3;          // Size of rounded magma lakes
uniform float pool_cutoff : hint_range(0.45, 0.78, 0.01) = 0.51;     // Higher = fewer, smaller pools
uniform float vein_scale : hint_range(1.2, 6.0, 0.1) = 2.2;          // Winding scale of lava rivers
uniform float vein_warp : hint_range(0.2, 2.2, 0.05) = 0.92;         // Curviness of river meanders
uniform float vein_width : hint_range(0.04, 0.24, 0.005) = 0.07;    // Width of connecting rivers
uniform float bank_bevel_depth : hint_range(0.0, 1.0, 0.02) = 0.94;  // Smooth 3D recessed shoreline relief
uniform float crust_scale : hint_range(1.5, 10.0, 0.5) = 3.2;
uniform float crust_smooth_relief : hint_range(0.0, 0.6, 0.02) = 0.0; // Gentle rolling basalt domes
uniform float ember_rim_glow : hint_range(0.0, 0.5, 0.02) = 0.0;
uniform int octaves : hint_range(1, 5) = 3;

group_uniforms Palette_Crust;
uniform vec4 crust_highlight : source_color = vec4(0.478, 0.294, 0.333, 1.0); // #7a4b55 smooth sunlit basalt
uniform vec4 crust_light : source_color = vec4(0.369, 0.220, 0.263, 1.0);     // #5e3843 lit obsidian crust
uniform vec4 crust_mid : source_color = vec4(0.231, 0.141, 0.188, 1.0);       // #3b2430 mid smooth crust
uniform vec4 crust_dark : source_color = vec4(0.133, 0.086, 0.129, 1.0);      // #221621 shaded crust
uniform vec4 crust_deep : source_color = vec4(0.071, 0.043, 0.078, 1.0);      // #120b14 deep terminator

group_uniforms Palette_Lava;
uniform vec4 lava_core : source_color = vec4(1.000, 0.969, 0.745, 1.0); // #fff7be hottest pool upwelling
uniform vec4 lava_hot : source_color = vec4(1.000, 0.878, 0.420, 1.0);  // #ffe06b bright golden magma
uniform vec4 lava_mid : source_color = vec4(0.980, 0.396, 0.173, 1.0);  // #fa652c flowing orange river
uniform vec4 lava_cool : source_color = vec4(0.678, 0.153, 0.235, 1.0); // #ad273c cooling magma shore

group_uniforms Palette_Outline;
uniform vec4 outline_light : source_color = vec4(0.961, 0.486, 0.224, 1.0); // #f57c39
uniform vec4 outline_mid : source_color = vec4(0.498, 0.173, 0.227, 1.0);   // #7f2c3a
uniform vec4 outline_dark : source_color = vec4(0.098, 0.055, 0.098, 1.0);  // #190e19
uniform float outline_light_border : hint_range(0.0, 1.0) = 0.64;
uniform float outline_shadow_border : hint_range(0.0, 1.0) = 0.30;

const mat3 SMOOTH_ROT = mat3(
	vec3(0.80, 0.48, 0.36),
	vec3(-0.60, 0.64, 0.48),
	vec3(0.00, -0.60, 0.80)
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

// Quintic C2-continuous 3D value noise for silky, rounded shorelines and domes
float noise3d_smooth(vec3 p) {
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
	for (int i = 0; i < 5; i++) {
		if (i >= octs) break;
		val += noise3d_smooth(p) * amp;
		p = SMOOTH_ROT * p * 1.94 + vec3(11.3, 17.7, 6.1);
		amp *= 0.44;
	}
	return val;
}

float smax(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / max(k, 0.0001), 0.0, 1.0);
	return mix(a, b, h) + k * h * (1.0 - h);
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

// Overlapping radial kernels give the pool texture soft, circular contours.
float round_noise(vec3 p) {
	vec3 base = floor(p);
	vec3 f = fract(p);
	float value = 0.0;
	for (int i = 0; i < 8; i++) {
		vec3 corner = vec3(float(i & 1), float((i >> 1) & 1), float(i >> 2));
		vec3 delta = f - corner;
		float w = max(0.0, 1.0 - 1.57 * dot(delta, delta));
		value += (hash13(base + corner) - 0.5) * w * w * w;
	}
	return value;
}

// Evaluates vec3(magma_sdf, smooth_crust_height, pool_s) on the 3D sphere:
// magma_sdf > 0.0 => molten lava pools & rivers, magma_sdf <= 0.0 => smooth basalt crust
vec3 eval_pools_and_rivers(vec3 pos, vec3 s_off) {
	// Shared gentle 3D domain warp so rivers naturally feed into rounded lava pools
	vec3 w_q = pos * 1.65 + s_off;
	vec3 w_vec = vec3(
		fbm3d_smooth(w_q, 2) - 0.5,
		fbm3d_smooth(w_q + vec3(7.3, 13.1, 4.9), 2) - 0.5,
		fbm3d_smooth(w_q + vec3(15.2, 3.8, 11.4), 2) - 0.5
	);

	// 1. Broad, rounded caldera lava pools
	float pool_n = fbm3d_smooth(pos * pool_scale + w_vec * (vein_warp * 0.65) + s_off * 0.5, min(octaves, 3));
	float pool_s = (pool_n - pool_cutoff) * 1.15;

	// 2. Two sinuous, rounded magma rivers meandering across the crust
	float r_a = fbm3d_smooth(pos * vein_scale + w_vec * vein_warp + s_off, octaves);
	float r_b = fbm3d_smooth(pos * (vein_scale * 1.12) - w_vec.yzx * (vein_warp * 0.80) + s_off + vec3(6.4, 3.1, 9.2), octaves);

	// Modulate river width gently so rivers swell near pools and stay smoothly rounded
	float river_w = vein_width * mix(0.78, 1.22, smoothstep(0.30, 0.72, pool_n));
	float river_a = river_w * 0.48 - abs(r_a - 0.5);
	float river_b = river_w * 0.42 - abs(r_b - 0.5);
	float rivers_s = smax(river_a, river_b, 0.032);

	// Smooth union merges river mouths seamlessly into caldera lakes with zero sharp corners
	float magma_sdf = smax(pool_s, rivers_s, 0.055);

	// Smooth rolling obsidian domes on the solid crust
	float crust_h = fbm3d_smooth(pos * crust_scale + s_off * 0.7, 3);

	return vec3(magma_sdf, crust_h, pool_s);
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

		// Orthogonal 3D tangent frame for smooth bank & basalt dome normals
		vec3 up_ref = (abs(pos.y) < 0.9) ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
		vec3 t1 = normalize(cross(up_ref, pos));
		vec3 t2 = cross(pos, t1);
		float eps = 0.016;

		vec3 s_off = vec3(seed * 3.9, seed * 5.7, seed * 2.5);
		vec3 m0 = eval_pools_and_rivers(pos, s_off);
		vec3 m1 = eval_pools_and_rivers(normalize(pos + t1 * eps), s_off);
		vec3 m2 = eval_pools_and_rivers(normalize(pos + t2 * eps), s_off);

		float magma_sdf = m0.x;
		float crust_h = m0.y;

		vec3 g_magma = ((m1.x - m0.x) * t1 + (m2.x - m0.x) * t2) / eps;
		vec3 g_crust = ((m1.y - m0.y) * t1 + (m2.y - m0.y) * t2) / eps;

		// Screen-space stabilization prevents thin river pinches from blinking out
		float px_p = 1.0 / max(pixels * inner_r, 8.0);
		vec2 p_dx = p + vec2((p.x > 0.0) ? -px_p : px_p, 0.0);
		vec2 p_dy = p + vec2(0.0, (p.y > 0.0) ? -px_p : px_p);
		vec3 sn_dx = normalize(vec3(p_dx, sqrt(max(0.0, 1.0 - dot(p_dx, p_dx)))));
		vec3 sn_dy = normalize(vec3(p_dy, sqrt(max(0.0, 1.0 - dot(p_dy, p_dy)))));
		vec3 dp_x = rotate_y(vec3(rot2(sn_dx.xy, rotation), sn_dx.z), spin) - pos;
		vec3 dp_y = rotate_y(vec3(rot2(sn_dy.xy, rotation), sn_dy.z), spin) - pos;
		float grad_px = clamp(length(vec2(dot(g_magma, dp_x), dot(g_magma, dp_y))), 0.004, 0.45);
		float shore_thresh = -0.35 * grad_px;

		float base_ndotl = dot(pos, local_light);
		float lit_mask = smoothstep(-0.28, 0.22, base_ndotl);

		vec4 final_col;
		if (magma_sdf > shore_thresh) {
			// Original shoreline and river heat.
			float depth_in = clamp((magma_sdf - shore_thresh) / max(vein_width * 0.72, 0.02), 0.0, 1.45);

			// Slow-drifting 3D magma convection ripples inside pools and rivers
			float t_flow = TIME * flow_speed;
			float conv = fbm3d_smooth(pos * 4.8 + vec3(t_flow, -t_flow * 0.65, t_flow * 0.4) + s_off, 2);

			float heat = smoothstep(0.0, 0.85, depth_in) * 0.85
				+ smoothstep(0.70, 1.35, depth_in) * 0.24
				+ (conv - 0.5) * 0.24;
			heat = heat * mix(0.84, 1.10, clamp(base_ndotl, 0.0, 1.0)) + dith * 0.45;

			if (heat > 0.84) {
				final_col = lava_core;
			} else if (heat > 0.54) {
				final_col = lava_hot;
			} else if (heat > 0.24) {
				final_col = lava_mid;
			} else {
				final_col = lava_cool;
			}

			// Mask by the caldera alone so rivers keep their original heat.
			float interior = floor(smoothstep(0.018, 0.048, m0.z) * 4.0 + 0.5) * 0.25;
			if (interior > 0.0) {
				// Estimate inward distance on the sphere from the same field as the banks.
				// Limit the slope correction near flat centres and steep shorelines.
				float slope = clamp(length(g_magma), 0.35, 2.7);
				float inward = magma_sdf / mix(1.0, slope, 0.32);
				float depth = smoothstep(0.020, 0.172, inward);

				// Rounded noise grows away from the shore, following the planet's rotation.
				vec3 q = SMOOTH_ROT * pos * 11.0 + s_off;
				float mottling = round_noise(q) + 0.48 * round_noise(SMOOTH_ROT * q * 1.87);
				float contour = inward + 0.030 * depth * mottling;
				float wave = sin(62.0 * contour - 6.283185 * t_flow);
				float warmth = 0.74 * exp(-13.0 * max(inward - 0.025, 0.0)) + 0.07;
				warmth += depth * (0.72 * mottling + 0.11 * (conv - 0.4));
				warmth += 0.077 * wave * (1.0 - abs(2.0 * depth - 1.0)) + dith * 0.45;

				// Step the falloff through the existing palette to keep pixel-art bands.
				float band = floor(clamp(warmth, 0.0, 1.0) * 6.0 + 0.5) / 6.0;
				vec4 pool_col = mix(lava_cool, lava_mid, min(2.0 * band, 1.0));
				pool_col = mix(pool_col, lava_hot, max(2.0 * band - 1.0, 0.0));
				final_col = mix(final_col, pool_col, interior);
			}
		} else {
			// Distance outside the lava shoreline for smooth rounded 3D bank bevels
			float dist_out = max(0.0, shore_thresh - magma_sdf);
			float bank_w = max(vein_width * 0.95, 0.065);
			float bank_bevel = smoothstep(bank_w, 0.0, dist_out);
			// Rounded S-curve slope so shorelines look sculpted and smooth, not jagged
			float bevel_slope_amt = bank_bevel * bank_bevel * (3.0 - 2.0 * bank_bevel);

			float g_len = length(g_magma);
			vec3 bank_dir = (g_len > 0.0001) ? (g_magma / g_len) : vec3(0.0);

			// Bank normal tilts smoothly down toward the recessed magma pool/river
			vec3 bank_slope = bank_dir * bevel_slope_amt * bank_bevel_depth;
			vec3 dome_slope = clamp(-g_crust * 0.22, vec3(-0.6), vec3(0.6)) * crust_smooth_relief;

			vec3 perturbed_normal = normalize(pos + (bank_slope + dome_slope) * lit_mask);
			float lit = dot(perturbed_normal, local_light);

			// Subtle smooth basalt shading + warm ember glow reflected along the shoreline banks
			lit += (crust_h - 0.5) * (0.16 * crust_smooth_relief);
			lit += bevel_slope_amt * ember_rim_glow * (0.55 + 0.45 * (1.0 - clamp(base_ndotl, 0.0, 1.0)));
			lit += dith;

			if (lit > light_border_1) {
				final_col = crust_highlight;
			} else if (lit > light_border_2) {
				final_col = crust_light;
			} else if (lit > light_border_3) {
				final_col = crust_mid;
			} else if (lit > light_border_4) {
				final_col = crust_dark;
			} else {
				final_col = crust_deep;
			}
		}

		COLOR = final_col;
	}
}
