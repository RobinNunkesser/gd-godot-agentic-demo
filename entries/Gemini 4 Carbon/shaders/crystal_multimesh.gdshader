shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

// ALLOTROPE // C-6 — 3600x sp3 Diamond Crystal MultiMesh Shader
// Driven by per-instance COLOR & INSTANCE_CUSTOM(layer, energy, phase, allotrope_mix)

uniform float u_time = 0.0;
uniform float u_high : hint_range(0.0, 2.0) = 0.0;
uniform float u_kick : hint_range(0.0, 2.0) = 0.0;

varying vec4 v_custom;
varying vec3 v_inst_color;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	v_inst_color = COLOR.rgb;
}

void fragment() {
	float energy = v_custom.y;
	float phase = v_custom.z;
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.6);
	float sparkle = pow(0.5 + 0.5 * sin(u_time * 7.0 + phase * 6.28318), 6.0) * u_high;

	ALBEDO = mix(vec3(0.06, 0.09, 0.14), v_inst_color, 0.45);
	METALLIC = 0.65;
	ROUGHNESS = 0.09;
	SPECULAR = 0.9;

	float emit = (0.35 + 1.65 * energy + 0.95 * fresnel + 1.1 * sparkle + 0.5 * u_kick);
	EMISSION = v_inst_color * emit;
}
