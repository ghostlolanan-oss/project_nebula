shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Single-Layer Brown Dwarf Shader
// Darker red-orange blobular convective surface (matching Red Dwarf granularity),
// crisp yellow Power-of-Ten outline, and thin wavy radiation clouds behind it
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(32.0, 1024.0, 2.0) = 240.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.15;
uniform float seed : hint_range(1.0, 100.0) = 11.4;
uniform float star_radius : hint_range(0.20, 0.44, 0.01) = 0.34;
uniform float outline_width_px : hint_range(1.0, 14.0, 0.5) = 3.5;

group_uniforms Surface_And_Radiation;
uniform float anim_speed : hint_range(0.0, 0.5, 0.005) = 0.03;
uniform float blob_scale : hint_range(4.0, 20.0) = 9.0;
uniform float cloud_reach : hint_range(0.05, 0.20, 0.005) = 0.15;
uniform float cloud_thinness : hint_range(1.5, 5.0) = 3.0;
uniform float cloud_intensity : hint_range(0.0, 1.5) = 0.95;
uniform int octaves : hint_range(1, 4) = 3;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.15) = 0.055;

group_uniforms Lighting_Rim;
uniform vec2 light_origin = vec2(0.25, 0.25);
uniform float outline_light_border : hint_range(0.0, 1.0) = 0.62;
uniform float outline_shadow_border : hint_range(0.0, 1.0) = 0.28;

group_uniforms Palette_Body;
uniform vec4 col_0 : source_color = vec4(1.000, 0.635, 0.239, 1.0); // #ffa23d hot ember blob highlight
uniform vec4 col_1 : source_color = vec4(0.839, 0.286, 0.110, 1.0); // #d6491c glowing rust-orange
uniform vec4 col_2 : source_color = vec4(0.549, 0.114, 0.094, 1.0); // #8c1d18 deep crimson red
uniform vec4 col_3 : source_color = vec4(0.290, 0.059, 0.078, 1.0); // #4a0f14 dark mahogany red
uniform vec4 col_4 : source_color = vec4(0.129, 0.027, 0.047, 1.0); // #21070c smoldering maroon trough

group_uniforms Palette_Outline_And_Clouds;
uniform vec4 outline_light : source_color = vec4(1.000, 0.941, 0.478, 1.0); // #fff07a bright yellow rim
uniform vec4 outline_mid : source_color = vec4(0.961, 0.761, 0.212, 1.0);   // #f5c236 golden yellow rim
uniform vec4 outline_dark : source_color = vec4(0.722, 0.463, 0.078, 1.0);  // #b87614 warm amber-yellow rim
uniform vec4 rad_hot : source_color = vec4(0.961, 0.678, 0.220, 0.92);      // #f5ad38 inner radiation filament
uniform vec4 rad_mid : source_color = vec4(0.761, 0.239, 0.110, 0.82);      // #c23d1c mid orange-red wisp
uniform vec4 rad_outer : source_color = vec4(0.420, 0.094, 0.102, 0.72);    // #6b181a faint crimson radiation cloud

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.53, seed * 2.37), vec2(127.1, 311.7))) * 43758.5453123);
}

vec2 rand2(vec2 p) {
	vec2 q = vec2(
		dot(p + vec2(seed * 1.19, seed * 2.27), vec2(127.1, 311.7)),
		dot(p + vec2(seed * 1.19, seed * 2.27), vec2(269.5, 183.3))
	);
	return fract(sin(q) * 43758.5453123);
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
		p = rot * p * 2.03 + vec2(13.1, 19.7);
		amp *= 0.5;
	}
	return val;
}

// Smooth Worley cellular blobs matching Red Dwarf surface style
float worley_blobs(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	float md = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = rand2(n + g);
			o = 0.5 + 0.42 * sin(TIME * anim_speed * 5.0 + 6.283185 * o);
			vec2 r = g + o - f;
			float d = dot(r, r);
			md = min(md, d);
		}
	}
	return sqrt(md);
}

vec2 rotate_uv(vec2 coord, float angle) {
	coord -= 0.5;
	float c = cos(angle);
	float s = sin(angle);
	coord = mat2(vec2(c, -s), vec2(s, c)) * coord;
	return coord + 0.5;
}

vec2 spherify_inner(vec2 uv, float inner_r) {
	vec2 centered = (uv - 0.5) / max(inner_r, 0.001);
	float r2 = min(dot(centered, centered), 0.9999);
	float z = sqrt(1.0 - r2);
	vec2 sphere = centered / (z + 1.0);
	return sphere * 0.5 + 0.5;
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

void fragment() {
	vec2 cell = floor(UV * pixels);
	vec2 uv = (cell + 0.5) / pixels;
	vec2 uv_rot = rotate_uv(uv, rotation);

	float outline_r = outline_width_px / pixels;
	float inner_r = max(star_radius - outline_r, 0.05);
	float d = distance(uv_rot, vec2(0.5));
	float max_r = min(star_radius + cloud_reach, 0.495);

	if (d > max_r) {
		discard;
	}

	vec2 raw_light = light_origin - vec2(0.5);
	vec2 light_2d = (length(raw_light) > 0.0001) ? normalize(raw_light) : vec2(-0.7071, -0.7071);
	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;
	float t = TIME * anim_speed;

	if (d <= inner_r) {
		// Blobular convective surface (matching Red Dwarf granularity in darker red-orange)
		vec2 uv_s = spherify_inner(uv_rot, inner_r);
		vec2 p_roll = vec2(uv_s.x + t * 0.40, uv_s.y);

		float warp = fbm(p_roll * 4.5 + vec2(0.0, t * 0.28)) * 0.36;
		float c_big = worley_blobs((p_roll + warp) * blob_scale);
		float c_small = worley_blobs((p_roll - warp * 0.6) * (blob_scale * 1.85) + vec2(6.7, 2.9));

		float plasma = 1.0 - clamp(c_big * 0.68 + c_small * 0.48, 0.0, 1.0);
		plasma = pow(plasma, 0.92);

		// Subtle warm center / cooler limb thermal gradient
		float edge_t = d / inner_r;
		float core_warmth = (1.0 - smoothstep(0.40, 1.0, edge_t)) * 0.16;
		float val = plasma * 0.86 + core_warmth + dith;

		vec4 col = col_4;
		if (val > 0.77) {
			col = col_0;
		} else if (val > 0.58) {
			col = col_1;
		} else if (val > 0.41) {
			col = col_2;
		} else if (val > 0.25) {
			col = col_3;
		}
		COLOR = col;
	} else if (d <= star_radius) {
		// Thick shaded yellow outline (Power of Ten style)
		vec2 rim_dir = normalize(uv - vec2(0.5) + vec2(0.0001));
		float rim_lit = dot(rim_dir, light_2d) * 0.5 + 0.5 + dith * 0.5;
		vec4 out_col = outline_dark;
		if (rim_lit > outline_light_border) {
			out_col = outline_light;
		} else if (rim_lit > outline_shadow_border) {
			out_col = outline_mid;
		}
		COLOR = out_col;
	} else {
		// Thin wavy radiation clouds drifting behind/around the brown dwarf
		vec2 rel = uv_rot - vec2(0.5);
		vec2 dir = rel / max(d, 0.0001);
		float radial_t = clamp((d - star_radius) / max(max_r - star_radius, 0.001), 0.0, 1.0);

		// Seamless swirl-warped thin filament ribbons (zero atan seam)
		float ang = atan(rel.y, rel.x);
		float warp_n = fbm(dir * 3.6 + vec2(radial_t * 2.4 - t * 2.2, t * 0.5));
		vec2 cloud_p = vec2(
			dir.x * 5.2 + dir.y * sin(radial_t * 5.0 - t * 2.5) * 1.4,
			dir.y * 5.2 - dir.x * cos(radial_t * 5.0 - t * 2.5) * 1.4
		) + vec2(warp_n * 1.8 - t * 1.5, radial_t * 3.2);

		float f_a = fbm(cloud_p);
		float f_b = fbm(cloud_p * 1.65 + vec2(8.4, -5.2));
		// Ridged thin wisps: sharp bright threads in dark space
		float wisp_a = pow(1.0 - abs(f_a * 2.0 - 1.0), cloud_thinness);
		float wisp_b = pow(1.0 - abs(f_b * 2.0 - 1.0), cloud_thinness + 0.6);

		// Subtle wavy angular modulation so clouds billow organically
		float wave_mod = 0.72 + 0.28 * sin(ang * 5.0 + radial_t * 7.5 - t * 3.2 + warp_n * 3.0);
		float falloff = 1.0 - smoothstep(0.0, 1.0, radial_t);
		float density = (wisp_a * 0.72 + wisp_b * 0.45) * wave_mod * cloud_intensity * (0.25 + 0.90 * falloff) - radial_t * 0.24 + dith;

		if (density < 0.20) {
			discard;
		}

		vec4 r_col = rad_outer;
		if (density > 0.56) {
			r_col = rad_hot;
		} else if (density > 0.36) {
			r_col = rad_mid;
		}
		COLOR = r_col;
	}
}
