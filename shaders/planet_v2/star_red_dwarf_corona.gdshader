shader_type canvas_item;
render_mode blend_mix;

// ============================================================================
// Red Dwarf In-Front Corona Overlay (Directly adapted from PixelPlanets StarFlares)
// Place on an overlay Sprite2D (z_index = 2, IN FRONT of star_red_dwarf.gdshader)
// Solid wavy white-yellow ring-like ejections rising continuously from the
// surface and expanding outward past the rim.
// ============================================================================

group_uniforms Pixel_And_Shape;
uniform float pixels : hint_range(32.0, 1024.0, 2.0) = 240.0;
uniform float rotation : hint_range(0.0, 6.283185) = 0.0;
uniform float seed : hint_range(1.0, 100.0) = 4.2;
uniform float time_speed : hint_range(0.0, 0.5, 0.005) = 0.04;
uniform bool should_dither = true;

group_uniforms PixelPlanets_Flares;
uniform float storm_width : hint_range(0.0, 0.45, 0.01) = 0.16;
uniform float storm_dither_width : hint_range(0.0, 0.25, 0.005) = 0.055;
uniform float scale : hint_range(0.2, 4.0, 0.05) = 1.6;
uniform float circle_amount : hint_range(1.5, 10.0, 0.5) = 2.0;
uniform float circle_scale : hint_range(0.2, 2.0, 0.05) = 1.25;
uniform float size : hint_range(2.0, 40.0, 0.5) = 8.0;
uniform int octaves : hint_range(1, 6) = 4;

group_uniforms Palette_White_Yellow;
uniform vec4 col_white : source_color = vec4(1.000, 0.996, 0.941, 1.0);  // #fffef0 solid hot white ring
uniform vec4 col_yellow : source_color = vec4(1.000, 0.898, 0.420, 1.0); // #ffe56b bright solar yellow ring

float rand(vec2 co) {
	co = mod(co, vec2(1.0, 1.0) * round(max(size, 2.0)));
	return fract(sin(dot(co.xy, vec2(12.9898, 78.233))) * 15.5453 * seed);
}

vec2 rotate_uv(vec2 vec, float angle) {
	vec -= vec2(0.5);
	float c = cos(angle);
	float s = sin(angle);
	vec *= mat2(vec2(c, -s), vec2(s, c));
	vec += vec2(0.5);
	return vec;
}

float circle(vec2 uv) {
	float invert = 1.0 / max(circle_amount, 1.0);

	if (mod(uv.y, invert * 2.0) < invert) {
		uv.x += invert * 0.5;
	}
	vec2 rand_co = floor(uv * circle_amount) / circle_amount;
	uv = mod(uv, invert) * circle_amount;

	float r = rand(rand_co);
	r = clamp(r, invert * 0.5, 1.0 - invert * 0.5);
	float circ = distance(uv, vec2(r));
	// Keep minimum radius floor (0.45..1.0) so rings always appear regardless of random seed
	float radius_rand = 0.45 + 0.55 * rand(rand_co * 1.5);
	return smoothstep(circ, circ + 0.5, invert * circle_scale * radius_rand);
}

float noise(vec2 coord) {
	vec2 i = floor(coord);
	vec2 f = fract(coord);

	float a = rand(i);
	float b = rand(i + vec2(1.0, 0.0));
	float c = rand(i + vec2(0.0, 1.0));
	float d = rand(i + vec2(1.0, 1.0));

	vec2 cubic = f * f * (3.0 - 2.0 * f);

	return mix(a, b, cubic.x) + (c - a) * cubic.y * (1.0 - cubic.x) + (d - b) * cubic.x * cubic.y;
}

float fbm(vec2 coord) {
	float value = 0.0;
	float scl = 0.5;

	for (int i = 0; i < 6; i++) {
		if (i >= octaves) break;
		value += noise(coord) * scl;
		coord *= 2.0;
		scl *= 0.5;
	}
	return value;
}

bool dither_check(vec2 cell) {
	return mod(cell.x + cell.y, 2.0) < 1.0;
}

void fragment() {
	vec2 cell = floor(UV * pixels);
	vec2 pixelized = (cell + 0.5) / pixels;

	bool dith = dither_check(cell);
	vec2 uv = rotate_uv(pixelized, rotation);

	// Distance from center (keep inside circular quad bounds)
	float d = distance(uv, vec2(0.5));
	if (d > 0.495) {
		discard;
	}

	// PixelPlanets StarFlares polar coordinate mapping for eternally outward-rising rings
	float angle = atan(uv.x - 0.5, uv.y - 0.5) * 0.4;
	vec2 circleUV = vec2(d, angle);

	float t = TIME * time_speed;
	float n = fbm(circleUV * size - t);
	float nc = circle(circleUV * scale - t + n);

	nc *= 1.5;
	float n2 = fbm(circleUV * size - t * 1.6 + vec2(100.0, 100.0));
	nc -= n2 * 0.1;

	// Solid wavy ring band via PixelPlanets double-threshold cutout
	// Exists cleanly from surface out past star_radius (up to d = (1.0 - storm_width) * 0.5 = 0.42)
	float a = 0.0;
	if (1.0 - d > nc) {
		if (nc > storm_width - storm_dither_width + d && (dith || !should_dither)) {
			a = 1.0;
		} else if (nc > storm_width + d) {
			a = 1.0;
		}
	}

	// Keep the very center clear so rings rise from the surface outward
	a *= step(n2 * 0.22, d);

	if (a < 0.5) {
		discard;
	}

	// Solid white-yellow ring coloring
	float interp = clamp(floor(n2 + nc), 0.0, 1.0);
	vec4 col = (interp >= 1.0) ? col_white : col_yellow;

	COLOR = vec4(col.rgb, a * col.a);
}