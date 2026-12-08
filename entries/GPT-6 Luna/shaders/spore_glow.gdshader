shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float u_time = 0.0;
uniform float u_bloom = 1.0;

void vertex() {
	float phase = INSTANCE_CUSTOM.r * TAU;
	float breath = 0.78 + 0.22 * sin(u_time * (0.55 + INSTANCE_CUSTOM.g) + phase);
	VERTEX *= breath;
}

void fragment() {
	vec3 tint = COLOR.rgb;
	float edge = smoothstep(0.08, 0.72, 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))));
	ALBEDO = tint;
	EMISSION = tint * (0.55 + edge * 1.8) * u_bloom;
}
