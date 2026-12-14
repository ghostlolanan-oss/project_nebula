shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Neutron Star Version 1 (Pulsar) - BEHIND Granular Jets + 2D Jet-to-Jet Arcs
// Draws BEHIND star_neutron_pulsar.gdshader (z_index = -1):
//   - Thin, granular crackling bipolar pulsar jets shooting from both poles
//   - Crisp 2D magnetic arcs peeling off the ends of one jet stream, looping
//     around the back of the star, and reconnecting into the opposite jet end
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(32.0, 1024.0, 2.0) = 300.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.35;
uniform float seed : hint_range(1.0, 100.0) = 7.7;
uniform float star_radius : hint_range(0.10, 0.28, 0.01) = 0.16;

group_uniforms Granular_Jets_And_2D_Arcs;
uniform float anim_speed : hint_range(0.0, 0.8, 0.01) = 0.08;
uniform float jet_width : hint_range(0.005, 0.030, 0.001) = 0.011;
uniform float grain_density : hint_range(12.0, 60.0) = 34.0;
uniform float arc_thickness_px : hint_range(1.25, 5.0, 0.25) = 2.0; // Guaranteed crisp 2D line width
uniform float arc_wave_amp : hint_range(0.0, 0.025, 0.001) = 0.007;
uniform float arc_brightness : hint_range(0.3, 1.2, 0.05) = 0.82;
uniform int octaves : hint_range(1, 4) = 3;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.12) = 0.045;

group_uniforms Palette_FX;
uniform vec4 col_white : source_color = vec4(1.000, 1.000, 1.000, 0.98);   // #ffffff granular jet core & arc sparks
uniform vec4 col_cyan : source_color = vec4(0.561, 0.910, 1.000, 0.90);    // #8fe8ff bright inner stream & hot arc core
uniform vec4 col_blue : source_color = vec4(0.200, 0.529, 1.000, 0.78);    // #3387ff main 2D magnetic arcs
uniform vec4 col_violet : source_color = vec4(0.549, 0.251, 0.941, 0.74);  // #8c40f0 jet spray & outer arc fringe
uniform vec4 col_indigo : source_color = vec4(0.145, 0.165, 0.580, 0.55);  // #252a94 subtle outer arc glow

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.63, seed * 2.19), vec2(127.1, 311.7))) * 43758.5453123);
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

vec2 rotate_uv(vec2 coord, float angle) {
	coord -= 0.5;
	float c = cos(angle);
	float s = sin(angle);
	coord = mat2(vec2(c, -s), vec2(s, c)) * coord;
	return coord + 0.5;
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

// Exact 2D circular magnetic arc anchored at (0, -y_anchor) and (0, +y_anchor) on the jets,
// bowing symmetrically outward to (+-x_bow, 0) around the back of the pulsar.
vec2 eval_jet_to_jet_arc(
	float ax, float ry, float y_anchor, float x_bow,
	float half_thick, float t, float phase_id, float strength
) {
	// Circle passing cleanly through (0, -y_anchor), (x_bow, 0), and (0, +y_anchor)
	float x_c = (x_bow * x_bow - y_anchor * y_anchor) / max(2.0 * x_bow, 0.001);
	float R = (x_bow * x_bow + y_anchor * y_anchor) / max(2.0 * x_bow, 0.001);

	vec2 v = vec2(ax - x_c, ry);
	float r_dist = length(v);
	float ang = atan(v.y, v.x);
	float ang_max = atan(y_anchor, -x_c);

	// Normalized position along the arc: 0 at equator, 1 right at the jet stream anchors
	float norm_a = clamp(abs(ang) / max(ang_max, 0.001), 0.0, 1.0);
	// Pin wave amplitude to zero at both jet ends so arcs lock seamlessly into the jet tips
	float pin = smoothstep(0.0, 0.25, 1.0 - norm_a);

	float wave = sin(ang * 5.0 - t * 9.0 + phase_id) * 0.65
		+ sin(ang * 9.0 + t * 6.5 + phase_id * 1.7) * 0.35;
	float r_target = R + wave * arc_wave_amp * pin;

	float dist = abs(r_dist - r_target);
	// Slightly taper toward the outer bow while staying above half_thick
	float local_hw = half_thick * (0.90 + 0.28 * norm_a);
	float mask = smoothstep(local_hw * 1.35, local_hw * 0.15, dist);

	// Flowing energy pulses streaming from one jet end around the loop to the other
	float pulse = 0.5 + 0.5 * sin(ang * 3.0 - t * 14.0 + phase_id);
	float anchor_boost = smoothstep(0.55, 1.0, norm_a) * 0.30;
	float energy = mask * strength * (0.58 + 0.38 * pow(pulse, 2.0) + anchor_boost);

	return vec2(mask, energy);
}

void fragment() {
	vec2 cell = floor(UV * pixels);
	vec2 uv = (cell + 0.5) / pixels;
	vec2 uv_rot = rotate_uv(uv, rotation);

	vec2 rel = uv_rot - vec2(0.5);
	float d = length(rel);
	// Draws strictly behind the pulsar sphere
	if (d > 0.495 || d < star_radius * 0.88) {
		discard;
	}

	float px = 1.0 / pixels;
	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;
	float t = TIME * anim_speed;
	float ax = abs(rel.x);
	float ay = abs(rel.y);

	// 1. Thin, granular bipolar pulsar jets streaming outward from behind both poles
	float jet_tip = 0.46;
	float jet_t = clamp((ay - star_radius * 0.90) / max(jet_tip - star_radius * 0.90, 0.05), 0.0, 1.0);
	float in_jet = smoothstep(star_radius * 0.88, star_radius * 1.00, ay);
	float jet_fade = 1.0 - smoothstep(0.84, 1.04, jet_t);

	float grain_a = value_noise(vec2(rel.x * grain_density * 2.6, ay * grain_density - t * 18.0));
	float grain_b = value_noise(vec2(rel.x * grain_density * 4.5 + 13.1, ay * grain_density * 1.6 - t * 26.0));
	float granular = smoothstep(0.18, 0.88, grain_a * 0.58 + grain_b * 0.52);

	float w_core = max(jet_width * (0.48 + jet_t * 0.42), px * 1.15);
	float w_spray = max(jet_width * (1.50 + jet_t * 1.25), px * 2.2);
	float jet_core = smoothstep(w_core, 0.0, ax) * in_jet * jet_fade * (0.62 + 0.58 * granular);
	float jet_spray = smoothstep(w_spray, 0.0, ax) * in_jet * jet_fade * pow(granular, 1.30) * 0.92;

	// 2. Nested 2D magnetic arcs starting from the ends of one jet stream and connecting to the other
	float base_hw = max(arc_thickness_px * 0.5 * px, px * 0.85);
	float arc_energy = 0.0;
	float arc_outer_tint = 0.0;
	vec2 a_res;

	// Inner-end arc (peels from mid-upper jet, loops cleanly behind star)
	a_res = eval_jet_to_jet_arc(ax, rel.y, 0.30, 0.255, base_hw * 0.95, t, 1.2, 0.86);
	arc_energy = max(arc_energy, a_res.y);

	// Mid-end arc
	a_res = eval_jet_to_jet_arc(ax, rel.y, 0.355, 0.330, base_hw * 1.05, t, 2.9, 0.92);
	arc_energy = max(arc_energy, a_res.y);

	// Outer jet-end arc (starts near jet tip, wide graceful sweep)
	a_res = eval_jet_to_jet_arc(ax, rel.y, 0.405, 0.398, base_hw * 1.00, t, 4.7, 0.84);
	if (a_res.y > arc_energy) {
		arc_energy = a_res.y;
		arc_outer_tint = 0.45;
	}

	// Outermost jet-tip fountain arc (flares right off the very ends of both jets)
	a_res = eval_jet_to_jet_arc(ax, rel.y, 0.435, 0.452, base_hw * 0.90, t, 6.4, 0.68);
	if (a_res.y > arc_energy) {
		arc_energy = a_res.y;
		arc_outer_tint = 0.85;
	}

	// Subtle granular shimmer along the 2D magnetic arcs
	float arc_grain = 0.84 + 0.26 * value_noise(rel * 28.0 - vec2(0.0, t * 10.0));
	float arc_total = arc_energy * arc_brightness * arc_grain * smoothstep(0.495, 0.465, d);

	float total = max(max(jet_core * 1.25, jet_spray * 0.92), arc_total) + dith;
	if (total < 0.20) {
		discard;
	}

	bool is_violet_zone = ((jet_spray > arc_total * 1.15) && (jet_core < 0.40) && (jet_t > 0.16))
		|| (arc_outer_tint > 0.6 && total < 0.48 && jet_core < 0.25);

	vec4 col = col_indigo;
	if (total > 0.82) {
		col = col_white;
	} else if (total > 0.56) {
		col = col_cyan;
	} else if (is_violet_zone && total > 0.26) {
		col = col_violet;
	} else if (total > 0.32) {
		col = col_blue;
	}

	COLOR = col;
}