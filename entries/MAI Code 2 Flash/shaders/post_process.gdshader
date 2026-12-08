shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float u_time = 0.0;
uniform float u_kick = 0.0;
uniform float u_snare = 0.0;
uniform float u_fade = 1.0;

float hash(vec2 p) {
    p = fract(p * vec2(123.34, 345.45));
    p += dot(p, p + 34.345);
    return fract(p.x * p.y);
}

void fragment() {
    vec2 uv = SCREEN_UV;
    vec2 dir = uv - 0.5;
    float d = length(dir);
    float aberration = (0.0010 + u_kick * 0.0040 + u_snare * 0.0025) * d;
    vec2 offset = dir * aberration;
    vec3 col;
    col.r = texture(screen_texture, uv + offset).r;
    col.g = texture(screen_texture, uv).g;
    col.b = texture(screen_texture, uv - offset).b;
    float vig = smoothstep(0.78, 0.22, d);
    col *= mix(0.68, 1.0, vig);
    col += (hash(uv * 800.0 + fract(u_time * 31.0)) - 0.5) * 0.018;
    col *= u_fade;
    COLOR = vec4(col, 1.0);
}
