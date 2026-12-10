shader_type canvas_item;

uniform float pixels : hint_range(8.0, 128.0) = 32.0;
uniform vec4 line_color : source_color = vec4(0.95, 0.40, 0.18, 1.0);
uniform vec4 glow_color : source_color = vec4(1.0, 0.84, 0.36, 1.0);
uniform vec4 core_color : source_color = vec4(0.06, 0.04, 0.05, 0.90);
uniform vec4 ring_color : source_color = vec4(1.0, 0.68, 0.28, 1.0);

uniform float time_val = 0.0;
uniform float spin_speed = 0.55;
uniform float tilt_x = 0.5235988; // 30 deg -> exact 2:1 isometric pitch
uniform float lat_lines = 5.0;
uniform float lon_lines = 8.0;
uniform float line_width = 0.11;
uniform float sphere_radius = 0.42;

uniform bool has_ring = false;
uniform bool is_black_hole = false;
uniform float ring_inner = 0.30;
uniform float ring_outer = 0.47;
uniform float ring_tilt_z = 0.18;
uniform float alpha_mult : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 q_uv = (floor(UV * pixels) + 0.5) / pixels;
	vec2 p = q_uv - vec2(0.5);

	float r2 = dot(p, p);
	float sr = sphere_radius;
	float sr2 = sr * sr;
	bool in_sphere = r2 <= sr2;

	// ---- Sphere surface shading ----
	vec4 sphere_col = vec4(0.0);
	if (in_sphere) {
		float z_surf = sqrt(max(sr2 - r2, 0.0));
		vec3 n = vec3(p.x, p.y, z_surf) / max(sr, 0.001);

		float cos_t = cos(tilt_x);
		float sin_t = sin(tilt_x);
		// Tilt north pole (0, -1, 0) toward viewer for isometric top-down perspective
		float y_obj = n.y * cos_t - n.z * sin_t;
		float z_obj = n.y * sin_t + n.z * cos_t;

		float r_norm = sqrt(r2) / max(sr, 0.001);
		float rim_thickness = max(1.25 / pixels / max(sr, 0.001), 0.10);
		float rim = step(1.0 - rim_thickness, r_norm);

		if (is_black_hole) {
			// Pitch-black event horizon with glowing photon ring rim
			vec3 bh_rgb = mix(core_color.rgb, glow_color.rgb, rim);
			float inner_glow = smoothstep(0.68, 0.96, r_norm) * (1.0 - rim);
			bh_rgb = mix(bh_rgb, line_color.rgb, inner_glow * 0.65);
			sphere_col = vec4(bh_rgb, max(core_color.a, rim));
		} else {
			float lat = asin(clamp(y_obj, -1.0, 1.0)); // -PI/2 (top) .. +PI/2 (bottom)
			float lon = atan(n.x, z_obj) + time_val * spin_speed;

			float lat_dist = abs(fract((lat / 3.14159265 + 0.5) * lat_lines + 0.5) - 0.5);
			float lon_dist = abs(fract((lon / 6.28318530) * lon_lines + 0.5) - 0.5);

			// Keep meridian width tidy toward the poles
			float cos_lat = max(cos(lat), 0.22);
			float lat_mask = step(lat_dist, line_width);
			float lon_mask = step(lon_dist * cos_lat, line_width * 0.72);
			float grid = max(max(lat_mask, lon_mask), rim);

			// Top-pole luminous gradient (matches glowing dome cap in reference)
			float top_glow = clamp((-y_obj - 0.15) * 1.25, 0.0, 1.0);
			vec3 wire_rgb = mix(line_color.rgb, glow_color.rgb, top_glow);
			// Subtle depth dimming near lower rim
			wire_rgb *= mix(0.75, 1.15, clamp(n.z * 0.7 + 0.45, 0.0, 1.0));

			vec3 final_rgb = mix(core_color.rgb, wire_rgb, grid);
			float final_a = mix(core_color.a, 1.0, grid);
			sphere_col = vec4(final_rgb, final_a);
		}
	}

	// ---- Optional Isometric Ring / Accretion Disk ----
	vec4 ring_col = vec4(0.0);
	bool ring_in_front = true;

	if (has_ring) {
		float c_rz = cos(ring_tilt_z);
		float s_rz = sin(ring_tilt_z);
		vec2 pr = vec2(p.x * c_rz - p.y * s_rz, p.x * s_rz + p.y * c_rz);

		float sin_t = max(sin(tilt_x), 0.18);
		float cos_t = cos(tilt_x);
		float z_hit = pr.y * cos_t / sin_t;
		float ring_r = length(vec2(pr.x, pr.y / sin_t));

		if (ring_r >= ring_inner && ring_r <= ring_outer) {
			float rf = (ring_r - ring_inner) / max(ring_outer - ring_inner, 0.001);
			float ang = atan(pr.y / sin_t, pr.x) + time_val * spin_speed * (is_black_hole ? 1.8 : 0.75);

			// Crisp concentric wireframe ring bands + subtle orbiting tick dashes
			float bands = is_black_hole ? 3.0 : 2.0;
			float band_dist = abs(fract(rf * bands + 0.5) - 0.5);
			float edge_band = step(rf, 0.14) + step(0.86, rf);
			float band_mask = max(step(band_dist, 0.16), min(edge_band, 1.0));

			float dash = step(0.32, fract(ang * (is_black_hole ? 2.5 : 3.5)));
			float ring_vis = max(band_mask * 0.85, dash * (1.0 - abs(rf - 0.5) * 1.4) * 0.55);

			if (ring_vis > 0.15) {
				vec3 r_rgb = is_black_hole
					? mix(glow_color.rgb, ring_color.rgb, rf)
					: mix(ring_color.rgb, glow_color.rgb, 1.0 - rf * 0.65);
				// Slight front-half brightness boost for isometric readability
				r_rgb *= (z_hit >= 0.0) ? 1.12 : 0.78;
				ring_col = vec4(r_rgb, clamp(ring_vis, 0.0, 1.0));
				ring_in_front = (!in_sphere) || (z_hit >= 0.0);
			}
		}
	}

	// ---- 3D Depth Composite (ring behind sphere vs ring in front of sphere) ----
	vec4 out_col = sphere_col;
	if (ring_col.a > 0.01) {
		if (ring_in_front) {
			out_col = vec4(
				mix(sphere_col.rgb, ring_col.rgb, ring_col.a),
				max(sphere_col.a, ring_col.a)
			);
		} else if (!in_sphere) {
			out_col = ring_col;
		}
	}

	out_col.a *= alpha_mult;
	COLOR = out_col;
}