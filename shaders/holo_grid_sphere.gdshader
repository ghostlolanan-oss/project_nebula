shader_type canvas_item;

// ============================================================================
// 3D Mesh Holographic Planet / Star / Black Hole Shader (gl_compatibility safe)
// - Dual-hemisphere 3D hollow wireframe cage (front + dimmer back through center)
// - Small rotating 3D low-poly faceted inner core sphere (WHITE for black holes)
// - Reskinned 3D faceted planet cores driven by planet_style & seed
// - Independent resolution (pixels), render_scale AA, wire thickness & core controls
// ============================================================================

group_uniforms Resolution_And_Quality;
uniform float pixels : hint_range(8.0, 1024.0) = 96.0;
uniform int render_scale : hint_range(1, 4) = 3;
uniform float grid_density_mult : hint_range(0.5, 4.0) = 1.0;
uniform float line_thinness : hint_range(0.3, 3.0) = 1.15;
uniform bool diagonal_struts = false;

group_uniforms Outer_Wireframe_Colors;
uniform vec4 line_color : source_color = vec4(0.73, 0.56, 1.00, 1.0);
uniform vec4 glow_color : source_color = vec4(0.97, 0.82, 0.33, 1.0);
uniform vec4 ring_color : source_color = vec4(0.97, 0.82, 0.33, 1.0);
uniform float back_wire_alpha : hint_range(0.0, 0.9) = 0.36;

group_uniforms Inner_3D_Core_Sphere;
uniform float core_radius_ratio : hint_range(0.12, 0.72) = 0.42;
uniform float core_spin_mult : hint_range(0.0, 4.0) = 1.80;
uniform vec4 core_color_primary : source_color = vec4(0.28, 0.79, 0.56, 1.0);
uniform vec4 core_color_secondary : source_color = vec4(0.97, 0.82, 0.33, 1.0);
// planet_style: 0=Earth/Continents, 1=Gas Bands, 2=Lava Fissures, 3=Ice Plates, 4=Rocky/Desert, 5=Star, 6=Black Hole (White Core)
uniform int planet_style : hint_range(0, 6) = 0;
uniform float seed : hint_range(0.0, 100.0) = 4.2;

group_uniforms Transform_And_Rings;
uniform float time_val = 0.0;
uniform float spin_speed = 0.05;
uniform float tilt_x = 0.5235988; // 30 deg -> exact 2:1 isometric pitch
uniform float lat_lines = 4.0;
uniform float lon_lines = 6.0;
uniform float line_width = 0.068;
uniform float sphere_radius = 0.44;

uniform bool has_ring = false;
uniform bool is_black_hole = false;
uniform float ring_inner = 0.30;
uniform float ring_outer = 0.48;
uniform float ring_tilt_z = 0.16;
uniform float alpha_mult : hint_range(0.0, 1.0) = 1.0;
uniform float hover_highlight : hint_range(0.0, 1.0) = 0.0;

const float PI_VAL = 3.14159265359;
const float TAU_VAL = 6.28318530718;

float hash31(vec3 p, float s) {
	p = fract(p * 0.1031 + vec3(s * 0.137, s * 0.293, s * 0.419));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p, float s) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i + vec3(0.0, 0.0, 0.0), s);
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0), s);
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0), s);
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0), s);
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0), s);
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0), s);
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0), s);
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0), s);
	float nx00 = mix(n000, n100, u.x);
	float nx10 = mix(n010, n110, u.x);
	float nx01 = mix(n001, n101, u.x);
	float nx11 = mix(n011, n111, u.x);
	return mix(mix(nx00, nx10, u.y), mix(nx01, nx11, u.y), u.z);
}

vec4 blend_over(vec4 dst, vec4 src) {
	float oa = src.a + dst.a * (1.0 - src.a);
	if (oa <= 0.0001) {
		return vec4(0.0);
	}
	vec3 orgb = (src.rgb * src.a + dst.rgb * dst.a * (1.0 - src.a)) / oa;
	return vec4(orgb, oa);
}

vec4 eval_hemisphere_wire(
	vec2 p,
	float r2,
	float sr,
	float sr2,
	float z_sign,
	float out_px_on_sphere,
	float eff_lat,
	float eff_lon,
	float half_w_sphere,
	float cos_t,
	float sin_t
) {
	float z_s = sqrt(max(sr2 - r2, 0.0)) * z_sign;
	vec3 n = vec3(p.x, p.y, z_s) / sr;
	float nz_safe = max(abs(n.z), 0.14);

	float y_obj = n.y * cos_t - n.z * sin_t;
	float z_obj = n.y * sin_t + n.z * cos_t;

	float lat = asin(clamp(y_obj, -1.0, 1.0));
	float lon = atan(n.x, z_obj) + time_val * spin_speed;
	float cos_lat = sqrt(max(1.0 - y_obj * y_obj, 0.0));

	float d_yobj_dx = (n.x / nz_safe) * sin_t * z_sign;
	float d_yobj_dy = cos_t + (n.y / nz_safe) * sin_t * z_sign;
	float grad_lat = clamp(length(vec2(d_yobj_dx, d_yobj_dy)) / max(cos_lat, 0.05), 1.0, 5.0);

	float lat_phase = (lat / PI_VAL + 0.5) * eff_lat;
	float lat_dist_rad = abs(fract(lat_phase + 0.5) - 0.5) * (PI_VAL / eff_lat);
	float lat_mask = step(lat_dist_rad / grad_lat, half_w_sphere);

	float d_zobj_dx = -(n.x / nz_safe) * cos_t * z_sign;
	float d_zobj_dy = sin_t - (n.y / nz_safe) * cos_t * z_sign;
	float grad_lon = clamp(length(vec2(z_obj - n.x * d_zobj_dx, -n.x * d_zobj_dy)) / max(cos_lat, 0.05), 1.0, 4.5);

	float lon_phase = (lon / TAU_VAL) * eff_lon;
	float lon_dist_rad = abs(fract(lon_phase + 0.5) - 0.5) * (TAU_VAL / eff_lon);
	float lon_mask = step((sin(lon_dist_rad) * cos_lat) / grad_lon, half_w_sphere * 0.96);

	float diag_mask = 0.0;
	if (diagonal_struts && abs(y_obj) < 0.85) {
		float diag_phase = lon_phase + lat_phase;
		float diag_dist = abs(fract(diag_phase + 0.5) - 0.5) * (PI_VAL / eff_lat) * max(cos_lat, 0.25);
		diag_mask = step(diag_dist / (grad_lat * 1.15), half_w_sphere * 0.65) * 0.60;
	}

	float r_norm = sqrt(max(r2, 0.0)) / sr;
	float rim_w = max(out_px_on_sphere * 1.05, half_w_sphere * 1.20);
	float rim = (z_sign > 0.0) ? step(1.0 - rim_w, r_norm) : 0.0;

	float grid = max(max(lat_mask, lon_mask), max(diag_mask, rim));
	if (grid <= 0.001) {
		return vec4(0.0);
	}

	float top_glow = clamp((-y_obj - 0.05) * 1.05, 0.0, 1.0);
	vec3 wire_rgb = mix(line_color.rgb, glow_color.rgb, clamp(top_glow * 0.58 + hover_highlight * 0.42, 0.0, 1.0));
	// Luminous vertex dots where latitude & longitude ribs cross
	wire_rgb = mix(wire_rgb, glow_color.rgb, lat_mask * lon_mask * 0.40);

	if (z_sign < 0.0) {
		// Back hemisphere: dimmed & subtly cooler to create true hollow 3D depth
		wire_rgb = mix(wire_rgb * 0.58, vec3(0.14, 0.10, 0.28), 0.25);
		return vec4(wire_rgb, grid * back_wire_alpha);
	} else {
		wire_rgb *= mix(0.84, 1.20, clamp(n.z * 0.72 + 0.42, 0.0, 1.0));
		return vec4(wire_rgb, grid);
	}
}

vec4 eval_rotating_3d_core(vec2 p, float r2, float cr, float cr2) {
	if (r2 > cr2 || cr <= 0.001) {
		return vec4(0.0);
	}

	float zc = sqrt(max(cr2 - r2, 0.0));
	vec3 n = vec3(p.x, p.y, zc) / cr;

	// Tilt & counter-rotate inner 3D low-poly mesh core smoothly inside the hollow cage
	float ct = cos(0.42);
	float st = sin(0.42);
	vec3 nt = vec3(n.x, n.y * ct - n.z * st, n.y * st + n.z * ct);

	float c_ang = -time_val * max(abs(spin_speed), 0.04) * core_spin_mult;
	float ca = cos(c_ang);
	float sa = sin(c_ang);
	vec3 rpos = vec3(nt.x * ca + nt.z * sa, nt.y, -nt.x * sa + nt.z * ca);

	// Quantize into crisp 3D low-poly mesh facets (6 lat x 8 lon polyhedron)
	float c_lat = asin(clamp(rpos.y, -1.0, 1.0));
	float c_lon = atan(rpos.x, rpos.z);
	float f_lat_steps = 6.0;
	float f_lon_steps = 8.0;
	float q_lat = ((floor((c_lat / PI_VAL + 0.5) * f_lat_steps) + 0.5) / f_lat_steps - 0.5) * PI_VAL;
	float q_lon = ((floor((c_lon / TAU_VAL + 0.5) * f_lon_steps) + 0.5) / f_lon_steps - 0.5) * TAU_VAL;

	vec3 fn_obj = vec3(cos(q_lat) * sin(q_lon), sin(q_lat), cos(q_lat) * cos(q_lon));
	// Transform facet normal back to view space for crisp 3D directional lighting
	vec3 fn_unspin = vec3(fn_obj.x * ca - fn_obj.z * sa, fn_obj.y, fn_obj.x * sa + fn_obj.z * ca);
	vec3 fn_view = normalize(vec3(fn_unspin.x, fn_unspin.y * ct + fn_unspin.z * st, -fn_unspin.y * st + fn_unspin.z * ct));

	vec3 light_dir = normalize(vec3(-0.48, -0.48, 0.74));
	float ndotl = clamp(dot(fn_view, light_dir), 0.0, 1.0);
	float fres = pow(1.0 - clamp(n.z, 0.0, 1.0), 2.1);

	float d_lat = abs(fract((c_lat / PI_VAL + 0.5) * f_lat_steps) - 0.5);
	float d_lon = abs(fract((c_lon / TAU_VAL + 0.5) * f_lon_steps) - 0.5);
	float edge_bevel = max(step(0.45, d_lat), step(0.45, d_lon));

	if (is_black_hole || planet_style == 6) {
		// Pure crisp WHITE rotating 3D faceted core sphere for Black Holes
		float shade = 0.80 + 0.20 * ndotl;
		vec3 bh_core = vec3(shade, shade * 0.99, min(shade * 1.04, 1.0));
		bh_core += vec3(0.24) * fres + vec3(0.10) * edge_bevel;
		return vec4(clamp(bh_core, 0.0, 1.0), 1.0);
	}

	// 3D-mesh-skinned biome/band pattern per planet/star type
	float pat = 0.5;
	if (planet_style == 1) {
		// Gas Giant / Vortex Giant: zonal 3D atmospheric bands
		float w = noise3(rpos * 2.6, seed) * 2.1;
		pat = smoothstep(0.32, 0.68, sin(rpos.y * 10.5 + w) * 0.5 + 0.5);
	} else if (planet_style == 2) {
		// Lava / Lava Veins: high-contrast glowing tectonic fissures
		float rdg = 1.0 - abs(noise3(rpos * 3.4, seed) * 2.0 - 1.0);
		pat = smoothstep(0.55, 0.85, rdg);
	} else if (planet_style == 3) {
		// Ice / Ice Wind: sharp glacial plates
		pat = smoothstep(0.38, 0.66, noise3(rpos * 3.0, seed));
	} else if (planet_style == 4) {
		// Rocky / Desert / Uranium: mottled highlands & basins
		pat = smoothstep(0.40, 0.64, noise3(rpos * 3.3, seed + 3.1));
	} else if (planet_style == 5) {
		// Star: bright luminous boiling stellar core
		pat = smoothstep(0.25, 0.78, noise3(rpos * 3.2, seed));
	} else {
		// Earth / Purple Earth: distinct continents & oceans
		pat = smoothstep(0.45, 0.60, noise3(rpos * 2.6, seed));
	}

	vec3 albedo = mix(core_color_primary.rgb, core_color_secondary.rgb, pat);
	float lit = (planet_style == 5) ? (0.82 + 0.26 * ndotl) : (0.44 + 0.68 * ndotl);
	vec3 rgb = albedo * lit + glow_color.rgb * (fres * 0.44 + edge_bevel * 0.14 + hover_highlight * 0.20);
	return vec4(clamp(rgb, 0.0, 1.0), 1.0);
}

vec4 sample_holo(
	vec2 p,
	float sr,
	float sr2,
	float cr,
	float cr2,
	float out_px_uv,
	float out_px_on_sphere,
	float eff_lat,
	float eff_lon,
	float half_w_sphere,
	float half_w_disk,
	float cos_t,
	float sin_t,
	float c_rz,
	float s_rz
) {
	float r2 = dot(p, p);
	bool in_sphere = r2 <= sr2;

	// ---- Optional 3D Tilted Ring (Gas Giants, Black Holes, Jump Gates) ----
	vec4 ring_col = vec4(0.0);
	bool ring_in_front = true;

	if (has_ring) {
		vec2 pr = vec2(p.x * c_rz - p.y * s_rz, p.x * s_rz + p.y * c_rz);
		float r_sin = is_black_hole ? max(sin_t * 0.68, 0.22) : max(sin_t * 0.72, 0.24);
		float z_hit = pr.y * cos_t / r_sin;
		vec2 disk_pos = vec2(pr.x, pr.y / r_sin);
		float disk_r = length(disk_pos);

		if (disk_r >= ring_inner && disk_r <= ring_outer) {
			float span = max(ring_outer - ring_inner, 0.001);
			float rf = (disk_r - ring_inner) / span;
			bool gap = (!is_black_hole) && (rf > 0.48 && rf < 0.62);

			if (!gap) {
				float grad_r = length(vec2(pr.x, pr.y / (r_sin * r_sin))) / max(disk_r, 0.001);
				float inner_e = step((disk_r - ring_inner) / max(grad_r, 1.0), half_w_disk * 1.35);
				float outer_e = step((ring_outer - disk_r) / max(grad_r, 1.0), half_w_disk * 1.25);

				float r_bands = is_black_hole ? 4.0 : 3.0;
				float d_band = abs(fract(rf * r_bands + 0.5) - 0.5) / r_bands * span / max(grad_r, 1.0);
				float band_m = step(d_band, half_w_disk * 0.90) * 0.82;

				float spoke_m = 0.0;
				if (is_black_hole) {
					float ang = atan(disk_pos.y, disk_pos.x);
					float spokes = 10.0;
					float twist = 1.35 * log(max(disk_r / max(ring_inner, 0.05), 0.1));
					float sp_ph = (ang / TAU_VAL) * spokes + twist - time_val * spin_speed * 2.2;
					float d_sp = abs(fract(sp_ph + 0.5) - 0.5) * (TAU_VAL / spokes);
					float ang_grad = mix(1.0 / r_sin, 1.0, abs(pr.y / max(disk_r * r_sin, 0.001)));
					spoke_m = step((d_sp * disk_r) / max(ang_grad, 1.0), half_w_disk * 0.85) * 0.72;
				}

				float vis = max(max(inner_e, outer_e), max(band_m, spoke_m));
				if (vis > 0.05) {
					vec3 r_rgb = mix(ring_color.rgb, glow_color.rgb, (1.0 - rf) * 0.38 + inner_e * 0.30 + hover_highlight * 0.30);
					r_rgb *= (z_hit >= 0.0) ? 1.12 : 0.70;
					ring_col = vec4(clamp(r_rgb, 0.0, 1.0), clamp(vis * 0.94, 0.0, 1.0));
					ring_in_front = (z_hit >= 0.0);
				}
			}
		}
	}

	// ---- Exact 3D Depth Composite (Back Ring -> Back Wire -> Rotating 3D Core -> Front Wire -> Front Ring) ----
	vec4 comp = vec4(0.0);

	if (ring_col.a > 0.01 && !ring_in_front) {
		comp = blend_over(comp, ring_col);
	}

	if (in_sphere) {
		vec4 back_w = eval_hemisphere_wire(
			p, r2, sr, sr2, -1.0, out_px_on_sphere, eff_lat, eff_lon, half_w_sphere, cos_t, sin_t
		);
		comp = blend_over(comp, back_w);

		vec4 inner_core = eval_rotating_3d_core(p, r2, cr, cr2);
		comp = blend_over(comp, inner_core);

		vec4 front_w = eval_hemisphere_wire(
			p, r2, sr, sr2, 1.0, out_px_on_sphere, eff_lat, eff_lon, half_w_sphere, cos_t, sin_t
		);
		comp = blend_over(comp, front_w);
	}

	if (ring_col.a > 0.01 && ring_in_front) {
		comp = blend_over(comp, ring_col);
	}

	return comp;
}

void fragment() {
	float out_px = max(pixels, 8.0);
	int ss = clamp(render_scale, 1, 4);
	float f_ss = float(ss);

	vec2 base_cell = floor(UV * out_px);
	vec2 p_center = (base_cell + 0.5) / out_px - vec2(0.5);

	float sr = max(sphere_radius, 0.001);
	float sr2 = sr * sr;
	float cr = sr * clamp(core_radius_ratio, 0.12, 0.72);
	float cr2 = cr * cr;

	float max_bound = has_ring ? max(ring_outer, sr) : sr;
	if (length(p_center) > max_bound + (1.5 / out_px)) {
		COLOR = vec4(0.0);
	} else {
		float out_px_uv = 1.0 / out_px;
		float out_px_on_sphere = out_px_uv / sr;

		float eff_lat = max(round(lat_lines * grid_density_mult * 0.5) * 2.0, 4.0);
		float eff_lon = max(round(lon_lines * grid_density_mult * 0.5) * 2.0, 6.0);

		float half_w_sphere = clamp(
			max(line_width * 0.48 * line_thinness, out_px_on_sphere * 0.65),
			out_px_on_sphere * 0.60,
			out_px_on_sphere * 1.90
		);
		float half_w_disk = max(out_px_uv * 0.62, out_px_uv * 0.85 * line_thinness);

		float cos_t = cos(tilt_x);
		float sin_t = sin(tilt_x);
		float c_rz = cos(ring_tilt_z);
		float s_rz = sin(ring_tilt_z);

		vec3 accum_rgb = vec3(0.0);
		float accum_a = 0.0;

		for (int sy = 0; sy < 4; sy++) {
			if (sy >= ss) break;
			for (int sx = 0; sx < 4; sx++) {
				if (sx >= ss) break;
				vec2 sub_uv = (base_cell + (vec2(float(sx), float(sy)) + 0.5) / f_ss) / out_px;
				vec2 p = sub_uv - vec2(0.5);
				vec4 s_col = sample_holo(
					p, sr, sr2, cr, cr2, out_px_uv, out_px_on_sphere,
					eff_lat, eff_lon, half_w_sphere, half_w_disk,
					cos_t, sin_t, c_rz, s_rz
				);
				accum_rgb += s_col.rgb * s_col.a;
				accum_a += s_col.a;
			}
		}

		float inv_n = 1.0 / (f_ss * f_ss);
		float avg_a = accum_a * inv_n;
		vec3 final_rgb = (accum_a > 0.0001) ? (accum_rgb / accum_a) : vec3(0.0);
		float final_a = (avg_a > 0.0001) ? clamp(pow(avg_a, 0.80) * 1.15, 0.0, 1.0) : 0.0;

		COLOR = vec4(final_rgb, final_a * alpha_mult);
	}
}
