shader_type canvas_item;

// ============================================================================
// PixelPlanets-Style Procedural Asteroid Shader for Godot 4 Polygon2D (v2)
// - Pixel-carved chunky silhouette (eliminates straight vector polygon edges)
// - Rotated + hex-staggered Voronoi craters + zoom-aware dither fade (no grid moire)
// - Border rules: crater no-spawn margin + radial limb foreshortening warp
// - Interactive 2D crater lighting under RigidBody2D spin + optional TIME rolling
// ============================================================================

group_uniforms Pixelation_And_Palette;
// World pixels per art pixel. At 4.0, a radius-90 asteroid is ~45 art pixels wide
// and a radius-43 split chunk is ~22 art pixels wide with identical texel density.
uniform float pixel_size : hint_range(1.0, 12.0, 0.5) = 4.0;
uniform sampler2D color_ramp : source_color, filter_nearest, repeat_disable;
uniform int color_steps : hint_range(2, 12) = 5;

group_uniforms Silhouette_And_Borders;
// How jagged/chunky the pixel-carved outer border is inside the Polygon2D margin
uniform float edge_roughness : hint_range(0.0, 0.35) = 0.18;
// Thickness of dark pixel-art rim along the carved silhouette (in normalized edge units)
uniform float outline_width : hint_range(0.0, 0.12) = 0.045;
// Max fraction of asteroid radius where new crater centers are allowed to spawn
uniform float crater_border_limit : hint_range(0.35, 0.85) = 0.66;
// Foreshortening warp near the rim (squashes craters into perspective ellipses)
uniform float border_warp_strength : hint_range(0.0, 1.4) = 0.65;

group_uniforms Surface_And_Craters;
uniform float noise_scale : hint_range(0.005, 0.12) = 0.022;
uniform int fbm_octaves : hint_range(2, 6) = 4;
uniform float domain_warp : hint_range(0.0, 0.8) = 0.25;
uniform float crater_depth : hint_range(0.0, 2.0) = 0.95;
uniform float rim_height : hint_range(0.0, 1.0) = 0.42;
uniform float micro_crater_mix : hint_range(0.0, 0.6) = 0.22;

group_uniforms Lighting_And_Animation;
uniform float bump_strength : hint_range(0.5, 14.0) = 6.2;
uniform float dome_curvature : hint_range(0.0, 1.5) = 0.60;
uniform float light_elevation : hint_range(0.15, 1.5) = 0.55;
uniform float dither_strength : hint_range(0.0, 0.35) = 0.12;
uniform float light_border_1 : hint_range(0.05, 0.65) = 0.26;
uniform float light_border_2 : hint_range(0.35, 0.95) = 0.72;
uniform float edge_darkening : hint_range(0.0, 0.85) = 0.30;
uniform float specular_boost : hint_range(0.0, 0.6) = 0.0;
// Optional PixelPlanets-style 3D surface rolling (0.0 = locked to spinning RigidBody2D)
uniform float time_speed : hint_range(-1.5, 1.5) = 0.0;

// ============================================================================
// Per-Instance Uniforms (6 of 16 max; randomized per asteroid in asteroid.gd)
// ============================================================================
instance uniform float seed = 1.0;
instance uniform float asteroid_radius = 90.0;
instance uniform float crater_density : hint_range(0.0, 1.0) = 0.46;
instance uniform float crater_scale : hint_range(0.006, 0.06) = 0.017;
instance uniform float roughness : hint_range(0.25, 0.85) = 0.54;
instance uniform float light_angle = -0.785398;

varying vec2 v_local_pos;
varying vec2 v_light_dir_local;
varying vec2 v_edge_uv;
varying vec4 v_modulate;

mat2 rot2d(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, s), vec2(-s, c));
}

float hash12(vec2 p, float s) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031 + vec3(s * 0.137, s * 0.293, s * 0.419));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p, float s) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973) + vec3(s * 0.173, s * 0.311, s * 0.487));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float value_noise(vec2 p, float s) {
	vec2 i = floor(p);
	vec2 f = fract(p);

	float a = hash12(i, s);
	float b = hash12(i + vec2(1.0, 0.0), s);
	float c = hash12(i + vec2(0.0, 1.0), s);
	float d = hash12(i + vec2(1.0, 1.0), s);

	vec2 cubic = f * f * (3.0 - 2.0 * f);
	return mix(a, b, cubic.x)
		+ (c - a) * cubic.y * (1.0 - cubic.x)
		+ (d - b) * cubic.x * cubic.y;
}

float rock_fbm(vec2 p, float s, float rgh, int oct) {
	float total = 0.0;
	float amp = 0.5;
	float norm = 0.0;
	// Pre-rotate octave 0 so lattice never aligns with screen X/Y axes
	vec2 q = rot2d(0.645 + s * 0.37) * p;

	for (int i = 0; i < 6; i++) {
		if (i >= oct) {
			break;
		}
		total += value_noise(q, s + float(i) * 3.17) * amp;
		norm += amp;
		q = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * q;
		amp *= rgh;
	}
	return total / max(norm, 0.0001);
}

// ----------------------------------------------------------------------------
// Hex-Staggered, Seed-Rotated Voronoi Craters (Parabolic Bowl + Raised Rim)
// Eliminates horizontal/vertical crater rows and blocks spawns near borders.
// ----------------------------------------------------------------------------
vec2 crater_layer(vec2 p, float s, float c_dens, float r_h, float max_cell_r_sq, bool clip_border) {
	float base_row = floor(p.y);
	float best_height = 0.0;
	float best_cavity = 0.0;

	for (int gy = -1; gy <= 1; gy++) {
		float row = base_row + float(gy);
		// Alternating 0.5-cell brick stagger breaks up orthogonal grid alignment
		float row_offset = fract(row * 0.5);
		float base_col = floor(p.x - row_offset);

		for (int gx = -1; gx <= 1; gx++) {
			float col = base_col + float(gx);
			vec2 cell_id = vec2(col, row);

			float spawn = hash12(cell_id + vec2(17.3, 9.1), s);
			if (spawn > c_dens) {
				continue;
			}

			vec2 pt = 0.20 + 0.60 * hash22(cell_id, s);
			vec2 center_p = vec2(col + row_offset, row) + pt;

			// Border rule: skip craters whose center falls too close to the asteroid rim
			if (clip_border && dot(center_p, center_p) > max_cell_r_sq) {
				continue;
			}

			float r_c = mix(0.22, 0.40, hash12(cell_id + vec2(41.7, 23.9), s));
			float dist = length(center_p - p);
			float u = dist / r_c;

			if (u < 1.65) {
				float bowl = (u < 1.0) ? -(1.0 - u * u) : 0.0;
				float rim_dist = (u - 1.0) / 0.22;
				float rim = r_h * exp(-(rim_dist * rim_dist)) * smoothstep(0.35, 0.80, u);
				float h = bowl + rim;

				if (h < best_height) {
					best_height = h;
				} else if (h > 0.0 && best_height >= -0.05) {
					best_height = max(best_height, h);
				}
				best_cavity = max(best_cavity, clamp(-bowl, 0.0, 1.0));
			}
		}
	}
	return vec2(best_height, best_cavity);
}

// ----------------------------------------------------------------------------
// Composite Heightfield Evaluator (FBM Rock + Border-Warped Voronoi Craters)
// Returns vec3(total_height, base_rock_albedo, crater_cavity_ao)
// ----------------------------------------------------------------------------
vec3 evaluate_surface(
	vec2 q_pos,
	float q_edge_t,
	float edge_cutoff,
	float s,
	float c_dens,
	float c_scale,
	float rgh,
	float a_rad,
	float roll_x
) {
	// Radial foreshortening warp near borders: stretches lookup radially so
	// craters compress into perspective ellipses hugging the asteroid curve.
	float r_norm = clamp(q_edge_t / max(edge_cutoff, 0.1), 0.0, 1.0);
	float warp_factor = 1.0 + (r_norm * r_norm) * border_warp_strength;
	vec2 dome_pos = q_pos * warp_factor + vec2(roll_x, 0.0);

	vec2 n_pos = dome_pos * noise_scale;
	vec2 warp = vec2(
		value_noise(n_pos * 1.35 + vec2(5.2, 1.3), s + 11.0),
		value_noise(n_pos * 1.35 + vec2(9.7, 4.1), s + 19.0)
	) - 0.5;

	float crags = rock_fbm(n_pos + warp * domain_warp, s, rgh, fbm_octaves);

	// Rotate crater lattice per seed so craters never align to X/Y axes
	mat2 c_rot_macro = rot2d(s * 1.61803 + 0.42);
	mat2 c_rot_micro = rot2d(s * 2.71828 + 1.15);

	// Convert border limit radius into stretched crater-cell units
	bool clip_border = abs(time_speed) < 0.001;
	float max_r_warped = a_rad * crater_border_limit * (1.0 + crater_border_limit * crater_border_limit * border_warp_strength);
	float max_cell_macro_sq = pow(max_r_warped * c_scale, 2.0);
	float max_cell_micro_sq = pow(max_r_warped * (c_scale * 2.05), 2.0);

	vec2 p_macro = c_rot_macro * (dome_pos * c_scale) + warp * 0.10;
	vec2 c_macro = crater_layer(p_macro, s + 31.0, c_dens, rim_height, max_cell_macro_sq, clip_border);

	vec2 c_micro = vec2(0.0);
	if (micro_crater_mix > 0.01) {
		vec2 p_micro = c_rot_micro * (dome_pos * (c_scale * 2.05));
		c_micro = crater_layer(p_micro, s + 73.0, c_dens * 0.55, rim_height * 0.55, max_cell_micro_sq, clip_border);
	}

	// Smoothly taper crater relief before the jagged carved border so no rim clips
	float border_fade = 1.0 - smoothstep(crater_border_limit * 0.92, edge_cutoff - 0.05, q_edge_t);
	float craters = (c_macro.x + c_micro.x * micro_crater_mix) * border_fade;
	float cavity_ao = clamp((c_macro.y + c_micro.y * micro_crater_mix) * border_fade, 0.0, 1.0);

	float height = crags * 0.75 + craters * crater_depth;
	return vec3(height, crags, cavity_ao);
}

// ----------------------------------------------------------------------------
// Snap Polygon2D's continuous radial UV.x onto the quantized art-pixel center
// ----------------------------------------------------------------------------
float quantize_edge_t(vec2 q_pos, vec2 local_pos, float edge_t) {
	vec2 dx_p = dFdx(local_pos);
	vec2 dy_p = dFdy(local_pos);
	float det = dx_p.x * dy_p.y - dx_p.y * dy_p.x;
	if (abs(det) < 1e-6) {
		return edge_t;
	}
	vec2 dp = q_pos - local_pos;
	vec2 ds = vec2(
		(dy_p.y * dp.x - dy_p.x * dp.y) / det,
		(-dx_p.y * dp.x + dx_p.x * dp.y) / det
	);
	float q_t = edge_t + dFdx(edge_t) * ds.x + dFdy(edge_t) * ds.y;
	return clamp(q_t, max(edge_t - 0.12, 0.0), edge_t + 0.12);
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25;
}

void vertex() {
	v_local_pos = VERTEX;
	v_edge_uv = UV;
	v_modulate = COLOR;

	// Project world-space star direction into unscaled local polygon space
	// so crater lighting stays anchored to the star as the asteroid spins.
	vec2 l_world = vec2(cos(light_angle), sin(light_angle));
	vec2 axis_x = normalize(MODEL_MATRIX[0].xy);
	vec2 axis_y = normalize(MODEL_MATRIX[1].xy);
	v_light_dir_local = normalize(vec2(dot(l_world, axis_x), dot(l_world, axis_y)));
}

void fragment() {
	// 1. Uniform Local-Space Pixelation
	float texel = max(pixel_size, 0.5);
	vec2 q_cell = floor(v_local_pos / texel);
	vec2 q_pos = (q_cell + 0.5) * texel;

	// 2. Exact Quantized Border Distance (0.0 at center -> 1.0 at Polygon2D border)
	// Falls back to radial distance if previewed in editor before _ready() runs.
	float q_edge_t = (v_edge_uv.y > 0.5)
		? quantize_edge_t(q_pos, v_local_pos, v_edge_uv.x)
		: (length(q_pos) / max(asteroid_radius, 1.0));

	// 3. Pixel-Carved Organic Chunk Silhouette (eliminates sharp straight polygon edges)
	float edge_noise = rock_fbm(q_pos * (noise_scale * 1.15), seed + 5.7, 0.55, 3);
	float edge_cutoff = clamp(0.87 + (edge_noise - 0.5) * edge_roughness, 0.68, 0.96);
	if (q_edge_t > edge_cutoff) {
		discard;
	}

	// 4. Centered Finite-Difference Heightfield Sampling (axis-unbiased normals)
	float roll_x = TIME * time_speed * 20.0;
	vec3 surf_c = evaluate_surface(q_pos, q_edge_t, edge_cutoff, seed, crater_density, crater_scale, roughness, asteroid_radius, roll_x);
	float h_px = evaluate_surface(q_pos + vec2(texel, 0.0), q_edge_t, edge_cutoff, seed, crater_density, crater_scale, roughness, asteroid_radius, roll_x).x;
	float h_nx = evaluate_surface(q_pos - vec2(texel, 0.0), q_edge_t, edge_cutoff, seed, crater_density, crater_scale, roughness, asteroid_radius, roll_x).x;
	float h_py = evaluate_surface(q_pos + vec2(0.0, texel), q_edge_t, edge_cutoff, seed, crater_density, crater_scale, roughness, asteroid_radius, roll_x).x;
	float h_ny = evaluate_surface(q_pos - vec2(0.0, texel), q_edge_t, edge_cutoff, seed, crater_density, crater_scale, roughness, asteroid_radius, roll_x).x;
	vec2 grad = vec2(h_px - h_nx, h_py - h_ny) * 0.5 * bump_strength;

	// 5. 2.5D Dome Curvature + Interactive Directional Starlight
	float r_norm = clamp(q_edge_t / max(edge_cutoff, 0.1), 0.0, 1.0);
	vec2 radial_dir = (length(q_pos) > 0.001) ? normalize(q_pos) : vec2(0.0);
	vec2 dome_xy = radial_dir * (r_norm * dome_curvature);
	vec3 normal = normalize(vec3(-grad.x + dome_xy.x, -grad.y + dome_xy.y, 1.0));

	vec3 light_dir = normalize(vec3(v_light_dir_local, light_elevation));
	float ndotl = clamp(dot(normal, light_dir), 0.0, 1.0);

	vec3 half_vec = normalize(light_dir + vec3(0.0, 0.0, 1.0));
	float spec = pow(clamp(dot(normal, half_vec), 0.0, 1.0), 12.0) * specular_boost;

	// 6. Shading Composition + Crater Cavity AO + Pixel-Art Rim Outline
	float raw_shade = ndotl * 0.80 + surf_c.y * 0.20 + spec;
	raw_shade -= surf_c.z * 0.22 * crater_depth;
	raw_shade -= smoothstep(0.55, 1.0, r_norm) * edge_darkening;

	// Crisp 1-texel dark pixel outline along the carved border (slightly lit on star side)
	if (q_edge_t > edge_cutoff - outline_width) {
		float rim_lit = clamp(dot(radial_dir, v_light_dir_local) * 0.5 + 0.5, 0.0, 1.0);
		raw_shade *= mix(0.35, 0.72, rim_lit);
	}

	float contrast_shade = smoothstep(light_border_1 * 0.5, light_border_2 + 0.20, raw_shade);
	contrast_shade = clamp(mix(raw_shade, contrast_shade, 0.60), 0.0, 1.0);

	// 7. Zoom-Aware Ordered Dithering (fades out when zoomed far away to prevent moire)
	float world_per_screen = max(length(fwidth(v_local_pos)) * 0.7071, 0.0001);
	float screen_px_per_texel = texel / world_per_screen;
	float zoom_dither_fade = smoothstep(1.15, 2.5, screen_px_per_texel);

	float dither_offset = (bayer_2x2(q_cell) - 0.375) * dither_strength * zoom_dither_fade;
	float dithered = clamp(contrast_shade + dither_offset, 0.0, 1.0);

	float step_idx = min(floor(dithered * float(color_steps)), float(color_steps - 1));
	float ramp_u = (step_idx + 0.5) / float(color_steps);
	vec4 ramp_color = texture(color_ramp, vec2(ramp_u, 0.5));

	COLOR = vec4(ramp_color.rgb * v_modulate.rgb, ramp_color.a * v_modulate.a);
}