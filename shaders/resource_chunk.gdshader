shader_type canvas_item;

// ============================================================================
// Pixel-Art 3D Volumetric Rotating 16-Resource Chunk Shader (gl_compatibility)
// Analytic 3D ray-polyhedron / ray-sphere / ray-cylinder + compact SDF raymarch
//    0 = Silica   (Si) : 3D Triangular Pyramid (Tetrahedron), light-blue glass (no rolling sheen)
//    1 = Ferrum   (Fe) : 3D Cube, punchy shiny silver-gray metallic
//    2 = Oxa      (O)  : 3D Glossy Torus, purple-to-blue contrast gradient (no specks)
//    3 = Ndymium  (Nd) : 3D Double Pyramid (Rhombus), gray + rolling blue glass sheen
//    4 = Hydro    (H)  : 3D Matte Sphere, punchy blue-green
//    5 = Nevun    (Ne) : 3D Pill (Capsule), light-reactive shiny green-yellow gradient (no sweeping sheen)
//    6 = Aurum    (Au) : 3D Regular Dodecahedron, punchy gleaming gold
//    7 = Lithium  (Li) : 3D Wavy Hexagonal Pyramid, matte tarnished charcoal-mauve oxide w/ waxy chalk-ash waves
//    8 = Nitrogen (N)  : 3D Curved Blobular Truncated Cone (no sharp edges), shiny yellow-orange liquid gradient
//    9 = Copper   (Cu) : 3D Square Frustum, burnished metallic bronze
//   10 = Cyalite  (Cy) : 3D 8-Sided Crystal Shard, light purple & yellow + blocky angled white glass sheen
//   11 = Xenon    (Xe) : 3D Liquidy Ellipsoid, light-reactive purple-to-neon-green smooth gradient + blocky complementary glass sheen
//   12 = Iridium  (Ir) : 3D Thick Cylinder (height = diameter), punchy mint-indigo metallic w/ shiny edges
//   13 = Titanium (Ti) : 3D Rectangular Prism, shiny silvery w/ warm titanium highlights
//   14 = Ad       (Ad) : 3D Pentagonal Prism, red metal w/ blue highlights
//   15 = Uranium  (Ur) : 3D Regular Icosahedron (20 faces), electric green
// ============================================================================

group_uniforms Resource_Style;
uniform int shape_type : hint_range(0, 15) = 1;
uniform float art_pixel_world : hint_range(0.5, 8.0, 0.5) = 1.0;
uniform float light_elevation : hint_range(0.15, 1.5) = 0.68;
uniform float spin_speed : hint_range(0.0, 3.0, 0.05) = 1.0;
uniform float sheen_speed : hint_range(0.0, 4.0, 0.05) = 1.45;

group_uniforms Xenon_Gradient;
uniform vec3 xenon_color_0 : source_color = vec3(0.604, 0.012, 0.977); // #9a03f9 electric purple (shadow)
uniform vec3 xenon_color_1 : source_color = vec3(0.437, 0.342, 0.839); // #6f57d6 periwinkle violet
uniform vec3 xenon_color_2 : source_color = vec3(0.358, 0.607, 0.593); // #5b9b97 cool sage-teal
uniform vec3 xenon_color_3 : source_color = vec3(0.397, 0.784, 0.189); // #65c830 fresh lime green
uniform vec3 xenon_color_4 : source_color = vec3(0.576, 0.973, 0.016); // #93f804 blazing neon lime (lit)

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

float smin(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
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

vec3 smooth_grad5(float t, vec3 c0, vec3 c1, vec3 c2, vec3 c3, vec3 c4) {
	float x = clamp(t, 0.0, 1.0) * 4.0;
	if (x < 1.0) return mix(c0, c1, smoothstep(0.0, 1.0, x));
	if (x < 2.0) return mix(c1, c2, smoothstep(0.0, 1.0, x - 1.0));
	if (x < 3.0) return mix(c2, c3, smoothstep(0.0, 1.0, x - 2.0));
	return mix(c3, c4, smoothstep(0.0, 1.0, x - 3.0));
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

// 5. 3D Pill / Capsule (Analytic cylinder + 2 hemispherical endcaps)
bool hit_pill(vec3 ro, vec3 rd, out vec3 hp, out vec3 hn, out float thick) {
	const float H = 0.42;
	const float R = 0.43;
	float tn = 1e9;
	float tf = -1e9;
	hn = vec3(0.0, 0.0, 1.0);

	float a = rd.x * rd.x + rd.z * rd.z;
	float b = ro.x * rd.x + ro.z * rd.z;
	float c = ro.x * ro.x + ro.z * ro.z - R * R;
	float disc = b * b - a * c;
	if (a > 0.00001 && disc >= 0.0) {
		float sd = sqrt(disc);
		float t0 = (-b - sd) / a;
		float t1 = (-b + sd) / a;
		float y0 = ro.y + rd.y * t0;
		if (t0 > 0.0 && abs(y0) <= H) {
			if (t0 < tn) {
				tn = t0;
				vec3 ph = ro + rd * t0;
				hn = vec3(ph.x / R, 0.0, ph.z / R);
			}
			tf = max(tf, t0);
		}
		float y1 = ro.y + rd.y * t1;
		if (t1 > 0.0 && abs(y1) <= H) {
			if (t1 < tn) {
				tn = t1;
				vec3 ph = ro + rd * t1;
				hn = vec3(ph.x / R, 0.0, ph.z / R);
			}
			tf = max(tf, t1);
		}
	}

	for (int k = 0; k < 2; k++) {
		float cy = (k == 0) ? -H : H;
		vec3 oc = ro - vec3(0.0, cy, 0.0);
		float bs = dot(oc, rd);
		float cs = dot(oc, oc) - R * R;
		float ds = bs * bs - cs;
		if (ds >= 0.0) {
			float sds = sqrt(ds);
			float ts0 = -bs - sds;
			float ts1 = -bs + sds;
			if (ts0 > 0.0) {
				if (ts0 < tn) {
					tn = ts0;
					hn = (ro + rd * ts0 - vec3(0.0, cy, 0.0)) / R;
				}
				tf = max(tf, ts0);
			}
			if (ts1 > 0.0) {
				if (ts1 < tn) {
					tn = ts1;
					hn = (ro + rd * ts1 - vec3(0.0, cy, 0.0)) / R;
				}
				tf = max(tf, ts1);
			}
		}
	}

	if (tn > 1e8) return false;
	hp = ro + rd * tn;
	thick = max(tf - tn, 0.0);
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

// 7. 3D Lithium (Li) — Wavy Hexagonal Pyramid SDF (6 sloped hex faces + flat base + 3D surface waves)
float lithium_wave(vec3 p) {
	float w1 = sin(p.y * 13.5 + sin(p.x * 4.8 - p.z * 4.8) * 1.45);
	float w2 = cos(p.y * 21.0 + (p.x + p.z) * 6.5) * 0.38;
	return (w1 + w2) / 1.38;
}

float sd_lithium_pyramid(vec3 p) {
	const float INV_L = 0.8920;
	const float NY = -0.4520;
	const float D_SIDE = 0.3710;
	const float D_BASE = 0.56;

	float d = p.y - D_BASE;
	for (int k = 0; k < 6; k++) {
		float ang = float(k) * 1.04719755;
		vec3 n = vec3(cos(ang) * INV_L, NY, sin(ang) * INV_L);
		d = max(d, dot(p, n) - D_SIDE);
	}
	float tip_mask = clamp((p.y + 0.80) / 0.32, 0.12, 1.0);
	float base_mask = clamp((0.58 - p.y) / 0.14, 0.30, 1.0);
	return d - 0.022 - lithium_wave(p) * 0.042 * tip_mask * base_mask;
}

bool hit_hex_pyramid(vec3 ro, vec3 rd, out vec3 hp, out vec3 hn) {
	const float BR = 1.02;
	float b = dot(ro, rd);
	float c = dot(ro, ro) - BR * BR;
	float disc = b * b - c;
	if (disc < 0.0) return false;

	float t = max(0.0, -b - sqrt(disc));
	for (int i = 0; i < 30; i++) {
		vec3 p = ro + rd * t;
		float d = sd_lithium_pyramid(p);
		if (d < 0.004) {
			hp = p;
			float eps = 0.012;
			hn = normalize(vec3(
				sd_lithium_pyramid(p + vec3(eps, 0.0, 0.0)) - sd_lithium_pyramid(p - vec3(eps, 0.0, 0.0)),
				sd_lithium_pyramid(p + vec3(0.0, eps, 0.0)) - sd_lithium_pyramid(p - vec3(0.0, eps, 0.0)),
				sd_lithium_pyramid(p + vec3(0.0, 0.0, eps)) - sd_lithium_pyramid(p - vec3(0.0, 0.0, eps))
			));
			return true;
		}
		t += d * 0.68;
		if (t > 6.0) break;
	}
	return false;
}

// 8. 3D Nitrogen (N) — Curved Blobular Truncated Cone (generous rounding, zero sharp edges)
float sd_nitrogen(vec3 p, float t_liq) {
	const float H = 0.36;
	const float R_TOP = 0.14;
	const float R_BOT = 0.39;
	const float R_ROUND = 0.27;

	// Gentle living blobular liquid sway
	float px = p.x + sin(p.y * 3.6 + t_liq * 1.7) * 0.026;
	float pz = p.z + cos(p.y * 3.2 - t_liq * 1.4) * 0.024;
	float qx = length(vec2(px, pz));
	// Flip Y so -H is wider base (+Y in screen) and +H is narrower top (-Y in screen)
	float qy = -p.y;

	vec2 q = vec2(qx, qy);
	vec2 k1 = vec2(R_TOP, H);
	vec2 k2 = vec2(R_TOP - R_BOT, 2.0 * H);
	vec2 ca = vec2(q.x - min(q.x, (q.y < 0.0) ? R_BOT : R_TOP), abs(q.y) - H);
	vec2 cb = q - k1 + k2 * clamp(dot(k1 - q, k2) / dot(k2, k2), 0.0, 1.0);
	float s = (cb.x < 0.0 && ca.y < 0.0) ? -1.0 : 1.0;
	float d_cone = s * sqrt(min(dot(ca, ca), dot(cb, cb)));

	// Soft curved belly bulge + gentle organic liquid surface ripples
	float by = (p.y - 0.04) / 0.48;
	float belly = exp(-(by * by)) * 0.045;
	float blob_rip = sin(p.y * 6.2 + t_liq * 2.1 + cos(px * 4.0 + pz * 4.0)) * 0.015;
	return d_cone - R_ROUND - belly + blob_rip;
}

bool hit_nitrogen(vec3 ro, vec3 rd, float t_liq, out vec3 hp, out vec3 hn) {
	const float BR = 0.96;
	float b = dot(ro, rd);
	float c = dot(ro, ro) - BR * BR;
	float disc = b * b - c;
	if (disc < 0.0) return false;

	float t = max(0.0, -b - sqrt(disc));
	for (int i = 0; i < 28; i++) {
		vec3 p = ro + rd * t;
		float d = sd_nitrogen(p, t_liq);
		if (d < 0.004) {
			hp = p;
			float eps = 0.008;
			hn = normalize(vec3(
				sd_nitrogen(p + vec3(eps, 0.0, 0.0), t_liq) - sd_nitrogen(p - vec3(eps, 0.0, 0.0), t_liq),
				sd_nitrogen(p + vec3(0.0, eps, 0.0), t_liq) - sd_nitrogen(p - vec3(0.0, eps, 0.0), t_liq),
				sd_nitrogen(p + vec3(0.0, 0.0, eps), t_liq) - sd_nitrogen(p - vec3(0.0, 0.0, eps), t_liq)
			));
			return true;
		}
		t += d * 0.80;
		if (t > 6.0) break;
	}
	return false;
}

// 9. 3D Copper (Cu) — Analytic Upright Square Frustum (6 exact planes)
bool hit_frustum(vec3 ro, vec3 rd, out vec3 hp, out vec3 hn, out float egap, out float thick) {
	const float NX = 0.9538509;
	const float NY = -0.3002863;
	const float D_SIDE = 0.486464;
	const float D_CAP = 0.54;

	float tn = -1e9; float tf = 1e9;
	hn = vec3(0.0, 0.0, 1.0); int fidx = -1;

	clip_plane(ro, rd, vec3( 0.0,  1.0,  0.0), D_CAP,  0, tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3( 0.0, -1.0,  0.0), D_CAP,  1, tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3(  NX,   NY,  0.0), D_SIDE, 2, tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3( -NX,   NY,  0.0), D_SIDE, 3, tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3( 0.0,   NY,   NX), D_SIDE, 4, tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3( 0.0,   NY,  -NX), D_SIDE, 5, tn, tf, hn, fidx);

	if (tn > tf || tf <= 0.0 || tn > 1e8) return false;
	hp = ro + rd * tn;
	thick = tf - tn;
	egap = 99.0;
	edge_gap_plane(hp, vec3( 0.0,  1.0,  0.0), D_CAP,  0, fidx, egap);
	edge_gap_plane(hp, vec3( 0.0, -1.0,  0.0), D_CAP,  1, fidx, egap);
	edge_gap_plane(hp, vec3(  NX,   NY,  0.0), D_SIDE, 2, fidx, egap);
	edge_gap_plane(hp, vec3( -NX,   NY,  0.0), D_SIDE, 3, fidx, egap);
	edge_gap_plane(hp, vec3( 0.0,   NY,   NX), D_SIDE, 4, fidx, egap);
	edge_gap_plane(hp, vec3( 0.0,   NY,  -NX), D_SIDE, 5, fidx, egap);
	return true;
}

// 10. 3D 8-Sided Faceted Crystal Shard (Cyalite)
bool hit_crystal_shard(vec3 ro, vec3 rd, out vec3 hp, out vec3 hn, out float egap, out float thick) {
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

// 11. 3D Xenon (Xe) — Liquidy Ellipsoid
float sd_xenon(vec3 p, float t_liq) {
	const vec3 R_AX = vec3(0.58, 0.85, 0.58);
	float k0 = length(p / R_AX);
	float k1 = length(p / (R_AX * R_AX));
	float d_ell = k0 * (k0 - 1.0) / max(k1, 0.0001);
	float rip = sin(p.y * 8.5 - t_liq * 2.5 + cos(p.x * 4.5 + p.z * 4.5)) * 0.014;
	return d_ell + rip;
}

bool hit_xenon(vec3 ro, vec3 rd, float t_liq, out vec3 hp, out vec3 hn) {
	const float BR = 0.96;
	float b = dot(ro, rd);
	float c = dot(ro, ro) - BR * BR;
	float disc = b * b - c;
	if (disc < 0.0) return false;

	float t = max(0.0, -b - sqrt(disc));
	for (int i = 0; i < 26; i++) {
		vec3 p = ro + rd * t;
		float d = sd_xenon(p, t_liq);
		if (d < 0.004) {
			hp = p;
			float eps = 0.008;
			hn = normalize(vec3(
				sd_xenon(p + vec3(eps, 0.0, 0.0), t_liq) - sd_xenon(p - vec3(eps, 0.0, 0.0), t_liq),
				sd_xenon(p + vec3(0.0, eps, 0.0), t_liq) - sd_xenon(p - vec3(0.0, eps, 0.0), t_liq),
				sd_xenon(p + vec3(0.0, 0.0, eps), t_liq) - sd_xenon(p - vec3(0.0, 0.0, eps), t_liq)
			));
			return true;
		}
		t += d * 0.82;
		if (t > 6.0) break;
	}
	return false;
}

// 12. 3D Thick Cylinder (height == diameter: R=0.56, half-height H=0.56 -> 1.12 x 1.12)
bool hit_thick_cylinder(vec3 ro, vec3 rd, out vec3 hp, out vec3 hn, out float egap, out float thick) {
	const float R = 0.56;
	const float H = 0.56;

	float a = rd.x * rd.x + rd.z * rd.z;
	float b = ro.x * rd.x + ro.z * rd.z;
	float c = ro.x * ro.x + ro.z * ro.z - R * R;

	float t_r0 = -1e9;
	float t_r1 = 1e9;
	if (a < 0.00001) {
		if (c > 0.0) return false;
	} else {
		float disc = b * b - a * c;
		if (disc < 0.0) return false;
		float sd = sqrt(disc);
		t_r0 = (-b - sd) / a;
		t_r1 = (-b + sd) / a;
	}

	float t_y0 = -1e9;
	float t_y1 = 1e9;
	if (abs(rd.y) < 0.00001) {
		if (abs(ro.y) > H) return false;
	} else {
		float ta = (-H - ro.y) / rd.y;
		float tb = ( H - ro.y) / rd.y;
		t_y0 = min(ta, tb);
		t_y1 = max(ta, tb);
	}

	float tn = max(t_r0, t_y0);
	float tf = min(t_r1, t_y1);
	if (tn > tf || tf <= 0.0 || tn > 1e8) return false;

	hp = ro + rd * tn;
	thick = tf - tn;
	if (t_y0 > t_r0) {
		hn = vec3(0.0, (rd.y < 0.0) ? 1.0 : -1.0, 0.0);
		egap = max(R - length(hp.xz), 0.0);
	} else {
		hn = normalize(vec3(hp.x, 0.0, hp.z));
		egap = max(H - abs(hp.y), 0.0);
	}
	return true;
}

// 13. 3D Rectangular Prism (Titanium bar: half-extents 0.38 x 0.72 x 0.48)
bool hit_rect_prism(vec3 ro, vec3 rd, out vec3 hp, out vec3 hn, out float egap, out float thick) {
	const float DX = 0.38;
	const float DY = 0.72;
	const float DZ = 0.48;

	float tn = -1e9; float tf = 1e9;
	hn = vec3(0.0, 0.0, 1.0); int fidx = -1;
	clip_plane(ro, rd, vec3( 1.0, 0.0, 0.0), DX, 0, tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3(-1.0, 0.0, 0.0), DX, 1, tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3( 0.0, 1.0, 0.0), DY, 2, tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3( 0.0,-1.0, 0.0), DY, 3, tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3( 0.0, 0.0, 1.0), DZ, 4, tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3( 0.0, 0.0,-1.0), DZ, 5, tn, tf, hn, fidx);

	if (tn > tf || tf <= 0.0 || tn > 1e8) return false;
	hp = ro + rd * tn;
	thick = tf - tn;
	egap = 99.0;
	edge_gap_plane(hp, vec3( 1.0, 0.0, 0.0), DX, 0, fidx, egap);
	edge_gap_plane(hp, vec3(-1.0, 0.0, 0.0), DX, 1, fidx, egap);
	edge_gap_plane(hp, vec3( 0.0, 1.0, 0.0), DY, 2, fidx, egap);
	edge_gap_plane(hp, vec3( 0.0,-1.0, 0.0), DY, 3, fidx, egap);
	edge_gap_plane(hp, vec3( 0.0, 0.0, 1.0), DZ, 4, fidx, egap);
	edge_gap_plane(hp, vec3( 0.0, 0.0,-1.0), DZ, 5, fidx, egap);
	return true;
}

// 14. 3D Pentagonal Prism (Ad: 5 sides + 2 pentagonal caps)
bool hit_pentagonal_prism(vec3 ro, vec3 rd, out vec3 hp, out vec3 hn, out float egap, out float thick) {
	const float D = 0.56;
	float tn = -1e9; float tf = 1e9;
	hn = vec3(0.0, 0.0, 1.0); int fidx = -1;
	clip_plane(ro, rd, vec3(0.0,  1.0, 0.0), D, 0, tn, tf, hn, fidx);
	clip_plane(ro, rd, vec3(0.0, -1.0, 0.0), D, 1, tn, tf, hn, fidx);
	for (int k = 0; k < 5; k++) {
		float ang = float(k) * 1.25663706;
		vec3 n = vec3(cos(ang), 0.0, sin(ang));
		clip_plane(ro, rd, n, D, k + 2, tn, tf, hn, fidx);
	}
	if (tn > tf || tf <= 0.0 || tn > 1e8) return false;
	hp = ro + rd * tn;
	thick = tf - tn;
	egap = 99.0;
	edge_gap_plane(hp, vec3(0.0,  1.0, 0.0), D, 0, fidx, egap);
	edge_gap_plane(hp, vec3(0.0, -1.0, 0.0), D, 1, fidx, egap);
	for (int k = 0; k < 5; k++) {
		float ang = float(k) * 1.25663706;
		vec3 n = vec3(cos(ang), 0.0, sin(ang));
		edge_gap_plane(hp, n, D, k + 2, fidx, egap);
	}
	return true;
}

// 15. 3D Regular Icosahedron (Uranium: 20 exact triangular faces)
bool hit_icosahedron(vec3 ro, vec3 rd, out vec3 hp, out vec3 hn, out float egap, out float thick) {
	const float S = 0.57735027;
	const float A = 0.35682209;
	const float B = 0.93417236;
	const float D = 0.73;

	float tn = -1e9; float tf = 1e9;
	hn = vec3(0.0, 0.0, 1.0); int fidx = -1;
	int idx = 0;
	for (int sx = -1; sx <= 1; sx += 2) {
		for (int sy = -1; sy <= 1; sy += 2) {
			for (int sz = -1; sz <= 1; sz += 2) {
				clip_plane(ro, rd, vec3(float(sx) * S, float(sy) * S, float(sz) * S), D, idx, tn, tf, hn, fidx);
				idx++;
			}
		}
	}
	for (int s1 = -1; s1 <= 1; s1 += 2) {
		for (int s2 = -1; s2 <= 1; s2 += 2) {
			float f1 = float(s1); float f2 = float(s2);
			clip_plane(ro, rd, vec3(0.0, f1 * A, f2 * B), D, idx, tn, tf, hn, fidx); idx++;
			clip_plane(ro, rd, vec3(f1 * A, f2 * B, 0.0), D, idx, tn, tf, hn, fidx); idx++;
			clip_plane(ro, rd, vec3(f1 * B, 0.0, f2 * A), D, idx, tn, tf, hn, fidx); idx++;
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
				edge_gap_plane(hp, vec3(float(sx) * S, float(sy) * S, float(sz) * S), D, idx, fidx, egap);
				idx++;
			}
		}
	}
	for (int s1 = -1; s1 <= 1; s1 += 2) {
		for (int s2 = -1; s2 <= 1; s2 += 2) {
			float f1 = float(s1); float f2 = float(s2);
			edge_gap_plane(hp, vec3(0.0, f1 * A, f2 * B), D, idx, fidx, egap); idx++;
			edge_gap_plane(hp, vec3(f1 * A, f2 * B, 0.0), D, idx, fidx, egap); idx++;
			edge_gap_plane(hp, vec3(f1 * B, 0.0, f2 * A), D, idx, fidx, egap); idx++;
		}
	}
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
	} else if (shape_type == 10) {
		R = rot_xyz(0.24 + 0.25 * sin(t_rot * 0.80), t_rot * 1.10 + 0.20, 0.20);
	} else if (shape_type == 2) {
		R = rot_xyz(0.60 * sin(t_rot * 0.85) + 0.45, 0.52 * cos(t_rot * 0.70), t_rot * 0.45);
	} else if (shape_type == 5 || shape_type == 11) {
		R = rot_xyz(0.32 + 0.36 * sin(t_rot * 0.75), t_rot * 0.95 + 0.35, 0.42 + 0.25 * cos(t_rot * 0.55));
	} else if (shape_type == 7) {
		R = rot_xyz(0.38 + 0.38 * sin(t_rot * 0.72), t_rot * 0.95 + 0.25, 0.25 * cos(t_rot * 0.55));
	} else if (shape_type == 8) {
		R = rot_xyz(0.24 * sin(t_rot * 0.80) + 0.16, t_rot * 0.95, 0.26 * cos(t_rot * 0.65) + 0.12);
	} else if (shape_type == 9) {
		R = rot_xyz(0.42 + 0.40 * sin(t_rot * 0.75), t_rot * 0.95 + 0.35, 0.24 * cos(t_rot * 0.55));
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
		// 0. SILICA (Si) — 3D Triangular Pyramid, punchy light-blue glass (no rolling sheen)
		vec3 hp; vec3 hn_loc; float egap; float thick; int fidx;
		if (!hit_tetrahedron(ro, rd, hp, hn_loc, egap, thick, fidx)) {
			discard;
		}
		vec3 n_w = normalize(R * hn_loc);
		float ndotl = clamp((dot(n_w, light_dir) + 0.22) / 1.22, 0.0, 1.0);
		float ndoth = max(dot(n_w, half_vec), 0.0);
		float spec = pow(ndoth, 14.0) * 0.35;

		float f_bias = (float(fidx) - 1.5) * 0.045;
		float shade = (ndotl * 0.80 + f_bias + spec - 0.06) / 0.94;
		final_rgb = pal4(
			quantize_dither(shade, 4, 0.12, q_cell),
			vec3(0.055, 0.329, 0.686),
			vec3(0.125, 0.635, 0.961),
			vec3(0.478, 0.898, 1.000),
			vec3(0.929, 0.992, 1.000)
		);
		if (egap < 0.052) {
			final_rgb = (ndotl > 0.38) ? vec3(0.90, 0.985, 1.00) : vec3(0.04, 0.22, 0.52);
		}
		rim_hit = thick < 0.20;
	} else if (shape_type == 1) {
		// 1. FERRUM (Fe) — 3D Cube, punchy shiny silver-gray metallic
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
			vec3(0.118, 0.145, 0.196),
			vec3(0.298, 0.353, 0.431),
			vec3(0.576, 0.643, 0.729),
			vec3(0.835, 0.890, 0.945),
			vec3(0.976, 0.992, 1.000)
		);
		if (egap < 0.055) {
			final_rgb = (ndotl > 0.36) ? vec3(0.94, 0.98, 1.00) : vec3(0.08, 0.10, 0.14);
		}
		rim_hit = thick < 0.24;
	} else if (shape_type == 2) {
		// 2. OXA (O) — 3D Glossy Torus, purple-to-blue contrast gradient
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
			vec3(0.247, 0.055, 0.451),
			vec3(0.478, 0.125, 0.784),
			vec3(0.165, 0.322, 0.878),
			vec3(0.098, 0.620, 0.980),
			vec3(0.549, 0.922, 1.000)
		);
		if (gloss_spot > 0.44) {
			final_rgb = vec3(0.92, 0.985, 1.00);
		}
		rim_hit = abs(dot(n_w, rd_w)) < 0.38;
	} else if (shape_type == 3) {
		// 3. NDYMIUM (Nd) — 3D Double Pyramid (Rhombus), gray + rolling blue glass sheen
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
			vec3(0.133, 0.161, 0.212),
			vec3(0.322, 0.369, 0.439),
			vec3(0.588, 0.643, 0.718),
			vec3(0.847, 0.886, 0.933)
		);

		float refract_off = n_w.x * 0.16 - n_w.y * 0.12;
		float roll_pos = mod((hp.y * 0.88 + hp.x * 0.35 + refract_off) - t_sheen, 2.4) - 1.2;
		float blue_band = exp(-pow(abs(roll_pos) / 0.22, 2.0));
		float blue_core = exp(-pow(abs(roll_pos) / 0.09, 2.0));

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
		// 4. HYDRO (H) — 3D Matte Sphere, punchy blue-green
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
			vec3(0.020, 0.180, 0.278),
			vec3(0.027, 0.388, 0.486),
			vec3(0.055, 0.659, 0.655),
			vec3(0.247, 0.886, 0.776)
		);
		rim_hit = (tf - tn) < 0.44;
	} else if (shape_type == 5) {
		// 5. NEVUN (Ne) — 3D Pill (Capsule), light-reactive shiny green-yellow gradient (no sweeping sheen)
		vec3 hp; vec3 hn_loc; float thick;
		if (!hit_pill(ro, rd, hp, hn_loc, thick)) {
			discard;
		}
		vec3 n_w = normalize(R * hn_loc);
		float ndotl = clamp((dot(n_w, light_dir) + 0.16) / 1.16, 0.0, 1.0);
		float ndoth = max(dot(n_w, half_vec), 0.0);
		float wet_gloss = pow(ndoth, 9.0) * 0.44;
		float wet_glint = pow(ndoth, 26.0);
		float fresnel = pow(max(1.0 - abs(n_w.z), 0.0), 1.6);

		float shade = (ndotl * 0.80 + wet_gloss - fresnel * 0.14 - 0.04) / 0.94;
		final_rgb = pal5(
			quantize_dither(shade, 5, 0.16, q_cell),
			vec3(0.043, 0.255, 0.125), // #0b4120 deep emerald shadow
			vec3(0.098, 0.557, 0.196), // #198e32 rich green
			vec3(0.369, 0.855, 0.165), // #5eda2a vibrant lime green
			vec3(0.855, 0.953, 0.200), // #daf333 shiny yellow-green
			vec3(1.000, 0.988, 0.620)  // #fffc9e glossy pale yellow highlight
		);
		if (wet_glint > 0.44 && ndotl > 0.45) {
			final_rgb = vec3(0.99, 1.00, 0.86);
		}
		rim_hit = thick < 0.32;
	} else if (shape_type == 6) {
		// 6. AURUM (Au) — 3D Regular Dodecahedron, punchy gleaming metallic gold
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
			vec3(0.369, 0.157, 0.027),
			vec3(0.745, 0.392, 0.047),
			vec3(0.961, 0.686, 0.094),
			vec3(1.000, 0.878, 0.235),
			vec3(1.000, 0.973, 0.710)
		);
		if (egap < 0.044) {
			final_rgb = (ndotl > 0.36) ? vec3(1.00, 0.96, 0.65) : vec3(0.28, 0.11, 0.02);
		}
		rim_hit = thick < 0.26;
	} else if (shape_type == 7) {
		// 7. LITHIUM (Li) — 3D Wavy Hexagonal Pyramid, matte tarnished charcoal-mauve + waxy chalk-ash waves
		vec3 hp; vec3 hn_loc;
		if (!hit_hex_pyramid(ro, rd, hp, hn_loc)) {
			discard;
		}
		vec3 n_w = normalize(R * hn_loc);
		float ndotl = clamp((dot(n_w, light_dir) + 0.22) / 1.22, 0.0, 1.0);
		float ndoth = max(dot(n_w, half_vec), 0.0);
		float spec = pow(ndoth, 4.0) * 0.08;
		float wave = lithium_wave(hp);

		float shade = (ndotl * 0.64 + spec + wave * 0.26 + 0.02) / 0.96;
		final_rgb = pal5(
			quantize_dither(shade, 5, 0.14, q_cell),
			vec3(0.149, 0.110, 0.165), // #261c2a dark lithium-nitride charcoal-plum
			vec3(0.302, 0.255, 0.322), // #4d4152 tarnished slate-mauve
			vec3(0.502, 0.467, 0.514), // #807783 dull waxy mauve-ash
			vec3(0.710, 0.690, 0.718), // #b5b0b7 matte chalky-lilac gray
			vec3(0.863, 0.855, 0.867)  // #dcdadd soft chalky lithium crest (matte, zero chrome)
		);
		rim_hit = abs(dot(n_w, rd_w)) < 0.36;
	} else if (shape_type == 8) {
		// 8. NITROGEN (N) — 3D Curved Blobular Truncated Cone (no sharp edges), shiny yellow-orange liquid gradient
		vec3 hp; vec3 hn_loc;
		if (!hit_nitrogen(ro, rd, t_rot, hp, hn_loc)) {
			discard;
		}
		vec3 n_w = normalize(R * hn_loc);
		float ndotl = clamp((dot(n_w, light_dir) + 0.16) / 1.16, 0.0, 1.0);
		float ndoth = max(dot(n_w, half_vec), 0.0);
		float wet_gloss = pow(ndoth, 10.0) * 0.36;
		float wet_glint = pow(ndoth, 30.0);
		float fresnel = pow(max(1.0 - abs(n_w.z), 0.0), 1.6);

		float swirl = 0.5 + 0.5 * sin(hp.y * 5.0 + atan(hp.z, hp.x) * 2.0 - t_rot * 1.4);
		float shade = (ndotl * 0.82 + wet_gloss * 0.55 - fresnel * 0.14 + (swirl - 0.5) * 0.06 - 0.04) / 0.94;
		final_rgb = pal5(
			quantize_dither(shade, 5, 0.16, q_cell),
			vec3(0.451, 0.118, 0.024), // #731e06 deep burnt-orange shadow
			vec3(0.784, 0.275, 0.031), // #c84608 rich tangerine-orange
			vec3(0.976, 0.510, 0.055), // #f9820e punchy bright orange
			vec3(1.000, 0.784, 0.118), // #ffc81e vivid golden yellow
			vec3(1.000, 0.945, 0.451)  // #fff173 luminous lemon-yellow
		);
		if (wet_glint > 0.46 && ndotl > 0.55) {
			final_rgb = vec3(1.000, 0.988, 0.835); // #fffcd5 tight glossy highlight on lit peak only
		}
		rim_hit = abs(dot(n_w, rd_w)) < 0.38;
	} else if (shape_type == 9) {
		// 9. COPPER (Cu) — 3D Square Frustum, burnished metallic bronze
		vec3 hp; vec3 hn_loc; float egap; float thick;
		if (!hit_frustum(ro, rd, hp, hn_loc, egap, thick)) {
			discard;
		}
		vec3 n_w = normalize(R * hn_loc);
		vec3 p_w = R * hp;
		float ndotl = clamp((dot(n_w, light_dir) + 0.16) / 1.16, 0.0, 1.0);
		float ndoth = max(dot(n_w, half_vec), 0.0);
		float spec = pow(ndoth, 10.0) * 0.32;
		float grad = (p_w.x * light_dir.x + p_w.y * light_dir.y) * 0.14;

		float shade = (ndotl * 0.76 + spec + grad - 0.08) / 0.95;
		final_rgb = pal5(
			quantize_dither(shade, 5, 0.10, q_cell),
			vec3(0.184, 0.082, 0.039), // #2f150a deep aged bronze
			vec3(0.388, 0.180, 0.082), // #632e15 burnished bronze
			vec3(0.608, 0.318, 0.145), // #9b5125 rich copper-bronze
			vec3(0.808, 0.494, 0.259), // #ce7e42 warm gleaming bronze
			vec3(0.945, 0.741, 0.510)  // #f1bd82 champagne-bronze glint
		);
		if (egap < 0.048) {
			final_rgb = (ndotl > 0.36) ? vec3(0.96, 0.78, 0.55) : vec3(0.14, 0.06, 0.03);
		}
		rim_hit = thick < 0.24;
	} else if (shape_type == 10) {
		// 10. CYALITE (Cy) — 3D 8-Sided Crystal Shard, light purple & yellow + blocky angled white glass sheen
		vec3 hp; vec3 hn_loc; float egap; float thick;
		if (!hit_crystal_shard(ro, rd, hp, hn_loc, egap, thick)) {
			discard;
		}
		vec3 n_w = normalize(R * hn_loc);
		float ndotl = clamp((dot(n_w, light_dir) + 0.22) / 1.22, 0.0, 1.0);
		float ndoth = max(dot(n_w, half_vec), 0.0);
		float spec = pow(ndoth, 16.0);

		float grad = (-hp.y * 0.52 + n_w.x * 0.22 - n_w.y * 0.14) + 0.50;
		float shade = clamp(grad * 0.78 + ndotl * 0.24, 0.0, 0.9999);
		final_rgb = pal5(
			quantize_dither(shade, 5, 0.12, q_cell),
			vec3(0.396, 0.231, 0.686), // #653baf deep lavender shadow
			vec3(0.620, 0.443, 0.929), // #9e71ed light purple
			vec3(0.816, 0.690, 1.000), // #d0b0ff bright pastel lilac
			vec3(0.969, 0.875, 0.349), // #f7df59 luminous yellow
			vec3(1.000, 0.965, 0.620)  // #fff69e pale sunlit yellow
		);
		final_rgb = clamp(final_rgb * (0.78 + 0.28 * ndotl), 0.0, 1.0);

		vec2 block_p = (floor(q_cell * 0.5) * 2.0 * texel) / rad;
		float diag_pos = (block_p.x * 0.76 + block_p.y * 0.65) - mod(t_sheen * 0.72, 2.6) + 1.3;
		if (abs(diag_pos - 0.25) < 0.055) {
			final_rgb = mix(final_rgb, vec3(0.95, 0.97, 1.00), 0.65);
		}
		if (abs(diag_pos) < 0.13) {
			final_rgb = vec3(0.97, 0.99, 1.00);
		}
		if (egap < 0.044 && ndotl > 0.40) {
			final_rgb = vec3(1.00, 0.98, 0.85);
		}
		if (spec > 0.58) {
			final_rgb = vec3(1.00, 1.00, 1.00);
		}
		rim_hit = thick < 0.22;
	} else if (shape_type == 11) {
		// 11. XENON (Xe) — 3D Liquidy Ellipsoid, light-reactive purple-to-neon-green gradient + blocky complementary glass sheen
		vec3 hp; vec3 hn_loc;
		if (!hit_xenon(ro, rd, t_rot, hp, hn_loc)) {
			discard;
		}
		vec3 n_w = normalize(R * hn_loc);
		float ndotl = clamp((dot(n_w, light_dir) + 0.16) / 1.16, 0.0, 1.0);
		float ndoth = max(dot(n_w, half_vec), 0.0);
		float wet_gloss = pow(ndoth, 10.0) * 0.32;
		float spec = pow(ndoth, 20.0);
		float fresnel = pow(max(1.0 - abs(n_w.z), 0.0), 1.65);

		// Light-reactive smooth gradient: electric purple in shadow -> periwinkle -> sage-teal -> neon lime on star-lit side
		float grad_t = clamp((ndotl * 0.88 + wet_gloss - fresnel * 0.16 - 0.04) / 0.92, 0.0, 1.0);
		float smooth_t = quantize_dither(grad_t, 14, 0.24, q_cell) / 13.0;
		vec3 base_grad = smooth_grad5(smooth_t, xenon_color_0, xenon_color_1, xenon_color_2, xenon_color_3, xenon_color_4);

		float lit = 0.78 + 0.26 * ndotl;
		final_rgb = clamp(base_grad * lit, 0.0, 1.0);

		// Blocky diagonal glass sheen in a lighter complementary color to the local gradient
		vec3 comp_light = clamp((vec3(1.0) - base_grad) * 0.38 + vec3(0.62), 0.0, 1.0);
		vec3 comp_core = clamp((vec3(1.0) - base_grad) * 0.24 + vec3(0.76), 0.0, 1.0);
		vec2 block_p = (floor(q_cell * 0.5) * 2.0 * texel) / rad;
		float diag_pos = (block_p.x * 0.76 + block_p.y * 0.65) - mod(t_sheen * 0.72, 2.5) + 1.25;
		if (abs(diag_pos - 0.23) < 0.048) {
			final_rgb = mix(final_rgb, comp_light, 0.52);
		}
		if (abs(diag_pos) < 0.108) {
			final_rgb = mix(final_rgb, comp_core, 0.84);
		}
		if (spec > 0.50 && ndotl > 0.45) {
			final_rgb = mix(final_rgb, comp_core, 0.78);
		}
		rim_hit = abs(dot(n_w, rd_w)) < 0.38;
	} else if (shape_type == 12) {
		// 12. IRIDIUM (Ir) — 3D Thick Cylinder (height == diameter), punchy mint-indigo metallic
		vec3 hp; vec3 hn_loc; float egap; float thick;
		if (!hit_thick_cylinder(ro, rd, hp, hn_loc, egap, thick)) {
			discard;
		}
		vec3 n_w = normalize(R * hn_loc);
		vec3 p_w = R * hp;
		float ndotl = clamp((dot(n_w, light_dir) + 0.20) / 1.20, 0.0, 1.0);
		float ndoth = max(dot(n_w, half_vec), 0.0);
		float spec = pow(ndoth, 11.0) * 0.40;
		float grad = (p_w.x * light_dir.x + p_w.y * light_dir.y) * 0.14;

		float shade = (ndotl * 0.78 + spec + grad - 0.06) / 0.94;
		final_rgb = pal5(
			quantize_dither(shade, 5, 0.10, q_cell),
			vec3(0.102, 0.098, 0.302), // #1a194d deep indigo shadow
			vec3(0.145, 0.314, 0.510), // #255082 rich indigo-teal
			vec3(0.086, 0.725, 0.600), // #16b999 punchy saturated mint
			vec3(0.329, 0.961, 0.784), // #54f5c8 electric bright mint
			vec3(0.878, 1.000, 0.957)  // #e0fff4 mint-chrome highlight
		);
		if (egap < 0.055) {
			final_rgb = (ndotl > 0.34) ? vec3(0.68, 1.00, 0.90) : vec3(0.07, 0.07, 0.24);
		}
		rim_hit = thick < 0.26;
	} else if (shape_type == 13) {
		// 13. TITANIUM (Ti) — 3D Rectangular Prism, shiny silvery w/ warm highlights (IRL titanium)
		vec3 hp; vec3 hn_loc; float egap; float thick;
		if (!hit_rect_prism(ro, rd, hp, hn_loc, egap, thick)) {
			discard;
		}
		vec3 n_w = normalize(R * hn_loc);
		vec3 p_w = R * hp;
		float ndotl = clamp((dot(n_w, light_dir) + 0.18) / 1.18, 0.0, 1.0);
		float ndoth = max(dot(n_w, half_vec), 0.0);
		float spec = pow(ndoth, 12.0) * 0.38;
		float grad = (p_w.x * light_dir.x + p_w.y * light_dir.y) * 0.14;

		float shade = (ndotl * 0.78 + spec + grad - 0.08) / 0.95;
		final_rgb = pal5(
			quantize_dither(shade, 5, 0.10, q_cell),
			vec3(0.145, 0.149, 0.173), // #25262c cool gunmetal shadow
			vec3(0.337, 0.341, 0.369), // #56575e titanium gray
			vec3(0.616, 0.612, 0.616), // #9d9c9d bright brushed titanium
			vec3(0.878, 0.847, 0.792), // #e0d8ca warm silvery titanium
			vec3(1.000, 0.965, 0.886)  // #fff6e2 warm champagne-silver highlight
		);
		if (egap < 0.052) {
			final_rgb = (ndotl > 0.36) ? vec3(1.00, 0.96, 0.87) : vec3(0.10, 0.10, 0.12);
		}
		rim_hit = thick < 0.24;
	} else if (shape_type == 14) {
		// 14. AD (Ad) — 3D Pentagonal Prism, red metal w/ blue highlights
		vec3 hp; vec3 hn_loc; float egap; float thick;
		if (!hit_pentagonal_prism(ro, rd, hp, hn_loc, egap, thick)) {
			discard;
		}
		vec3 n_w = normalize(R * hn_loc);
		vec3 p_w = R * hp;
		float ndotl = clamp((dot(n_w, light_dir) + 0.18) / 1.18, 0.0, 1.0);
		float ndoth = max(dot(n_w, half_vec), 0.0);
		float spec = pow(ndoth, 9.0) * 0.48;
		float fresnel = pow(max(1.0 - abs(n_w.z), 0.0), 1.8);
		float grad = (p_w.x * light_dir.x + p_w.y * light_dir.y) * 0.12;

		float shade = (ndotl * 0.80 + grad - 0.06) / 0.94;
		final_rgb = pal4(
			quantize_dither(shade, 4, 0.10, q_cell),
			vec3(0.180, 0.027, 0.059), // #2e070f forged dark crimson
			vec3(0.431, 0.059, 0.118), // #6e0f1e deep metallic red
			vec3(0.718, 0.110, 0.188), // #b71c30 punchy red metal
			vec3(0.890, 0.227, 0.282)  // #e33a48 lit scarlet metal
		);

		float blue_hi = clamp(spec * 1.50 + fresnel * ndotl * 0.58, 0.0, 1.0);
		if (blue_hi > 0.30) {
			final_rgb = vec3(0.220, 0.569, 0.980); // #3891fa electric blue metal highlight
		}
		if (blue_hi > 0.50) {
			final_rgb = vec3(0.620, 0.890, 1.000); // #9ee3ff bright ice-blue glint
		}
		if (egap < 0.052) {
			final_rgb = (ndotl > 0.34) ? vec3(0.478, 0.835, 1.000) : vec3(0.12, 0.02, 0.05);
		}
		rim_hit = thick < 0.24;
	} else {
		// 15. URANIUM (Ur) — 3D Regular Icosahedron (20 faces), electric green
		vec3 hp; vec3 hn_loc; float egap; float thick;
		if (!hit_icosahedron(ro, rd, hp, hn_loc, egap, thick)) {
			discard;
		}
		vec3 n_w = normalize(R * hn_loc);
		vec3 p_w = R * hp;
		float ndotl = clamp((dot(n_w, light_dir) + 0.20) / 1.20, 0.0, 1.0);
		float ndoth = max(dot(n_w, half_vec), 0.0);
		float spec = pow(ndoth, 12.0) * 0.36;
		float grad = (p_w.x * light_dir.x + p_w.y * light_dir.y) * 0.12;

		float shade = (ndotl * 0.78 + spec + grad - 0.08) / 0.94;
		final_rgb = pal5(
			quantize_dither(shade, 5, 0.10, q_cell),
			vec3(0.020, 0.204, 0.082), // #053415 deep emerald shadow
			vec3(0.043, 0.510, 0.169), // #0b822b rich radioactive green
			vec3(0.118, 0.863, 0.290), // #1edc4a punchy electric green
			vec3(0.478, 1.000, 0.420), // #7aff6b blazing neon green
			vec3(0.890, 1.000, 0.816)  // #e3ffd0 electric green-white glint
		);
		if (egap < 0.044) {
			final_rgb = (ndotl > 0.34) ? vec3(0.78, 1.00, 0.72) : vec3(0.02, 0.16, 0.06);
		}
		rim_hit = thick < 0.24;
	}

	if (is_targeted && rim_hit) {
		final_rgb = target_highlight_color.rgb;
	}

	COLOR = vec4(final_rgb * v_modulate.rgb, v_modulate.a);
}
