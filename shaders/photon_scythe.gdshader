shader_type canvas_item;
render_mode unshaded;

// Square pixel canvas centered on the scythe pivot (local -Y is forward in ship space!)
uniform float canvas_pixels : hint_range(160.0, 340.0, 2.0) = 240.0;
uniform float pixel_size : hint_range(1.0, 4.0, 1.0) = 2.0;
uniform float blade_reach_px : hint_range(60.0, 145.0, 1.0) = 104.0;

// 0.0 = start of swing (manifesting solidified light) -> 1.0 = end of swing (shattering into prism motes)
uniform float progress : hint_range(0.0, 1.0) = 0.0;
// -1.0 = Left Swing (right -> left), +1.0 = Right Swing (left -> right)
uniform float swing_dir = -1.0;
// 1.0 on Combo Hit 3 (adds extra intensity & wider prismatic wake!)
uniform float finisher_boost : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 1.0;

// Prismatic Solidified-Light Crystal Palette (Light Purple, Light Yellow, Light Cyan, Light Magenta + Pure White Edges)
uniform vec4 col_white : source_color = vec4(1.00, 1.00, 1.00, 1.0);
uniform vec4 col_light_purple : source_color = vec4(0.84, 0.68, 1.00, 0.88);
uniform vec4 col_light_yellow : source_color = vec4(1.00, 0.94, 0.62, 0.90);
uniform vec4 col_light_cyan : source_color = vec4(0.62, 0.95, 1.00, 0.86);
uniform vec4 col_light_magenta : source_color = vec4(1.00, 0.66, 0.94, 0.86);
uniform vec4 col_glass_edge : source_color = vec4(0.96, 0.94, 1.00, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
	return vec2(hash21(p), hash21(p + vec2(37.2, 17.9)));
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

// 2D Voronoi polygonal crystal facet evaluator:
// returns vec3(cell_id_hash, edge_dist, cell_shade) for true blocky glass crystal facets!
vec3 eval_crystal_facet(vec2 p, float cell_scale) {
	vec2 g = p / max(cell_scale, 1.0);
	vec2 gi = floor(g);
	vec2 gf = fract(g);

	float d1 = 8.0;
	float d2 = 8.0;
	float best_id = 0.0;
	vec2 best_diff = vec2(0.0);

	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 nb = vec2(float(x), float(y));
			vec2 pt = hash22(gi + nb + vec2(seed * 3.1, seed * 7.7));
			// Crisp polygonal jitter
			vec2 diff = nb + (0.15 + pt * 0.70) - gf;
			float d = length(diff);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				best_id = hash21(gi + nb + vec2(19.3, seed * 5.1));
				best_diff = diff;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	float edge_dist = d2 - d1;
	float facet_slope = clamp(dot(normalize(best_diff + vec2(0.0001)), vec2(0.6, -0.8)) * 0.5 + 0.5, 0.0, 1.0);
	return vec3(best_id, edge_dist, facet_slope);
}

// Pick one of the 4 prismatic crystal light tints (light purple, light yellow, light cyan, light magenta)
vec4 pick_prismatic_tint(float id_val) {
	float k = fract(id_val);
	if (k < 0.30) {
		return col_light_purple;
	} else if (k < 0.60) {
		return col_light_yellow;
	} else if (k < 0.80) {
		return col_light_cyan;
	} else {
		return col_light_magenta;
	}
}

float sd_segment(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
	return length(pa - ba * h);
}

void fragment() {
	float ps = max(pixel_size, 1.0);
	float grid_n = floor(canvas_pixels / ps);
	vec2 cell = floor(UV * grid_n);
	vec2 px = (cell + 0.5) * ps - vec2(canvas_pixels * 0.5);
	float bayer = bayer4(cell);

	float t = clamp(progress, 0.0, 1.0);
	// Snappy ease-out-in slash curve: rapid manifest -> fierce whip across front arc -> crisp shatter!
	float slash_t = smoothstep(0.05, 0.84, t);
	float slash_ease = 1.0 - pow(1.0 - slash_t, 2.35);

	// Swing arc sweeps 215 degrees cleanly across ship's front (-Y = angle 0)!
	// Left swing (swing_dir = -1): starts right (+108 deg) -> whips across top (0) -> ends left (-108 deg)
	// Right swing (swing_dir = +1): starts left (-108 deg) -> whips across top (0) -> ends right (+108 deg)
	float start_ang = -swing_dir * 1.92;
	float end_ang = swing_dir * 1.92;
	float cur_ang = mix(start_ang, end_ang, slash_ease);

	// Polar coordinates relative to ship forward (-Y is 0 rad; +X is +PI/2)
	float r = length(px);
	float pix_ang = atan(px.x, -px.y);

	vec4 out_col = vec4(0.0);

	// =========================================================================
	// 1. PRISMATIC POLYGONAL FACETED SLASH WAKE (trails behind the swinging scythe!)
	// =========================================================================
	float wake_fade = smoothstep(0.06, 0.18, t) * (1.0 - smoothstep(0.58, 0.98, t));
	if (wake_fade > 0.01 && r > blade_reach_px * 0.36 && r < blade_reach_px * (1.06 + finisher_boost * 0.08)) {
		// Angular distance BEHIND the leading scythe blade
		float delta_a = (cur_ang - pix_ang) * swing_dir;
		float wake_span = mix(0.65, 1.85 + finisher_boost * 0.35, slash_t);
		if (delta_a > 0.0 && delta_a < wake_span) {
			float wake_u = delta_a / max(wake_span, 0.01); // 0 right behind blade -> 1 at fading tail
			// Outer crescent blade band sweeps wide at the outer reach
			float inner_r = blade_reach_px * mix(0.46, 0.84, pow(wake_u, 0.72));
			float outer_r = blade_reach_px * (1.02 + finisher_boost * 0.06) * (1.0 - wake_u * 0.06);
			if (r >= inner_r && r <= outer_r) {
				float band_pos = (r - inner_r) / max(outer_r - inner_r, 1.0);
				// Polygonal glass crystal facets in polar-bent wake space!
				vec3 fac = eval_crystal_facet(px * 0.85 + vec2(cur_ang * 14.0, 0.0), 13.0);
				float w_alpha = (1.0 - wake_u) * wake_fade * (0.48 + band_pos * 0.52);

				if (w_alpha > bayer * 0.62) {
					// Shift prismatic colors smoothly across facets & arc position
					vec4 wcol = pick_prismatic_tint(fac.x + wake_u * 0.55 + t * 0.45);
					// Razor-bright light-yellow/white cutting rim along the outer wake curve!
					if (band_pos > 0.82 && wake_u < 0.65) {
						wcol = mix(col_light_yellow, col_white, step(0.35, 1.0 - wake_u));
					} else if (fac.y < 0.14) {
						// Crisp polygonal glass facet seams inside the wake!
						wcol = mix(wcol, col_white, 0.72);
					}
					wcol.a = clamp(w_alpha * (0.82 + finisher_boost * 0.25), 0.0, 0.92);
					out_col = blend_over(out_col, wcol);
				}
			}
		}
	}

	// =========================================================================
	// 2. THE SOLIDIFIED-LIGHT POLYGONAL BLOCKY CRYSTAL SCYTHE MANIFESTATION!
	// =========================================================================
	// Rotate pixel into the scythe's local frame (local -Y = shaft direction from hilt to head,
	// local +X * swing_dir = direction the hooked crescent scythe blade sweeps forward!)
	float c_a = cos(-cur_ang);
	float s_a = sin(-cur_ang);
	vec2 lp = vec2(px.x * c_a - px.y * s_a, px.x * s_a + px.y * c_a);
	// Mirror horizontally for left vs right swing so the hooked cutting edge ALWAYS leads the slash!
	vec2 sp = vec2(lp.x * swing_dir, -lp.y); // sp.y = distance forward from pivot (0..blade_reach_px); sp.x = forward hook direction

	// Manifestation & shatter envelope:
	// 0.00..0.16: crystal facets assemble rapidly from hilt -> tip
	// 0.72..1.00: blocky crystal facets shatter outward & dissolve
	float manifest_reach = smoothstep(0.0, 0.16, t);
	float dissolve_t = smoothstep(0.72, 1.0, t);

	// Subtle blocky shatter drift on final 28%
	vec3 shard_fac = eval_crystal_facet(sp, 11.5);
	vec2 sp_eval = sp;
	if (dissolve_t > 0.001) {
		float sh_ang = shard_fac.x * 6.28318;
		sp_eval -= vec2(cos(sh_ang), sin(sh_ang)) * (dissolve_t * 14.0);
	}

	float R = blade_reach_px;
	// A) Crystalline Scythe Shaft / Haft (faceted tapering crystal rod from r=16 to head at y=0.78*R)
	float shaft_d = sd_segment(sp_eval, vec2(-4.0, 14.0), vec2(-2.0, R * 0.78));
	float shaft_w = mix(3.2, 4.6, clamp((sp_eval.y - 14.0) / max(R * 0.70, 1.0), 0.0, 1.0));
	bool in_shaft = (shaft_d <= shaft_w);

	// B) Iconic Hooked Crescent Scythe Blade (curves aggressively forward from head (-2, 0.78*R) -> sweeping tip (+0.72*R, 0.42*R)!)
	// Defined by the intersection of two crisp curved arcs + polygonal spine bevel for an unmistakable scythe silhouette!
	vec2 outer_arc_c = vec2(R * 0.18, R * 0.28);
	vec2 inner_arc_c = vec2(R * 0.24, R * 0.15);
	float d_outer_arc = length(sp_eval - outer_arc_c);
	float d_inner_arc = length(sp_eval - inner_arc_c);

	float outer_arc_r = R * 0.68;
	float inner_arc_r = R * 0.54;
	// Angular span of the crescent scythe blade around outer_arc_c
	float b_ang = atan(sp_eval.x - outer_arc_c.x, sp_eval.y - outer_arc_c.y); // ~ -0.45 at heel -> +1.42 at hooked point!
	bool in_blade = (d_outer_arc <= outer_arc_r)
		&& (d_inner_arc >= inner_arc_r)
		&& (b_ang >= -0.48)
		&& (b_ang <= 1.48);

	// C) Sharp faceted crystalline collar/spike at the scythe neck (behind the head where shaft meets blade!)
	float collar_d = sd_segment(sp_eval, vec2(-18.0, R * 0.84), vec2(12.0, R * 0.82));
	bool in_collar = (collar_d <= 4.8);

	bool in_scythe = in_shaft || in_blade || in_collar;

	if (in_scythe) {
		// Assembly progress along the scythe from hilt (0) to hooked blade tip (1)
		float build_coord = clamp((sp_eval.y + max(sp_eval.x, 0.0) * 0.6) / max(R * 1.15, 1.0), 0.0, 1.0);
		bool assembled = (build_coord <= manifest_reach + 0.08);

		// Per-facet blocky shatter gate during dissolve!
		float shard_alive = 1.0 - smoothstep(0.0, 1.0, dissolve_t * 1.25 + shard_fac.x * 0.35 - 0.18);
		if (assembled && shard_alive > bayer * 0.70) {
			vec3 fac = eval_crystal_facet(sp_eval, 10.5);
			// Choose prismatic glass tint per polygonal crystal facet (shifts shimmeringly as the blade swings!)
			vec4 base_tint = pick_prismatic_tint(fac.x + t * 0.75 + (in_shaft ? 0.15 : 0.0));

			// Glass-like crystalline shading: translucent luminous body + sharp white facet seams + razor cutting edge!
			float is_cutting_edge = in_blade ? smoothstep(outer_arc_r - 5.5, outer_arc_r, d_outer_arc) : 0.0;
			float is_inner_edge = in_blade ? smoothstep(inner_arc_r + 3.8, inner_arc_r, d_inner_arc) : 0.0;
			float is_facet_ridge = (fac.y < 0.15) ? 1.0 : 0.0;

			vec4 scol = base_tint;
			// Glass-like stepped specular highlight on upward-angled facets
			if (fac.z > 0.68) {
				scol = mix(scol, col_white, 0.45);
			}
			// Luminous crystalline interior glass translucency (lets dark space & stars subtly refract through!)
			scol.a = mix(0.74, 0.94, fac.z);

			// Razor-bright light-yellow -> white cutting edge along the outer scythe curve!
			if (is_cutting_edge > 0.48) {
				scol = mix(col_light_yellow, col_white, smoothstep(0.55, 0.92, is_cutting_edge));
				scol.a = 1.0;
			} else if (is_inner_edge > 0.55 || is_facet_ridge > 0.5) {
				// Crisp polygonal glass-crystal wireframe facets!
				scol = mix(scol, col_glass_edge, 0.82);
				scol.a = 0.98;
			}

			// Blinding manifestation edge flash while assembling (t < 0.18)
			if (t < 0.18 && abs(build_coord - manifest_reach) < 0.16) {
				scol = col_white;
			}
			// Extra prismatic brilliance on Combo Hit 3 finisher
			if (finisher_boost > 0.5) {
				scol.rgb = mix(scol.rgb, col_white.rgb, 0.18);
			}

			out_col = blend_over(out_col, scol);
		}
	}

	COLOR = out_col;
}
