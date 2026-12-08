shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform float u_time = 0.0;
uniform float u_kick = 0.0;
uniform float u_bass = 0.0;
uniform float u_mid = 0.0;
uniform float u_shockwave_radius = -10.0;
uniform float u_shockwave_strength = 0.0;
uniform vec3 u_grid_color : source_color = vec3(0.06, 0.82, 1.0);
uniform vec3 u_pulse_color : source_color = vec3(1.0, 0.16, 0.68);
uniform float u_grid_scale = 2.0;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world_pos.xz;
	float dist = length(p);

	// Anti-aliased infinite cyber grid
	vec2 coord = p / u_grid_scale;
	vec2 grid = abs(fract(coord - 0.5) - 0.5) / max(fwidth(coord), vec2(0.0005));
	float line = 1.0 - min(min(grid.x, grid.y), 1.0);

	// Major grid every 4 cells
	vec2 major_coord = p / (u_grid_scale * 4.0);
	vec2 major_grid = abs(fract(major_coord - 0.5) - 0.5) / max(fwidth(major_coord), vec2(0.0005));
	float major_line = 1.0 - min(min(major_grid.x, major_grid.y), 1.0);

	// Concentric radar rings pulsing outward with time
	float radar = smoothstep(0.92, 1.0, sin(dist * 0.55 - u_time * 2.4) * 0.5 + 0.5);

	// Explicit beat/act shockwave ring
	float sw_band = exp(-abs(dist - u_shockwave_radius) * 0.45) * u_shockwave_strength;

	// Distance fog fade so horizon stays seamless
	float dist_fade = exp(-dist * 0.018);

	// Base obsidian mirror surface
	vec3 base_albedo = vec3(0.015, 0.02, 0.035);
	ALBEDO = base_albedo;
	METALLIC = 0.86;
	ROUGHNESS = mix(0.14, 0.05, clamp(line + major_line, 0.0, 1.0));

	// HDR neon emission
	vec3 em = vec3(0.0);
	em += u_grid_color * line * (0.45 + 0.55 * u_bass);
	em += mix(u_grid_color, u_pulse_color, 0.5) * major_line * (1.1 + 1.2 * u_kick);
	em += u_pulse_color * radar * (0.25 + 0.75 * u_mid) * 0.55;
	em += mix(u_pulse_color, vec3(1.0, 0.9, 0.55), 0.35) * sw_band * 4.2;

	// Central core floor pool glow
	float center_glow = exp(-dist * 0.16) * (0.65 + 1.15 * u_kick);
	em += mix(u_grid_color, u_pulse_color, 0.35) * center_glow;

	EMISSION = em * dist_fade;
}
