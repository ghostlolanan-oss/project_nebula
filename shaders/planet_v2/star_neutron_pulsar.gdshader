shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Neutron Star Version 1 (Pulsar) - Base Core Shader
// Luminous ice-white / pale cyan marbled sphere with crisp blazing white rim
// and soft electric-blue outer glow (matches Pulsar & Dipole references).
// Pair with star_neutron_pulsar_fx.gdshader on an IN-FRONT overlay (z_index=2).
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(32.0, 1024.0, 2.0) = 300.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.35;
uniform float seed : hint_range(1.0, 100.0) = 7.7;
uniform float star_radius : hint_range(0.10, 0.28, 0.01) = 0.16;
uniform float outline_width_px : hint_range(1.0, 8.0, 0.5) = 2.5;

group_uniforms Surface_And_Glow;
uniform float anim_speed : hint_range(0.0, 0.5, 0.005) = 0.035;
uniform float halo_reach : hint_range(0.03, 0.16, 0.005) = 0.095;
uniform int octaves : hint_range(1, 4) = 3;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.12) = 0.045;

group_uniforms Palette;
uniform vec4 col_white : source_color = vec4(0.988, 0.996, 1.000, 1.0);     // #fcfeff blazing white center
uniform vec4 col_ice : source_color = vec4(0.796, 0.961, 1.000, 1.0);       // #cbf5ff luminous ice cyan
uniform vec4 col_sky : source_color = vec4(0.514, 0.843, 1.000, 1.0);       // #83d7ff pale sky blue marble
uniform vec4 col_blue : source_color = vec4(0.247, 0.561, 0.980, 1.0);      // #3f8ffa soft cobalt marbling
uniform vec4 outline_col : source_color = vec4(0.965, 0.992, 1.000, 1.0);   // #f6fdff crisp luminous white rim
uniform vec4 halo_inner : source_color = vec4(0.329, 0.682, 1.000, 0.65);   // #54aeff inner glow
uniform vec4 halo_outer : source_color = vec4(0.212, 0.251, 0.780, 0.38);   // #3640c7 soft indigo-blue glow

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.91, seed * 2.63), vec2(127.1, 311.7))) * 43758.5453123);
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
		p = rot * p * 2.02 + vec2(9.4, 17.8);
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

	vec2 rel = uv_rot - vec2(0.5);
	float d = length(rel);
	float max_r = min(star_radius + halo_reach, 0.495);

	if (d > max_r) {
		discard;
	}

	float outline_r = outline_width_px / pixels;
	float inner_r = max(star_radius - outline_r, 0.04);
	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;
	float t = TIME * anim_speed;

	if (d <= inner_r) {
		// Incandescent pale ice-white sphere with delicate sky-blue marbled clouds
		vec2 uv_s = spherify_inner(uv_rot, inner_r);
		vec2 p_roll = vec2(uv_s.x + t * 0.55, uv_s.y);

		float m1 = fbm(p_roll * 6.5);
		float m2 = fbm(p_roll * 11.0 + vec2(m1 * 1.4, -t * 0.4));

		float edge_t = d / inner_r;
		float center_blaze = (1.0 - smoothstep(0.0, 0.92, edge_t)) * 0.42;
		float polar_glow = pow(abs(rel.y) / max(inner_r, 0.001), 2.0) * 0.22;
		float lum = 0.32 + m1 * 0.26 + m2 * 0.20 + center_blaze + polar_glow + dith;

		vec4 col = col_blue;
		if (lum > 0.80) {
			col = col_white;
		} else if (lum > 0.60) {
			col = col_ice;
		} else if (lum > 0.44) {
			col = col_sky;
		}
		COLOR = col;
	} else if (d <= star_radius) {
		COLOR = outline_col;
	} else {
		// Soft pixel-dithered atmospheric glow hugging the star
		float ht = clamp((d - star_radius) / max(halo_reach, 0.001), 0.0, 1.0);
		float glow = (1.0 - ht) * (1.0 - ht) + dith;
		if (glow < 0.16) {
			discard;
		}
		COLOR = (glow > 0.48) ? halo_inner : halo_outer;
	}
}
