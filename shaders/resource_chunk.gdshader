shader_type canvas_item;

// ============================================================================
// Pixel-Art 3D Volumetric Rotating 7-Resource Chunk Shader (gl_compatibility)
// Analytic 3D ray-polyhedron / ray-sphere + Torus raymarch in volumetric space
//   0 = Silica  (Si) : 3D Triangular Pyramid (Tetrahedron), light-blue glass + rolling sheen
//   1 = Ferrum  (Fe) : 3D Cube, punchy shiny silver-gray metallic
//   2 = Oxa     (O)  : 3D Glossy Torus, purple-to-blue contrast gradient (no specks)
//   3 = Ndymium (Nd) : 3D Double Pyramid (Rhombus), gray + rolling blue glass sheen
//   4 = Hydro   (H)  : 3D Matte Sphere, punchy blue-green
//   5 = Nevun   (Ne) : 3D 8-Sided Crystal Shard, purple-green-yellow + rolling sheen
//   6 = Aurum   (Au) : 3D Regular Dodecahedron, punchy gleaming gold
// ============================================================================

group_uniforms Resource_Style;
uniform int shape_type : hint_range(0, 6) = 1;
uniform float art_pixel_world : hint_range(0.5, 8.0, 0.5) = 1.0;
uniform float light_elevation : hint_range(0.15, 1.5) = 0.68;
uniform float spin_speed : hint_range(0.0, 3.0, 0.05) = 1.0;
uniform float sheen_speed : hint_range(0.0, 4.0, 0.05) = 1.45;

group_uniforms Tether_Target_Highlight;
uniform bool is_targeted = false;
uniform vec4 target_highlight_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

// Driven per-chunk by resource_chunk.gd
uniform float seed = 1.0;
uniform float chunk_radius = 30.0;
uniform float light_angle = -0.785398;

varying vec2 v_local_pos;
varying vec2 v_light_dir_local;
varying vec4 v_modulate;

mat3 rot_xyz(float ax, float ay, float az) {
	float cx = cos(ax); float sx = sin(ax);
	float cy = cos(ay); float sy = sin(ay);
	float cz = cos(az); float sz = sin(az);
	mat3 rx = mat3(
		vec3(1.0, 0.0, 0.0),
		vec3(0.0, cx, sx),
		vec3(0.0, -sx, cx)
	);
	mat3 ry = mat3(
		vec3(cy, 0.0, -sy),
		vec3(0.0, 1.0, 0.0),
		vec3(sy, 0.0, cy)
	);
	mat3 rz = mat3(
		vec3(cz, sz, 0.0),
		vec3(-sz, cz, 0.0),
		vec3(0.0, 0.0, 1.0)
	);
	return rz * ry * rx;
}

float quantize_dither(float shade, int steps, float dither_w, vec2 cell) {
	float bands = float(max(steps - 1, 1));
	float scaled = clamp(shade, 0.0, 0.9999) * bands;
	float base_idx = floor(scaled);
	float frac = fract(scaled);
	float checker = mod(cell.x + cell.y, 2.0);
	float half_d = dither_w * 0.5;
	float final_idx = base_idx;
	if (frac > 0.5 + half_d) {
		final_idx = base_idx + 1.0;
	} else if (frac > 0.5 - half_d) {
		final_idx = base_idx + checker;
	}
	return clamp(final_idx, 0.0, bands);
}

vec3 pal4(float idx, vec3 c0, vec3 c1, vec3 c2, vec3 c3) {
	if (idx < 0.5) return c0;
	if (idx < 1.5) return c1;
	if (idx < 2.5) return c2;
	return c3;
}

vec3 pal5(float idx, vec3 c0, vec3 c1, vec3 c2, vec3 c3, vec3 c4) {
	if (idx < 0.5) return c0;
	if (idx < 1.5) return c1;
	if (idx < 2.5) return c2;
	if (idx < 3.5) return c3;
	return c4;
}

void clip_plane(
	vec3 ro, vec3 rd, vec3 n, float d, int idx,
	inout float t_near, inout float t_far, inout vec3 hit_n, inout int hit_idx
) {
	float ndot_o = dot(ro, n);
	float ndot_d = dot(rd, n);
	if (abs(ndot_d) < 0.00001) {
		if (ndot_o > d) {
			t_near = 1e9;
		}
		return;
	}
	float t = (d - ndot_o) / ndot_d;
	if (ndot_d < 0.0) {
		if (t > t_near) {
			t_near = t;
			hit_n = n;
			hit_idx = idx;
		}
	} else {
		t_far = min(t_far, t);
	}
}

void edge_gap_plane(vec3 hit_p, vec3 n, float d, int idx, int hit_idx, inout float min_gap) {
	if (idx != hit_idx) {
		min_gap = min(min_gap, max(d - dot(hit_p, n), 0.0));
	}
}

// 0. Regular Tetrahedron (3D Triangular Pyramid, 4 equilateral faces)
bool hit_tetrahedron(vec3 ro, vec3 rd, out vec3 hp, out vec3 hn, out float egap, out float thick, out int fidx) {
	const float S = 0.57735027;
	const float D = 0.375;
	vec3 n0 = vec3( S,  S,  S);
	vec3 n1 = vec3( S, -S, -S);
	vec3 n2 = vec3(-S,  S, -S);
	vec3 n3 = vec3(-S, -S,  S);

	float tn = -1e9; float tf = 1e9;
	hn = vec3(0.0, 0.0, 1.0); fidx = -1;
	clip_plane(ro, rd, n0, D, 0, tn, tf, hn, fidx);
	clip_plane(ro, rd, n1, D, 1, tn, tf, hn, fidx);
	clip_plane(ro, rd, n2, D, 2, tn, tf, hn, fidx);
	clip_plane(ro, rd, n3, D, 3, tn, tf, hn, fidx);

	if (tn > tf || tf <= 0.0 || tn > 1e8) return false;
	hp = ro + rd * tn;
	thick = tf - tn;
	egap = 99.0;
	edge_gap_plane(hp, n0, D, 0, fidx, egap);
	edge_gap_plane(hp, n1, D, 1, fidx, egap);
	edge_gap_plane(hp, n2, D, 2, fidx, egap);
	edge_gap_plane(hp, n3, D, 3, fidx, egap);
	return true;
}

// 1. 3D Cube (6 faces)
bool hit_cube(vec3 ro, vec3 rd, out vec3 hp, out vec3 hn, out float egap, out float thick) {
	const float D = 0.56;
	float tn = -1e9; float tf = 1e9;
	hn = vec3(0.0, 0.0, 1.0); int fidx = -1;
	clip_plane(ro, rd, vec3( 1.0, 0.0, 0.0), D, 0, tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3(-1.0, 0.0, 0.0), D, 1, tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3( 0.0, 1.0, 0.0), D, 2, tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3( 0.0,-1.0, 0.0), D, 3, tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3( 0.0, 0.0, 1.0), D, 4, tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3( 0.0, 0.0,-1.0), D, 5, tn, tf, hn, fidx);

	if (tn > tf || tf <= 0.0 || tn > 1e8) return false;
	hp = ro + rd * tn;
	thick = tf - tn;
	egap = 99.0;
	edge_gap_plane(hp, vec3( 1.0, 0.0, 0.0), D, 0, fidx, egap);
	edge_gap_plane(hp, vec3(-1.0, 0.0, 0.0), D, 1, fidx, egap);
	edge_gap_plane(hp, vec3( 0.0, 1.0, 0.0), D, 2, fidx, egap);
	edge_gap_plane(hp, vec3( 0.0,-1.0, 0.0), D, 3, fidx, egap);
	edge_gap_plane(hp, vec3( 0.0, 0.0, 1.0), D, 4, fidx, egap);
	edge_gap_plane(hp, vec3( 0.0, 0.0,-1.0), D, 5, fidx, egap);
	return true;
}

// 2. 3D Torus (bounding sphere + compact SDF raymarch)
bool hit_torus(vec3 ro, vec3 rd, out vec3 hp, out vec3 hn) {
	const float R = 0.61;
	const float r = 0.32;
	const float BR = R + r + 0.04;
	float b = dot(ro, rd);
	float c = dot(ro, ro) - BR * BR;
	float disc = b * b - c;
	if (disc < 0.0) return false;

	float t = max(0.0, -b - sqrt(disc));
	for (int i = 0; i < 26; i++) {
		vec3 p = ro + rd * t;
		float qx = length(p.xy) - R;
		float d = length(vec2(qx, p.z)) - r;
		if (d < 0.004) {
			hp = p;
			float rho = max(length(p.xy), 0.0001);
			float k = (rho - R) / rho;
			hn = normalize(vec3(p.x * k, p.y * k, p.z));
			return true;
		}
		t += d * 0.88;
		if (t > 6.0) break;
	}
	return false;
}

// 3. 3D Double Pyramid stuck at base (Elongated Octahedron -> Rhombus silhouette)
bool hit_bipyramid(vec3 ro, vec3 rd, out vec3 hp, out vec3 hn, out float egap, out float thick) {
	vec3 n_base = normalize(vec3(1.0 / 0.76, 1.0 / 1.00, 1.0 / 0.76));
	float D = 1.0 / length(vec3(1.0 / 0.76, 1.0 / 1.00, 1.0 / 0.76));

	float tn = -1e9; float tf = 1e9;
	hn = vec3(0.0, 0.0, 1.0); int fidx = -1;
	int idx = 0;
	for (int sx = -1; sx <= 1; sx += 2) {
		for (int sy = -1; sy <= 1; sy += 2) {
			for (int sz = -1; sz <= 1; sz += 2) {
				vec3 n = vec3(float(sx) * n_base.x, float(sy) * n_base.y, float(sz) * n_base.z);
				clip_plane(ro, rd, n, D, idx, tn, tf, hn, fidx);
				idx++;
			}
		}
	}
	if (tn > tf || tf <= 0.0 || tn > 1e8) return false;
	hp = ro + rd * tn;
	thick = tf - tn;
	egap = 99.0;
	idx = 0;
	for (int sx = -1; sx <= 1; sx += 2) {
		for (int sy = -1; sy <= 1; sy += 2) {
			for (int sz = -1; sz <= 1; sz += 2) {
				vec3 n = vec3(float(sx) * n_base.x, float(sy) * n_base.y, float(sz) * n_base.z);
				edge_gap_plane(hp, n, D, idx, fidx, egap);
				idx++;
			}
		}
	}
	return true;
}

// 5. 3D 8-Sided Faceted Crystal Shard
bool hit_nevun_shard(vec3 ro, vec3 rd, out vec3 hp, out vec3 hn, out float egap, out float thick) {
	vec3 n_tip = normalize(vec3(1.0 / 0.86, 1.0 / 1.02, 1.0 / 0.86));
	float D_tip = 1.0 / length(vec3(1.0 / 0.86, 1.0 / 1.02, 1.0 / 0.86));
	const float D_waist = 0.62;

	float tn = -1e9; float tf = 1e9;
	hn = vec3(0.0, 0.0, 1.0); int fidx = -1;
	int idx = 0;
	for (int sx = -1; sx <= 1; sx += 2) {
		for (int sy = -1; sy <= 1; sy += 2) {
			for (int sz = -1; sz <= 1; sz += 2) {
				vec3 n = vec3(float(sx) * n_tip.x, float(sy) * n_tip.y, float(sz) * n_tip.z);
				clip_plane(ro, rd, n, D_tip, idx, tn, tf, hn, fidx);
				idx++;
			}
		}
	}
	clip_plane(ro, rd, vec3( 1.0, 0.0, 0.0), D_waist, 8,  tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3(-1.0, 0.0, 0.0), D_waist, 9,  tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3( 0.0, 0.0, 1.0), D_waist, 10, tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3( 0.0, 0.0,-1.0), D_waist, 11, tn, tf, hn, fidx);

	if (tn > tf || tf <= 0.0 || tn > 1e8) return false;
	hp = ro + rd * tn;
	thick = tf - tn;
	egap = 99.0;
	idx = 0;
	for (int sx = -1; sx <= 1; sx += 2) {
		for (int sy = -1; sy <= 1; sy += 2) {
			for (int sz = -1; sz <= 1; sz += 2) {
				vec3 n = vec3(float(sx) * n_tip.x, float(sy) * n_tip.y, float(sz) * n_tip.z);
				edge_gap_plane(hp, n, D_tip, idx, fidx, egap);
				idx++;
			}
		}
	}
	edge_gap_plane(hp, vec3( 1.0, 0.0, 0.0), D_waist, 8,  fidx, egap);
	edge_gap_plane(hp, vec3(-1.0, 0.0, 0.0), D_waist, 9,  fidx, egap);
	edge_gap_plane(hp, vec3( 0.0, 0.0, 1.0), D_waist, 10, fidx, egap);
	edge_gap_plane(hp, vec3( 0.0, 0.0,-1.0), D_waist, 11, fidx, egap);
	return true;
}

// 6. 3D Regular Dodecahedron (12 pentagonal faces)
bool hit_dodecahedron(vec3 ro, vec3 rd, out vec3 hp, out vec3 hn, out float egap, out float thick) {
	const float A = 0.52573111;
	const float B = 0.85065081;
	const float D = 0.77;

	float tn = -1e9; float tf = 1e9;
	hn = vec3(0.0, 0.0, 1.0); int fidx = -1;

	clip_plane(ro, rd, vec3( 0.0,  A,  B), D, 0,  tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3( 0.0,  A, -B), D, 1,  tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3( 0.0, -A,  B), D, 2,  tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3( 0.0, -A, -B), D, 3,  tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3(  A,   B, 0.0), D, 4,  tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3(  A,  -B, 0.0), D, 5,  tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3( -A,   B, 0.0), D, 6,  tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3( -A,  -B, 0.0), D, 7,  tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3(  B, 0.0,  A), D, 8,  tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3(  B, 0.0, -A), D, 9,  tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3( -B, 0.0,  A), D, 10, tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3( -B, 0.0, -A), D, 11, tn, tf, hn, fidx);

	if (tn > tf || tf <= 0.0 || tn > 1e8) return false;
	hp = ro + rd * tn;
	thick = tf - tn;
	egap = 99.0;
	edge_gap_plane(hp, vec3( 0.0,  A,  B), D, 0,  fidx, egap);
	edge_gap_plane(hp, vec3( 0.0,  A, -B), D, 1,  fidx, egap);
	edge_gap_plane(hp, vec3( 0.0, -A,  B), D, 2,  fidx, egap);
	edge_gap_plane(hp, vec3( 0.0, -A, -B), D, 3,  fidx, egap);
	edge_gap_plane(hp, vec3(  A,   B, 0.0), D, 4,  fidx, egap);
	edge_gap_plane(hp, vec3(  A,  -B, 0.0), D, 5,  fidx, egap);
	edge_gap_plane(hp, vec3( -A,   B, 0.0), D, 6,  fidx, egap);
	edge_gap_plane(hp, vec3( -A,  -B, 0.0), D, 7,  fidx, egap);
	edge_gap_plane(hp, vec3(  B, 0.0,  A), D, 8,  fidx, egap);
	edge_gap_plane(hp, vec3(  B, 0.0, -A), D, 9,  fidx, egap);
	edge_gap_plane(hp, vec3( -B, 0.0,  A), D, 10, fidx, egap);
	edge_gap_plane(hp, vec3( -B, 0.0, -A), D, 11, fidx, egap);
	return true;
}

void vertex() {
	v_local_pos = VERTEX;
	v_modulate = COLOR;

	vec2 axis_x = normalize(MODEL_MATRIX[0].xy);
	vec2 axis_y = normalize(MODEL_MATRIX[1].xy);
	vec2 l_world = vec2(cos(light_angle), sin(light_angle));
	v_light_dir_local = normalize(vec2(dot(l_world, axis_x), dot(l_world, axis_y)));
}

void fragment() {
	float texel = max(art_pixel_world, 1.0);
	vec2 q_cell = floor(v_local_pos / texel);
	vec2 q_pos = (q_cell + 0.5) * texel;
	float rad = max(chunk_radius, 4.0);
	vec2 p = q_pos / rad;

	vec3 ro_w = vec3(p * 0.96, 3.0);
	vec3 rd_w = normalize(vec3(p * 0.16, -1.0));

	float t_rot = TIME * spin_speed + seed * 1.73;
	float t_sheen = TIME * sheen_speed + seed * 0.85;

	mat3 R;
	if (shape_type == 3) {
		R = rot_xyz(0.20 + 0.22 * sin(t_rot * 0.85), t_rot * 1.15 + 0.35, 0.18 * cos(t_rot * 0.60));
	} else if (shape_type == 5) {
		R = rot_xyz(0.24 + 0.25 * sin(t_rot * 0.80), t_rot * 1.10 + 0.20, 0.20);
	} else if (shape_type == 2) {
		R = rot_xyz(0.60 * sin(t_rot * 0.85) + 0.45, 0.52 * cos(t_rot * 0.70), t_rot * 0.45);
	} else {
		R = rot_xyz(t_rot * 0.62 + 0.48, t_rot * 0.95 + 0.55, t_rot * 0.30 + 0.20);
	}

	mat3 Rt = transpose(R);
	vec3 ro = Rt * ro_w;
	vec3 rd = Rt * rd_w;

	vec3 light_dir = normalize(vec3(v_light_dir_local, light_elevation));
	vec3 half_vec = normalize(light_dir + vec3(0.0, 0.0, 1.0));

	vec3 final_rgb = vec3(1.0);
	bool rim_hit = false;

	if (shape_type == 0) {
		// ----------------------------------------------------------------
		// 0. SILICA (Si) — 3D Triangular Pyramid, punchy light-blue glass + rolling sheen
		// ----------------------------------------------------------------
		vec3 hp; vec3 hn_loc; float egap; float thick; int fidx;
		if (!hit_tetrahedron(ro, rd, hp, hn_loc, egap, thick, fidx)) {
			discard;
		}
		vec3 n_w = normalize(R * hn_loc);
		vec3 p_w = R * hp;
		float ndotl = clamp((dot(n_w, light_dir) + 0.22) / 1.22, 0.0, 1.0);
		float ndoth = max(dot(n_w, half_vec), 0.0);
		float spec = pow(ndoth, 14.0) * 0.35;

		float roll_pos = mod((p_w.x * 0.72 + p_w.y * 0.69 + p_w.z * 0.35) - t_sheen, 2.4) - 1.2;
		float sheen_band = exp(-pow(roll_pos / 0.22, 2.0));
		float sheen_core = exp(-pow(roll_pos / 0.09, 2.0));

		float f_bias = (float(fidx) - 1.5) * 0.045;
		float shade = (ndotl * 0.72 + f_bias + spec + sheen_band * 0.56 - 0.14) / 0.94;
		final_rgb = pal4(
			quantize_dither(shade, 4, 0.12, q_cell),
			vec3(0.055, 0.329, 0.686), // #0e54af punchy cerulean shadow
			vec3(0.125, 0.635, 0.961), // #20a2f5 vibrant sky glass
			vec3(0.478, 0.898, 1.000), // #7ae5ff glowing ice-cyan
			vec3(0.929, 0.992, 1.000)  // #edfdff crisp glass specular
		);

		if (sheen_core > 0.50) {
			final_rgb = vec3(0.96, 0.996, 1.00);
		}
		if (egap < 0.052) {
			final_rgb = (ndotl > 0.38) ? vec3(0.90, 0.985, 1.00) : vec3(0.04, 0.22, 0.52);
		}
		rim_hit = thick < 0.20;
	} else if (shape_type == 1) {
		// ----------------------------------------------------------------
		// 1. FERRUM (Fe) — 3D Cube, punchy shiny silver-gray metallic
		// ----------------------------------------------------------------
		vec3 hp; vec3 hn_loc; float egap; float thick;
		if (!hit_cube(ro, rd, hp, hn_loc, egap, thick)) {
			discard;
		}
		vec3 n_w = normalize(R * hn_loc);
		vec3 p_w = R * hp;
		float ndotl = clamp((dot(n_w, light_dir) + 0.18) / 1.18, 0.0, 1.0);
		float ndoth = max(dot(n_w, half_vec), 0.0);
		float spec = pow(ndoth, 12.0) * 0.36;
		float grad = (p_w.x * light_dir.x + p_w.y * light_dir.y) * 0.14;

		float shade = (ndotl * 0.78 + spec + grad - 0.10) / 0.96;
		final_rgb = pal5(
			quantize_dither(shade, 5, 0.10, q_cell),
			vec3(0.118, 0.145, 0.196), // #1e2532 punchy dark gunmetal
			vec3(0.298, 0.353, 0.431), // #4c5a6e steel slate
			vec3(0.576, 0.643, 0.729), // #93a4ba bright brushed steel
			vec3(0.835, 0.890, 0.945), // #d5e3f1 polished silver
			vec3(0.976, 0.992, 1.000)  // #f9fdff chrome highlight
		);

		if (egap < 0.055) {
			final_rgb = (ndotl > 0.36) ? vec3(0.94, 0.98, 1.00) : vec3(0.08, 0.10, 0.14);
		}
		rim_hit = thick < 0.24;
	} else if (shape_type == 2) {
		// ----------------------------------------------------------------
		// 2. OXA (O) — 3D Glossy Torus, purple-to-blue contrast gradient (no specks)
		// ----------------------------------------------------------------
		vec3 hp; vec3 hn_loc;
		if (!hit_torus(ro, rd, hp, hn_loc)) {
			discard;
		}
		vec3 n_w = normalize(R * hn_loc);
		float ndotl = clamp((dot(n_w, light_dir) + 0.16) / 1.16, 0.0, 1.0);
		float ndoth = max(dot(n_w, half_vec), 0.0);
		float gloss_band = pow(ndoth, 9.0) * 0.42;
		float gloss_spot = pow(ndoth, 28.0);
		float fresnel = pow(max(1.0 - abs(n_w.z), 0.0), 1.6) * 0.14;

		float shade = (ndotl * 0.80 + gloss_band - fresnel - 0.06) / 0.94;
		final_rgb = pal5(
			quantize_dither(shade, 5, 0.16, q_cell),
			vec3(0.247, 0.055, 0.451), // #3f0e73 deep vivid royal purple
			vec3(0.478, 0.125, 0.784), // #7a20c8 punchy purple contrast
			vec3(0.165, 0.322, 0.878), // #2a52e0 electric violet-cobalt
			vec3(0.098, 0.620, 0.980), // #199efa punchy vibrant azure blue
			vec3(0.549, 0.922, 1.000)  // #8cebff glossy ice-cyan highlight
		);

		if (gloss_spot > 0.44) {
			final_rgb = vec3(0.92, 0.985, 1.00);
		}
		rim_hit = abs(dot(n_w, rd_w)) < 0.38;
	} else if (shape_type == 3) {
		// ----------------------------------------------------------------
		// 3. NDYMIUM (Nd) — 3D Double Pyramid (Rhombus), gray + rolling blue glass sheen
		// ----------------------------------------------------------------
		vec3 hp; vec3 hn_loc; float egap; float thick;
		if (!hit_bipyramid(ro, rd, hp, hn_loc, egap, thick)) {
			discard;
		}
		vec3 n_w = normalize(R * hn_loc);
		float ndotl = clamp((dot(n_w, light_dir) + 0.24) / 1.24, 0.0, 1.0);
		float ndoth = max(dot(n_w, half_vec), 0.0);
		float spec = pow(ndoth, 14.0) * 0.38;

		float gray_shade = (ndotl * 0.80 + spec * 0.45 - 0.06) / 0.92;
		final_rgb = pal4(
			quantize_dither(gray_shade, 4, 0.10, q_cell),
			vec3(0.133, 0.161, 0.212), // #222936 deep graphite
			vec3(0.322, 0.369, 0.439), // #525e70 slate gray
			vec3(0.588, 0.643, 0.718), // #96a4b7 metallic silver-gray
			vec3(0.847, 0.886, 0.933)  // #d8e2ee bright gray
		);

		float refract_off = n_w.x * 0.16 - n_w.y * 0.12;
		float roll_pos = mod((hp.y * 0.88 + hp.x * 0.35 + refract_off) - t_sheen, 2.4) - 1.2;
		float blue_band = exp(-pow(roll_pos / 0.22, 2.0));
		float blue_core = exp(-pow(roll_pos / 0.09, 2.0));

		final_rgb = mix(final_rgb, vec3(0.078, 0.635, 1.000), clamp(blue_band * 0.88, 0.0, 0.92));
		if (blue_core > 0.50) {
			final_rgb = vec3(0.66, 0.96, 1.00);
		}
		if (egap < 0.044) {
			if (blue_band > 0.32) {
				final_rgb = vec3(0.88, 0.98, 1.00);
			} else if (ndotl > 0.45) {
				final_rgb = vec3(0.76, 0.84, 0.92);
			}
		}
		rim_hit = thick < 0.22;
	} else if (shape_type == 4) {
		// ----------------------------------------------------------------
		// 4. HYDRO (H) — 3D Matte Sphere, punchy blue-green
		// ----------------------------------------------------------------
		const float R_SPH = 0.88;
		float b = dot(ro, rd);
		float c = dot(ro, ro) - R_SPH * R_SPH;
		float disc = b * b - c;
		if (disc < 0.0) {
			discard;
		}
		float sqrt_d = sqrt(disc);
		float tn = -b - sqrt_d;
		float tf = -b + sqrt_d;
		vec3 hp = ro + rd * tn;
		vec3 n_w = normalize(R * (hp / R_SPH));

		float swirl = 0.5 + 0.5 * sin(hp.y * 4.5 + sin(hp.x * 3.8 + hp.z * 3.8) * 1.1);
		float ndotl = clamp(dot(n_w, light_dir), 0.0, 1.0);
		float limb = 0.82 + 0.18 * pow(max(n_w.z, 0.0), 0.5);
		float shade = (ndotl * limb + (swirl - 0.5) * 0.09 - 0.04) / 0.94;

		final_rgb = pal4(
			quantize_dither(shade, 4, 0.22, q_cell),
			vec3(0.020, 0.180, 0.278), // #052e47 deep abyssal blue-teal
			vec3(0.027, 0.388, 0.486), // #07637c rich oceanic teal
			vec3(0.055, 0.659, 0.655), // #0ea8a7 punchy vibrant blue-green
			vec3(0.247, 0.886, 0.776)  // #3fe2c6 luminous matte seafoam-aqua
		);
		rim_hit = (tf - tn) < 0.44;
	} else if (shape_type == 5) {
		// ----------------------------------------------------------------
		// 5. NEVUN (Ne) — 3D 8-Sided Shard, purple-green-yellow + rolling sheen
		// ----------------------------------------------------------------
		vec3 hp; vec3 hn_loc; float egap; float thick;
		if (!hit_nevun_shard(ro, rd, hp, hn_loc, egap, thick)) {
			discard;
		}
		vec3 n_w = normalize(R * hn_loc);
		float ndotl = clamp((dot(n_w, light_dir) + 0.20) / 1.20, 0.0, 1.0);
		float ndoth = max(dot(n_w, half_vec), 0.0);
		float spec = pow(ndoth, 18.0);

		float prism_base = (-hp.y * 0.52 + n_w.x * 0.24 - n_w.y * 0.16) + 0.50;
		float roll_pos = mod((hp.y * 0.85 + hp.x * 0.40) - t_sheen, 2.4) - 1.2;
		float sheen_wave = exp(-pow(roll_pos / 0.24, 2.0));
		float sheen_core = exp(-pow(roll_pos / 0.08, 2.0));

		float shade = clamp(prism_base * 0.74 + ndotl * 0.20 + sheen_wave * 0.30, 0.0, 0.9999);
		final_rgb = pal5(
			quantize_dither(shade, 5, 0.14, q_cell),
			vec3(0.322, 0.067, 0.620), // #52119e punchy deep royal purple
			vec3(0.678, 0.145, 0.945), // #ad25f1 neon violet-purple
			vec3(0.075, 0.855, 0.430), // #13da6e punchy emerald green
			vec3(0.753, 0.945, 0.145), // #c0f125 vivid lime-gold
			vec3(1.000, 0.902, 0.125)  // #ffe620 blazing crystal yellow
		);

		final_rgb = clamp(final_rgb * (0.74 + 0.32 * ndotl), 0.0, 1.0);
		if (sheen_core > 0.58) {
			final_rgb = vec3(1.00, 0.96, 0.42);
		}
		if (egap < 0.042 && ndotl > 0.44) {
			final_rgb = vec3(0.98, 0.96, 0.52);
		}
		if (spec > 0.58) {
			final_rgb = vec3(1.00, 0.99, 0.78);
		}
		rim_hit = thick < 0.22;
	} else {
		// ----------------------------------------------------------------
		// 6. AURUM (Au) — 3D Regular Dodecahedron, punchy gleaming metallic gold
		// ----------------------------------------------------------------
		vec3 hp; vec3 hn_loc; float egap; float thick;
		if (!hit_dodecahedron(ro, rd, hp, hn_loc, egap, thick)) {
			discard;
		}
		vec3 n_w = normalize(R * hn_loc);
		vec3 p_w = R * hp;
		float ndotl = clamp((dot(n_w, light_dir) + 0.16) / 1.16, 0.0, 1.0);
		float ndoth = max(dot(n_w, half_vec), 0.0);
		float spec = pow(ndoth, 12.0) * 0.38;
		float grad = (p_w.x * light_dir.x + p_w.y * light_dir.y) * 0.14;

		float shade = (ndotl * 0.76 + spec + grad - 0.10) / 0.96;
		final_rgb = pal5(
			quantize_dither(shade, 5, 0.10, q_cell),
			vec3(0.369, 0.157, 0.027), // #5e2807 burnished bronze shadow
			vec3(0.745, 0.392, 0.047), // #be640c deep warm gold
			vec3(0.961, 0.686, 0.094), // #f5af18 punchy rich gold
			vec3(1.000, 0.878, 0.235), // #ffe03c gleaming bright gold
			vec3(1.000, 0.973, 0.710)  // #fff8b5 blazing gold glint
		);

		if (egap < 0.044) {
			final_rgb = (ndotl > 0.36) ? vec3(1.00, 0.96, 0.65) : vec3(0.28, 0.11, 0.02);
		}
		rim_hit = thick < 0.26;
	}

	if (is_targeted && rim_hit) {
		final_rgb = target_highlight_color.rgb;
	}

	COLOR = vec4(final_rgb * v_modulate.rgb, v_modulate.a);
}