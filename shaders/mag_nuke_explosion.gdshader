shader_type canvas_item;
render_mode unshaded;

uniform float canvas_pixels : hint_range(128.0, 512.0, 2.0) = 380.0;
uniform float pixel_size : hint_range(1.0, 4.0, 1.0) = 2.0;
uniform float blast_radius_px : hint_range(60.0, 240.0, 1.0) = 165.0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 1.0;

// Crisp Blocky White / Ice-Cyan / Electric-Blue Palette (matching Plasma Nuke's blocky aesthetic)
uniform vec4 col_white : source_color = vec4(1.00, 1.00, 1.00, 1.0);
uniform vec4 col_ice : source_color = vec4(0.84, 0.97, 1.00, 1.0);
uniform vec4 col_cyan : source_color = vec4(0.38, 0.86, 1.00, 1.0);
uniform vec4 col_blue : source_color = vec4(0.14, 0.48, 0.98, 1.0);
uniform vec4 col_slate : source_color = vec4(0.10, 0.18, 0.38, 0.90);

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
	return fract(p.x * p.y);
}

// Array-free 4x4 Bayer matrix [0..1) (GL Compatibility / OpenGL 3.3 safe)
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

// Crisp blocky crescent shape: inside outer circle (center, r_out) AND outside offset inner circle!
float eval_crescent(vec2 px, vec2 center, float r_out, float r_cut, vec2 cut_dir, float cut_offset) {
	float d_out = length(px - center);
	if (d_out > r_out) {
		return 0.0;
	}
	vec2 cut_center = center + cut_dir * cut_offset;
	float d_in = length(px - cut_center);
	if (d_in < r_cut) {
		return 0.0;
	}
	// Thickness ratio (0 at tip/edge -> 1 at belly of crescent)
	float belly = clamp((d_in - r_cut) / max(r_out - r_cut + cut_offset, 1.0), 0.0, 1.0);
	return clamp(0.35 + belly * 0.65, 0.0, 1.0);
}

void fragment() {
	float ps = max(pixel_size, 1.0);
	float grid_n = floor(canvas_pixels / ps);
	vec2 cell = floor(UV * grid_n);
	vec2 px = (cell + 0.5) * ps - vec2(canvas_pixels * 0.5);
	float dist = length(px);
	float bayer = bayer4(cell);

	float t = clamp(progress, 0.0, 1.0);
	vec4 out_col = vec4(0.0);

	// 1. OUTER BLOCKY CIRCULAR SHOCKWAVE RING (cleanly outlines blast_radius_px)
	float shock_t = clamp(t / 0.62, 0.0, 1.0);
	if (shock_t < 1.0) {
		float sr = blast_radius_px * (0.18 + pow(shock_t, 0.52) * 0.86);
		float sw = mix(10.0, 2.5, shock_t);
		float sd = abs(dist - sr);
		if (sd <= sw) {
			float fade = (1.0 - shock_t) * (1.0 - sd / max(sw, 1.0));
			if (fade > bayer * 0.52) {
				vec4 scol = (shock_t < 0.35 || sd < sw * 0.35) ? col_white : col_ice;
				out_col = blend_over(out_col, scol);
			}
		}
	}

	// 2. CLUSTER OF OVERLAPPING BLOCKY WHITE CIRCLES THAT POP & HOLLOW INTO CRESCENTS!
	// 7 staggered circular blasts arranged around the blast zone, each expanding cleanly
	// then getting carved by an offset inner circle so circles morph into crisp white crescents!
	for (int i = 0; i < 7; i++) {
		float fi = float(i);
		float delay = (i == 0) ? 0.0 : (0.04 + hash11(fi * 17.3 + seed) * 0.22);
		float dur = (i == 0) ? 0.72 : (0.50 + hash11(fi * 29.1 + seed) * 0.24);
		float lt = clamp((t - delay) / dur, 0.0, 1.0);
		if (lt <= 0.001 || lt >= 0.999) {
			continue;
		}

		float a = (fi / 6.0) * 6.28318 + hash11(fi * 11.7 + seed) * 0.65;
		float rad_dist = (i == 0) ? 0.0 : blast_radius_px * (0.22 + hash11(fi * 43.3 + seed) * 0.36) * pow(lt, 0.45);
		vec2 c_pos = vec2(cos(a), sin(a)) * rad_dist;

		float max_r = (i == 0)
			? blast_radius_px * 0.62
			: blast_radius_px * (0.28 + hash11(fi * 53.7 + seed) * 0.24);
		float r_out = max_r * pow(clamp(lt * 2.4, 0.0, 1.0), 0.48) * (1.0 - smoothstep(0.75, 1.0, lt) * 0.18);

		// Carving circle grows faster from lt=0.22 onward, turning the solid blocky circle into a crescent!
		float cut_phase = smoothstep(0.18, 0.96, lt);
		float r_cut = r_out * (0.05 + cut_phase * 0.94);
		float cut_ang = a + 0.85 + lt * 0.9 * ((mod(fi, 2.0) < 0.5) ? 1.0 : -1.0);
		vec2 cut_dir = vec2(cos(cut_ang), sin(cut_ang));
		float cut_off = r_out * (0.24 + (1.0 - cut_phase) * 0.22);

		float mask = eval_crescent(px, c_pos, r_out, r_cut, cut_dir, cut_off);
		if (mask > 0.01) {
			float life_fade = 1.0 - smoothstep(0.68, 1.0, lt);
			if (life_fade > bayer * 0.72) {
				// Crisp stepped blocky shading: solid pure white belly, ice-cyan inner rim, electric blue cooling edge
				vec4 ccol;
				if (lt < 0.32 || mask > 0.68) {
					ccol = col_white;
				} else if (lt < 0.58 || mask > 0.46) {
					ccol = col_ice;
				} else if (lt < 0.80) {
					ccol = col_cyan;
				} else {
					ccol = col_blue;
				}
				out_col = blend_over(out_col, ccol);
			}
		}
	}

	// 3. BOLD OVERLAPPING SWEPT WHITE BLOCKY CRESCENTS ORBITING & EXPANDING OUTWARD!
	// 5 crisp geometric sickle-crescents layered on top for unmistakable graphic punch
	for (int j = 0; j < 5; j++) {
		float fj = float(j);
		float dly = 0.06 + fj * 0.075;
		float lt = clamp((t - dly) / 0.62, 0.0, 1.0);
		if (lt <= 0.001 || lt >= 0.999) {
			continue;
		}

		float base_ang = (fj / 5.0) * 6.28318 + seed * 1.7;
		float spin = base_ang + lt * 1.35 * ((mod(fj, 2.0) < 0.5) ? 1.0 : -1.0);
		vec2 dir = vec2(cos(spin), sin(spin));

		float r_outer = blast_radius_px * (0.26 + pow(lt, 0.52) * 0.68);
		float r_inner = r_outer * mix(0.66, 0.94, lt);
		float offset_amt = r_outer * mix(0.28, 0.14, lt);

		float cm = eval_crescent(px, vec2(0.0), r_outer, r_inner, -dir, offset_amt);
		if (cm > 0.01) {
			float fade = 1.0 - smoothstep(0.60, 1.0, lt);
			if (fade > bayer * 0.65) {
				vec4 cr_col = (lt < 0.45 && cm > 0.48) ? col_white : ((lt < 0.72) ? col_ice : col_cyan);
				out_col = blend_over(out_col, cr_col);
			}
		}
	}

	// 4. INITIAL SOLID WHITE BLOCKY CORE FLASH (t = 0.0 .. 0.22)
	if (t < 0.22) {
		float ft = 1.0 - (t / 0.22);
		float fr = blast_radius_px * (0.18 + ft * 0.42);
		if (dist <= fr) {
			float f_edge = 1.0 - dist / max(fr, 1.0);
			if (f_edge * ft > bayer * 0.30) {
				out_col = blend_over(out_col, (f_edge > 0.28) ? col_white : col_ice);
			}
		}
	}

	// 5. SCATTERED BLOCKY WHITE/CYAN PIXEL FRAGMENTS AT PERIMETER
	float frag_fade = 1.0 - smoothstep(0.62, 1.0, t);
	if (frag_fade > 0.02) {
		for (int k = 0; k < 14; k++) {
			float fk = float(k);
			float ka = (fk / 14.0) * 6.28318 + hash21(vec2(fk, seed)) * 0.45;
			float kr = blast_radius_px * (0.48 + hash21(vec2(fk + 17.0, seed)) * 0.56) * pow(t, 0.55);
			vec2 kp = vec2(cos(ka), sin(ka)) * kr;
			vec2 dp = abs(px - kp);
			float bsz = ps * mix(2.2, 0.9, t);
			if (max(dp.x, dp.y) <= bsz && frag_fade > bayer * 0.55) {
				vec4 kcol = (t < 0.45) ? col_white : ((t < 0.75) ? col_ice : col_cyan);
				out_col = blend_over(out_col, kcol);
			}
		}
	}

	COLOR = out_col;
}
