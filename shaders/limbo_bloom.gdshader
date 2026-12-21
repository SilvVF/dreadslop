shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;

uniform float amount : hint_range(0.0, 1.0) = 0.0;     // distance-driven washout
uniform float whiteout : hint_range(0.0, 1.0) = 0.0;   // final stage, 0 -> 1

uniform vec3 lift_color : source_color = vec3(0.6, 0.66, 0.72);
uniform float lift_strength = 1.0;
uniform float desaturate = 0.8;
uniform float contrast_drop = 0.5;
uniform float brighten = 1.0;

uniform vec3 whiteout_color : source_color = vec3(0.93, 0.94, 0.95);
uniform float keep_detail : hint_range(0.0, 1.0) = 0.12;  // how much of the scene survives at whiteout = 1
uniform float blur_amount = 0.004;                        // softens the image at the end
uniform float orb_glow = 0.6;                             // extra brightness for bright pixels

vec3 sample_blur(vec2 uv, float r) {
    vec3 c = texture(screen_tex, uv).rgb * 0.25;
    c += texture(screen_tex, uv + vec2( r, 0.0)).rgb * 0.125;
    c += texture(screen_tex, uv + vec2(-r, 0.0)).rgb * 0.125;
    c += texture(screen_tex, uv + vec2(0.0,  r)).rgb * 0.125;
    c += texture(screen_tex, uv + vec2(0.0, -r)).rgb * 0.125;
    c += texture(screen_tex, uv + vec2( r,  r)).rgb * 0.0625;
    c += texture(screen_tex, uv + vec2(-r,  r)).rgb * 0.0625;
    c += texture(screen_tex, uv + vec2( r, -r)).rgb * 0.0625;
    c += texture(screen_tex, uv + vec2(-r, -r)).rgb * 0.0625;
    return c;
}

void fragment() {
    float a = smoothstep(0.0, 1.0, amount);
    float w = smoothstep(0.0, 1.0, whiteout);

    vec3 c = sample_blur(SCREEN_UV, blur_amount * w);

    // Distance-based washout
    c += lift_color * lift_strength * a * (1.0 - c);
    float luma = dot(c, vec3(0.299, 0.587, 0.114));
    c = mix(c, vec3(luma), desaturate * a);
    c = (c - 0.5) * (1.0 - contrast_drop * a) + 0.5;
    c *= 1.0 + brighten * a;

    // Bright areas (the orb) bloom outward toward white
    c += vec3(luma) * orb_glow * w;

    // Final stage: fade to light grey-white, keeping a faint ghost of the scene
    vec3 end_frame = mix(whiteout_color, c, keep_detail);
    c = mix(c, end_frame, w);

    // Push the orb area to pure white
    float bright = smoothstep(0.7, 1.2, dot(c, vec3(0.333)));
    c = mix(c, vec3(1.0), bright * w);

    COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}