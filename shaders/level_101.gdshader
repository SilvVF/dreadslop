
shader_type sky;

uniform samplerCube source_panorama : filter_linear, source_color;
uniform float exposure : hint_range(0.0, 5.0) = 1.0;

uniform vec3 zenith_color : source_color = vec3(0.20, 0.28, 0.36);
uniform vec3 horizon_color : source_color = vec3(0.48, 0.43, 0.37);

void sky() {
    vec3 direction = normalize(EYEDIR);

    // Atmospheric gradient.
    float height = clamp(direction.y * 0.5 + 0.5, 0.0, 1.0);
    vec3 background = mix(horizon_color, zenith_color, height);

    // Sample the cubemap, including its transparency.
    vec4 sample_color = texture(source_panorama, direction);

    // Composite the sky texture over the atmospheric gradient.
    COLOR = mix(background, sample_color.rgb, sample_color.a) * exposure;
}
