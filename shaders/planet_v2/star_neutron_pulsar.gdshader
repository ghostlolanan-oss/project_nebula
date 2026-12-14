shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Planet V2 - 2.5D/3D Neutron Star / Pulsar Core Shader (Body Layer, z_index = 0)
// Compact, blazing blue-white 3D rotating neutron star with glowing magnetic
// polar hot-spots, etched surface flux currents converging at both poles, and
// a crisp white-cyan outline. Pairs with star_neutron_pulsar_fx.gdshader at z = -1.
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(32.0, 1024.0, 2.0) = 240.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.38;
uniform float seed : hint_range(1.0, 100.0) = 7.4;
uniform float star_radius : hint_range(0.10, 0.36, 0.005) = 0.16;
uniform float outline_width_px : hint_range(1.0, 8.0, 0.5) = 2.0;

group_uniforms Surface_Plasma_And_Spin;
uniform float roll_speed : hint_range(-1.5, 1.5, 0.01) = 0.16;        // Brisk neutron-star spin
uniform float anim_speed : hint_range(0.0, 2.0, 0.02) = 0.28;        // Surface magnetic crackle speed
uniform float plasma_scale : hint_range(3.0, 14.0, 0.2) = 6.2;
uniform float surface_flux_strength : hint_range(0.0, 1.0, 0.02) = 0.55; // Glowing field lines etched across crust
uniform float pole_hotspot_size : hint_range(0.15, 0.65, 0.02) = 0.36;   // Bright magnetic jet anchor caps
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.14) = 0.045;

group_uniforms Palette_Pulsar_Core;
uniform vec4 col_core : source_color = vec4(0.976, 0.996, 1.000, 1.0);   // #f9feff blazing polar white
uniform vec4 col_hot : source_color = vec4(0.753, 0.945, 1.000, 1.0);    // #c0f1ff electric ice-cyan
uniform vec4 col_mid : source_color = vec4(0.376, 0.753, 0.988, 1.0);    // #60c0fc vivid neutron blue
uniform vec4 col_cool : source_color = vec4(0.173, 0.443, 0.859, 1.0);   // #2c71db deep sapphire plasma
uniform vec4 col_trough : source_color = vec4(0.094, 0.235, 0.608, 1.0); // #183c9b dense magnetic trough
uniform vec4 outline_col : source_color = vec4(0.910, 0.980, 1.000, 1.0);// #e8faff crisp radiant rim

const mat3 OCT_ROT = mat3(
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

float fbm3d(vec3 p) {
	float val = 0.0;
	float amp = 0.56;
	for (int i = 0; i < 3; i++) {
		val += noise3d(p) * amp;
		p = OCT_ROT * p * 2.04 + vec3(11.3, 19.7, 7.1);
		amp *= 0.44;
	}
	return val;
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

void fragment() {
	vec2 cell = floor(UV * pixels);
	vec2 uv = (cell + 0.5) / pixels;
	vec2 rel = rot2(uv - vec2(0.5), rotation);

	float outline_r = outline_width_px / pixels;
	float inner_r = max(star_radius - outline_r, 0.03);
	float d = length(rel);

	if (d > star_radius) {
		discard;
	}

	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;

	if (d <= inner_r) {
		vec2 p = rel / inner_r;
		float z = sqrt(max(0.0, 1.0 - dot(p, p)));
		vec3 screen_n = normalize(vec3(p, z));

		float spin = TIME * roll_speed;
		float t = TIME * anim_speed;
		vec3 pos = rotate_y(screen_n, spin);
		vec3 s_off = vec3(seed * 3.7, seed * 6.1, seed * 2.9);

		// Fast-churning superheated degenerate plasma
		vec3 w_p = pos * (plasma_scale * 0.55) + s_off + vec3(0.0, t * 0.7, -t * 0.5);
		float warp = fbm3d(w_p) - 0.5;
		float plasma = fbm3d(pos * plasma_scale + vec3(warp * 1.4, -warp * 1.1, warp * 0.9) + s_off);

		// Glowing surface magnetic flux filaments converging toward the North & South poles
		float lon = (abs(pos.x) + abs(pos.z) > 0.0001) ? atan(pos.z, pos.x) : 0.0;
		float flux_wave = sin(lon * 6.0 + warp * 5.2 + pos.y * 2.2);
		float flux_lines = pow(1.0 - abs(flux_wave), 4.5) * surface_flux_strength;

		// Blazing polar magnetic hot-spots right where the relativistic jets erupt
		float pole_dist = abs(screen_n.y);
		float pole_cap = smoothstep(1.0 - pole_hotspot_size, 0.98, pole_dist);
		float pole_flicker = 0.88 + 0.12 * sin(TIME * 9.5 + plasma * 6.0);

		// Radiant white-blue limb glow characteristic of an ultra-hot neutron star
		float limb = smoothstep(0.62, 0.08, z) * 0.22;
		float val = plasma * 0.58 + flux_lines * 0.42 + pole_cap * 0.46 * pole_flicker + limb + dith;

		vec4 col = col_trough;
		if (val > 0.82) {
			col = col_core;
		} else if (val > 0.64) {
			col = col_hot;
		} else if (val > 0.46) {
			col = col_mid;
		} else if (val > 0.30) {
			col = col_cool;
		}
		COLOR = col;
	} else {
		// Clean radiant white-cyan rim (no dark border)
		COLOR = outline_col;
	}
}