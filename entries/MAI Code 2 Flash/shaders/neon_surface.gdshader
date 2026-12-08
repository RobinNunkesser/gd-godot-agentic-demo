shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

uniform float u_time = 0.0;
uniform float u_act = 0.0;
uniform float u_kick = 0.0;
uniform float u_rms = 0.0;

vec3 palette(float t) {
    vec3 a = vec3(0.16, 0.24, 0.34);
    vec3 b = vec3(0.60, 0.56, 0.50);
    vec3 c = vec3(1.0, 1.0, 1.0);
    vec3 d = vec3(0.05, 0.18, 0.38);
    d += vec3(u_act * 0.08, u_act * 0.03, u_act * 0.12);
    return a + b * cos(6.28318 * (c * t + d));
}

void fragment() {
    vec3 pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
    float bands = sin(pos.y * 5.0 - u_time * 2.2 + pos.x * 2.0);
    bands = smoothstep(0.15, 0.95, bands);
    vec3 col = palette(UV.y + u_time * 0.035 + u_kick * 0.12);
    col *= 0.55 + bands * 0.75 + u_rms * 0.35;
    ALBEDO = col;
    EMISSION = col * (1.2 + u_kick * 2.2);
}
