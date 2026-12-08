shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform float u_time = 0.0;
uniform float u_kick = 0.0;
uniform float u_snare = 0.0;
uniform float u_act = 0.0;

varying vec4 v_custom;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
}

vec3 palette(float t) {
	vec3 a = vec3(0.5, 0.5, 0.5);
	vec3 b = vec3(0.5, 0.5, 0.5);
	vec3 c = vec3(1.0, 1.0, 1.0);
	vec3 d = vec3(0.05, 0.35, 0.65);
	return a + b * cos(6.28318 * (c * t + d));
}

void fragment() {
	float id_norm = v_custom.r;
	float local_e = v_custom.g;
	float phase = v_custom.b;
	float flash = v_custom.a;

	vec3 irid = palette(id_norm * 1.4 + u_act * 0.25 + u_time * 0.06);
	float fresnel = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 2.2);

	ALBEDO = mix(vec3(0.08, 0.1, 0.16), irid, 0.75);
	METALLIC = 0.92;
	ROUGHNESS = 0.16;
	EMISSION = irid * (0.35 + local_e * 1.1 + u_kick * 0.7 + flash * 1.5) + vec3(0.8, 0.92, 1.0) * fresnel * (0.5 + phase * 0.5);
}
