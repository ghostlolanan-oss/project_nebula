
shader_type canvas_item;

uniform sampler2D surface_map : filter_nearest, repeat_enable;
uniform float rotation_offset = 0.0;
uniform vec2 pixel_resolution = vec2(128.0, 128.0);

void fragment() {
    vec2 pixel_uv = (
		floor(UV * pixel_resolution) + 0.5
	) / pixel_resolution;

vec2 p = (pixel_uv - vec2(0.5)) * 2.0;
	
    float r2 = dot(p, p);

    if (r2 > 1.0) {
        discard;
    }

    float z = sqrt(1.0 - r2);

    float longitude = atan(p.x, z) / TAU + rotation_offset;
    float latitude = asin(-p.y) / PI + 0.5;

    vec4 surface = texture(
        surface_map,
        vec2(longitude, latitude)
    );

    vec3 normal = normalize(vec3(p.x, -p.y, z));
    vec3 light_dir = normalize(vec3(-0.5, -0.3, 0.85));

    float lighting = max(dot(normal, light_dir), 0.0);
    float shade = 0.2 + 0.8 * lighting;

    COLOR = vec4(surface.rgb * shade, surface.a);
}
