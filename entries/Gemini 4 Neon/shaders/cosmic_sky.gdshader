shader_type sky;

uniform float u_time = 0.0;
uniform float u_bass = 0.0;
uniform float u_mid = 0.0;
uniform float u_high = 0.0;
uniform float u_energy = 0.0;
uniform vec3 u_color_primary : source_color = vec3(0.05, 0.78, 1.0);
uniform vec3 u_color_secondary : source_color = vec3(0.95, 0.14, 0.68);
uniform vec3 u_color_zenith : source_color = vec3(0.015, 0.02, 0.06);

float hash31(vec3 p) {
	p = fract(p * vec3(443.8975, 397.2973, 491.1871));
	p += dot(p.zxy, p.yxz + 19.19);
	return fract(p.x * p.y * p.z);
}

float noise3d(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	float nxy0 = mix(nx00, nx10, f.y);
	float nxy1 = mix(nx01, nx11, f.y);
	return mix(nxy0, nxy1, f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise3d(p);
		p = p * 2.07 + vec3(1.7, -1.3, 0.9);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float elev = clamp(dir.y, -1.0, 1.0);
	float horizon = exp(-abs(elev) * 4.8);

	// Base deep-space gradient
	vec3 col = mix(u_color_zenith * 0.4, u_color_zenith, smoothstep(-0.2, 0.7, elev));

	// Flowing nebula clouds
	vec3 neb_p = dir * 2.8 + vec3(u_time * 0.035, -u_time * 0.02, u_time * 0.025);
	float n1 = fbm(neb_p);
	float n2 = fbm(neb_p * 1.9 + vec3(n1 * 1.4, -u_time * 0.04, 0.5));
	float neb_mask = smoothstep(0.32, 0.85, n2);
	vec3 neb_col = mix(u_color_primary, u_color_secondary, clamp(n1 * 1.25, 0.0, 1.0));
	col += neb_col * neb_mask * (0.28 + 0.42 * u_energy + 0.25 * u_bass);

	// Horizon aurora ribbons
	float angle = atan(dir.z, dir.x);
	float ribbon = sin(angle * 5.0 + u_time * 0.7 + n1 * 4.0) * 0.5 + 0.5;
	float aurora = horizon * pow(ribbon, 2.2) * (0.45 + 0.85 * u_mid);
	col += mix(u_color_primary, u_color_secondary, 0.45) * aurora * 0.85;

	// Crisp procedural multi-scale starfield
	vec3 star_cell = floor(dir * 165.0);
	float s_rnd = hash31(star_cell);
	if (s_rnd > 0.992) {
		float twinkle = 0.65 + 0.35 * sin(u_time * (4.0 + s_rnd * 12.0) + s_rnd * 90.0);
		float star_int = smoothstep(0.992, 0.9995, s_rnd) * twinkle * (1.2 + u_high * 1.4);
		vec3 star_tint = mix(vec3(0.85, 0.93, 1.0), u_color_primary, 0.35);
		col += star_tint * star_int * smoothstep(-0.08, 0.15, elev);
	}

	// Ground-hemisphere subtle glow reflection
	if (elev < 0.0) {
		col *= mix(1.0, 0.35, clamp(-elev * 2.5, 0.0, 1.0));
	}

	COLOR = col;
}
