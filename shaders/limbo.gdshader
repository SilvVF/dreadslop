shader_type spatial;
render_mode cull_disabled, specular_disabled, unshaded, blend_add, depth_draw_never;

// Shape
uniform float radius = 24.0;
uniform float fan_angle_deg = 250.0;
uniform int lobe_count = 7;
uniform float lobe_height = 1.4;
uniform float peak_height = 1.2;
uniform float hill_falloff = 2.0;
uniform float side_lift = 1.0;
uniform float orb_lift = 0.0;          // set from the orb script

// Pleats
uniform int pleats = 70;
uniform float pleat_depth = 0.10;
uniform float irregularity = 0.6;
uniform float wobble = 0.5;
uniform float wobble_freq = 14.0;

// Waves
uniform float wave_height = 0.25;      // keep small if she walks on the cloth
uniform float wave_length = 5.0;       // distance between crests
uniform float wave_speed = 1.2;        // crests travel outward
uniform float ripple_height = 0.08;    // small side-to-side flutter
uniform float ripple_speed = 1.5;
uniform float wave_shimmer = 0.35;     // how much waves brighten/darken the folds

// Look
uniform vec3 glow_color : source_color = vec3(0.45, 0.8, 1.0);
uniform float glow_strength = 1.6;
uniform float glow_falloff = 2.0;
uniform float valley_contrast = 2.5;
uniform float lobe_valley = 0.1;
uniform float cutoff = 0.01;

varying vec2 v_pos;
varying float v_wave;

float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float noise1(float x) {
    float i = floor(x);
    float f = fract(x);
    f = f * f * (3.0 - 2.0 * f);
    return mix(hash(i), hash(i + 1.0), f);
}

float fold_phase(float rel, float t, float u) {
    float n = noise1(rel * float(pleats) * 0.35 + t * 5.0) - 0.5;
    return rel * float(pleats) + sin(t * wobble_freq + u * 4.0) * wobble + n * irregularity * 3.0;
}

float edge_fade(float t, float u) {
    return (1.0 - smoothstep(0.8, 1.0, t)) * (1.0 - smoothstep(0.85, 1.0, abs(u)));
}

// Returns the wave offset only (-1..1 scale before wave_height)
float wave_at(vec2 p, float t, float rel) {
    float r = length(p);
    float travel = sin(r * TAU / wave_length - TIME * wave_speed * TAU * 0.25);
    float flutter = sin(rel * 9.0 + r * 0.6 - TIME * ripple_speed) * ripple_height / max(wave_height, 0.001);
    float env = smoothstep(0.0, 0.2, t) * (1.0 - t);
    return (travel + flutter) * env;
}

float height_at(vec2 p) {
    float half_a = radians(fan_angle_deg) * 0.5;
    float t = clamp(length(p) / radius, 0.0, 1.0);
    float rel = clamp(atan(p.x, p.y + 1e-5), -half_a, half_a);
    float u = rel / half_a;

    float k = float(max(lobe_count - 1, 1));
    float lobe = 0.5 + 0.5 * cos(u * k * PI);
    float env = smoothstep(0.0, 0.25, t) * (1.0 - t);

    float h = pow(1.0 - t, hill_falloff) * (peak_height + orb_lift);
    h += lobe * lobe_height * env;
    h += abs(u) * side_lift * smoothstep(0.1, 0.7, t) * (1.0 - t);
    h += sin(fold_phase(rel, t, u)) * pleat_depth * (0.2 + t) * (1.0 - t * t);
    h += wave_at(p, t, rel) * wave_height;
    return h * edge_fade(t, u);
}

void vertex() {
    vec2 p = VERTEX.xz;
    float half_a = radians(fan_angle_deg) * 0.5;
    float t = clamp(length(p) / radius, 0.0, 1.0);
    float rel = clamp(atan(p.x, p.y + 1e-5), -half_a, half_a);
    VERTEX.y += height_at(p);
    v_wave = wave_at(p, t, rel);
    v_pos = p;
}

void fragment() {
    float half_a = radians(fan_angle_deg) * 0.5;
    float t = length(v_pos) / radius;
    float rel = atan(v_pos.x, v_pos.y + 1e-5);
    if (abs(rel) > half_a || t > 1.0) discard;

    rel = clamp(rel, -half_a, half_a);
    float u = rel / half_a;
    float k = float(max(lobe_count - 1, 1));

    float lobe = 0.5 + 0.5 * cos(u * k * PI);
    float fold = 0.5 + 0.5 * sin(fold_phase(rel, t, u));
    float valley = pow(fold, valley_contrast);

    float fade = pow(1.0 - t, glow_falloff) * edge_fade(t, u);
    float brightness = mix(lobe_valley, 1.0, lobe) * mix(0.04, 1.0, valley);
    brightness *= 1.0 + v_wave * wave_shimmer;   // crests brighten, troughs dim

    vec3 col = glow_color * brightness * fade * glow_strength;
    if (max(col.r, max(col.g, col.b)) < cutoff) discard;

    ALBEDO = col;
}