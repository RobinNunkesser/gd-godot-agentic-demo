shader_type canvas_item;
render_mode unshaded;

uniform float clock = 0.0;
uniform int act = 0;
uniform float beat_pulse = 0.0;

mat2 rot(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, -s), vec2(s, c));
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float torus_xy(vec3 p, float radius, float thickness) {
	return length(vec2(length(p.xy) - radius, p.z)) - thickness;
}

vec2 scene(vec3 p) {
	if (act == 0) {
		vec3 q = p - vec3(0.0, 0.0, 4.4);
		q.xy *= rot(clock * 0.19);
		q.xz *= rot(clock * 0.14);
		float crystal = (abs(q.x) + abs(q.y) + abs(q.z) - 1.28) * 0.57735;
		float shell = abs(crystal) - 0.035;
		float core = length(q) - 0.38;
		float rings = torus_xy(q, 1.48, 0.022);
		q.yz *= rot(1.05);
		rings = min(rings, torus_xy(q, 1.9, 0.016));
		return shell < min(core, rings) ? vec2(shell, 1.0) :
			(core < rings ? vec2(core, 2.0) : vec2(rings, 3.0));
	}
	if (act == 1) {
		p.z += (clock - 24.0) * 1.55;
		vec3 q = p;
		q.z = mod(q.z + 1.6, 3.2) - 1.6;
		float frame = abs(max(abs(p.x) - 2.15, abs(p.y) - 1.48)) - 0.035;
		frame = max(frame, abs(q.z) - 0.035);
		float rails = min(length(abs(p.xy) - vec2(2.15, 1.48)) - 0.025,
			length(abs(p.xy) - vec2(1.82, 1.18)) - 0.012);
		float diamond = abs(abs(p.x) + abs(p.y) - 2.35) * 0.707 - 0.018;
		diamond = max(diamond, abs(q.z - 0.8) - 0.018);
		float structure = min(frame, min(rails, diamond));
		vec3 core_p = p;
		core_p.z = mod(core_p.z + 4.8, 9.6) - 4.8;
		float core = length(core_p) - 0.22;
		return structure < core ? vec2(structure, 3.0) : vec2(core, 2.0);
	}
	vec3 q = p - vec3(0.0, 0.0, 5.0);
	q.xy *= rot(clock * 0.07);
	float sphere = length(q) - 0.62;
	float rings = torus_xy(q, 1.35, 0.025);
	vec3 r = q;
	r.yz *= rot(0.85);
	rings = min(rings, torus_xy(r, 1.85, 0.025));
	r.xz *= rot(1.15);
	rings = min(rings, torus_xy(r, 2.35, 0.018));
	float fragments = length(vec2(length(q.xy) - 2.7, q.z)) - 0.012;
	fragments = max(fragments, sin(atan(q.y, q.x) * 20.0 + clock * 0.8) * 0.13);
	rings = min(rings, fragments);
	return sphere < rings ? vec2(sphere, 2.0) : vec2(rings, 3.0);
}

vec3 normal_at(vec3 p) {
	vec2 e = vec2(0.003, 0.0);
	return normalize(vec3(
		scene(p + e.xyy).x - scene(p - e.xyy).x,
		scene(p + e.yxy).x - scene(p - e.yxy).x,
		scene(p + e.yyx).x - scene(p - e.yyx).x
	));
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	uv.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float t = clock;
	vec3 cyan = vec3(0.13, 0.83, 0.92);
	vec3 amber = vec3(1.0, 0.32, 0.10);
	vec3 accent = act == 2 ? amber : cyan;
	vec3 ro = vec3(0.12 * sin(t * 0.2), 0.08 * cos(t * 0.17), 0.0);
	vec3 rd = normalize(vec3(uv, 1.75));
	rd.xy *= rot(0.025 * sin(t * 0.22));

	vec3 color = vec3(0.003, 0.009, 0.025);
	color += vec3(0.012, 0.035, 0.06) * exp(-length(uv) * 1.4);
	vec2 star_uv = uv * 115.0;
	vec2 cell = floor(star_uv);
	float star = hash21(cell);
	float dot_size = length(fract(star_uv) - 0.5);
	color += vec3(0.35, 0.64, 0.8) * smoothstep(0.045, 0.0, dot_size) *
		step(0.994, star) * (0.5 + 0.5 * sin(t * 2.0 + star * 100.0));

	float travel = 0.0;
	float glow = 0.0;
	vec2 hit = vec2(1.0, 0.0);
	for (int i = 0; i < 72; i++) {
		vec3 p = ro + rd * travel;
		hit = scene(p);
		glow += exp(-abs(hit.x) * 18.0) * 0.012 / (1.0 + travel * travel * 0.04);
		if (hit.x < 0.002 || travel > 22.0) {
			break;
		}
		travel += max(hit.x * 0.72, 0.015);
	}
	if (travel < 22.0 && hit.x < 0.002) {
		vec3 p = ro + rd * travel;
		vec3 n = normal_at(p);
		vec3 light_dir = normalize(vec3(-0.5, 0.8, -1.0));
		float diffuse = max(dot(n, light_dir), 0.0);
		float fresnel = pow(1.0 - abs(dot(n, rd)), 2.2);
		float specular = pow(max(dot(reflect(-light_dir, n), -rd), 0.0), 24.0);
		vec3 surface = vec3(0.025, 0.065, 0.09) + accent * (diffuse * 0.3 + fresnel * 0.65);
		if (hit.y > 1.5 && hit.y < 2.5) {
			surface = accent * (1.2 + 0.8 * beat_pulse) + vec3(0.75);
		} else if (hit.y > 2.5) {
			surface = accent * (0.8 + beat_pulse * 0.6) + vec3(specular * 0.6);
		} else {
			surface += vec3(specular) * 0.8;
			float grid = pow(abs(sin(p.y * 22.0 + p.x * 12.0)), 30.0);
			surface += cyan * grid * 0.12;
		}
		color += surface * exp(-travel * 0.035);
	}
	color += accent * glow * (0.25 + 0.25 * beat_pulse);
	float center_glow = exp(-length(uv) * (act == 2 ? 3.2 : 5.0));
	color += accent * center_glow * (0.08 + 0.09 * beat_pulse);
	float transition = mod(t, 24.0);
	float flash = exp(-transition * 3.5) * 0.28;
	color += accent * flash;
	float fade_in = smoothstep(0.0, 2.0, t);
	float fade_out = 1.0 - smoothstep(69.0, 72.0, t);
	color *= fade_in * fade_out;
	color *= 1.0 - 0.35 * smoothstep(0.4, 1.45, length(uv));
	color = color / (1.0 + color);
	color = pow(color, vec3(0.82));
	float bars = step(0.065, UV.y) * step(UV.y, 0.935);
	COLOR = vec4(color * bars, 1.0);
}
