shader_type sky;

// Night sky over the transmitter site: layered fbm cloud deck, a cold moon and
// lightning forks that the director fires straight from the kick envelope.

uniform float u_time = 0.0;
uniform float u_rms = 0.0;
uniform float u_kick = 0.0;
uniform float u_flash = 0.0;
uniform float u_act = 0.0;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i);
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	float z0 = mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y);
	float z1 = mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y);
	return mix(z0, z1, f.z);
}

float fbm(vec3 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 5; i++) {
		s += a * vnoise(p);
		p = p * 2.07 + vec3(11.0, 7.0, 3.0);
		a *= 0.5;
	}
	return s;
}

void sky() {
	vec3 rd = normalize(EYEDIR);
	float t = u_time * 0.035;

	// deep blue-black gradient, brighter towards the horizon
	vec3 zenith = vec3(0.006, 0.011, 0.026);
	vec3 horizon = vec3(0.030, 0.052, 0.088);
	vec3 col = mix(horizon, zenith, smoothstep(0.0, 0.65, rd.y));

	// city light spill from behind the transmitter
	col += vec3(0.10, 0.055, 0.020) * exp(-abs(rd.y) * 7.0) * (0.35 + u_rms * 0.5);

	// sparse cold stars, only above the cloud deck
	vec3 cell = floor(rd * 220.0);
	float sh = hash31(cell);
	if (sh > 0.9955) {
		float tw = 0.55 + 0.45 * sin(u_time * 3.4 + sh * 120.0);
		col += vec3(0.70, 0.80, 0.95) * tw * 1.1 * smoothstep(0.05, 0.4, rd.y);
	}

	// moon disc with a soft halo, drifting slowly through the deck
	vec3 moon_dir = normalize(vec3(-0.42, 0.62, -0.66));
	float mad = dot(rd, moon_dir);
	col += vec3(0.62, 0.72, 0.88) * smoothstep(0.9987, 0.9995, mad) * 2.4;
	col += vec3(0.20, 0.28, 0.42) * pow(max(mad, 0.0), 220.0) * 1.6;

	// rolling fbm cloud deck
	vec3 cp = rd / max(abs(rd.y) + 0.16, 0.16) * 1.6;
	float cloud = fbm(vec3(cp.x + t * 1.3, cp.z - t * 0.9, t * 0.6));
	float cover = smoothstep(0.46, 0.80, cloud) * smoothstep(-0.05, 0.22, rd.y);
	vec3 cloud_lit = mix(vec3(0.030, 0.042, 0.070), vec3(0.115, 0.135, 0.185), cloud);
	col = mix(col, cloud_lit, cover * 0.92);

	// lightning: a hard fork inside the deck plus a global sky lift
	float bolt = smoothstep(0.62, 0.86, cloud) * u_flash;
	col += vec3(0.78, 0.86, 1.0) * (bolt * 1.9 + u_flash * 0.42 * cover);

	// act tint — the palette warms as the programme comes up
	vec3 warm = vec3(0.055, 0.020, 0.006) * clamp(u_act, 0.0, 3.0) * 0.30;
	col += warm * (0.4 + u_rms * 0.6);

	COLOR = col;
}
