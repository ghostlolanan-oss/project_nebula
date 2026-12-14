shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Single-Layer Interstellar Monochrome Black Hole - Unified 3D Lensed Disk
// Exact Schwarzschild null-geodesic raybending against ONE flat circular ring
// (y = 0): the accretion disk wraps smoothly across the front of the black hole
// and curves continuously over the top and bottom arches as one singular entity.
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(32.0, 1024.0, 2.0) = 260.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.22;
uniform float seed : hint_range(1.0, 100.0) = 21.4;
uniform float bh_radius : hint_range(0.10, 0.24, 0.005) = 0.145;
uniform float outline_width_px : hint_range(1.0, 8.0, 0.5) = 2.5;
uniform bool front_wraps_over_core = true; // true = front ribbon wraps across the horizon

group_uniforms Gargantua_Disk;
uniform float disk_speed : hint_range(-0.5, 0.5, 0.005) = 0.05;
uniform float disk_outer_radius : hint_range(0.35, 0.495, 0.005) = 0.49;
uniform float disk_tilt : hint_range(1.8, 6.0, 0.05) = 6;
uniform float string_count : hint_range(3.0, 12.0, 0.5) = 3.0;
uniform float string_sharpness : hint_range(1.2, 4.5, 0.1) = 2.3;
uniform float min_line_width_px : hint_range(1.5, 6.0, 0.25) = 6;
uniform float debris_amount : hint_range(0.0, 1.0, 0.05) = 0.45;
uniform float disk_luminosity : hint_range(1.0, 2.5, 0.05) = 1.0; // Raise to 1.35+ with HDR 2D Glow
uniform int octaves : hint_range(1, 4) = 3;
uniform bool should_dither = true;
uniform float dither_strength : hint_range(0.0, 0.15) = 0.055;

group_uniforms Palette_Monochrome;
uniform vec4 col_void : source_color = vec4(0.012, 0.012, 0.018, 1.00);    // #030305 pitch-black shadow
uniform vec4 mono_white : source_color = vec4(1.000, 1.000, 1.000, 1.00);  // #ffffff pure blazing white
uniform vec4 mono_silver : source_color = vec4(0.925, 0.945, 0.976, 1.00); // #ecf1f9 ice silver
uniform vec4 mono_mid : source_color = vec4(0.776, 0.808, 0.863, 0.98);    // #c6cedc bright mist grey
uniform vec4 mono_dark : source_color = vec4(0.604, 0.643, 0.714, 0.94);   // #9aa4b6 light slate
uniform vec4 mono_faint : source_color = vec4(0.443, 0.482, 0.557, 0.86);  // #717b8e soft outer sheen
uniform vec4 mono_bg : source_color = vec4(0.314, 0.353, 0.427, 0.76);     // #505a6d high-luminosity silver base

const float TWO_PI = 6.2831853;
const float B_CRIT = 2.5980762; // Exact Schwarzschild critical impact parameter (3*sqrt(3)/2 * r_s)

float rand(vec2 p) {
	return fract(sin(dot(p + vec2(seed * 1.51, seed * 2.33), vec2(127.1, 311.7))) * 43758.5453123);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);

	float a = rand(i);
	float b = rand(i + vec2(1.0, 0.0));
	float c = rand(i + vec2(0.0, 1.0));
	float d = rand(i + vec2(1.0, 1.0));

	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float val = 0.0;
	float amp = 0.5;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		if (i >= octaves) break;
		val += value_noise(p) * amp;
		p = rot * p * 2.02 + vec2(14.1, 19.7);
		amp *= 0.5;
	}
	return val;
}

vec2 rotate_uv(vec2 coord, float angle) {
	coord -= 0.5;
	float c = cos(angle);
	float s = sin(angle);
	coord = mat2(vec2(c, -s), vec2(s, c)) * coord;
	return coord + 0.5;
}

float bayer_2x2(vec2 cell) {
	vec2 c = mod(floor(cell), 2.0);
	return (c.x * 2.0 + c.y * 3.0 - 4.0 * c.x * c.y) * 0.25 - 0.375;
}

// Evaluates the single unified 3D equatorial Gargantua disk at a ray-plane crossing
// Returns vec2(body_mask, luminance)
vec2 eval_gargantua_hit(
	vec3 hit, vec3 v_dir, float disk_r_in, float disk_r_out,
	float world_scale, float px, float t
) {
	float r_hit = length(hit.xz);
	if (r_hit <= disk_r_in || r_hit >= disk_r_out) {
		return vec2(0.0);
	}

	float span = max(disk_r_out - disk_r_in, 0.25);
	float radial_pos = clamp((r_hit - disk_r_in) / span, 0.0, 1.0);
	float ang = atan(hit.z, hit.x);

	float inner_fade = smoothstep(disk_r_in, disk_r_in + min(0.42, span * 0.09), r_hit);
	float outer_fade = smoothstep(disk_r_out, disk_r_out - max(0.85, span * 0.16), r_hit);
	float body = inner_fade * outer_fade;

	float z_frac = (hit.z * hit.z) / max(r_hit * r_hit, 0.001);
	float sin_inc = clamp(abs(v_dir.y) / max(length(v_dir), 0.001), 0.20, 1.0);
	float foreshorten = mix(1.0, 1.0 / sin_inc, z_frac);
	float dnorm_px = (world_scale * px * foreshorten) / span;

	float omega = 0.82 + (1.0 - radial_pos) * 1.65;
	float sa = ang + t * TWO_PI * omega;

	vec2 dir1 = vec2(cos(sa), sin(sa));
	vec2 dir2 = vec2(cos(sa * 2.0), sin(sa * 2.0));
	float warp = fbm(dir1 * 1.80 + vec2(radial_pos * 3.6, -t * 0.60));

	// Primary silky light strings
	float freq_a = string_count;
	float cyc_a = radial_pos * freq_a - sa / TWO_PI + warp * 0.46;
	float dcyc_px_a = max(freq_a * dnorm_px, 0.002);
	float dist_px_a = abs(fract(cyc_a) - 0.5) / dcyc_px_a;
	float hw_px_a = max((0.48 / max(string_sharpness, 1.0)) / dcyc_px_a, min_line_width_px * 0.56);
	float strands_a = smoothstep(hw_px_a * 1.15, hw_px_a * 0.15, dist_px_a);

	// Secondary interleaved strings floored above min_line_width_px
	float freq_b = string_count * 1.50;
	float cyc_b = radial_pos * freq_b - (2.0 * sa) / TWO_PI - warp * 0.34 + 0.37;
	float dcyc_px_b = max(freq_b * dnorm_px, 0.002);
	float dist_px_b = abs(fract(cyc_b) - 0.5) / dcyc_px_b;
	float hw_px_b = max((0.42 / max(string_sharpness, 1.0)) / dcyc_px_b, min_line_width_px * 0.50);
	float strands_b = smoothstep(hw_px_b * 1.15, hw_px_b * 0.15, dist_px_b);

	float arc_len_a = smoothstep(0.18, 0.72, fbm(dir1 * 1.40 + vec2(radial_pos * 5.6, 3.3)));
	float arc_len_b = smoothstep(0.24, 0.76, fbm(dir2 * 1.30 + vec2(radial_pos * 8.2, -2.9)));

	// Stretched silver debris streaks
	vec2 deb_dir = vec2(cos(sa * 2.0), sin(sa * 2.0));
	float deb_raw = value_noise(deb_dir * 2.1 + vec2(radial_pos * 13.0 + warp * 1.9, t * 0.85));
	float debris = smoothstep(0.68, 0.91, deb_raw) * debris_amount;

	float inner_glue = smoothstep(0.24, 0.0, radial_pos) * 0.44;
	float strings = clamp(
		inner_glue
		+ max(strands_a * (0.32 + 0.88 * arc_len_a), strands_b * (0.26 + 0.84 * arc_len_b)) * 0.90
		+ debris * 0.42,
		0.0,
		1.25
	);

	// Relativistic Doppler beaming (approaching left side burns pure white)
	float doppler = clamp((-hit.x / max(r_hit, 0.1)) * (1.0 - radial_pos * 0.25) * 0.20, -0.12, 0.20);

	float lum = body * (1.0 - radial_pos * 0.38) * (0.34 + 0.86 * strings) + doppler * body;
	return vec2(body, lum);
}

vec4 mono_gradient_color(float lum) {
	if (lum > 0.74) {
		return mono_white;
	} else if (lum > 0.56) {
		return mono_silver;
	} else if (lum > 0.40) {
		return mono_mid;
	} else if (lum > 0.27) {
		return mono_dark;
	} else if (lum > 0.18) {
		return mono_faint;
	}
	return mono_bg;
}

void fragment() {
	vec2 cell = floor(UV * pixels);
	vec2 uv = (cell + 0.5) / pixels;
	vec2 uv_rot = rotate_uv(uv, rotation);

	vec2 rel = uv_rot - vec2(0.5);
	float d = length(rel);
	if (d > 0.495) {
		discard;
	}

	float px = 1.0 / pixels;
	float outline_r = outline_width_px / pixels;
	float photon_outer = bh_radius + outline_r;
	float dith = should_dither ? bayer_2x2(cell) * dither_strength : 0.0;
	float t = TIME * disk_speed;

	float world_scale = B_CRIT / max(bh_radius, 0.02);
	float disk_r_in = 1.72;
	float disk_r_out = max(disk_outer_radius * world_scale - 0.55, disk_r_in + 1.2);
	float r_bound = max(disk_r_out + 2.2, 12.0);

	float b = d * world_scale;
	if (b >= r_bound) {
		discard;
	}

	float sin_tilt = clamp(0.75 / max(disk_tilt, 1.0), 0.10, 0.55);
	float cos_tilt = sqrt(max(0.0, 1.0 - sin_tilt * sin_tilt));

	vec3 cam_fwd = vec3(0.0, -sin_tilt, -cos_tilt);
	vec3 cam_right = vec3(1.0, 0.0, 0.0);
	vec3 cam_up = vec3(0.0, cos_tilt, -sin_tilt);

	float z_entry = sqrt(max(0.0, r_bound * r_bound - b * b));
	vec3 p = (rel.x * world_scale) * cam_right + (-rel.y * world_scale) * cam_up - z_entry * cam_fwd;
	vec3 v = cam_fwd;

	vec3 h_vec = cross(p, v);
	float h2 = dot(h_vec, h_vec);

	float r2 = dot(p, p);
	float r = sqrt(r2);
	vec3 acc = -1.5 * h2 * p / (r2 * r2 * r);

	float front_body = 0.0;
	float front_lum = 0.0;
	float back_body = 0.0;
	float back_lum = 0.0;

	// Velocity-Verlet geodesic raymarch against the single equatorial disk (y = 0)
	for (int i = 0; i < 52; i++) {
		float v_len = max(length(v), 1.0);
		float dt = clamp(r * 0.17 / v_len, 0.045, 0.65);

		vec3 prev_p = p;
		p = p + v * dt + 0.5 * acc * (dt * dt);

		if ((prev_p.y > 0.0 && p.y <= 0.0) || (prev_p.y < 0.0 && p.y >= 0.0)) {
			float denom = prev_p.y - p.y;
			float frac = (abs(denom) > 0.00001) ? clamp(prev_p.y / denom, 0.0, 1.0) : 0.5;
			vec3 hit = mix(prev_p, p, frac);
			vec2 res = eval_gargantua_hit(hit, v, disk_r_in, disk_r_out, world_scale, px, t);

			if (res.x > 0.001) {
				if (dot(hit, cam_fwd) < 0.0) {
					if (res.x > front_body) {
						front_body = res.x;
						front_lum = res.y;
					}
				} else {
					if (res.x > back_body) {
						back_body = res.x;
						back_lum = res.y;
					}
				}
			}
		}

		r2 = dot(p, p);
		if (r2 < 1.04) {
			break;
		}

		r = sqrt(r2);
		vec3 next_acc = -1.5 * h2 * p / (r2 * r2 * r);
		v = v + 0.5 * (acc + next_acc) * dt;
		acc = next_acc;

		if (r > r_bound && dot(p, v) > 0.0) {
			break;
		}
	}

	bool front_visible = front_wraps_over_core && (front_body + dith * 0.70 >= 0.16);

	// Front-to-back 3D compositing: Near Disk -> Event Horizon & Photon Ring -> Far Lensed Disk
	if (d <= photon_outer) {
		if (front_visible) {
			vec4 col = mono_gradient_color(clamp(front_lum + dith, 0.0, 1.0));
			COLOR = vec4(col.rgb * disk_luminosity, col.a);
		} else if (d <= bh_radius) {
			COLOR = col_void;
		} else {
			COLOR = mono_white;
		}
	} else {
		float combined_body = max(front_body, back_body);
		if (combined_body + dith * 0.70 < 0.16) {
			discard;
		}

		float combined_lum = (back_body > 0.001)
			? mix(back_lum, max(front_lum, back_lum * 0.45), smoothstep(0.14, 0.55, front_body))
			: front_lum;

		vec4 col = mono_gradient_color(clamp(combined_lum + dith, 0.0, 1.0));
		COLOR = vec4(col.rgb * disk_luminosity, col.a);
	}
}