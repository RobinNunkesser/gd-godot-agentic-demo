// ORBITAL CANTICLE -- procedural nebula sky (fbm nebula + hashed star field + warp streaks)
shader_type sky;

uniform float u_time = 0.0;
uniform float u_low = 0.0;
uniform float u_high = 0.0;
uniform float u_flash = 0.0;
uniform float u_warp = 0.0;
uniform float u_star_gain = 1.0;
uniform float u_nebula_gain = 1.0;
uniform vec3 u_tint_a : source_color = vec3(0.05, 0.02, 0.12);
uniform vec3 u_tint_b : source_color = vec3(0.0, 0.22, 0.32);
uniform vec3 u_tint_c : source_color = vec3(0.9, 0.3, 0.45);

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash13(i);
	float n100 = hash13(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash13(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash13(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash13(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash13(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash13(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash13(i + vec3(1.0, 1.0, 1.0));
	return mix(mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
			mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 5; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return s;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	if (AT_CUBEMAP_PASS) {
		COLOR = mix(u_tint_a, u_tint_b, 0.5 + 0.5 * d.y) * 0.3;
	} else {
		float n = fbm(d * 2.2 + vec3(0.0, u_time * 0.015, 0.0));
		float n2 = fbm(d * 4.5 + n * 1.6 - vec3(u_time * 0.01));
		float filaments = pow(1.0 - abs(n2 * 2.0 - 1.0), 6.0);
		vec3 col = mix(u_tint_a, u_tint_b, smoothstep(0.35, 0.75, n2));
		col += u_tint_c * filaments * 0.35 * (0.6 + 1.4 * u_low);
		col *= (0.35 + 0.9 * n) * u_nebula_gain;

		// star field: one candidate star per angular cell
		vec3 sp = d * 180.0;
		vec3 cell = floor(sp);
		float h = hash13(cell);
		vec3 off = vec3(hash13(cell + 7.1), hash13(cell + 3.3), hash13(cell + 1.9)) - 0.5;
		float dist = length(fract(sp) - 0.5 - off * 0.6);
		float star = step(0.975, h) * smoothstep(0.18, 0.0, dist);
		float tw = 0.6 + 0.4 * sin(u_time * (3.0 + h * 9.0) + h * 80.0);
		col += vec3(0.8, 0.9, 1.0) * star * (2.0 + 3.0 * u_high) * tw * u_star_gain;

		// warp streaks (used on act transitions)
		float streak = pow(max(0.0, 1.0 - abs(d.y) * 1.2), 3.0) * step(0.9, hash13(floor(vec3(atan(d.z, d.x) * 120.0, 0.0, 0.0))));
		col += vec3(0.5, 0.8, 1.0) * streak * u_warp * 3.0;

		col += vec3(u_flash);
		COLOR = col;
	}
}
