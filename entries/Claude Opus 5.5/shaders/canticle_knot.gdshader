// ORBITAL CANTICLE -- (3,5) torus-knot tube with thin-film iridescence.
// UV.x = arc-length parameter along the knot, UV.y = angle around the tube.
// Lead-synth notes travel along the tube as light packets (u_note_ages / u_note_pos).
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform float u_time = 0.0;
uniform float u_reveal = 1.0;
uniform float u_kick = 0.0;
uniform float u_snare = 0.0;
uniform float u_mid = 0.0;
uniform float u_high = 0.0;
uniform vec4 u_note_ages = vec4(-1.0);
uniform vec4 u_note_pos = vec4(0.0);
uniform float u_glow = 1.0;

varying float v_s;
varying float v_a;

float packet(float age, float pos, float s) {
	if (age < 0.0) {
		return 0.0;
	}
	float head = fract(pos + age * 0.11);
	float dd = abs(s - head);
	dd = min(dd, 1.0 - dd);
	return exp(-age * 1.1) * exp(-dd * dd * 9000.0);
}

void vertex() {
	v_s = UV.x;
	v_a = UV.y;
	float ph = fract(UV.x * 3.0 - u_time * 0.35);
	float pulse = exp(-pow((ph - 0.5) * 10.0, 2.0)) * (0.25 + u_kick);
	float wob = sin(UV.y * 6.2831853 * 3.0 + UV.x * 90.0 + u_time * 4.0) * 0.05 * (0.3 + u_mid);
	VERTEX += NORMAL * (pulse * 0.16 + wob + u_snare * 0.04);
}

void fragment() {
	if (v_s > u_reveal) {
		discard;
	}
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	vec3 film = 0.5 + 0.5 * cos(6.2831853 * (fres * 1.3 + v_s * 2.0 + u_time * 0.04 + vec3(0.0, 0.33, 0.67)));
	float scan = smoothstep(0.92, 1.0, sin(v_s * 520.0 - u_time * 12.0) * 0.5 + 0.5) * (0.15 + u_high);
	float seam = smoothstep(0.9, 1.0, sin(v_a * 6.2831853 * 6.0) * 0.5 + 0.5) * 0.25;
	float tip = exp(-max(u_reveal - v_s, 0.0) * 70.0) * step(u_reveal, 0.999);
	float notes = packet(u_note_ages.x, u_note_pos.x, v_s) + packet(u_note_ages.y, u_note_pos.y, v_s)
			+ packet(u_note_ages.z, u_note_pos.z, v_s) + packet(u_note_ages.w, u_note_pos.w, v_s);

	ALBEDO = film * 0.12;
	METALLIC = 1.0;
	ROUGHNESS = 0.14;
	EMISSION = (film * (fres * 2.2 + scan * 1.6 + seam * (0.3 + u_kick)) + vec3(1.0, 0.92, 0.8) * (tip * 7.0 + notes * 5.0)) * u_glow;
}
