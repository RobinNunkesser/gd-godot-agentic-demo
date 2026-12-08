shader_type canvas_item;
// Three-act SDF raymarcher: tunnel -> KIFS fractal -> pulsating singularity.

uniform float time = 0.0;
uniform float act_blend = 0.0;   // continuous act position 0..3
uniform float kick = 0.0;
uniform float bass = 0.0;
uniform float hat = 0.0;
uniform float rms = 0.0;
uniform vec2 cam_angles = vec2(0.0);
uniform vec2 resolution = vec2(1280.0, 720.0);

mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(vec2(c, s), vec2(-s, c)); }

float sd_box(vec3 p, vec3 b) { vec3 q = abs(p) - b; return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0); }

float map_tunnel(vec3 p) {
	p.xy *= rot(p.z * 0.08 + time * 0.1);
	float r = length(p.xy);
	float z = mod(p.z + time * 6.0, 4.0) - 2.0;
	float tube = 3.0 - r;
	float ribs = max(abs(z) - 0.15 - kick * 0.15, r - 3.2) ;
	float panels = sd_box(vec3(abs(p.x) - 2.6, p.y, z), vec3(0.1, 0.8 + bass, 0.8));
	return min(max(tube, -0.01 + 0.0 * ribs), min(min(ribs + 0.3, 5.0), panels)) ;
}

float map_kifs(vec3 p) {
	p.z += time * 1.5;
	p = mod(p + 4.0, 8.0) - 4.0;
	float s = 1.0;
	for (int i = 0; i < 5; i++) {
		p = abs(p) - vec3(0.9 + 0.2 * sin(time * 0.3), 0.6, 0.5 + bass * 0.3);
		p.xy *= rot(0.5 + time * 0.07);
		p.yz *= rot(0.4);
		p *= 1.35; s *= 1.35;
	}
	return sd_box(p, vec3(0.9)) / s;
}

float map_core(vec3 p) {
	p.xz *= rot(time * 0.4);
	p.xy *= rot(time * 0.25);
	float d = length(p) - (1.6 + kick * 0.5);
	float w = sin(p.x * 5.0 + time * 3.0) * sin(p.y * 5.0) * sin(p.z * 5.0) * (0.12 + bass * 0.2);
	d += w;
	float tor = length(vec2(length(p.xz) - 3.2 - sin(time) * 0.3, p.y)) - 0.18;
	float tor2 = length(vec2(length(p.xy) - 4.6, p.z)) - 0.1;
	return min(d, min(tor, tor2));
}

float map(vec3 p, out float which) {
	float a = act_blend;
	float d0 = map_tunnel(p), d1 = map_kifs(p), d2 = map_core(p);
	float w0 = clamp(1.0 - a, 0.0, 1.0);
	float w1 = clamp(1.0 - abs(a - 1.0), 0.0, 1.0);
	float w2 = clamp(a - 1.0, 0.0, 1.0);
	which = w1 + 2.0 * w2;
	// distance blend; act 2 keeps some fractal field around the core
	float d = d0 * w0 + d1 * w1 + mix(min(d2, d1 + 0.6), d2, 0.5) * w2;
	return d;
}

vec3 palette(float t, float act) {
	vec3 a = vec3(0.5), b = vec3(0.5);
	vec3 c = vec3(1.0);
	vec3 d0 = vec3(0.0, 0.33, 0.67);
	vec3 d1 = vec3(0.8, 0.9, 0.0);
	vec3 d2 = vec3(0.0, 0.1, 0.2);
	vec3 d = act < 1.0 ? mix(d0, d1, act) : mix(d1, d2, clamp(act - 1.0, 0.0, 1.0));
	return a + b * cos(6.28318 * (c * t + d));
}

void fragment() {
	vec2 uv = (UV - 0.5) * vec2(resolution.x / resolution.y, 1.0) * 2.0;
	float ac = act_blend;
	vec3 ro = vec3(0.0, 0.0, -time * 0.0);
	if (ac < 1.0) ro = vec3(sin(time * 0.5) * 0.5, cos(time * 0.4) * 0.4, 0.0);
	else if (ac < 2.0) ro = vec3(0.4, 0.2, 0.0);
	else ro = vec3(0.0, 0.5, -9.0 + kick * 0.6);
	vec3 rd = normalize(vec3(uv, 1.6 - rms * 0.5));
	rd.yz *= rot(cam_angles.y);
	rd.xz *= rot(cam_angles.x + (ac > 2.0 ? sin(time * 0.3) * 0.3 : 0.0));
	rd.xy *= rot(time * 0.05 + kick * 0.04);

	float t = 0.0, which = 0.0, d = 0.0;
	int steps = 0;
	for (int i = 0; i < 80; i++) {
		d = map(ro + rd * t, which);
		if (d < 0.003 * t || t > 40.0) break;
		t += d * 0.8;
		steps = i;
	}
	float glow = float(steps) / 80.0;
	vec3 col = vec3(0.0);
	vec3 bg = palette(0.6 + uv.y * 0.2, ac) * 0.08;
	if (t < 40.0) {
		vec3 p = ro + rd * t;
		float dummy;
		vec2 e = vec2(0.01, 0.0);
		vec3 n = normalize(vec3(map(p + e.xyy, dummy) - map(p - e.xyy, dummy),
			map(p + e.yxy, dummy) - map(p - e.yxy, dummy),
			map(p + e.yyx, dummy) - map(p - e.yyx, dummy)));
		vec3 l = normalize(vec3(0.4, 0.8, -0.5));
		float diff = max(dot(n, l), 0.0);
		float fres = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
		float fog = exp(-t * 0.06);
		col = palette(length(p) * 0.15 + time * 0.05 + glow, ac) * (0.15 + diff * 0.8);
		col += fres * palette(time * 0.1 + 0.5, ac) * (0.8 + kick * 2.0);
		col *= fog;
		col += bg * (1.0 - fog);
	} else {
		col = bg;
	}
	col += palette(time * 0.1 + glow, ac) * pow(glow, 3.0) * (0.6 + kick * 1.5 + hat * 0.5);
	COLOR = vec4(col, 1.0);
}
