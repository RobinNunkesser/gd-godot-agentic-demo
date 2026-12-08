// ORBITAL CANTICLE -- full-screen post pass (chromatic aberration, flash, grain, vignette, fades)
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float u_time = 0.0;
uniform float u_aberration = 0.0;
uniform float u_flash = 0.0;
uniform float u_fade = 1.0;
uniform float u_vignette = 0.9;
uniform float u_grain = 0.035;
uniform float u_scan = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float r2 = dot(c, c);
	vec2 off = c * (0.004 + u_aberration * 0.05) * (0.3 + r2 * 2.0);
	vec3 col;
	col.r = texture(screen_tex, uv + off).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - off).b;

	col *= 1.0 - u_vignette * r2 * 1.6;
	col *= 1.0 - u_scan * 0.25 * (0.5 + 0.5 * sin(uv.y * 900.0));
	col += (hash(uv * 1000.0 + fract(u_time * 13.0)) - 0.5) * u_grain;
	col = mix(col, vec3(1.0, 0.97, 0.92), clamp(u_flash, 0.0, 1.0));
	col *= u_fade;
	COLOR = vec4(col, 1.0);
}
