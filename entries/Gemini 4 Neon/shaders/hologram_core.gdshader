shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform float u_time = 0.0;
uniform float u_kick = 0.0;
uniform float u_mid = 0.0;
uniform float u_high = 0.0;
uniform vec3 u_color_primary : source_color = vec3(0.08, 0.88, 1.0);
uniform vec3 u_color_secondary : source_color = vec3(1.0, 0.15, 0.72);
uniform float u_emission_power = 2.4;

varying vec3 v_world_pos;

void vertex() {
	// Subtle audio-reactive micro-breathing along normal
	float wave = sin(VERTEX.y * 5.0 + u_time * 4.5) * 0.025 * u_kick;
	VERTEX += NORMAL * wave;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.4);
	float scan = sin(v_world_pos.y * 14.0 - u_time * 6.5) * 0.5 + 0.5;
	float veins = smoothstep(0.65, 0.98, sin(v_world_pos.x * 6.0 + u_time * 2.1) * cos(v_world_pos.z * 6.0 - u_time * 1.7));

	vec3 iridescent = mix(u_color_primary, u_color_secondary, clamp(fresnel * 1.15 + 0.25 * sin(u_time + v_world_pos.y), 0.0, 1.0));

	ALBEDO = mix(vec3(0.04, 0.06, 0.10), iridescent * 0.45, fresnel);
	METALLIC = 0.92;
	ROUGHNESS = 0.12;

	float energy = (0.55 + 1.35 * u_kick + 0.65 * u_mid);
	vec3 em = iridescent * (fresnel * 2.2 + scan * 0.45 + veins * (0.9 + u_high)) * u_emission_power * energy;
	EMISSION = em;
}
