shader_type canvas_item;

uniform float u_time = 0.0;
uniform float u_bass = 0.0;
uniform float u_mid = 0.0;
uniform float u_high = 0.0;
uniform float u_beat_pulse = 0.0;
uniform float u_portal_dissolve = 0.0;

mat2 rot2(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, -s), vec2(s, c));
}

float smin(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}

float sdBox(vec3 p, vec3 b) {
	vec3 q = abs(p) - b;
	return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
}

float sdCross(vec3 p, float w) {
	float da = sdBox(p.xyz, vec3(10.0, w, w));
	float db = sdBox(p.yzx, vec3(w, 10.0, w));
	float dc = sdBox(p.zxy, vec3(w, w, 10.0));
	return min(da, min(db, dc));
}

float mapScene(vec3 p, out float mat_id) {
	// Infinite tunnel repetition with twist
	vec3 q = p;
	q.xy *= rot2(p.z * 0.08 + u_time * 0.18);
	vec3 cell = mod(q + 2.0, 4.0) - 2.0;

	// Menger-style cross lattice
	float lattice = sdBox(cell, vec3(1.15 + u_bass * 0.12));
	float c = sdCross(cell * 1.4, 0.42 + u_beat_pulse * 0.06) / 1.4;
	lattice = max(lattice, -c);

	// Orbiting smooth-min metaball core along camera path
	vec3 orb_p = p - vec3(sin(u_time * 1.3) * 0.7, cos(u_time * 1.1) * 0.5, u_time * 2.8 + 4.2);
	float sph1 = length(orb_p) - (0.48 + u_beat_pulse * 0.25);
	vec3 orb2_p = orb_p - vec3(cos(u_time * 2.3) * 0.85, sin(u_time * 2.0) * 0.85, 0.2);
	float sph2 = length(orb2_p) - (0.28 + u_high * 0.14);
	float orbs = smin(sph1, sph2, 0.45);

	mat_id = (orbs < lattice) ? 1.0 : 0.0;
	return smin(lattice, orbs, 0.22);
}

vec3 calcNormal(vec3 p) {
	float dummy = 0.0;
	vec2 e = vec2(0.0025, 0.0);
	return normalize(vec3(
		mapScene(p + e.xyy, dummy) - mapScene(p - e.xyy, dummy),
		mapScene(p + e.yxy, dummy) - mapScene(p - e.yxy, dummy),
		mapScene(p + e.yyx, dummy) - mapScene(p - e.yyx, dummy)
	));
}

vec3 palette(float t) {
	vec3 a = vec3(0.45, 0.50, 0.55);
	vec3 b = vec3(0.45, 0.42, 0.45);
	vec3 c = vec3(1.0, 1.0, 1.0);
	vec3 d = vec3(0.05, 0.35, 0.75);
	return a + b * cos(6.28318 * (c * t + d));
}

void fragment() {
	vec2 res = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 uv = (FRAGCOORD.xy - 0.5 * res) / res.y;

	// Portal dissolve opening in center at end of Act 1
	float r = length(uv);
	if (u_portal_dissolve > 0.001) {
		float portal_r = u_portal_dissolve * 1.35;
		if (r < portal_r) {
			discard;
		}
	}

	vec3 ro = vec3(sin(u_time * 0.7) * 0.35, cos(u_time * 0.6) * 0.25, u_time * 2.8);
	vec3 rd = normalize(vec3(uv, 1.15 - u_beat_pulse * 0.1));
	rd.xy *= rot2(sin(u_time * 0.35) * 0.22);

	float t = 0.0;
	float glow = 0.0;
	float mat_id = 0.0;
	bool hit = false;

	for (int i = 0; i < 64; i++) {
		vec3 p = ro + rd * t;
		float d = mapScene(p, mat_id);
		glow += 0.014 / (0.04 + abs(d));
		if (d < 0.003) {
			hit = true;
			break;
		}
		if (t > 36.0) {
			break;
		}
		t += d * 0.85;
	}

	vec3 col = vec3(0.015, 0.02, 0.05);
	if (hit) {
		vec3 p = ro + rd * t;
		vec3 n = calcNormal(p);
		float fresnel = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
		vec3 base = palette(p.z * 0.06 + u_time * 0.12 + mat_id * 0.4);
		float diff = max(dot(n, normalize(vec3(0.4, 0.7, -0.5))), 0.08);
		col = base * diff + vec3(0.15, 0.9, 1.0) * fresnel * (0.9 + u_beat_pulse * 1.1);
		col *= exp(-0.045 * t);
	}

	// Volumetric neon glow
	vec3 glow_col = mix(vec3(0.0, 0.75, 1.0), vec3(1.0, 0.2, 0.7), u_mid);
	col += glow_col * glow * (0.045 + u_beat_pulse * 0.055);

	// Glowing portal rim during Act 1 -> Act 2 transition
	if (u_portal_dissolve > 0.001) {
		float portal_r = u_portal_dissolve * 1.35;
		float ring = exp(-abs(r - portal_r) * 32.0);
		col += vec3(0.3, 0.95, 1.0) * ring * 2.4;
	}

	COLOR = vec4(col, 1.0);
}
