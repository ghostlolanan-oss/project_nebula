shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Single-Layer Red Dwarf Star Shader
// Orange-yellow convective blobs, crisp white outline, and PixelPlanets-style
// circular corona ejections & plasma flares in one Intel-iGPU-friendly pass
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(32.0, 1024.0, 2.0) = 220.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 4.2;
uniform float star_radius : hint_range(0.20, 0.44, 0.01) = 0.34;
uniform float outline_width_px : hint_range(1.0, 14.0, 0.5) = 3.5;

group_uniforms Animation_And_Corona;
uniform float anim_speed : hint_range(0.0, 0.5, 0.005) = 0.035;
uniform float blob_scale : hint_range(4.0, 20.0) = 9.0;
uniform float corona_reach : hint_range(0.04, 0.20, 0.005) = 0.14;
uniform float corona_density : hint_range(3.0, 14.0, 1.0) = 7.0;
uniform float flare_intensity : hint_range(0.0, 1.5) = 0.95;
uniform int octaves : hint_range(1, 4) = 3;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.15) = 0.055;

group_uniforms Palette_Body;
uniform vec4 col_0 : source_color = vec4(1.000, 0.965, 0.678, 1.0); // #fff6ad pale yellow-white hot core
uniform vec4 col_1 : source_color = vec4(1.000, 0.824, 0.298, 1.0); // #ffd24c bright solar yellow
uniform vec4 col_2 : source_color = vec4(1.000, 0.549, 0.141, 1.0); // #ff8c24 vivid fiery orange
uniform vec4 col_3 : source_color = vec4(0.851, 0.282, 0.078, 1.0); // #d94814 deep burnt orange
uniform vec4 col_4 : source_color = vec4(0.541, 0.122, 0.043, 1.0); // #8a1f0b dark crimson trough

group_uniforms Palette_Outline_And_Corona;
uniform vec4 outline_col : source_color = vec4(1.000, 0.988, 0.945, 1.0);  // #fffcf1 crisp hot white
uniform vec4 corona_hot : source_color = vec4(1.000, 0.902, 0.451, 1.0);   // #ffe673 yellow corona core
uniform vec4 corona_mid : source_color = vec4(1.000, 0.502, 0.125, 1.0);   // #ff8020 orange corona blob
uniform vec4 corona_outer : source_color = vec4(0.820, 0.220, 0.063, 1.0); // #d13810 outer red-orange wisp

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.73, seed * 2.41), vec2(127.1, 311.7))) * 43758.5453123);
}

vec2 rand2(vec2 p) {
	vec2 q = vec2(
		dot(p + vec2(seed * 1.17, seed * 2.13), vec2(127.1, 311.7)),
		dot(p + vec2(seed * 1.17, seed * 2.13), vec2(269.5, 183.3))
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
		p = rot * p * 2.02 + vec2(11.7, 23.4);
		amp *= 0.5;
	}
	return val;
}

// Smooth Worley cellular blobs inspired by PixelPlanets Star.gdshader
float worley_blobs(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	float md = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = rand2(n + g);
			o = 0.5 + 0.42 * sin(TIME * anim_speed * 6.0 + 6.283185 * o);
			vec2 r = g + o - f;
			float d = dot(r, r);
			md = min(md, d);
		}
	}
	return sqrt(md);
}

// Seamless periodic polar circle ejections inspired by PixelPlanets StarBlobs.gdshader
float polar_ejections(float dist, float ang, float t) {
	float count = max(round(corona_density), 3.0);
	float norm_ang = (ang / 6.283185 + 0.5) * count;
	float acc = 0.0;

	// 4 staggered outward-moving rings of circular plasma blobs (Intel-iGPU friendly)
	for (int layer = 0; layer < 4; layer++) {
		float lf = float(layer);
		float radial_coord = (dist - star_radius) / max(corona_reach, 0.02) * 2.2 - t * (1.2 + lf * 0.35) + lf * 0.73;
		float ang_coord = norm_ang + lf * 0.37 + sin(radial_coord * 2.5 + lf) * 0.18;

		vec2 cell_id = floor(vec2(ang_coord, radial_coord));
		vec2 cell_f = fract(vec2(ang_coord, radial_coord));

		// Wrap angular cell ID seamlessly around [0, count)
		cell_id.x = mod(cell_id.x, count);
		vec2 rnd = rand2(cell_id + vec2(lf * 17.3, lf * 9.1));

		vec2 blob_center = vec2(0.25 + rnd.x * 0.5, 0.25 + rnd.y * 0.5);
		float blob_d = length(cell_f - blob_center);
		float blob_r = 0.18 + 0.22 * fract(rnd.x * 13.7 + rnd.y * 7.3);

		acc += smoothstep(blob_r + 0.14, blob_r * 0.35, blob_d) * (0.75 + 0.25 * rnd.y);
	}
	return acc * 0.48;
}

vec2 rotate_uv(vec2 coord, float angle) {
	coord -= 0.5;
	float c = cos(angle);
	float s = sin(angle);
	coord = mat2(vec2(c, -s), vec2(s, c)) * coord;
	return coord + 0.5;
}

vec2 spherify_inner(vec2 uv, float r) {
	vec2 centered = (uv - 0.5) / max(r, 0.001);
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
	float max_r = min(star_radius + corona_reach, 0.495);

	if (d > max_r) {
		discard;
	}

	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;
	float t = TIME * anim_speed;

	if (d <= inner_r) {
		// Star photosphere: two-scale convective plasma blobs
		vec2 uv_s = spherify_inner(uv_rot, inner_r);
		vec2 p_roll = vec2(uv_s.x + t * 0.45, uv_s.y);

		float warp = fbm(p_roll * 4.5 + vec2(0.0, t * 0.3)) * 0.35;
		float c_big = worley_blobs((p_roll + warp) * blob_scale);
		float c_small = worley_blobs((p_roll - warp * 0.6) * (blob_scale * 1.85) + vec2(7.3, 3.1));

		// Combine cells so hot granules form bright orange-yellow blobs
		float plasma = 1.0 - clamp(c_big * 0.68 + c_small * 0.48, 0.0, 1.0);
		plasma = pow(plasma, 0.85);

		// Subtle hot limb brightening near the white outline
		float edge_t = d / inner_r;
		float limb = smoothstep(0.55, 1.0, edge_t) * 0.22;
		float val = plasma * 0.86 + limb + dith;

		vec4 col = col_4;
		if (val > 0.78) {
			col = col_0;
		} else if (val > 0.60) {
			col = col_1;
		} else if (val > 0.43) {
			col = col_2;
		} else if (val > 0.27) {
			col = col_3;
		}
		COLOR = col;
	} else if (d <= star_radius) {
		// Crisp white star outline (Power of Ten style)
		COLOR = outline_col;
	} else {
		// Circular corona ejections & solar flare loops outside the white outline
		vec2 rel = uv_rot - vec2(0.5);
		float ang = atan(rel.y, rel.x);
		float radial_t = clamp((d - star_radius) / max(corona_reach, 0.001), 0.0, 1.0);

		// Seamless 2D circular lookup for flare noise (zero atan seam)
		vec2 dir = rel / max(d, 0.0001);
		float flare_n = fbm(dir * 3.8 + vec2(radial_t * 2.2 - t * 2.4, t * 0.6));
		float blobs = polar_ejections(d, ang, t);

		// Falloff from outline outward so ejections detach into crisp circular plasma puffs
		float falloff = 1.0 - smoothstep(0.0, 1.0, radial_t);
		float field = (blobs * 0.85 + flare_n * 0.48) * flare_intensity * (0.35 + 0.85 * falloff) - radial_t * 0.42 + dith;

		if (field < 0.24) {
			discard;
		}

		vec4 c_col = corona_outer;
		if (field > 0.62) {
			c_col = corona_hot;
		} else if (field > 0.41) {
			c_col = corona_mid;
		}
		COLOR = c_col;
	}
}
