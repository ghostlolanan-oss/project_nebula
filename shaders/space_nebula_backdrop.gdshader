shader_type canvas_item;
render_mode unshaded;

uniform float pixel_resolution : hint_range(256.0, 2048.0, 1.0) = 1024.0;
uniform float seed = 1.0;
uniform float cloud_scale : hint_range(1.5, 8.0) = 3.4;
uniform float cloud_coverage : hint_range(0.2, 0.85) = 0.54;
uniform float dither_strength : hint_range(0.0, 1.0) = 0.78;
uniform float star_density : hint_range(0.0, 1.0) = 0.35;

uniform vec4 col_dust : source_color = vec4(0.133, 0.153, 0.220, 1.0);
uniform vec4 col_mid : source_color = vec4(0.212, 0.259, 0.369, 1.0);
uniform vec4 col_luminous : source_color = vec4(0.420, 0.522, 0.678, 1.0);
uniform vec4 col_core : source_color = vec4(0.740, 0.820, 0.920, 1.0);
uniform vec4 col_rift : source_color = vec4(0.082, 0.090, 0.125, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7) + vec2(seed * 19.3, seed * 7.1));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	mat2 rot = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		v += amp * noise(p);
		p = rot * p * 2.02 + vec2(13.7, 9.2);
		amp *= 0.5;
	}
	return v;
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

void fragment() {
	vec2 px = floor(UV * pixel_resolution);
	vec2 p_uv = (px + 0.5) / pixel_resolution;
	vec2 centered = (p_uv - 0.5) * 2.0;

	// Irregular circular silhouette mask so outer edges vanish cleanly before the square border
	float radial = length(centered);
	float edge_warp = (fbm(centered * 2.2 + vec2(seed * 2.1, seed * 4.3)) - 0.5) * 0.34;
	float mask = 1.0 - smoothstep(0.42, 0.96, radial + edge_warp);
	if (mask <= 0.01) {
		discard;
	}

	// Domain-warped FBM creates sweeping nebula arms and luminous gas folds
	vec2 q = centered * cloud_scale + vec2(seed * 5.7, seed * 3.1);
	vec2 warp = vec2(fbm(q + vec2(1.7, 9.2)), fbm(q + vec2(8.3, 2.8)));
	float cloud = fbm(q + warp * 1.45);

	// Narrow luminous filament ridge + dark cosmic dust lane cutting through
	float ridge = 1.0 - abs(fbm(q * 1.15 - warp * 0.85) * 2.0 - 1.0);
	ridge = pow(clamp(ridge, 0.0, 1.0), 3.0);
	float dust_lane = smoothstep(0.56, 0.76, fbm(q * 1.85 + vec2(4.1, 6.9)));

	float density = (cloud * 0.78 + ridge * 0.48 - dust_lane * 0.28) * mask;
	density += (cloud_coverage - 0.5) * 0.55;

	float b = bayer4(px);
	float dithered = density + (b - 0.5) * 0.16 * dither_strength;

	// Bayer-dithered outer alpha cutoff
	if (dithered < 0.22) {
		discard;
	}

	vec3 col;
	float alpha = 1.0;

	if (dust_lane > 0.62 && dithered < 0.56) {
		col = col_rift.rgb;
		alpha = 0.85;
	} else if (dithered < 0.38) {
		col = col_dust.rgb;
		alpha = smoothstep(0.20, 0.36, dithered);
	} else if (dithered < 0.58) {
		col = col_mid.rgb;
	} else if (dithered < 0.76) {
		col = col_luminous.rgb;
	} else {
		col = col_core.rgb;
	}

	// Subtle baked deep-space star dust inside the nebula clouds
	if (star_density > 0.01) {
		float st = hash21(px * 0.5 + vec2(17.3, 91.1));
		float thresh = 1.0 - (0.0022 * star_density);
		if (st > thresh) {
			float lum = smoothstep(thresh, 1.0, st);
			col = mix(col, col_core.rgb * 1.15, 0.45 + lum * 0.55);
			alpha = max(alpha, 0.75);
		}
	}

	COLOR = vec4(col, alpha);
}