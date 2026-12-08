shader_type canvas_item;

uniform float u_time = 0.0;
uniform float u_act = 0.0;
uniform float u_kick = 0.0;
uniform float u_snare = 0.0;
uniform float u_energy = 0.0;
uniform float u_fade = 1.0;
uniform float u_aspect = 1.7778;

mat2 rotate2d(float angle) {
	float s = sin(angle);
	float c = cos(angle);
	return mat2(vec2(c, s), vec2(-s, c));
}

float sd_box(vec3 p, vec3 b) {
	vec3 q = abs(p) - b;
	return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
}

float sd_torus(vec3 p, vec2 t) {
	vec2 q = vec2(length(p.xz) - t.x, p.y);
	return length(q) - t.y;
}

float smooth_union(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}

float map_scene(vec3 p) {
	p.xz *= rotate2d(u_time * (0.08 + u_act * 0.025));
	p.xy *= rotate2d(sin(u_time * 0.17) * 0.24);

	float pulse = 1.0 + u_kick * 0.16;
	float core = length(p) - 1.18 * pulse;
	float shell = abs(length(p) - (2.05 + sin(p.y * 4.0 + u_time) * 0.08)) - 0.035;

	float gyroid = abs(sin(p.x * 2.7) * cos(p.y * 2.7) + sin(p.y * 2.7) * cos(p.z * 2.7) + sin(p.z * 2.7) * cos(p.x * 2.7));
	float lattice = gyroid * 0.19 - 0.052;
	lattice = max(lattice, -(length(p) - 2.85));

	vec3 q = p;
	q.yz *= rotate2d(u_time * 0.22);
	float orbit = sd_torus(q, vec2(2.25, 0.07 + u_snare * 0.025));
	vec3 r = p;
	r.xy *= rotate2d(PI * 0.5);
	float orbit_b = sd_torus(r, vec2(2.25, 0.07));

	vec3 folded = abs(p);
	folded -= vec3(1.35, 0.85, 1.35);
	float pillars = sd_box(folded, vec3(0.10, 1.45, 0.10));
	pillars = max(pillars, -(length(p.xz) - 2.35));

	float act0 = min(core, smooth_union(shell, lattice, 0.12));
	float act1 = smooth_union(lattice, min(orbit, orbit_b), 0.14);
	float act2 = smooth_union(min(orbit, orbit_b), pillars, 0.16);
	float act3 = smooth_union(core, abs(length(p) - 2.5) - 0.025, 0.2);
	act3 = min(act3, pillars * 0.8);

	float lower = u_act < 1.0 ? act0 : (u_act < 2.0 ? act1 : act2);
	float result = mix(lower, act3, smoothstep(2.0, 3.0, u_act));
	return result;
}

vec3 scene_normal(vec3 p) {
	vec2 e = vec2(0.0018, 0.0);
	return normalize(vec3(
		map_scene(p + e.xyy) - map_scene(p - e.xyy),
		map_scene(p + e.yxy) - map_scene(p - e.yxy),
		map_scene(p + e.yyx) - map_scene(p - e.yyx)
	));
}

vec3 spectrum(float x) {
	vec3 a = vec3(0.13, 0.18, 0.30);
	vec3 b = vec3(0.48, 0.42, 0.50);
	vec3 c = vec3(1.0, 0.92, 0.76);
	vec3 d = vec3(0.02, 0.28, 0.57) + vec3(u_act * 0.08, -u_act * 0.035, -u_act * 0.06);
	return a + b * cos(6.28318 * (c * x + d));
}

void fragment() {
	vec2 uv = (UV * 2.0 - 1.0);
	uv.x *= u_aspect;

	float cam_phase = u_time * 0.075;
	float radius = 6.8 - u_kick * 0.35 - smoothstep(2.0, 3.0, u_act) * 1.1;
	vec3 ro = vec3(sin(cam_phase) * radius, 1.15 + sin(u_time * 0.11) * 0.9, cos(cam_phase) * radius);
	vec3 target = vec3(0.0, 0.05 + sin(u_time * 0.07) * 0.25, 0.0);
	vec3 forward = normalize(target - ro);
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), forward));
	vec3 up = cross(forward, right);
	vec3 rd = normalize(forward * 1.9 + uv.x * right + uv.y * up);

	float travel = 0.0;
	float glow = 0.0;
	float material_id = 0.0;
	bool hit = false;
	for (int i = 0; i < 88; i++) {
		vec3 p = ro + rd * travel;
		float d = map_scene(p);
		glow += 0.010 / (0.035 + abs(d));
		if (d < 0.0015) {
			hit = true;
			material_id = 0.25 + length(p) * 0.12;
			break;
		}
		travel += d * 0.72;
		if (travel > 18.0) {
			break;
		}
	}

	vec3 color = vec3(0.003, 0.006, 0.018);
	float vignette = max(0.0, 1.0 - 0.28 * dot(uv, uv));
	float stars = pow(max(0.0, fract(sin(dot(floor(uv * 240.0), vec2(127.1, 311.7))) * 43758.5453) - 0.997), 14.0);
	color += stars * vec3(0.25, 0.45, 0.65);

	if (hit) {
		vec3 p = ro + rd * travel;
		vec3 n = scene_normal(p);
		vec3 light_dir = normalize(vec3(-0.35, 0.75, 0.4));
		float diffuse = max(dot(n, light_dir), 0.0);
		float rim = pow(1.0 - max(dot(n, -rd), 0.0), 2.4);
		float stripes = 0.5 + 0.5 * sin(p.y * 10.0 - u_time * 3.2 + p.x * 2.0);
		vec3 base = spectrum(material_id + u_time * 0.018 + u_kick * 0.08);
		color = base * (0.22 + diffuse * 0.8 + stripes * 0.18);
		color += spectrum(material_id + 0.18) * rim * (1.1 + u_energy);
		color += pow(max(dot(reflect(-light_dir, n), -rd), 0.0), 28.0) * vec3(1.1, 0.85, 1.0);
	}

	color += spectrum(0.42 + u_time * 0.012) * glow * (0.016 + u_kick * 0.010);
	float scan = 0.97 + 0.03 * sin(UV.y * 720.0);
	color *= vignette * scan;
	float flash = u_snare * exp(-6.0 * abs(uv.x));
	color += vec3(0.08, 0.13, 0.22) * flash;
	color = color / (1.0 + color);
	color = pow(color, vec3(0.82));
	COLOR = vec4(color * u_fade, 1.0);
}
