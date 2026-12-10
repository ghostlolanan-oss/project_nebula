shader_type canvas_item;
render_mode unshaded;

uniform sampler2D star_tex : filter_nearest, repeat_enable;
uniform vec2 viewport_size = vec2(1920.0, 1080.0);
uniform vec2 tile_size = vec2(1024.0, 1024.0);
uniform vec2 scroll_px = vec2(0.0, 0.0);
uniform float scale_factor = 1.0;
uniform float twinkle_speed = 2.4;
uniform float twinkle_amount = 0.22;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 screen_px = (UV * viewport_size) / max(scale_factor, 0.01);
	vec2 wrapped_px = mod(screen_px + scroll_px, tile_size);
	vec2 sample_uv = wrapped_px / tile_size;

	vec4 col = texture(star_tex, sample_uv);
	if (col.a <= 0.01) {
		discard;
	}

	// Group twinkle by 8x8 tile blocks so multi-pixel glint stars pulse as a single star
	vec2 cell = floor(wrapped_px / 8.0);
	float phase = hash21(cell) * 6.28318;
	float twinkle = 1.0 - twinkle_amount * (0.5 + 0.5 * sin(TIME * twinkle_speed + phase));
	col.rgb *= twinkle;

	COLOR = col;
}