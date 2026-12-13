shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Neutron Star Version 2 (Magnetar) - Base Core + Slow Smoke Aura Behind
// Luminous pale ice-blue & frosty white marbled sphere, crisp cyan-white rim,
// and a slow billowing smoky blue-violet nebula aura radiating behind it.
// Pair with star_neutron_magnetar_fx.gdshader on an IN-FRONT overlay (z_index=2).
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(32.0, 1024.0, 2.0) = 300.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.22;
uniform float seed : hint_range(1.0, 100.0) = 19.3;
uniform float star_radius : hint_range(0.10, 0.28, 0.01) = 0.18;
uniform float outline_width_px : hint_range(1.0, 8.0, 0.5) = 2.5;

group_uniforms Surface_And_Smoke_Aura;
uniform float anim_speed : hint_range(0.0, 0.3, 0.005) = 0.02;
uniform float aura_reach : hint_range(0.10, 0.31, 0.01) = 0.29;
uniform float aura_intensity : hint_range(0.0, 1.5) = 0.95;
uniform int octaves : hint_range(1, 4) = 3;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.12) = 0.048;

group_uniforms Palette;
uniform vec4 col_white : source_color = vec4(0.953, 0.988, 1.000, 1.0);     // #f3fcff blazing frost white
uniform vec4 col_ice : source_color = vec4(0.710, 0.929, 1.000, 1.0);       // #b5edff pale magnetar cyan
uniform vec4 col_sky : source_color = vec4(0.478, 0.788, 0.988, 1.0);       // #7ac9fc cool ice blue
uniform vec4 col_slate : source_color = vec4(0.329, 0.549, 0.859, 1.0);     // #548cdb subtle darker blue patch
uniform vec4 outline_col : source_color = vec4(0.878, 0.976, 1.000, 1.0);   // #e0f9ff luminous ice rim
uniform vec4 smoke_inner : source_color = vec4(0.478, 0.835, 1.000, 0.68);  // #7ad5ff inner smoky cyan mist
uniform vec4 smoke_mid : source_color = vec4(0.220, 0.451, 0.878, 0.54);    // #3873e0 mid blue smoke cloud
uniform vec4 smoke_outer : source_color = vec4(0.200, 0.145, 0.478, 0.40);  // #33257a deep violet-indigo smoke

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.71, seed * 2.43), vec2(127.1, 311.7))) * 43758.5453123);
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
		p = rot * p * 2.02 + vec2(12.7, 21.3);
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
	float max_r = min(star_radius + aura_reach, 0.495);

	if (d > max_r) {
		discard;
	}

	float outline_r = outline_width_px / pixels;
	float inner_r = max(star_radius - outline_r, 0.04);
	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;
	float t = TIME * anim_speed;

	if (d <= inner_r) {
		// Luminous mottled ice-blue/white magnetar crust
		vec2 uv_s = spherify_inner(uv_rot, inner_r);
		vec2 p_roll = vec2(uv_s.x + t * 0.50, uv_s.y);

		float m1 = fbm(p_roll * 5.2);
		float m2 = fbm(p_roll * 10.5 + vec2(m1 * 1.8, t * 0.30));
		float bright_cracks = pow(1.0 - abs(m2 * 2.0 - 1.0), 2.4) * 0.25;

		float edge_t = d / inner_r;
		float rim_bright = smoothstep(0.65, 1.0, edge_t) * 0.16;
		float lum = 0.26 + m1 * 0.34 + m2 * 0.22 + bright_cracks + rim_bright + dith;

		vec4 col = col_slate;
		if (lum > 0.74) {
			col = col_white;
		} else if (lum > 0.54) {
			col = col_ice;
		} else if (lum > 0.38) {
			col = col_sky;
		}
		COLOR = col;
	} else if (d <= star_radius) {
		COLOR = outline_col;
	} else {
		// Slow billowing smoky nebula aura radiating behind the magnetar
		vec2 dir = rel / max(d, 0.0001);
		float rt = clamp((d - star_radius) / max(max_r - star_radius, 0.001), 0.0, 1.0);

		// Seamless slow-drifting domain-warped smoke clouds
		float w1 = fbm(rel * 5.5 - dir * (t * 2.4) + vec2(t * 0.4, -t * 0.3));
		float w2 = fbm(rel * 9.5 + vec2(w1 * 1.9, -w1 * 1.5) - dir * (t * 3.2));

		float falloff = pow(1.0 - rt, 1.35);
		// Slight asymmetric billowing stretch toward lower-left like the FRB reference
		float asym = 0.82 + 0.34 * max(0.0, dot(dir, normalize(vec2(-0.85, 0.45))));
		float smoke = (w1 * 0.55 + w2 * 0.55) * falloff * asym * aura_intensity + (1.0 - rt) * 0.14 + dith;

		if (smoke < 0.20) {
			discard;
		}

		vec4 s_col = smoke_outer;
		if (smoke > 0.58) {
			s_col = smoke_inner;
		} else if (smoke > 0.36) {
			s_col = smoke_mid;
		}
		COLOR = s_col;
	}
}
