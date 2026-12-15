shader_type canvas_item;

// Drop-in 2.5D Top-Down Orbital Station Shader (Godot 4)
// Assign *_albedo.png to Sprite2D.texture (hframes=8, vframes=6, filter=NEAREST)
// Assign *_normal.png and *_height_rim.png below.

uniform sampler2D normal_sheet : filter_nearest;
uniform sampler2D height_rim_sheet : filter_nearest;

uniform vec2 star_light_dir = vec2(-0.707, -0.707); // normalized 2D world direction toward local star
uniform vec3 star_color : source_color = vec3(1.0, 0.93, 0.82);
uniform vec3 rim_color  : source_color = vec3(0.55, 0.80, 0.92);
uniform float light_elevation : hint_range(0.1, 1.0) = 0.45;
uniform float ambient_strength : hint_range(0.0, 1.0) = 0.42;
uniform float rim_strength : hint_range(0.0, 2.0) = 0.78;
uniform float emissive_boost : hint_range(0.5, 2.5) = 1.25;

void fragment() {
    vec4 alb = texture(TEXTURE, UV);
    if (alb.a < 0.5) {
        discard;
    }

    vec3 n_tex = texture(normal_sheet, UV).rgb * 2.0 - 1.0;
    // Sprite normal map encodes R=+X right, G=+Y screen-up (-Z), B=+Y_up toward camera
    vec3 N = normalize(vec3(n_tex.x, -n_tex.y, max(n_tex.z, 0.05)));

    vec3 data = texture(height_rim_sheet, UV).rgb;
    float y_height = data.r; // Normalized 3D Y elevation (0=chassis floor, 1=protruding top panels)
    float rim_mask = data.g; // Bevel slope + protruding Y-cliff rim mask
    float emissive = clamp((data.b - 0.5) * 2.0, 0.0, 1.0);

    vec3 L = normalize(vec3(star_light_dir.x, star_light_dir.y, light_elevation));
    float ndotl = clamp(dot(N, L), 0.0, 1.0);

    // Higher Y-axis mechanisms catch stronger star key & space back-rim light
    float height_weight = mix(0.35, 1.18, y_height);
    float key_rim  = pow(ndotl, 1.4) * rim_mask * height_weight * rim_strength;
    float back_rim = clamp(dot(N, normalize(vec3(-L.xy, 0.35))), 0.0, 1.0) * rim_mask * height_weight * 0.45;

    vec3 lit = alb.rgb * (ambient_strength + 0.85 * ndotl * star_color);
    lit += key_rim * star_color * 0.65 + back_rim * rim_color * 0.50;

    COLOR = vec4(mix(lit, alb.rgb * emissive_boost, emissive), 1.0);
}
