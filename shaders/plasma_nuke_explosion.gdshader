shader_type canvas_item;
render_mode unshaded;

uniform float canvas_pixels : hint_range(128.0, 512.0, 2.0) = 360.0;
uniform float pixel_size : hint_range(1.0, 4.0, 1.0) = 2.0;
uniform float blast_radius_px : hint_range(60.0, 240.0, 1.0) = 155.0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 1.0;

// Project Nebula thermonuclear plasma explosion palette
uniform vec4 col_white : source_color = vec4(1.00, 0.99, 0.88, 1.0);
uniform vec4 col_yellow : source_color = vec4(1.00, 0.84, 0.24, 1.0);
uniform vec4 col_orange : source_color = vec4(1.00, 0.44, 0.08, 1.0);
uniform vec4 col_crimson : source_color = vec4(0.76, 0.14, 0.06, 1.0);
uniform vec4 col_smoke_mid : source_color = vec4(0.24, 0.18, 0.28, 0.92);
uniform vec4 col_smoke_dk : source_color = vec4(0.11, 0.09, 0.16, 0.88);
uniform vec4 col_shock : source_color = vec4(1.00, 0.92, 0.62, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.07 + vec2(13.7, 9.2);
		a *= 0.48;
	}
	return v;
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

	// 1. EXPANDING OUTER SHOCKWAVE RING (punches cleanly to full blast_radius_px!)
	float shock_t = clamp(t / 0.58, 0.0, 1.0);
	if (shock_t < 1.0) {
		float shock_r = blast_radius_px * (0.14 + pow(shock_t, 0.55) * 0.92);
		float shock_w = mix(11.0, 2.5, shock_t);
		float ring_dist = abs(dist - shock_r);
		if (ring_dist <= shock_w) {
			float fade = (1.0 - shock_t) * (1.0 - ring_dist / max(shock_w, 1.0));
			if (fade > bayer * 0.55) {
				vec4 scol = mix(col_white, col_shock, smoothstep(0.05, 0.40, shock_t));
				scol.a = clamp(fade * 1.45, 0.0, 1.0);
				out_col = blend_over(out_col, scol);
			}
		}
	}

	// 2. BOILING TURBULENT FIREBALL & SMOKE BILLOWS
	float expand = pow(clamp(t * 2.2, 0.0, 1.0), 0.45);
	float max_r = blast_radius_px * (0.28 + expand * 0.66);

	// Domain-warped radial cloud noise expanding outward from center
	vec2 radial_dir = (dist > 0.001) ? (px / dist) : vec2(1.0, 0.0);
	vec2 flow_uv = (px / max(blast_radius_px * 0.24, 1.0)) - radial_dir * (t * 2.3);
	float n_main = fbm(flow_uv + vec2(seed * 4.3, seed * 7.1));
	float n_fine = fbm(flow_uv * 2.1 + vec2(seed * 11.1, -t * 1.8));
	float billow = n_main * 0.68 + n_fine * 0.32;

	// Lumpy mushroom-like radial boundary
	float edge_r = max_r * (0.76 + billow * 0.44);
	float r_norm = dist / max(edge_r, 1.0);

	// Hollow out the center late in the explosion so smoke curls into a dramatic toroidal blast ring!
	float inner_clear = smoothstep(0.42, 0.96, t) * (1.0 - smoothstep(0.0, 0.72, r_norm)) * (0.65 + (1.0 - n_fine) * 0.45);
	float density = (1.0 - r_norm) + (billow - 0.45) * 0.52 - inner_clear - smoothstep(0.66, 1.0, t) * 0.85;

	if (density > 0.06) {
		// Temperature cools rapidly from blinding white -> yellow -> orange -> crimson -> dark space smoke
		float heat = (1.0 - t * 1.25) * 1.15 + (1.0 - r_norm) * 0.55 + (n_fine - 0.5) * 0.32;
		// Extra initial flash punch
		float flash = (1.0 - smoothstep(0.0, 0.16, t)) * 0.95;
		heat += flash;

		vec4 fcol = vec4(0.0);
		if (heat > 1.08) {
			fcol = col_white;
		} else if (heat > 0.74) {
			fcol = col_yellow;
		} else if (heat > 0.46) {
			fcol = col_orange;
		} else if (heat > 0.24) {
			fcol = col_crimson;
		} else if (heat > 0.06) {
			fcol = col_smoke_mid;
		} else {
			fcol = col_smoke_dk;
		}

		// Crisp pixel-dithered silhouette & late-stage dissipation
		float alpha_gate = clamp(density * 2.2, 0.0, 1.0) * (1.0 - smoothstep(0.76, 1.0, t));
		if (alpha_gate > bayer * 0.82) {
			out_col = blend_over(out_col, fcol);
		}
	}

	// 3. INNER SECONDARY SHOCK RING (mid-explosion hot plasma ripple)
	if (t > 0.10 && t < 0.70) {
		float st2 = (t - 0.10) / 0.60;
		float r2 = blast_radius_px * (0.18 + pow(st2, 0.7) * 0.68);
		float d2 = abs(dist - r2);
		if (d2 < 3.5 && (1.0 - st2) > bayer * 0.75) {
			vec4 rc2 = (st2 < 0.45) ? col_yellow : col_orange;
			rc2.a = (1.0 - st2) * 0.85;
			out_col = blend_over(out_col, rc2);
		}
	}

	// 4. INITIAL BLINDING CORE FLASH (t = 0.0 .. 0.18)
	if (t < 0.18) {
		float ft = 1.0 - (t / 0.18);
		float flash_r = blast_radius_px * (0.52 * ft + 0.12);
		if (dist < flash_r) {
			float fall = 1.0 - dist / max(flash_r, 1.0);
			if (fall * ft > bayer * 0.35) {
				out_col = blend_over(out_col, vec4(col_white.rgb, clamp(fall * ft * 1.6, 0.0, 1.0)));
			}
		}
	}

	// 5. FLYING HOT PIXEL SHRAPNEL EMBERS
	float ember_fade = 1.0 - smoothstep(0.55, 0.98, t);
	if (ember_fade > 0.02) {
		for (int i = 0; i < 14; i++) {
			float fi = float(i);
			float ea = (fi / 14.0) * 6.28318 + hash21(vec2(fi, seed)) * 0.45;
			float spd = 0.58 + hash21(vec2(fi + 19.0, seed)) * 0.62;
			float er = blast_radius_px * spd * pow(t, 0.62);
			vec2 ep = vec2(cos(ea), sin(ea)) * er;
			if (length(px - ep) <= ps * 1.35 && ember_fade > bayer * 0.5) {
				vec4 ecol = (t < 0.35) ? col_white : ((t < 0.65) ? col_yellow : col_orange);
				out_col = blend_over(out_col, ecol);
			}
		}
	}

	COLOR = out_col;
}
