shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec3 u_color_a : source_color = vec3(0.08, 0.9, 0.78);
uniform vec3 u_color_b : source_color = vec3(0.17, 0.42, 1.0);
uniform float u_time = 0.0;
uniform float u_pulse = 0.0;

varying vec3 local_point;

void vertex() {
	local_point = VERTEX;
}

void fragment() {
	float bands = 0.5 + 0.5 * sin(local_point.y * 13.0 + u_time * 1.7
		+ sin(local_point.x * 7.0 - u_time) * 1.2);
	float filaments = pow(max(0.0, sin(atan(local_point.z, local_point.x) * 11.0
		+ local_point.y * 4.0 - u_time * 1.3)), 5.0);
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.0);
	vec3 color = mix(u_color_a, u_color_b, bands * 0.72 + filaments * 0.28);
	ALBEDO = color;
	EMISSION = color * (0.48 + bands * 0.52 + filaments * 1.8 + u_pulse * 0.35);
	ALPHA = clamp(0.12 + rim * 0.42 + filaments * 0.25, 0.0, 0.78);
}
