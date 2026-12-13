shader_type canvas_item;



uniform float pixels : hint_range(8.0, 512.0) = 64.0;

uniform int render_scale : hint_range(1, 4) = 3; // Internal supersampling factor (renders higher-res and scales down)

uniform float grid_density_mult : hint_range(0.5, 4.0) = 1.6; // Increases grid line count cleanly without seams

uniform float line_thinness : hint_range(0.25, 2.0) = 0.55; // Thinner wireframe strokes (< 1.0 = thinner)



uniform vec4 line_color : source_color = vec4(0.95, 0.40, 0.18, 1.0);

uniform vec4 glow_color : source_color = vec4(1.0, 0.84, 0.36, 1.0);

uniform vec4 core_color : source_color = vec4(0.06, 0.04, 0.05, 0.0);

uniform vec4 ring_color : source_color = vec4(1.0, 0.68, 0.28, 1.0);



uniform float time_val = 0.0;

uniform float spin_speed = 0.12;

uniform float tilt_x = 0.5235988; // 30 deg -> exact 2:1 isometric pitch

uniform float lat_lines = 8.0;

uniform float lon_lines = 12.0;

uniform float line_width = 0.048;

uniform float sphere_radius = 0.42;



uniform bool has_ring = false;

uniform bool is_black_hole = false;

uniform float ring_inner = 0.29;

uniform float ring_outer = 0.48;

uniform float ring_tilt_z = 0.18;

uniform float alpha_mult : hint_range(0.0, 1.0) = 1.0;



const float PI_VAL = 3.14159265359;

const float TAU_VAL = 6.28318530718;



vec4 sample_holo(

	vec2 p,

	float sr,

	float sr2,

	float hi_px_uv,

	float hi_px_on_sphere,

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



	// ---- 1. Sphere Surface Shading ----

	vec4 sphere_col = vec4(0.0);

	if (in_sphere) {

		float z_surf = sqrt(max(sr2 - r2, 0.0));

		vec3 n = vec3(p.x, p.y, z_surf) / sr;

		float nz_safe = max(n.z, 0.08);



		// Tilt north pole (0, -1, 0) toward viewer for isometric top-down perspective

		float y_obj = n.y * cos_t - n.z * sin_t;

		float z_obj = n.y * sin_t + n.z * cos_t;



		float r_norm = sqrt(r2) / sr;

		float rim_w = max(hi_px_on_sphere * 0.95, half_w_sphere * 1.15);

		float rim = step(1.0 - rim_w, r_norm);



		if (is_black_hole) {

			// Pitch-black event horizon with thin bright photon ring

			float inner_halo = smoothstep(0.80, 0.98, r_norm) * (1.0 - rim);

			vec3 bh_rgb = mix(core_color.rgb, line_color.rgb, inner_halo * 0.72);

			bh_rgb = mix(bh_rgb, glow_color.rgb, rim);

			sphere_col = vec4(bh_rgb, max(core_color.a, rim));

		} else {

			float lat = asin(clamp(y_obj, -1.0, 1.0)); // -PI/2 (north pole) .. +PI/2 (south pole)

			float lon = atan(n.x, z_obj) + time_val * spin_speed;

			float cos_lat = sqrt(max(1.0 - y_obj * y_obj, 0.0));



			// Exact analytical screen-space gradient of latitude so top & side latitude rings never break

			float d_yobj_dx = (n.x / nz_safe) * sin_t;

			float d_yobj_dy = cos_t + (n.y / nz_safe) * sin_t;

			float grad_lat = clamp(

				length(vec2(d_yobj_dx, d_yobj_dy)) / max(cos_lat, 0.03),

				1.0,

				6.0

			);



			float lat_phase = (lat / PI_VAL + 0.5) * eff_lat;

			float lat_dist_rad = abs(fract(lat_phase + 0.5) - 0.5) * (PI_VAL / eff_lat);

			float screen_dist_lat = lat_dist_rad / grad_lat;

			float lat_mask = step(screen_dist_lat, half_w_sphere);



			// Exact analytical screen-space distance to meridians: all longitudes connect cleanly at the top pole

			float d_zobj_dx = -(n.x / nz_safe) * cos_t;

			float d_zobj_dy = sin_t - (n.y / nz_safe) * cos_t;

			float grad_lon = clamp(

				length(vec2(z_obj - n.x * d_zobj_dx, -n.x * d_zobj_dy)) / max(cos_lat, 0.03),

				1.0,

				5.0

			);



			float lon_phase = (lon / TAU_VAL) * eff_lon;

			float lon_dist_rad = abs(fract(lon_phase + 0.5) - 0.5) * (TAU_VAL / eff_lon);

			float d_lon_3d = sin(lon_dist_rad) * cos_lat;

			float screen_dist_lon = d_lon_3d / grad_lon;

			float lon_mask = step(screen_dist_lon, half_w_sphere * 0.92);



			float grid = max(max(lat_mask, lon_mask), rim);



			// Top-pole luminous gradient + subtle front-facing depth modulation

			float top_glow = clamp((-y_obj - 0.08) * 1.12, 0.0, 1.0);

			vec3 wire_rgb = mix(line_color.rgb, glow_color.rgb, top_glow);

			float cross_boost = lat_mask * lon_mask * 0.22;

			wire_rgb = mix(wire_rgb, glow_color.rgb, cross_boost);

			wire_rgb *= mix(0.76, 1.15, clamp(n.z * 0.72 + 0.42, 0.0, 1.0));



			// Transparent interior (core_color.a == 0.0 for planets/stars) so objects behind show through

			vec3 final_rgb = mix(core_color.rgb, wire_rgb, grid);

			float final_a = mix(core_color.a, 1.0, grid);

			sphere_col = vec4(final_rgb, final_a);

		}

	}



	// ---- 2. Optional Isometric Ring (Holographic Grid Accretion Disk vs Planetary Rings) ----

	vec4 ring_col = vec4(0.0);

	bool ring_in_front = true;



	if (has_ring) {

		vec2 pr = vec2(p.x * c_rz - p.y * s_rz, p.x * s_rz + p.y * c_rz);



		if (is_black_hole) {

			// --- HOLOGRAPHIC GRID ACCRETION DISK: warped spiral-polar wireframe + Doppler beaming + lensed grid arches ---

			float disk_sin = max(sin_t * 0.68, 0.18);

			float z_hit = pr.y * cos_t / disk_sin;

			vec2 disk_pos = vec2(pr.x, pr.y / disk_sin);

			float disk_r = length(disk_pos);



			// 2a. Main equatorial holographic spiral-grid disk

			if (disk_r >= ring_inner && disk_r <= ring_outer) {

				float span = max(ring_outer - ring_inner, 0.001);

				float rf = (disk_r - ring_inner) / span;

				float ang = atan(disk_pos.y, disk_pos.x);



				// Screen-space gradient of disk_r so concentric holo rings keep uniform thinness all around the ellipse

				float grad_r = length(vec2(pr.x, pr.y / (disk_sin * disk_sin))) / max(disk_r, 0.001);



				// Non-linear radial spacing (denser near inner photon edge, wider outward)

				float radial_rings = 6.0;

				float r_warp = pow(clamp(rf, 0.0, 1.0), 0.82) * radial_rings;

				float d_ring_rf = abs(fract(r_warp + 0.5) - 0.5) / radial_rings;

				float screen_dist_ring = (d_ring_rf * span) / max(grad_r, 1.0);

				float conc_mask = step(screen_dist_ring, half_w_disk);



				// Crisp inner photon ring & outer boundary ring

				float inner_edge = step((disk_r - ring_inner) / max(grad_r, 1.0), half_w_disk * 1.35);

				float outer_edge = step((ring_outer - disk_r) / max(grad_r, 1.0), half_w_disk * 1.05);



				// Spiraling radial grid spokes (warped inward by gravity well, rotating calmly)

				float spokes = 18.0;

				float twist = 1.65 * log(max(disk_r / max(ring_inner, 0.05), 0.1));

				float spoke_phase = (ang / TAU_VAL) * spokes + twist - time_val * spin_speed * 2.1;

				float d_spoke_rad = abs(fract(spoke_phase + 0.5) - 0.5) * (TAU_VAL / spokes);

				// Account for ellipse foreshortening along X vs Y

				float ang_grad = mix(1.0 / disk_sin, 1.0, abs(pr.y / max(disk_r * disk_sin, 0.001)));

				float screen_dist_spoke = (d_spoke_rad * disk_r) / max(ang_grad, 1.0);

				float spoke_mask = step(screen_dist_spoke, half_w_disk * 0.90);



				float disk_grid = max(max(conc_mask, spoke_mask * (1.0 - smoothstep(0.84, 1.0, rf))), max(inner_edge, outer_edge));

				// Very faint holographic field tint inside inner disk so the grid reads as a unified plane

				float holo_field = (1.0 - rf) * 0.14;



				if (disk_grid > 0.05 || holo_field > 0.02) {

					// Relativistic Doppler beaming: approaching (left) side glows brighter white-gold

					float doppler = clamp(0.5 - pr.x / max(ring_outer, 0.001) * 0.55, 0.0, 1.0);

					float node_boost = conc_mask * spoke_mask * 0.28;

					vec3 hot_col = mix(ring_color.rgb, glow_color.rgb, clamp((1.0 - rf) * 0.65 + doppler * 0.40 + node_boost + inner_edge * 0.45, 0.0, 1.0));

					hot_col *= mix(0.72, 1.24, doppler);

					hot_col *= (z_hit >= 0.0) ? 1.12 : 0.78;

					float disk_a = max(disk_grid * (0.78 + 0.22 * (1.0 - rf)), holo_field);

					ring_col = vec4(hot_col, clamp(disk_a, 0.0, 1.0));

					ring_in_front = (!in_sphere) || (z_hit >= 0.0);

				}

			}



			// 2b. Gravitationally lensed holographic wireframe arch over top & bottom of the event horizon

			if (!in_sphere) {

				float r_circ = length(pr);

				float arch_inner = sr * 1.04;

				float arch_outer = sr * 1.38;

				if (r_circ >= arch_inner && r_circ <= arch_outer) {

					float arch_span = max(arch_outer - arch_inner, 0.001);

					float af = (r_circ - arch_inner) / arch_span;

					float polar = clamp(abs(pr.y) / max(r_circ, 0.001), 0.0, 1.0);

					float polar_mask = smoothstep(0.32, 0.54, polar);



					// 2 thin concentric lensed wireframe arcs + subtle polar meridian ticks

					float d_arc1 = abs(r_circ - mix(arch_inner, arch_outer, 0.28));

					float d_arc2 = abs(r_circ - mix(arch_inner, arch_outer, 0.78));

					float arc_lines = max(step(d_arc1, half_w_disk * 1.05), step(d_arc2, half_w_disk * 0.90));



					float lensed_ang = atan(pr.y, pr.x);

					float lensed_spokes = 16.0;

					float d_lsp = abs(fract((lensed_ang / TAU_VAL) * lensed_spokes + 0.5) - 0.5) * (TAU_VAL / lensed_spokes) * r_circ;

					float lsp_mask = step(d_lsp, half_w_disk * 0.85) * step(af, 0.80);



					float lensed_grid = max(arc_lines, lsp_mask * 0.75) * polar_mask;

					if (lensed_grid > ring_col.a) {

						vec3 l_rgb = mix(glow_color.rgb, line_color.rgb, af * 0.80);

						ring_col = vec4(l_rgb, clamp(lensed_grid * 0.92, 0.0, 1.0));

						ring_in_front = false;

					}

				}

			}

		} else {

			// --- GAS GIANT / PLANETARY RINGS: crisp geometric concentric rings with Cassini division ---

			float ring_sin = max(sin_t, 0.20);

			float z_hit = pr.y * cos_t / ring_sin;

			float ring_r = length(vec2(pr.x, pr.y / ring_sin));



			if (ring_r >= ring_inner && ring_r <= ring_outer) {

				float span = max(ring_outer - ring_inner, 0.001);

				float rf = (ring_r - ring_inner) / span;



				// Distinct dark Cassini division between inner B-ring and outer A-ring

				bool in_cassini_gap = (rf > 0.54 && rf < 0.66);

				if (!in_cassini_gap) {

					float grad_r = length(vec2(pr.x, pr.y / (ring_sin * ring_sin))) / max(ring_r, 0.001);

					float inner_edge = step((ring_r - ring_inner) / max(grad_r, 1.0), half_w_disk * 1.30);

					float outer_edge = step((ring_outer - ring_r) / max(grad_r, 1.0), half_w_disk * 1.20);



					float ringlet_count = 7.0;

					float d_rlet = (abs(fract(rf * ringlet_count) - 0.5) / ringlet_count) * span / max(grad_r, 1.0);

					float mid_ringlets = step(d_rlet, half_w_disk * 0.95) * 0.78;

					float ring_vis = max(max(inner_edge, outer_edge), mid_ringlets);



					if (ring_vis > 0.10) {

						vec3 r_rgb = mix(ring_color.rgb, glow_color.rgb, (rf < 0.54 ? 0.35 : 0.12) + inner_edge * 0.35);

						r_rgb *= (z_hit >= 0.0) ? 1.08 : 0.65;

						ring_col = vec4(r_rgb, clamp(ring_vis * 0.92, 0.0, 1.0));

						ring_in_front = (!in_sphere) || (z_hit >= 0.0);

					}

				}

			}

		}

	}



	// ---- 3. 3D Depth Composite (transparent planet interior reveals back ring) ----

	vec4 out_col = sphere_col;

	if (ring_col.a > 0.01) {

		if (ring_in_front) {

			out_col = vec4(

				mix(sphere_col.rgb, ring_col.rgb, ring_col.a),

				max(sphere_col.a, ring_col.a)

			);

		} else {

			vec3 behind_rgb = mix(ring_col.rgb, sphere_col.rgb, sphere_col.a);

			float behind_a = max(sphere_col.a, ring_col.a);

			out_col = vec4(behind_rgb, behind_a);

		}

	}



	return out_col;

}



void fragment() {

	float out_px = max(pixels, 8.0);

	int ss = clamp(render_scale, 1, 4);

	float f_ss = float(ss);



	vec2 base_cell = floor(UV * out_px);

	vec2 p_center = (base_cell + 0.5) / out_px - vec2(0.5);



	float sr = max(sphere_radius, 0.001);

	float sr2 = sr * sr;



	// Fast bounding-circle early-out to keep Intel iGPU overhead minimal

	float max_bound = has_ring ? max(ring_outer, sr * (is_black_hole ? 1.42 : 1.0)) : sr;

	if (length(p_center) > max_bound + (1.25 / out_px)) {

		COLOR = vec4(0.0);

	} else {

		float hi_res = out_px * f_ss;

		float hi_px_uv = 1.0 / hi_res;

		float hi_px_on_sphere = hi_px_uv / sr;



		// Even integer grid counts guarantee symmetric equator & zero seam at longitude wrap

		float eff_lat = max(round(lat_lines * grid_density_mult * 0.5) * 2.0, 6.0);

		float eff_lon = max(round(lon_lines * grid_density_mult * 0.5) * 2.0, 8.0);



		// Razor-thin ~1 high-res pixel strokes that scale down cleanly without dropping pixels

		float half_w_sphere = clamp(

			line_width * 0.36 * line_thinness,

			hi_px_on_sphere * 0.52,

			hi_px_on_sphere * 1.05

		);

		float half_w_disk = max(hi_px_uv * 0.56, hi_px_uv * 0.90 * line_thinness);



		float cos_t = cos(tilt_x);

		float sin_t = sin(tilt_x);

		float c_rz = cos(ring_tilt_z);

		float s_rz = sin(ring_tilt_z);



		// Render at (render_scale x render_scale) higher resolution and downscale with premultiplied alpha

		vec3 accum_rgb = vec3(0.0);

		float accum_a = 0.0;



		for (int sy = 0; sy < 4; sy++) {

			if (sy >= ss) {

				break;

			}

			for (int sx = 0; sx < 4; sx++) {

				if (sx >= ss) {

					break;

				}

				vec2 sub_uv = (base_cell + (vec2(float(sx), float(sy)) + 0.5) / f_ss) / out_px;

				vec2 p = sub_uv - vec2(0.5);

				vec4 s_col = sample_holo(

					p, sr, sr2, hi_px_uv, hi_px_on_sphere,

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

		// Slight holographic luminance lift keeps sub-pixel-thin lines crisp and readable

		float final_a = (avg_a > 0.0001) ? clamp(pow(avg_a, 0.85) * 1.12, 0.0, 1.0) : 0.0;



		COLOR = vec4(final_rgb, final_a * alpha_mult);

	}

}
