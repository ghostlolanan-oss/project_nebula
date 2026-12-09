shader_type canvas_item;

// ============================================================================
// Pixel-Art Shaded Resource Chunk Shader
// - shape_type 0: Circular Blue Orb (deep navy-blue -> cobalt -> ice cyan)
// - shape_type 1: Cubic / Pentagonal Silver-Gray Ore (dark navy -> slate -> silver)
// - Directional starlight under RigidBody2D spin + 1x1 PixelPlanets dithering
// ============================================================================

group_uniforms Resource_Style;
// 0 = Circular Blue, 1 = Cubic / Pentagonal Silver-Gray (Dark Navy)
uniform int shape_type : hint_range(0, 1) = 0;
uniform float art_pixel_world : hint_range(1.0, 8.0, 0.5) = 2.0;
uniform float dither_band_width : hint_range(0.0, 0.45) = 0.22;
uniform float light_elevation : hint_range(0.15, 1.5) = 0.58;

group_uniforms Circular_Blue_Palette;
uniform vec4 blue_shadow : source_color = vec4(0.086, 0.149, 0.259, 1.0);    // #162642
uniform vec4 blue_mid : source_color = vec4(0.176, 0.431, 0.710, 1.0);       // #2D6EB5
uniform vec4 blue_highlight : source_color = vec4(0.486, 0.878, 1.000, 1.0); // #7CE0FF

group_uniforms Silver_Navy_Palette;
uniform vec4 silver_shadow : source_color = vec4(0.082, 0.118, 0.188, 1.0);    // #151E30 (Dark Navy)
uniform vec4 silver_mid : source_color = vec4(0.322, 0.384, 0.478, 1.0);       // #52627A (Steel Slate)
uniform vec4 silver_highlight : source_color = vec4(0.769, 0.820, 0.878, 1.0); // #C4D1E0 (Silver Gray)

group_uniforms Tether_Target_Highlight;
uniform bool is_targeted = false;
uniform vec4 target_highlight_color : source_color = vec4(0.224, 1.0, 0.478, 1.0); // #39FF7A

// Driven per-chunk by resource_chunk.gd
uniform float seed = 1.0;
uniform float chunk_radius = 13.0;
uniform float light_angle = -0.785398;

varying vec2 v_local_pos;
varying vec2 v_light_dir_local;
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

// Regular N-gon signed distance (r_norm <= 1.0 is inside)
float polygon_radial_dist(vec2 p, int sides, float rot_angle) {
	vec2 q = rot2d(rot_angle) * p;
	float a = atan(q.y, q.x) + 3.14159265;
	float slice = 6.2831853 / float(sides);
	float d = cos(floor(0.5 + a / slice) * slice - a) * length(q);
	return d;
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

	vec3 normal = vec3(0.0, 0.0, 1.0);
	float edge_t = 0.0;
	float spec = 0.0;
	float facet_bias = 0.0;

	if (shape_type == 0) {
		// ----------------------------------------------------------------
		// 0. CIRCULAR BLUE ORB (Spherical 3D normal + crisp specular glint)
		// ----------------------------------------------------------------
		edge_t = length(q_pos) / rad;
		if (edge_t > 1.0) {
			discard;
		}
		float z = sqrt(max(0.06, 1.0 - edge_t * edge_t));
		normal = normalize(vec3((q_pos / rad) * 1.15, z));

		vec3 light_dir = normalize(vec3(v_light_dir_local, light_elevation));
		vec3 half_vec = normalize(light_dir + vec3(0.0, 0.0, 1.0));
		spec = pow(max(dot(normal, half_vec), 0.0), 14.0) * 0.28;
	} else {
		// ----------------------------------------------------------------
		// 1. CUBIC / PENTAGONAL SILVER-GRAY ORE (Faceted 3D crystal faces)
		// ----------------------------------------------------------------
		bool is_pentagon = hash12(vec2(seed, 3.7), seed) > 0.5;
		int sides = is_pentagon ? 5 : 6; // 6-sided hexagon = isometric cube silhouette; 5 = pentagon
		float poly_rot = hash12(vec2(seed, 9.1), seed) * 6.2831853;

		edge_t = polygon_radial_dist(q_pos / rad, sides, poly_rot);
		if (edge_t > 0.94) {
			discard;
		}

		// Inner flat crown + angled outer crystal/cube facets
		vec2 rq = rot2d(poly_rot) * (q_pos / rad);
		float a = atan(rq.y, rq.x) + 3.14159265;
		float slice = 6.2831853 / float(sides);
		float sector_idx = floor((a + slice * 0.5) / slice);
		float face_angle = sector_idx * slice - 3.14159265 - poly_rot;

		if (edge_t < 0.44) {
			// Flat top crown table
			normal = normalize(vec3(0.10, -0.10, 1.0));
			facet_bias = 0.06;
		} else {
			// Crisp beveled side faces catching directional light independently
			vec2 face_dir = vec2(cos(face_angle), sin(face_angle));
			normal = normalize(vec3(face_dir * 0.88, 0.72));
			facet_bias = (hash12(vec2(sector_idx, seed), seed + 5.2) - 0.5) * 0.12;
		}
	}

	// Directional starlight shading
	vec3 light_dir = normalize(vec3(v_light_dir_local, light_elevation));
	float ndotl = clamp((dot(normal, light_dir) + 0.18) / 1.18, 0.0, 1.0);
	float shade = clamp(ndotl + facet_bias + spec, 0.0, 0.9999);

	// 3-stop PixelPlanets 1x1 checkerboard dithering
	float scaled = shade * 2.0;
	float base_idx = floor(scaled);
	float frac = fract(scaled);
	float checker = mod(q_cell.x + q_cell.y, 2.0);
	float half_d = dither_band_width * 0.5;

	float tone_idx = base_idx;
	if (frac > 0.5 + half_d) {
		tone_idx = base_idx + 1.0;
	} else if (frac > 0.5 - half_d) {
		tone_idx = base_idx + checker;
	}
	tone_idx = clamp(tone_idx, 0.0, 2.0);

	vec3 c_shadow = (shape_type == 0) ? blue_shadow.rgb : silver_shadow.rgb;
	vec3 c_mid = (shape_type == 0) ? blue_mid.rgb : silver_mid.rgb;
	vec3 c_high = (shape_type == 0) ? blue_highlight.rgb : silver_highlight.rgb;

	vec3 final_rgb = (tone_idx < 0.5) ? c_shadow : ((tone_idx < 1.5) ? c_mid : c_high);

	// 1-texel neon-green outline when targeted by the player's tether
	float rim_cutoff = (shape_type == 0) ? (1.0 - texel / rad) : (0.94 - texel / rad);
	if (is_targeted && edge_t > rim_cutoff) {
		final_rgb = target_highlight_color.rgb;
	}

	COLOR = vec4(final_rgb * v_modulate.rgb, v_modulate.a);
}