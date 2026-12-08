shader_type sky;

uniform float u_time = 0.0;
uniform vec3 u_shallow : source_color = vec3(0.04, 0.48, 0.58);
uniform vec3 u_deep : source_color = vec3(0.004, 0.018, 0.052);
uniform vec3 u_lantern : source_color = vec3(0.18, 0.95, 0.78);
uniform float u_tide = 0.0;

float hash31(vec3 p) {
	p = fract(p * vec3(443.897, 397.297, 491.187));
	p += dot(p, p.yxz + 19.19);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash31(i);
	float b = hash31(i + vec3(1.0, 0.0, 0.0));
	float c = hash31(i + vec3(0.0, 1.0, 0.0));
	float d = hash31(i + vec3(1.0, 1.0, 0.0));
	float e = hash31(i + vec3(0.0, 0.0, 1.0));
	float f1 = hash31(i + vec3(1.0, 0.0, 1.0));
	float g = hash31(i + vec3(0.0, 1.0, 1.0));
	float h = hash31(i + vec3(1.0, 1.0, 1.0));
	return mix(mix(mix(a, b, f.x), mix(c, d, f.x), f.y),
		mix(mix(e, f1, f.x), mix(g, h, f.x), f.y), f.z);
}

void sky() {
	vec3 direction = normalize(EYEDIR);
	float height = clamp(direction.y, -1.0, 1.0);
	float depth_fade = smoothstep(-0.9, 0.65, height);
	vec3 color = mix(u_deep, u_shallow * 0.34, depth_fade);

	vec3 current = direction * 3.1 + vec3(u_time * 0.025, -u_time * 0.018, u_time * 0.012);
	float cloud = noise3(current) * 0.58 + noise3(current * 2.1 + 4.7) * 0.42;
	float veil = smoothstep(0.39, 0.82, cloud);
	color += mix(u_deep, u_lantern, 0.72) * veil * (0.32 + u_tide * 0.24);

	float horizon = exp(-abs(height) * 5.2);
	float ribbon = sin(atan(direction.z, direction.x) * 4.0 + u_time * 0.38 + cloud * 3.0);
	color += u_lantern * horizon * smoothstep(0.1, 0.92, ribbon) * 0.38;

	vec3 cell = floor(direction * 150.0);
	float star = hash31(cell);
	if (star > 0.991) {
		float shimmer = 0.55 + 0.45 * sin(u_time * (1.3 + star * 8.0) + star * 82.0);
		color += mix(vec3(0.46, 0.88, 0.94), u_lantern, 0.58)
			* smoothstep(0.991, 0.999, star) * shimmer * depth_fade;
	}

	COLOR = color;
}
