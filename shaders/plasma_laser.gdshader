shader_type canvas_item;
render_mode unshaded;

uniform float canvas_width = 76.0;
uniform float beam_length = 1100.0;
uniform float pixel_size : hint_range(1.0, 4.0, 1.0) = 1.0;
uniform float beam_half_width : hint_range(4.0, 26.0) = 11.0;

// 0.0 = off, 1.0 = full blast, decays 1.0 -> 0.0 during brief pinch-off
uniform float fire_intensity : hint_range(0.0, 1.0) = 0.0;
// 1.0 when hitting an asteroid/enemy at beam tip
uniform float hit_active : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 1.0;

// Flowing Orange-Yellow-White Plasma Beam Palette
uniform vec4 col_core_white : source_color = vec4(1.00, 0.99, 0.86, 1.0);
uniform vec4 col_bright_yellow : source_color = vec4(1.00, 0.88, 0.24, 1.0);
uniform vec4 col_warm_orange : source_color = vec4(1.00, 0.50, 0.08, 1.0);
uniform vec4 col_deep_orange : source_color = vec4(0.86, 0.20, 0.04, 0.95);
uniform vec4 col_corona : source_color = vec4(0.62, 0.10, 0.02, 0.70);

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

float bayer4(vec2 p) {
	vec2 c = floor(mod(p, 4.0));
	float b0 = mod(floor(c.x * 0.5), 2.0);
	float b1 = mod(floor(c.y * 0.5), 2.0);
	float b2 = mod(c.x, 2.0);
	float b3 = mod(c.y, 2.0);
	float v = mod(b2 + b3, 2.0) * 8.0 + b3 * 4.0 + mod(b0 + b1, 2.0) * 2.0 + b1;
	return (v + 0.5) / 16.0;
}

vec4 blend_over(vec4 dst, vec4 src) {
	if (src.a <= 0.001) {
		return dst;
	}
	float out_a = src.a + dst.a * (1.0 - src.a);
	if (out_a <= 0.001) {
		return vec4(0.0);
	}
	vec3 out_rgb = (src.rgb * src.a + dst.rgb * dst.a * (1.0 - src.a)) / out_a;
	return vec4(out_rgb, out_a);
}

void fragment() {
	if (fire_intensity <= 0.005) {
		COLOR = vec4(0.0);
	} else {
		float ps = max(pixel_size, 1.0);
		float len_safe = max(beam_length, 4.0);

		vec2 cell = vec2(
			floor((UV.x * canvas_width) / ps),
			floor(((1.0 - UV.y) * len_safe) / ps)
		);
		float x_px = (cell.x + 0.5) * ps - canvas_width * 0.5;
		float d_px = (cell.y + 0.5) * ps; // 0 at turret muzzle, len_safe at beam tip
		float bayer = bayer4(cell);

		vec4 out_col = vec4(0.0);
		float t = TIME;

		// Rapidly scrolling orange-yellow plasma wave running FROM muzzle -> tip!
		float flow_fast = d_px * 0.055 - t * 28.0 + seed * 3.1;
		float flow_med  = d_px * 0.024 - t * 15.0 + seed * 5.7;
		float wave_grad = sin(flow_fast) * 0.5 + 0.5;          // 0..1 fast running plasma bands
		float surge_pkt = pow(sin(flow_med) * 0.5 + 0.5, 2.0); // travelling super-hot yellow-white energy surges

		// Subtle sinuous plasma core wobble
		float wobble = sin(d_px * 0.07 - t * 26.0) * 1.15 * fire_intensity;
		float ax = abs(x_px - wobble * 0.55);

		// Slight muzzle flare near d=0 and tip taper if not hitting a solid obstacle
		float muzzle_swell = exp(-d_px * 0.055) * 4.5;
		float tip_taper = (hit_active > 0.5) ? 1.0 : smoothstep(0.0, 22.0, len_safe - d_px);
		float hw = (beam_half_width + muzzle_swell) * fire_intensity * tip_taper * (0.86 + 0.22 * wave_grad);

		if (hw > 0.4 && ax <= hw + 5.0) {
			float norm_x = ax / max(hw, 0.5);

			// Shift radial color bands smoothly using the running orange-yellow gradient!
			// When wave_grad/surge_pkt peaks, bright yellow-white runs boldly across the beam;
			// in troughs, deep molten orange swells inward — giving a lively flowing orange-yellow gradient!
			float grad_shift = (wave_grad * 0.26 + surge_pkt * 0.24);
			float eff_r = norm_x - grad_shift * 0.55;

			vec4 bcol = vec4(0.0);
			if (eff_r < 0.22) {
				bcol = mix(col_bright_yellow, col_core_white, step(0.28, surge_pkt + (0.22 - eff_r) * 2.5));
			} else if (eff_r < 0.54) {
				// Flowing yellow-to-orange stepped gradient bands running through the beam
				float band = smoothstep(0.22, 0.54, eff_r);
				float dither_pick = step(bayer * 0.35 + 0.32, band + (1.0 - wave_grad) * 0.22);
				bcol = mix(col_bright_yellow, col_warm_orange, dither_pick);
			} else if (eff_r < 0.84) {
				bcol = mix(col_warm_orange, col_deep_orange, step(0.45, wave_grad));
			} else if (norm_x < 1.08) {
				// Crisp Bayer-dithered molten orange corona edge
				float edge_a = clamp((1.08 - norm_x) / 0.26, 0.0, 1.0);
				if (edge_a > bayer * 0.78) {
					bcol = col_corona;
				}
			}

			// Travelling diagonal bright plasma chevrons streaking along the core
			float chevron = sin((d_px - abs(x_px) * 1.4) * 0.11 - t * 34.0);
			if (chevron > 0.78 && norm_x < 0.62) {
				bcol = mix(bcol, col_core_white, 0.65);
			}

			out_col = blend_over(out_col, bcol);
		}

		// Muzzle plasma bloom right at d_px == 0
		float md = length(vec2(x_px, d_px - 2.0));
		float mr = (beam_half_width * 1.35) * fire_intensity;
		if (md < mr) {
			float mf = 1.0 - md / max(mr, 1.0);
			if (mf > bayer * 0.55) {
				vec4 mcol = (mf > 0.55) ? col_core_white : ((mf > 0.28) ? col_bright_yellow : col_warm_orange);
				out_col = blend_over(out_col, mcol);
			}
		}

		// Sizzling impact flare at beam tip when hitting a solid target
		if (hit_active > 0.5) {
			float id = length(vec2(x_px, len_safe - d_px));
			float ir = (beam_half_width * 1.75 + sin(t * 36.0) * 2.5) * fire_intensity;
			if (id < ir) {
				float ifac = 1.0 - id / max(ir, 1.0);
				if (ifac > bayer * 0.50) {
					vec4 icol = (ifac > 0.58) ? col_core_white : ((ifac > 0.30) ? col_bright_yellow : col_warm_orange);
					out_col = blend_over(out_col, icol);
				}
			}
		}

		COLOR = out_col;
	}
}
