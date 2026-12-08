shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float u_aberration = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 dir = uv - vec2(0.5);
	float dist = length(dir);
	vec2 offset = dir * u_aberration * 0.018;

	float r = texture(screen_texture, uv + offset).r;
	float g = texture(screen_texture, uv).g;
	float b = texture(screen_texture, uv - offset).b;

	vec3 col = vec3(r, g, b);
	// Crisp cinematic vignette
	float vig = smoothstep(0.95, 0.35, dist);
	col *= mix(0.68, 1.0, vig);

	COLOR = vec4(col, 1.0);
}
