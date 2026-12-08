shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float u_time = 0.0;
uniform float u_kick = 0.0;
uniform float u_energy = 0.0;
uniform float u_flash = 0.0;
uniform float u_letterbox = 0.065;
uniform float u_chroma_strength = 0.0045;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 centered = uv - 0.5;
	float r2 = dot(centered, centered);

	// Beat-reactive radial chromatic aberration
	float ca = u_chroma_strength * (0.25 + 1.35 * u_kick + 1.8 * u_flash) * (0.4 + r2 * 2.4);
	vec2 dir = normalize(centered + vec2(0.0001));
	float col_r = texture(screen_texture, uv + dir * ca).r;
	float col_g = texture(screen_texture, uv).g;
	float col_b = texture(screen_texture, uv - dir * ca).b;
	vec3 col = vec3(col_r, col_g, col_b);

	// Subtle high-frequency demoscene scanlines
	float scan = 1.0 - 0.045 * (sin(FRAGCOORD.y * 1.5 + u_time * 12.0) * 0.5 + 0.5);
	col *= scan;

	// Beat-flash highlight bloom boost
	col += col * u_flash * 0.42;

	// Cinematic vignette
	float vig = smoothstep(0.92, 0.22, length(centered * vec2(1.25, 1.05)));
	col *= mix(0.68, 1.0, vig);

	// Cinema letterbox bars
	if (uv.y < u_letterbox || uv.y > (1.0 - u_letterbox)) {
		col = vec3(0.008, 0.01, 0.018);
	}

	COLOR = vec4(col, 1.0);
}
