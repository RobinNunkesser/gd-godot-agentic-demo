shader_type spatial;
render_mode unshaded, cull_front, blend_mix, depth_draw_never;

uniform float u_time = 0.0;
uniform float u_kick = 0.0;
uniform float u_snare = 0.0;
uniform float u_rms = 0.0;
uniform float u_act = 0.0;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

mat2 rot2(float a) {
	float s = sin(a);
	float c = cos(a);
	return mat2(vec2(c, -s), vec2(s, c));
}

float sd_gyroid(vec3 p, float scale) {
	p *= scale;
	return abs(dot(sin(p), cos(p.yzx))) / scale;
}

vec2 map_sdf(vec3 p) {
	// Rotate core
	p.xz *= rot2(u_time * 0.35);
	p.xy *= rot2(u_time * 0.22);

	// KIFS-like octahedral folding in Acts 1-3
	float fold_amt = smoothstep(0.5, 2.5, u_act);
	vec3 q = p;
	for (int i = 0; i < 3; i++) {
		q = mix(q, abs(q) - vec3(0.55 + u_kick * 0.12), fold_amt * 0.65);
		q.xz *= rot2(0.45 + u_time * 0.1);
	}

	float base_r = 2.0 + u_kick * 0.32 + sin(u_time * 2.0) * 0.12;
	float sphere = length(p) - base_r;

	// Gyroid carving
	float g = sd_gyroid(q + vec3(u_time * 0.3), 2.4 + u_act * 0.5) - (0.28 + u_rms * 0.12);
	float d = max(sphere, g);

	// Inner glowing plasma core
	float inner = length(p) - (0.85 + u_kick * 0.25);
	float trap = clamp(length(q) * 0.4, 0.0, 1.0);
	return vec2(min(d, inner), trap);
}

vec3 calc_normal(vec3 p) {
	vec2 e = vec2(0.004, 0.0);
	return normalize(vec3(
		map_sdf(p + e.xyy).x - map_sdf(p - e.xyy).x,
		map_sdf(p + e.yxy).x - map_sdf(p - e.yxy).x,
		map_sdf(p + e.yyx).x - map_sdf(p - e.yyx).x
	));
}

void fragment() {
	vec3 ro = CAMERA_POSITION_WORLD;
	vec3 rd = normalize(v_world_pos - ro);
	// Core is centered at world origin (0, 2.5, 0) - adjust relative to node origin
	vec3 center = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 oc = ro - center;

	float bound_r = 5.0;
	float b = dot(oc, rd);
	float c = dot(oc, oc) - bound_r * bound_r;
	float h = b * b - c;

	if (h < 0.0) {
		discard;
	}

	h = sqrt(h);
	float t_near = max(0.0, -b - h);
	float t_far = -b + h;

	float t = t_near;
	float glow = 0.0;
	bool hit = false;
	float trap_val = 0.0;

	for (int i = 0; i < 48; i++) {
		vec3 p = oc + rd * t;
		vec2 res = map_sdf(p);
		float d = res.x;
		trap_val = res.y;
		glow += exp(-abs(d) * 5.5) * 0.045;
		if (d < 0.004) {
			hit = true;
			break;
		}
		t += max(d * 0.75, 0.02);
		if (t > t_far) {
			break;
		}
	}

	vec3 c1 = mix(vec3(0.08, 0.85, 1.0), vec3(1.0, 0.2, 0.65), clamp(u_act * 0.5, 0.0, 1.0));
	vec3 c2 = mix(vec3(0.55, 0.2, 1.0), vec3(1.0, 0.82, 0.25), clamp((u_act - 1.5) * 0.6, 0.0, 1.0));

	vec3 final_col = vec3(0.0);
	float alpha = 0.0;

	if (hit) {
		vec3 p = oc + rd * t;
		vec3 n = calc_normal(p);
		float fresnel = pow(1.0 - max(dot(n, -rd), 0.0), 2.5);
		vec3 light_dir = normalize(vec3(0.6, 0.8, 0.4));
		float diff = max(dot(n, light_dir), 0.0);

		vec3 base = mix(c1, c2, trap_val);
		final_col = base * (0.35 + diff * 0.85) + mix(c2, vec3(1.0), 0.4) * fresnel * (1.8 + u_kick * 1.4);
		final_col += glow * c1 * (1.2 + u_snare * 0.8);
		alpha = 1.0;
	} else {
		// Smooth volumetric aura halo
		final_col = mix(c1, c2, 0.5) * glow * (1.6 + u_kick * 1.1 + u_rms * 0.8);
		alpha = clamp(glow * 1.35, 0.0, 0.92);
	}

	ALBEDO = final_col;
	ALPHA = alpha;
}
