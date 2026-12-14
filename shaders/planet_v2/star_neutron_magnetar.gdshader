shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Planet V2 - 2.5D/3D Magnetar Core Shader (Body Layer, z_index = 0)
// Lighter, high-key radiant white-lavender-periwinkle 3D rotating magnetar
// with crackling surface magnetic currents, glowing polar anchor caps, and a
// pure white outline. Pairs with star_neutron_magnetar_fx.gdshader at z = 2.
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(32.0, 1024.0, 2.0) = 240.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.30;
uniform float seed : hint_range(1.0, 100.0) = 19.2;
uniform float star_radius : hint_range(0.10, 0.36, 0.005) = 0.17;
uniform float outline_width_px : hint_range(1.0, 8.0, 0.5) = 2.0;

group_uniforms Surface_Plasma_And_Spin;
uniform float roll_speed : hint_range(-1.5, 1.5, 0.01) = 0.14;            // Matches revolving magnetic cage spin
uniform float anim_speed : hint_range(0.0, 2.0, 0.02) = 0.32;            // Magnetic crust crackle velocity
uniform float plasma_scale : hint_range(3.0, 14.0, 0.2) = 5.8;
uniform float surface_flux_strength : hint_range(0.0, 1.0, 0.02) = 0.62; // Bright twisted magnetic crust veins
uniform float pole_hotspot_size : hint_range(0.15, 0.70, 0.02) = 0.42;   // Broad radiant polar anchor zones
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.14) = 0.045;

group_uniforms Palette_Magnetar_Core;
// Lighter, high-key incandescent white -> pale ice-lavender -> bright periwinkle gradient
uniform vec4 col_core : source_color = vec4(1.000, 1.000, 1.000, 1.0);   // #ffffff pure incandescent white
uniform vec4 col_hot : source_color = vec4(0.933, 0.945, 1.000, 1.0);    // #eef1ff blazing pale ice-lavender
uniform vec4 col_mid : source_color = vec4(0.769, 0.816, 1.000, 1.0);    // #c4d0ff luminous light periwinkle
uniform vec4 col_cool : source_color = vec4(0.557, 0.627, 0.961, 1.0);   // #8ea0f5 bright electric periwinkle
uniform vec4 col_trough : source_color = vec4(0.361, 0.408, 0.800, 1.0); // #5c68cc soft radiant indigo trough
uniform vec4 outline_col : source_color = vec4(0.976, 0.984, 1.000, 1.0);// #f9fbff crisp white rim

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

		// Blazing high-energy magnetar plasma
		vec3 w_p = pos * (plasma_scale * 0.55) + s_off + vec3(0.0, t * 0.65, -t * 0.55);
		float warp = fbm3d(w_p) - 0.5;
		float plasma = fbm3d(pos * plasma_scale + vec3(warp * 1.45, -warp * 1.15, warp * 0.95) + s_off);

		// Twisted magnetic crust fractures converging into both poles
		float lon = (abs(pos.x) + abs(pos.z) > 0.0001) ? atan(pos.z, pos.x) : 0.0;
		float flux_a = pow(1.0 - abs(sin(lon * 5.0 + warp * 5.6 + pos.y * 2.8)), 4.0);
		float flux_b = pow(1.0 - abs(sin(lon * 3.0 - warp * 4.2 - pos.y * 3.2 + 1.1)), 4.5);
		float flux_lines = max(flux_a, flux_b * 0.85) * surface_flux_strength;

		// Bright magnetic polar anchor zones + radiant core glow
		float pole_cap = smoothstep(1.0 - pole_hotspot_size, 0.98, abs(screen_n.y));
		float pulse = 0.90 + 0.10 * sin(TIME * 7.5 + plasma * 5.0);
		float center_glow = smoothstep(0.10, 0.95, z) * 0.16;
		float limb_sheen = smoothstep(0.58, 0.06, z) * 0.24;

		float val = plasma * 0.50 + flux_lines * 0.42 + pole_cap * 0.42 * pulse + center_glow + limb_sheen + dith;

		vec4 col = col_trough;
		if (val > 0.78) {
			col = col_core;
		} else if (val > 0.60) {
			col = col_hot;
		} else if (val > 0.42) {
			col = col_mid;
		} else if (val > 0.25) {
			col = col_cool;
		}
		COLOR = col;
	} else {
		COLOR = outline_col;
	}
}