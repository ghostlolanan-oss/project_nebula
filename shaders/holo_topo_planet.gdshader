shader_type canvas_item;

// ============================================================================
// PDA Holographic Topographic Planet Map Shader (gl_compatibility safe)
// Uses the exact planet shader seed + planet_mode to project 3D terrain
// elevation contours, crater rings, tectonic ridges, or gas bands onto a
// rotating holographic globe matching the Light Purple + Solar Yellow PDA.
//
// planet_mode:
//   0 = Earth / Purple Earth (continents + mountain spines + polar contours)
//   1 = Rocky / Moon (crater basins + rille scarps)
//   2 = Desert (wind-carved dune ridges + canyon mesas)
//   3 = Lava / Lava Veins (ridged tectonic fissures + volcanic calderas)
//   4 = Ice / Ice Wind (fractured glacial plates + cryo crevasses)
//   5 = Uranium (crystalline ridged spires + irradiated basins)
//   6 = Gas Giant / Vortex (zonal jet bands + storm eye vortex contours)
// ============================================================================

uniform float pixels : hint_range(64.0, 512.0) = 240.0;
uniform float seed : hint_range(1.0, 100.0) = 4.1;
uniform int planet_mode : hint_range(0, 6) = 0;
uniform float time_val = 0.0;
uniform float spin_speed = 0.14;
uniform float tilt_x = 0.34;
uniform bool has_ring = false;

// Unified PDA + Planet Accent Holographic Palette
uniform vec4 bg_tint : source_color = vec4(0.07, 0.05, 0.14, 0.88);
uniform vec4 grid_color : source_color = vec4(0.55, 0.42, 0.84, 0.42);
uniform vec4 topo_low : source_color = vec4(0.42, 0.32, 0.78, 1.0);
uniform vec4 topo_mid : source_color = vec4(0.73, 0.56, 1.00, 1.0);
uniform vec4 topo_high : source_color = vec4(0.97, 0.82, 0.33, 1.0);
uniform vec4 rim_color : source_color = vec4(0.86, 0.74, 1.00, 1.0);

const float PI_VAL = 3.14159265359;
const float TAU_VAL = 6.28318530718;

float hash31(vec3 p, float s) {
	p = fract(p * 0.1031 + vec3(s * 0.137, s * 0.293, s * 0.419));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

vec3 hash33(vec3 p, float s) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973) + vec3(s * 0.173, s * 0.311, s * 0.487));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float noise3d(vec3 p, float s) {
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

float fbm3(vec3 p, float s) {
	float v = 0.0;
	float a = 0.52;
	for (int i = 0; i < 4; i++) {
		v += a * noise3d(p, s + float(i) * 3.7);
		p = p * 2.03 + vec3(4.1, -2.7, 3.3);
		a *= 0.5;
	}
	return v;
}

float ridged3(vec3 p, float s) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 3; i++) {
		float n = 1.0 - abs(noise3d(p, s + float(i) * 5.3) * 2.0 - 1.0);
		v += a * n * n;
		p = p * 2.12 + vec3(-3.2, 5.1, 1.9);
		a *= 0.48;
	}
	return v;
}

// 3D spherical crater field (for Rocky / Moon / Volcanic calderas)
float crater_height(vec3 p, float scale, float s) {
	vec3 q = p * scale;
	vec3 cell = floor(q);
	float best_h = 0.0;
	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 c = cell + vec3(float(x), float(y), float(z));
				vec3 rnd = hash33(c, s + 19.0);
				if (rnd.z > 0.48) continue;
				vec3 pt = c + 0.2 + 0.6 * rnd;
				float d = length(q - pt);
				float r = 0.26 + 0.22 * hash31(c + vec3(7.0), s + 41.0);
				if (d < r * 1.32) {
					float u = d / max(r, 0.01);
					if (u < 1.0) {
						best_h -= (1.0 - u * u) * 0.42;
					} else {
						float rt = (u - 1.0) / 0.32;
						best_h += sin(rt * PI_VAL) * 0.22;
					}
				}
			}
		}
	}
	return best_h;
}

float eval_elevation(vec3 sp, float s) {
	if (planet_mode == 0) {
		// Earth / Purple Earth: continents + mountain spines + polar shelves
		vec3 w = vec3(fbm3(sp * 1.8 + vec3(2.3), s), fbm3(sp * 1.8 - vec3(4.1), s + 9.0), 0.0) * 0.45;
		float cont = fbm3((sp + w) * 2.3, s);
		float mtn = ridged3(sp * 4.4, s + 17.0) * smoothstep(0.48, 0.72, cont) * 0.38;
		float pole = smoothstep(0.76, 0.94, abs(sp.y)) * 0.22;
		return clamp(cont + mtn + pole, 0.0, 1.0);
	} else if (planet_mode == 1) {
		// Rocky / Moon: undulating highlands + recessed crater basins & rims
		float base = fbm3(sp * 2.4, s) * 0.65 + 0.22;
		float cr = crater_height(sp, 3.2, s);
		return clamp(base + cr, 0.0, 1.0);
	} else if (planet_mode == 2) {
		// Desert: wind-swept dune ridges + canyon mesas
		vec3 dp = vec3(sp.x * 2.2, sp.y * 4.8, sp.z * 2.2);
		float dunes = fbm3(dp, s) * 0.55 + ridged3(sp * 3.6, s + 11.0) * 0.38;
		return clamp(dunes, 0.0, 1.0);
	} else if (planet_mode == 3) {
		// Lava / Lava Veins: deep glowing tectonic trenches + volcanic ridges
		float rdg = ridged3(sp * 3.1, s);
		float cald = crater_height(sp, 2.6, s + 7.0) * 0.6;
		return clamp(rdg * 0.85 + cald + 0.12, 0.0, 1.0);
	} else if (planet_mode == 4) {
		// Ice / Ice Wind: sharp fractured ice shelves + cryo-crevasses
		float shelf = fbm3(sp * 2.1, s);
		float crack = ridged3(sp * 4.2, s + 21.0);
		return clamp(shelf * 0.52 + crack * 0.48, 0.0, 1.0);
	} else if (planet_mode == 5) {
		// Uranium: high-contrast crystalline ridges & basins
		float spire = ridged3(sp * 3.8, s + 5.0);
		float base = fbm3(sp * 2.8, s);
		return clamp(spire * 0.68 + base * 0.36, 0.0, 1.0);
	} else {
		// Gas Giant / Vortex: zonal jet bands + swirling vortex storm contour
		float warp = fbm3(sp * 3.0, s) * 0.38;
		float bands = sin((sp.y * 9.5 + warp * 5.2) + seed) * 0.5 + 0.5;
		float storm_d = length(sp - normalize(vec3(0.45, 0.18, 0.86)));
		float storm = exp(-storm_d * storm_d * 18.0) * 0.55;
		return clamp(bands * 0.65 + warp * 0.45 + storm, 0.0, 1.0);
	}
}

void fragment() {
	float px = max(pixels, 64.0);
	vec2 q_uv = (floor(UV * px) + 0.5) / px;
	vec2 p = q_uv - vec2(0.5);

	float sr = has_ring ? 0.36 : 0.44;
	float sr2 = sr * sr;
	float r2 = dot(p, p);
	float px_uv = 1.0 / px;

	vec4 out_col = vec4(0.0);

	// Optional outer holographic ring for Gas Giants
	vec4 ring_col = vec4(0.0);
	bool ring_front = false;
	if (has_ring) {
		float c_rz = cos(0.16);
		float s_rz = sin(0.16);
		vec2 pr = vec2(p.x * c_rz - p.y * s_rz, p.x * s_rz + p.y * c_rz);
		float r_sin = 0.34;
		float ring_r = length(vec2(pr.x, pr.y / r_sin));
		if (ring_r >= 0.40 && ring_r <= 0.49) {
			float rf = (ring_r - 0.40) / 0.09;
			bool gap = (rf > 0.48 && rf < 0.62);
			if (!gap) {
				float band = step(abs(fract(rf * 4.0) - 0.5), 0.18);
				float edge = step(rf, 0.08) + step(0.92, rf);
				float vis = clamp(max(band * 0.7, edge), 0.0, 1.0);
				if (vis > 0.05) {
					ring_col = vec4(mix(topo_mid.rgb, topo_high.rgb, 0.45), vis * 0.85);
					ring_front = pr.y >= 0.0;
				}
			}
		}
	}

	if (r2 <= sr2) {
		float z = sqrt(max(sr2 - r2, 0.0));
		vec3 n = vec3(p.x, p.y, z) / sr;
		float r_norm = sqrt(r2) / sr;

		// Tilt + slow axial spin around planet's Y axis
		float ct = cos(tilt_x);
		float st = sin(tilt_x);
		vec3 nt = vec3(n.x, n.y * ct - n.z * st, n.y * st + n.z * ct);

		float ang = time_val * spin_speed;
		float ca = cos(ang);
		float sa = sin(ang);
		vec3 sp = vec3(nt.x * ca + nt.z * sa, nt.y, -nt.x * sa + nt.z * ca);

		// 1. Seed-driven 3D topographic elevation + crisp isoline contours!
		float elev = eval_elevation(sp, seed);
		float contour_count = 7.0;
		float c_phase = elev * contour_count;
		float c_dist = abs(fract(c_phase + 0.5) - 0.5);
		float contour_line = 1.0 - smoothstep(0.06, 0.15, c_dist);
		// Emphasize major sea-level / ridge contour
		float major_line = (1.0 - smoothstep(0.02, 0.065, abs(elev - 0.52))) * 1.15;

		// 2. Sparse holographic lat/lon reticle grid (6 lat, 8 lon)
		float lat = asin(clamp(nt.y, -1.0, 1.0));
		float lon = atan(nt.x, nt.z) + ang;
		float lat_d = abs(fract((lat / PI_VAL + 0.5) * 6.0 + 0.5) - 0.5);
		float lon_d = abs(fract((lon / TAU_VAL) * 8.0 + 0.5) - 0.5) * sqrt(max(1.0 - nt.y * nt.y, 0.08));
		float grid_l = max(step(lat_d, 0.032), step(lon_d, 0.024));

		// 3. Soft holographic scanline sweep moving vertically across the globe
		float scan_y = fract(q_uv.y - time_val * 0.18);
		float scan_beam = smoothstep(0.90, 1.0, scan_y) * 0.35;
		float crt_line = mod(floor(q_uv.y * px), 2.0) * 0.08;

		// 4. Crisp 2-pixel holographic globe rim
		float rim = smoothstep(1.0 - px_uv * 4.5, 1.0 - px_uv * 1.2, r_norm);
		float fresnel = pow(1.0 - max(n.z, 0.0), 2.2) * 0.55;

		// Composite topographic terrain fill + glowing contours + reticle grid
		vec3 elev_col = (elev < 0.52)
			? mix(topo_low.rgb, topo_mid.rgb, smoothstep(0.18, 0.52, elev))
			: mix(topo_mid.rgb, topo_high.rgb, smoothstep(0.52, 0.86, elev));

		vec3 rgb = mix(bg_tint.rgb, elev_col * 0.38, smoothstep(0.28, 0.85, elev));
		rgb = mix(rgb, grid_color.rgb, grid_l * grid_color.a);
		rgb = mix(rgb, elev_col, clamp(contour_line * 0.88, 0.0, 1.0));
		rgb = mix(rgb, topo_high.rgb, clamp(major_line * 0.85, 0.0, 1.0));
		rgb += rim_color.rgb * (fresnel * 0.45 + scan_beam);
		rgb = mix(rgb, rim_color.rgb, rim * 0.92);
		rgb *= (1.0 - crt_line);

		float alpha = clamp(bg_tint.a + contour_line * 0.35 + rim * 0.5, 0.0, 1.0);
		out_col = vec4(rgb, alpha);
	}

	// Composite ring cleanly in 3D depth order
	if (ring_col.a > 0.01) {
		if (ring_front || out_col.a < 0.01) {
			out_col = vec4(mix(out_col.rgb, ring_col.rgb, ring_col.a), max(out_col.a, ring_col.a));
		} else {
			out_col = vec4(mix(ring_col.rgb, out_col.rgb, out_col.a), max(out_col.a, ring_col.a));
		}
	}

	COLOR = out_col;
}
