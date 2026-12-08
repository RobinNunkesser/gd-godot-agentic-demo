shader_type canvas_item;

// ALLOTROPE // C-6 — Fullscreen Demoscene Anamorphic Post-Processing Shader

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float u_time = 0.0;
uniform float u_aberration : hint_range(0.0, 0.03) = 0.0015;
uniform float u_flash : hint_range(0.0, 1.0) = 0.0;
uniform float u_vignette : hint_range(0.0, 1.5) = 0.52;
uniform float u_scanline : hint_range(0.0, 0.2) = 0.035;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 centered = uv - vec2(0.5);
	float dist2 = dot(centered, centered);

	// Radial anamorphic chromatic dispersion (stronger at screen edges & snare/kick transients)
	vec2 offset = vec2(centered.x * 1.35, centered.y * 0.55) * u_aberration * (0.4 + 2.6 * dist2);
	float r = texture(screen_tex, clamp(uv + offset, vec2(0.001), vec2(0.999))).r;
	float g = texture(screen_tex, uv).g;
	float b = texture(screen_tex, clamp(uv - offset, vec2(0.001), vec2(0.999))).b;
	vec3 col = vec3(r, g, b);

	// Ultra-subtle high-res demoscene CRT scanline shimmer
	float scan = sin(FRAGCOORD.y * 1.570796 + u_time * 6.0) * 0.5 + 0.5;
	col *= 1.0 - u_scanline * scan;

	// Smooth anamorphic vignette
	float vig = clamp(1.0 - dist2 * u_vignette * 1.75, 0.28, 1.0);
	col *= vig;

	// Transient beat flash + subtle cyan-gold highlight tint
	col += mix(vec3(0.08, 0.85, 1.0), vec3(1.0, 0.85, 0.65), 0.5) * u_flash * 0.22;

	COLOR = vec4(col, 1.0);
}
