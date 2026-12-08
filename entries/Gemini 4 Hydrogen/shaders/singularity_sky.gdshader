shader_type sky;

uniform float u_time = 0.0;
uniform float u_kick = 0.0;
uniform float u_snare = 0.0;
uniform float u_rms = 0.0;
uniform float u_act = 0.0;

float gyroid(vec3 p) {
	return dot(sin(p), cos(p.yzx));
}

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void sky() {
	vec3 rd = normalize(EYEDIR);
	float t = u_time * 0.25;

	// Layered 3D gyroid nebula in view direction
	vec3 p = rd * 3.5 + vec3(t * 0.4, -t * 0.2, t * 0.3);
	float g1 = gyroid(p);
	float g2 = gyroid(p * 2.1 + vec3(g1 * 0.6));
	float neb = smoothstep(-0.4, 1.2, g1 * 0.6 + g2 * 0.4);

	// Act-driven color palette
	vec3 c_act0 = vec3(0.03, 0.12, 0.28);
	vec3 c_act1 = vec3(0.18, 0.04, 0.24);
	vec3 c_act2 = vec3(0.04, 0.20, 0.26);
	vec3 c_act3 = vec3(0.24, 0.08, 0.05);

	vec3 base_col = mix(c_act0, c_act1, clamp(u_act, 0.0, 1.0));
	base_col = mix(base_col, c_act2, clamp(u_act - 1.0, 0.0, 1.0));
	base_col = mix(base_col, c_act3, clamp(u_act - 2.0, 0.0, 1.0));

	vec3 accent = mix(vec3(0.1, 0.75, 1.0), vec3(1.0, 0.25, 0.65), clamp(u_act * 0.45, 0.0, 1.0));
	accent = mix(accent, vec3(1.0, 0.75, 0.25), clamp((u_act - 2.0), 0.0, 1.0));

	// Horizon glow + beat pulse
	float horizon = exp(-abs(rd.y) * 4.5);
	vec3 col = base_col * 0.45 + accent * neb * (0.28 + u_rms * 0.45 + u_kick * 0.35);
	col += accent * horizon * (0.35 + u_kick * 0.45);

	// Crisp procedural starfield
	vec3 star_cell = floor(rd * 160.0);
	float star_h = hash31(star_cell);
	if (star_h > 0.992) {
		float twinkle = 0.6 + 0.4 * sin(u_time * 4.0 + star_h * 100.0);
		col += vec3(0.85, 0.92, 1.0) * twinkle * (1.2 + u_snare * 0.8);
	}

	COLOR = col;
}
