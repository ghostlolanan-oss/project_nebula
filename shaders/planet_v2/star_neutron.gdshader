shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Single-Layer Neutron Star / Pulsar Core Shader
// High-highlight blobular convective surface (matching Red Dwarf granularity),
// crisp white-blue outline, and relativistic bipolar magnetic jets.
// Pair with star_neutron_magnetic_coils.gdshader on an overlay Sprite2D.
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(32.0, 1024.0, 2.0) = 240.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.38;
uniform float seed : hint_range(1.0, 100.0) = 7.7;
uniform float star_radius : hint_range(0.14, 0.30, 0.01) = 0.24;
uniform float outline_width_px : hint_range(1.0, 10.0, 0.5) = 3.0;

group_uniforms Surface_And_Jets;
uniform float anim_speed : hint_range(0.0, 0.6, 0.005) = 0.055;
uniform float blob_scale : hint_range(4.0, 20.0) = 9.5;
uniform float highlight_boost : hint_range(0.0, 0.40) = 0.18;
uniform float jet_length : hint_range(0.15, 0.49, 0.01) = 0.48;
uniform float jet_width : hint_range(0.015, 0.09, 0.005) = 0.040;
uniform int octaves : hint_range(1, 4) = 3;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.15) = 0.05;

group_uniforms Palette;
uniform vec4 col_white : source_color = vec4(0.980, 0.996, 1.000, 1.0);    // #faffff intense white highlight
uniform vec4 col_ice : source_color = vec4(0.678, 0.945, 1.000, 1.0);      // #adf1ff bright ice-cyan highlight
uniform vec4 col_blue : source_color = vec4(0.220, 0.561, 1.000, 1.0);     // #388fff vivid electric blue
uniform vec4 col_indigo : source_color = vec4(0.220, 0.145, 0.620, 1.0);   // #38259e deep electric indigo
uniform vec4 col_dark_ind : source_color = vec4(0.090, 0.055, 0.302, 1.0); // #170e4d outer indigo trough
uniform vec4 outline_col : source_color = vec4(0.949, 0.988, 1.000, 1.0);  // #f2fcff blazing white-blue outline

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.91, seed * 2.63), vec2(127.1, 311.7))) * 43758.5453123);
}

vec2 rand2(vec2 p) {
	vec2 q = vec2(
		dot(p + vec2(seed * 1.31, seed * 2.47), vec2(127.1, 311.7)),
		dot(p + vec2(seed * 1.31, seed * 2.47), vec2(269.5, 183.3))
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
		p = rot * p * 2.02 + vec2(9.4, 17.8);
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
			o = 0.5 + 0.42 * sin(TIME * anim_speed * 6.5 + 6.283185 * o);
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

	vec2 rel = uv_rot - vec2(0.5);
	float d = length(rel);
	if (d > 0.495) {
		discard;
	}

	float outline_r = outline_width_px / pixels;
	float inner_r = max(star_radius - outline_r, 0.04);
	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;
	float t = TIME * anim_speed;

	if (d <= inner_r) {
		// High-highlight blobular neutron star surface (Red-Dwarf-style cells + intense white/ice glow)
		vec2 uv_s = spherify_inner(uv_rot, inner_r);
		vec2 p_roll = vec2(uv_s.x + t * 0.65, uv_s.y);

		float warp = fbm(p_roll * 4.8 + vec2(0.0, t * 0.35)) * 0.32;
		float c_big = worley_blobs((p_roll + warp) * blob_scale);
		float c_small = worley_blobs((p_roll - warp * 0.6) * (blob_scale * 1.9) + vec2(5.1, 8.3));

		float plasma = 1.0 - clamp(c_big * 0.65 + c_small * 0.48, 0.0, 1.0);
		plasma = pow(plasma, 0.76);

		// Extra polar & center incandescent highlights
		float polar_heat = pow(abs(rel.y) / max(inner_r, 0.001), 1.5) * 0.22;
		float edge_t = d / inner_r;
		float limb_glow = smoothstep(0.62, 1.0, edge_t) * 0.16;
		float energy = plasma * 0.86 + highlight_boost + polar_heat + limb_glow + dith;

		vec4 col = col_dark_ind;
		if (energy > 0.72) {
			col = col_white;
		} else if (energy > 0.52) {
			col = col_ice;
		} else if (energy > 0.36) {
			col = col_blue;
		} else if (energy > 0.22) {
			col = col_indigo;
		}
		COLOR = col;
	} else if (d <= star_radius) {
		// Crisp white-blue outline
		COLOR = outline_col;
	} else {
		// Relativistic bipolar magnetic jets + tight electric halo
		float ay = abs(rel.y);
		float ax = abs(rel.x);
		float jet_t = clamp((ay - star_radius) / max(jet_length - star_radius, 0.02), 0.0, 1.0);
		float jet_flow = fbm(vec2(rel.x * 26.0, ay * 12.0 - t * 11.0));
		float jet_flare = jet_width * (0.55 + jet_t * 1.15) + (jet_flow - 0.5) * 0.018;
		float jet_core = smoothstep(jet_flare, jet_flare * 0.12, ax) * smoothstep(1.0, 0.08, jet_t) * step(star_radius * 0.75, ay);
		float jet_energy = jet_core * (0.76 + 0.48 * jet_flow);

		float halo_t = clamp((d - star_radius) / 0.075, 0.0, 1.0);
		float halo = (1.0 - halo_t) * (1.0 - halo_t) * (0.48 + 0.32 * jet_flow);

		float total = max(jet_energy * 1.18, halo) + dith;

		if (total < 0.22) {
			discard;
		}

		vec4 col = col_dark_ind;
		if (total > 0.80) {
			col = col_white;
		} else if (total > 0.58) {
			col = col_ice;
		} else if (total > 0.40) {
			col = col_blue;
		} else if (total > 0.28) {
			col = col_indigo;
		}
		COLOR = col;
	}
}
