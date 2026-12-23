shader_type canvas_item;
render_mode unshaded;

uniform float canvas_pixels : hint_range(128.0, 512.0, 2.0) = 390.0;
uniform float pixel_size : hint_range(1.0, 4.0, 1.0) = 2.0;
uniform float blast_radius_px : hint_range(60.0, 240.0, 1.0) = 165.0;
// 0.00..0.34: Phase 1 (Instant detonation flash + inner crystal burst)
// 0.24..0.58: 2 opposing beams of light rotate rapidly & sweep wider -> coalescing into a solid block circle!
// 0.56..1.00: Phase 2 (Delayed heavy detonation — SOLID BLOCK CIRCLE of radiant light fracturing into blocks!)
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 1.0;

// Radiant Photonic Light-Yellow & Prismatic Light-Purple Palette
uniform vec4 col_white : source_color = vec4(1.00, 1.00, 0.96, 1.0);
uniform vec4 col_light_yellow : source_color = vec4(1.00, 0.95, 0.58, 1.0);
uniform vec4 col_gold : source_color = vec4(1.00, 0.78, 0.22, 1.0);
uniform vec4 col_light_purple : source_color = vec4(0.84, 0.66, 1.00, 1.0);
uniform vec4 col_light_cyan : source_color = vec4(0.66, 0.95, 1.00, 1.0);
uniform vec4 col_deep_violet : source_color = vec4(0.46, 0.24, 0.86, 0.90);

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
	return fract(p.x * p.y);
}

float bayer4(vec2 p) {
	vec2 c = floor(mod(p, 4.0));
	float b0 = mod(floor(c.x * 0.5), 2.0);
	float b1 = mod(floor(c.y * 0.5), 2.0);
	float b2 = mod(c.x, 2.0);
	float b3 = mod(c.y, 2.0);
	float v = mod(b2 + b3, 2.0) * 8.0 + b3 * 4.0 + mod(b0 + b1, 2.0) * 2.0 + b1;
	return (v + 0.5) / 16.0;
}

vec4 blend_over(vec4 dst, vec4 src) {
	if (src.a <= 0.001) {
		return dst;
	}
	float out_a = src.a + dst.a * (1.0 - src.a);
	if (out_a <= 0.001) {
		return vec4(0.0);
	}
	vec3 out_rgb = (src.rgb * src.a + dst.rgb * dst.a * (1.0 - src.a)) / out_a;
	return vec4(out_rgb, out_a);
}

void fragment() {
	float ps = max(pixel_size, 1.0);
	float grid_n = floor(canvas_pixels / ps);
	vec2 cell = floor(UV * grid_n);
	vec2 px = (cell + 0.5) * ps - vec2(canvas_pixels * 0.5);
	float dist = length(px);
	float ang = atan(px.y, px.x);
	float bayer = bayer4(cell);

	float t = clamp(progress, 0.0, 1.0);
	vec4 out_col = vec4(0.0);

	// =========================================================================
	// PHASE 1: INSTANT CRYSTALLINE FLASH & INITIAL RING (t = 0.00 .. 0.36)
	// =========================================================================
	if (t < 0.36) {
		float p1 = t / 0.36;
		// Instant diamond-crystal flash at center
		float diam_d = abs(px.x) + abs(px.y);
		float diam_r = blast_radius_px * (0.24 + pow(p1, 0.45) * 0.48);
		float p1_fade = 1.0 - smoothstep(0.32, 1.0, p1);
		if (diam_d < diam_r && p1_fade > bayer * 0.55) {
			float f = 1.0 - diam_d / max(diam_r, 1.0);
			vec4 dcol = (f > 0.55) ? col_white : ((f > 0.28) ? col_light_yellow : col_light_purple);
			dcol.a = p1_fade;
			out_col = blend_over(out_col, dcol);
		}
		// Fast initial shockwave outline showing the full blast circle
		float r1 = blast_radius_px * (0.16 + pow(p1, 0.50) * 0.84);
		if (abs(dist - r1) <= mix(8.0, 2.5, p1) && p1_fade > bayer * 0.5) {
			out_col = blend_over(out_col, (p1 < 0.4) ? col_white : col_light_yellow);
		}
	}

	// =========================================================================
	// TRANSITION + PHASE 2: 2 ROTATING BEAMS OF LIGHT SWEEPING INTO A SOLID BLOCK CIRCLE!
	// =========================================================================
	if (t >= 0.16) {
		// Beam spin-up & coalescence: 0.16 -> 0.58
		// Solid block circle peak hold: 0.56 -> 0.72
		// Crisp blocky fracture fadeout: 0.72 -> 1.00
		float rot_t = clamp((t - 0.16) / 0.42, 0.0, 1.0);
		float phase2_t = clamp((t - 0.56) / 0.44, 0.0, 1.0);

		// Two opposing beams (180 deg apart -> 2-fold angular symmetry `mod(angle, PI)`)
		// Spin accelerates smoothly as they widen from narrow razor beams (12 deg) -> full 180 deg SOLID BLOCK CIRCLE!
		float spin_angle = seed * 3.1 + pow(rot_t, 1.55) * 6.8 + phase2_t * 2.4;
		// Angular distance from the nearest of the 2 opposing beams [0 .. PI/2]
		float rel_a = abs(mod(ang - spin_angle + 1.5707963, 3.14159265) - 1.5707963);

		// Beam half-width in radians: starts crisp (0.16 rad ≈ 9 deg) -> sweeps wider -> hits PI/2 (solid circle!) at rot_t = 1.0!
		float beam_half_ang = mix(0.16, 1.58, pow(rot_t, 1.75));
		float circle_r = blast_radius_px * mix(0.92, 1.02, smoothstep(0.0, 0.25, phase2_t));

		if (dist <= circle_r) {
			float r_norm = dist / max(circle_r, 1.0);

			// 1) Inside the 2 rotating beams / merged SOLID BLOCK CIRCLE!
			if (rel_a <= beam_half_ang) {
				// Blocky grid fracture during Phase 2 dissolution (0.68 -> 1.0)
				vec2 block_cell = floor(px / (ps * 4.0));
				float blk_rnd = hash21(block_cell + vec2(seed * 7.3, 19.1));
				// Dissolve outward/inward in crisp square pixel blocks!
				float dissolve_gate = 1.0 - smoothstep(0.24, 0.96, phase2_t + (blk_rnd - 0.5) * 0.42 + (1.0 - r_norm) * 0.18);

				if (dissolve_gate > 0.12) {
					float beam_edge_norm = rel_a / max(beam_half_ang, 0.01);
					vec4 bcol;

					if (rot_t < 0.96) {
						// While 2 beams are still rotating & merging into the solid block circle:
						// Bright white spine -> light yellow body -> shimmering light-purple trailing sweep edge!
						if (beam_edge_norm < 0.30 || r_norm < 0.22) {
							bcol = col_white;
						} else if (beam_edge_norm < 0.68) {
							bcol = col_light_yellow;
						} else if (beam_edge_norm < 0.88) {
							bcol = col_gold;
						} else {
							bcol = col_light_purple;
						}
					} else {
						// PHASE 2 SOLID BLOCK CIRCLE PEAK!
						// Crisp flat-stepped concentric block circle with rotating 2-beam specular bands!
						float sweep_band = sin((ang - spin_angle) * 2.0) * 0.5 + 0.5;
						if (phase2_t < 0.24) {
							// Initial Phase 2 blinding solid white-yellow block circle!
							bcol = (r_norm < 0.68) ? col_white : ((r_norm < 0.88) ? col_light_yellow : col_light_purple);
						} else if (r_norm < 0.42) {
							bcol = (sweep_band > 0.55) ? col_white : col_light_yellow;
						} else if (r_norm < 0.74) {
							bcol = (sweep_band > 0.62) ? col_light_yellow : ((sweep_band > 0.28) ? col_gold : col_light_purple);
						} else if (r_norm < 0.92) {
							bcol = (sweep_band > 0.50) ? col_light_purple : col_light_cyan;
						} else {
							bcol = col_deep_violet;
						}
					}

					if (dissolve_gate > bayer * 0.55) {
						out_col = blend_over(out_col, bcol);
					}
				}
			}

			// 2) Crisp outer bounding block ring lighting up as the 2 beams paint the circle!
			if (dist >= circle_r - 4.0 && phase2_t < 0.72) {
				float ring_vis = (rot_t * 0.75 + 0.25) * (1.0 - smoothstep(0.35, 0.72, phase2_t));
				if (ring_vis > bayer * 0.55) {
					vec4 rcol = (rel_a <= beam_half_ang + 0.25 || rot_t > 0.92) ? col_white : col_light_purple;
					out_col = blend_over(out_col, rcol);
				}
			}
		}

		// 3) Phase 2 final crisp blocky outer shockwave ring bursting past blast_radius_px
		if (phase2_t > 0.01 && phase2_t < 0.75) {
			float st2 = phase2_t / 0.75;
			float r2 = blast_radius_px * (0.94 + pow(st2, 0.55) * 0.20);
			if (abs(dist - r2) <= mix(6.0, 2.0, st2) && (1.0 - st2) > bayer * 0.5) {
				out_col = blend_over(out_col, (st2 < 0.45) ? col_white : col_light_yellow);
			}
		}
	}

	COLOR = out_col;
}
