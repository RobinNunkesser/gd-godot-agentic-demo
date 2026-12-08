shader_type sky;

// ALLOTROPE // C-6 — Procedural Carbon Nebula & Hexagonal Constellation Sky
// Feeds dynamic ambient illumination & metallic PBR reflections across the entire 3D scene.

uniform float u_time = 0.0;
uniform float u_bass : hint_range(0.0, 2.0) = 0.0;
uniform float u_high : hint_range(0.0, 2.0) = 0.0;
uniform vec3 u_nebula_a : source_color = vec3(0.03, 0.35, 0.58);
uniform vec3 u_nebula_b : source_color = vec3(0.52, 0.18, 0.08);

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float value_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash31(i), hash31(i + vec3(1, 0, 0)), f.x),
			mix(hash31(i + vec3(0, 1, 0)), hash31(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash31(i + vec3(0, 0, 1)), hash31(i + vec3(1, 0, 1)), f.x),
			mix(hash31(i + vec3(0, 1, 1)), hash31(i + vec3(1, 1, 1)), f.x), f.y),
		f.z
	);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * value_noise(p);
		p = p * 2.03 + vec3(7.1, 3.4, 5.7);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float elev = clamp(dir.y, -1.0, 1.0);

	// Deep cosmic carbon gradient
	vec3 deep = mix(vec3(0.008, 0.012, 0.024), vec3(0.015, 0.030, 0.055), smoothstep(-0.2, 0.6, elev));

	// Swirling dual-tone molecular cloud
	vec3 flow_dir = dir * 2.8 + vec3(u_time * 0.025, -u_time * 0.015, u_time * 0.02);
	float n1 = fbm(flow_dir);
	float n2 = fbm(flow_dir * 1.9 + vec3(n1 * 1.6));
	float band = exp(-abs(elev - 0.12) * 3.2);

	vec3 neb = u_nebula_a * pow(n1, 2.2) * (0.55 + 0.45 * u_bass);
	neb += u_nebula_b * pow(n2, 3.0) * band * (0.65 + 0.55 * u_high);

	// Horizon atmospheric glow rim
	float horizon = exp(-abs(elev) * 9.5);
	vec3 horizon_col = mix(u_nebula_a, u_nebula_b, 0.35 + 0.25 * sin(u_time * 0.4)) * horizon * (0.45 + 0.3 * u_bass);

	// Crisp starfield above horizon
	vec3 star_cell = floor(dir * 190.0);
	float sh = hash31(star_cell);
	float star = 0.0;
	if (sh > 0.992 && elev > -0.05) {
		vec3 center = normalize(star_cell + 0.5);
		float d = length(dir * 190.0 - (star_cell + 0.5));
		float twinkle = 0.65 + 0.35 * sin(u_time * 5.0 + sh * 120.0);
		star = smoothstep(0.32, 0.02, d) * twinkle * (1.0 + 0.8 * u_high) * smoothstep(-0.05, 0.2, center.y);
	}

	COLOR = deep + neb + horizon_col + vec3(0.75, 0.92, 1.0) * star;
}
