shader_type canvas_item;

// ============================================================================
// PDA Clean Pixel-Art 3D Topographic Planet Shader (gl_compatibility safe)
// - Single flat signature color per planet (stepped depth shading only, zero hue shift)
// - Zero glow, zero Fresnel bloom, zero lat/lon wireframe grid, zero vertex dots
// - Disjoint 3D stacked topographic islands protruding radially off a rotating
//   sphere inside a crisp 1-pixel circular boundary
// - Locked to planet_v2 axial tilt (`rotation`) and Y-axis spin (`TIME * roll_speed`)
// ============================================================================

group_uniforms Pixel_And_Relief;
uniform float pixels : hint_range(32.0, 256.0, 2.0) = 96.0;
uniform int contour_shells : hint_range(3, 10) = 6;
uniform float relief_height : hint_range(0.01, 0.14) = 0.09;
uniform float base_sphere_radius : hint_range(0.20, 0.44) = 0.385;
uniform float line_thickness : hint_range(0.5, 2.0) = 1.0;
uniform float circle_rim_alpha : hint_range(0.0, 1.0) = 0.40;
uniform float alpha_mult : hint_range(0.0, 1.0) = 1.0;

group_uniforms Planet_Sync;
uniform float seed : hint_range(1.0, 100.0) = 4.1;
// planet_mode: 0=Earth/PurpleEarth, 1=Rocky/Moon, 2=Desert, 3=Lava, 4=Ice, 5=Uranium, 6=GasGiant
uniform int planet_mode : hint_range(0, 6) = 0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.32;
uniform float roll_speed : hint_range(-0.5, 0.5) = 0.015;
uniform bool use_engine_time = true;
uniform float time_val = 0.0;
uniform bool has_ring = false;

group_uniforms Single_Planet_Color;
uniform vec4 planet_color : source_color = vec4(0.282, 0.788, 0.557, 1.0); // #48c98e

vec2 rot2(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, -s), vec2(s, c)) * v;
}

vec3 rotate_y(vec3 v, float a) {
	float s = sin(a);
	float c = cos(a);
	return vec3(v.x * c + v.z * s, v.y, -v.x * s + v.z * c);
}

vec3 to_planet_space(vec3 n, float tilt_ang, float spin_ang) {
	vec3 tilted = vec3(rot2(n.xy, tilt_ang), n.z);
	return rotate_y(tilted, spin_ang);
}

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

float noise3d(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float n000 = hash13(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash13(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash13(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash13(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash13(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash13(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash13(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash13(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, u.x);
	float nx10 = mix(n010, n110, u.x);
	float nx01 = mix(n001, n101, u.x);
	float nx11 = mix(n011, n111, u.x);
	return mix(mix(nx00, nx10, u.y), mix(nx01, nx11, u.y), u.z);
}

float smooth_fbm3(vec3 p) {
	float n1 = noise3d(p);
	vec3 p2 = vec3(
		(0.80 * p.x + 0.48 * p.y + 0.36 * p.z) * 1.92 + 3.1,
		(-0.60 * p.x + 0.64 * p.y + 0.48 * p.z) * 1.92 - 2.3,
		(-0.60 * p.y + 0.80 * p.z) * 1.92 + 1.7
	);
	float n2 = noise3d(p2);
	return n1 * 0.72 + n2 * 0.28;
}

// High-threshold sculptural elevation produces cleanly separated, disjoint floating islands
float eval_disjoint_elev(vec3 sp, float s) {
	vec3 s_off = vec3(s * 3.7, s * 6.1, s * 2.9);
	if (planet_mode == 0) {
		// Earth / Purple Earth: distinct continent islands & peaks
		float c = smooth_fbm3(sp * 1.65 + s_off);
		float m = noise3d(sp * 2.45 + vec3(-s_off.x * 0.6, s_off.y * 0.6, s_off.z * 0.6));
		float cont = smoothstep(0.50, 0.79, c);
		float peak = pow(clamp(m, 0.0, 1.0), 2.0) * smoothstep(0.50, 0.75, c) * 0.62;
		return clamp(cont * 0.62 + peak, 0.0, 1.0);
	} else if (planet_mode == 1) {
		// Rocky / Moon: isolated crater domes & highlands
		float b = smooth_fbm3(sp * 1.60 + s_off);
		float c2 = noise3d(sp * 2.30 + vec3(s_off.x * 0.5, -s_off.y * 0.5, s_off.z * 0.5));
		float d_rim = (c2 - 0.66) / 0.13;
		float rim = exp(-d_rim * d_rim) * 0.66;
		return clamp(smoothstep(0.52, 0.78, b) * 0.46 + rim * smoothstep(0.42, 0.64, b), 0.0, 1.0);
	} else if (planet_mode == 2) {
		// Desert: isolated dune ridge clusters & stepped mesas
		vec3 dp = vec3(sp.x * 1.55, sp.y * 2.50, sp.z * 1.55) + s_off;
		float d = smooth_fbm3(dp);
		float mesa = smoothstep(0.54, 0.80, noise3d(sp * 2.15 - s_off * 0.4)) * 0.56;
		return clamp(smoothstep(0.50, 0.78, d) * 0.50 + mesa, 0.0, 1.0);
	} else if (planet_mode == 3) {
		// Lava / Lava Veins: disjoint volcanic ridges & calderas
		float b = smooth_fbm3(sp * 1.55 + s_off);
		float r = 1.0 - abs(noise3d(sp * 2.05 + vec3(-s_off.x * 0.4, s_off.y * 0.4, -s_off.z * 0.4)) * 2.0 - 1.0);
		float spine = pow(clamp(r, 0.0, 1.0), 3.0) * smoothstep(0.46, 0.70, b) * 0.82;
		return clamp(smoothstep(0.54, 0.80, b) * 0.44 + spine, 0.0, 1.0);
	} else if (planet_mode == 4) {
		// Ice / Ice Wind: disjoint floating glacial plateaus & cryo peaks
		float b = smooth_fbm3(sp * 1.60 + s_off);
		float p = noise3d(sp * 2.35 + vec3(s_off.x * 0.3, -s_off.y * 0.7, s_off.z * 0.5));
		return clamp(smoothstep(0.50, 0.77, b) * 0.56 + pow(clamp(p, 0.0, 1.0), 2.2) * smoothstep(0.48, 0.74, b) * 0.58, 0.0, 1.0);
	} else if (planet_mode == 5) {
		// Uranium: isolated crystalline spire clusters
		float b = smooth_fbm3(sp * 1.65 + s_off);
		float r = 1.0 - abs(noise3d(sp * 2.35 + s_off * 0.5) * 2.0 - 1.0);
		return clamp(smoothstep(0.52, 0.78, b) * 0.46 + pow(clamp(r, 0.0, 1.0), 2.6) * smoothstep(0.45, 0.70, b) * 0.72, 0.0, 1.0);
	} else {
		// Gas Giant / Vortex: disjoint zonal storm ovals & swirling vortex eye
		float w = smooth_fbm3(sp * 1.70 + s_off);
		float bands = smoothstep(0.58, 0.94, sin(sp.y * 7.2 + w * 4.2 + s) * 0.5 + 0.5) * smoothstep(0.44, 0.72, w);
		vec3 storm_d = sp - normalize(vec3(0.35, 0.14, 0.92));
		float storm = exp(-dot(storm_d, storm_d) * 11.0) * 0.92;
		return clamp(bands * 0.66 + storm, 0.0, 1.0);
	}
}

void fragment() {
	float out_px = max(pixels, 32.0);
	vec2 base_cell = floor(UV * out_px);
	vec2 p = (base_cell + 0.5) / out_px - vec2(0.5);
	float px_uv = 1.0 / out_px;

	float br = has_ring ? min(base_sphere_radius, 0.295) : base_sphere_radius;
	float rh = has_ring ? min(relief_height, 0.056) : relief_height;
	float r2 = dot(p, p);

	float max_r = has_ring ? 0.495 : (br + rh + px_uv * 2.0);
	if (r2 > max_r * max_r) {
		COLOR = vec4(0.0);
	} else {
		float spin_ang = (use_engine_time ? TIME : time_val) * roll_speed;
		vec3 col = planet_color.rgb;
		vec4 out_col = vec4(0.0);

		// Optional crisp 1px hard-edged planetary ring (Gas Giants)
		bool ring_front_hit = false;
		if (has_ring) {
			vec2 pr = rot2(p, 0.16);
			float r_sin = 0.34;
			float ring_r = length(vec2(pr.x, pr.y / r_sin));
			float r_in = br + 0.062;
			float r_out = 0.48;
			if (ring_r >= r_in && ring_r <= r_out) {
				float span = max(r_out - r_in, 0.001);
				float rf = (ring_r - r_in) / span;
				bool gap = (rf > 0.46 && rf < 0.64);
				if (!gap) {
					float grad_r = length(vec2(pr.x, pr.y / (r_sin * r_sin))) / max(ring_r, 0.001);
					float hw = px_uv * 0.62 * line_thickness;
					bool e_in = ((ring_r - r_in) / max(grad_r, 1.0)) <= hw * 1.15;
					bool e_out = ((r_out - ring_r) / max(grad_r, 1.0)) <= hw * 1.10;
					bool mid_r = (abs(rf - 0.25) * span / max(grad_r, 1.0)) <= hw * 0.85;
					if (e_in || e_out || mid_r) {
						if (pr.y < 0.0) {
							out_col = vec4(col * 0.55, 0.85);
						} else {
							ring_front_hit = true;
						}
					}
				}
			}
		}

		// Clean 1-pixel circular boundary ring (zero grid, zero dots, zero glow)
		if (circle_rim_alpha > 0.005) {
			float r_dist = abs(sqrt(max(r2, 0.0)) - br);
			if (r_dist <= px_uv * 0.54) {
				out_col = vec4(col * 0.55, circle_rim_alpha);
			}
		}

		// Stacked 3D radial contour shells (from lowest slice up to highest peak)
		int n_sh = clamp(contour_shells, 3, 10);
		float inv_sh = 1.0 / float(max(n_sh - 1, 1));

		for (int k = 0; k < 10; k++) {
			if (k >= n_sh) {
				break;
			}
			float frac = float(k) * inv_sh;
			float target_elev = 0.26 + frac * 0.62;
			float rk = br + frac * rh;
			float rk2 = rk * rk;
			if (r2 > rk2) {
				continue;
			}

			float zk = sqrt(max(rk2 - r2, 0.0));
			vec3 nk = vec3(p.x, p.y, zk) / rk;
			// Crisp horizon cutoff prevents grazing 1px edge speckles
			if (nk.z < 0.30) {
				continue;
			}

			vec3 sp = to_planet_space(nk, rotation, spin_ang);
			float e_val = eval_disjoint_elev(sp, seed);
			float diff = abs(e_val - target_elev);
			if (diff > 0.14) {
				continue;
			}

			// Exact 1-pixel screen-space tangent finite difference
			float dp = px_uv / rk;
			float inv_z = 1.0 / max(nk.z, 0.24);
			vec3 nx_p = normalize(nk + vec3(dp, 0.0, -nk.x * inv_z * dp));
			vec3 ny_p = normalize(nk + vec3(0.0, dp, -nk.y * inv_z * dp));
			float ex = eval_disjoint_elev(to_planet_space(nx_p, rotation, spin_ang), seed);
			float ey = eval_disjoint_elev(to_planet_space(ny_p, rotation, spin_ang), seed);
			float fw_e = max(length(vec2(ex - e_val, ey - e_val)), 0.008);

			bool is_major = ((k % 2) == 0) || (k == n_sh - 1);
			float band_px = (is_major ? 0.64 : 0.48) * line_thickness;

			if ((diff / fw_e) <= band_px) {
				// Pure single-color stepped depth shading (no hue shift, no glow halo)
				float shade = 0.56 + 0.44 * frac;
				if (is_major) {
					shade = min(shade + 0.12, 1.0);
				}
				if (nk.z <= 0.52) {
					shade *= 0.80;
				}
				out_col = vec4(col * shade, 1.0);
			}
		}

		// Front planetary ring overwrites cleanly in 3D depth order
		if (ring_front_hit) {
			out_col = vec4(col, 1.0);
		}

		COLOR = vec4(out_col.rgb, out_col.a * alpha_mult);
	}
}
