// ORBITAL CANTICLE -- resonant column lattice (MultiMesh of unit boxes).
// Heights are computed on the GPU from the instance grid position, band envelopes
// and the ages of the four most recent kicks (expanding shock rings).
shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

uniform float u_time = 0.0;
uniform float u_rise = 0.0;
uniform float u_low = 0.0;
uniform float u_mid = 0.0;
uniform float u_high = 0.0;
uniform float u_kick = 0.0;
uniform float u_snare = 0.0;
uniform vec4 u_kick_ages = vec4(-1.0);
uniform float u_glow = 1.0;
uniform vec3 u_col_a : source_color = vec3(0.05, 0.5, 1.0);
uniform vec3 u_col_b : source_color = vec3(1.0, 0.25, 0.6);
uniform vec3 u_col_c : source_color = vec3(1.0, 0.9, 0.6);

varying vec3 v_lp;
varying float v_h;
varying float v_rip;
varying float v_cell;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float ring(float age, float d) {
	if (age < 0.0) {
		return 0.0;
	}
	float r = age * 15.0;
	return exp(-age * 1.4) * exp(-pow(d - r, 2.0) * 0.25);
}

void vertex() {
	vec2 g = MODEL_MATRIX[3].xz;
	float d = length(g);
	float cell = hash12(floor(g + 100.0));
	float h = 0.35;
	h += sin(g.x * 0.33 + u_time * 1.3) * cos(g.y * 0.27 - u_time * 1.05) * (0.35 + 1.1 * u_mid);
	h += sin(d * 0.55 - u_time * 3.2) * 0.45 * u_low;
	float rip = ring(u_kick_ages.x, d) + ring(u_kick_ages.y, d) + ring(u_kick_ages.z, d) + ring(u_kick_ages.w, d);
	h += rip * 2.4;
	h += cell * cell * 1.6 * u_high;
	h = max(h + 0.9, 0.05);
	float rise = clamp(u_rise * 1.8 - d / 34.0, 0.0, 1.0);
	h *= rise * rise * (3.0 - 2.0 * rise);
	h = max(h, 0.015);

	v_lp = vec3(VERTEX.x, VERTEX.y + 0.5, VERTEX.z);
	VERTEX.y = (VERTEX.y + 0.5) * h;
	v_h = h;
	v_rip = rip;
	v_cell = cell;
}

void fragment() {
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float top = step(0.5, wn.y);
	float edge = smoothstep(0.40, 0.49, max(abs(v_lp.x), abs(v_lp.z)));
	float heat = clamp(v_h / 4.5, 0.0, 1.0);
	vec3 hue = mix(u_col_a, u_col_b, heat);
	hue = mix(hue, u_col_c, clamp(v_rip, 0.0, 1.0));

	float bands = smoothstep(0.93, 1.0, sin((v_lp.y * v_h) * 9.0 - u_time * 6.0) * 0.5 + 0.5) * (0.2 + u_high);
	float side_glow = pow(v_lp.y, 5.0) * heat * 0.9 + bands * 0.7;
	float top_glow = 0.25 + edge * 2.8 + v_rip * 2.0 + step(0.985, v_cell) * u_snare * 6.0;

	ALBEDO = vec3(0.015, 0.02, 0.035);
	METALLIC = 0.85;
	ROUGHNESS = mix(0.45, 0.18, top);
	EMISSION = hue * mix(side_glow, top_glow, top) * u_glow * (1.0 + u_kick * 1.5);
}
