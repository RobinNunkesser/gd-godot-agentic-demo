shader_type canvas_item;
// Post: chromatic aberration (kick), scanlines, vignette, tone curve, fade.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float kick = 0.0;
uniform float hat = 0.0;
uniform float fade = 1.0;
uniform float time = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 dir = (uv - 0.5);
	float ca = 0.002 + kick * 0.012;
	vec3 c;
	c.r = texture(screen_tex, uv + dir * ca).r;
	c.g = texture(screen_tex, uv).g;
	c.b = texture(screen_tex, uv - dir * ca).b;
	float scan = 0.94 + 0.06 * sin(uv.y * 900.0 + time * 4.0);
	c *= scan;
	float vig = smoothstep(1.05, 0.25, length(dir) * 1.4);
	c *= vig;
	c += kick * 0.06;
	c = c / (1.0 + c * 0.35) * 1.25; // soft tone map
	COLOR = vec4(c * fade, 1.0);
}
