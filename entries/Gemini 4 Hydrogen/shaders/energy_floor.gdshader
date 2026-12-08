shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D u_compute_tex : filter_linear, repeat_disable;
uniform float u_time = 0.0;
uniform float u_kick = 0.0;
uniform float u_rms = 0.0;
uniform float u_act = 0.0;
uniform float u_has_compute = 0.0;

varying vec2 v_uv;
varying float v_radial;

void vertex() {
	v_uv = UV;
	vec2 centered = UV * 2.0 - 1.0;
	v_radial = length(centered);

	float wave = sin(v_radial * 18.0 - u_time * 4.5) * 0.12 * (0.3 + u_kick * 0.9);
	if (u_has_compute > 0.5) {
		float ce = texture(u_compute_tex, UV).a;
		wave += ce * 0.18 * (0.4 + u_rms);
	}
	VERTEX.y += wave * (1.0 - smoothstep(0.6, 1.0, v_radial));
}

void fragment() {
	vec2 centered = v_uv * 2.0 - 1.0;
	float r = length(centered);
	if (r > 1.0) {
		discard;
	}

	vec3 compute_col = vec3(0.0);
	if (u_has_compute > 0.5) {
		compute_col = texture(u_compute_tex, v_uv).rgb;
	} else {
		float fallback = abs(sin(r * 16.0 - u_time * 5.0));
		compute_col = vec3(0.1, 0.6, 1.0) * fallback * (0.5 + u_rms);
	}

	// Crisp geometric grid overlay
	vec2 grid_uv = centered * 24.0;
	vec2 grid = abs(fract(grid_uv - 0.5) - 0.5) / fwidth(grid_uv);
	float line = 1.0 - min(min(grid.x, grid.y), 1.0);

	float edge_fade = 1.0 - smoothstep(0.55, 0.98, r);
	vec3 grid_tint = mix(vec3(0.05, 0.75, 1.0), vec3(1.0, 0.3, 0.65), clamp(u_act * 0.4, 0.0, 1.0));

	ALBEDO = vec3(0.02, 0.03, 0.06);
	METALLIC = 0.88;
	ROUGHNESS = 0.18;
	EMISSION = (compute_col * 0.85 + grid_tint * line * (0.25 + u_kick * 0.6)) * edge_fade;
	ALPHA = edge_fade;
}
