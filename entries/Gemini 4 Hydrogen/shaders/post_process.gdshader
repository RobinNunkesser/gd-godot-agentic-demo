shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float u_kick = 0.0;
uniform float u_snare = 0.0;
uniform float u_fade = 1.0;
uniform float u_time = 0.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 dir = uv - vec2(0.5);
	float dist = length(dir);

	// Subtle radial chromatic aberration driven by kick & snare
	float ca = (0.0012 + u_kick * 0.0045 + u_snare * 0.003) * dist;
	vec2 offset = dir * ca;

	float r = texture(screen_texture, uv + offset).r;
	float g = texture(screen_texture, uv).g;
	float b = texture(screen_texture, uv - offset).b;
	vec3 col = vec3(r, g, b);

	// Subtle vignette
	float vig = smoothstep(0.95, 0.28, dist);
	col *= mix(0.68, 1.0, vig);

	// Micro film grain
	float grain = (hash12(uv * 1024.0 + fract(u_time * 37.0)) - 0.5) * 0.025;
	col += grain;

	// Intro / Outro fade
	col *= clamp(u_fade, 0.0, 1.0);

	COLOR = vec4(col, 1.0);
}
