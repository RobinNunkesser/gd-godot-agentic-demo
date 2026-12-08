shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, blend_add;

uniform float u_time = 0.0;
uniform float u_kick = 0.0;
uniform float u_bass = 0.0;
uniform float u_mid = 0.0;
uniform float u_high = 0.0;
uniform float u_morph = 0.0; // 0..3 continuous act morph
uniform float u_intensity = 1.0;
uniform vec3 u_color_a : source_color = vec3(0.08, 0.85, 1.0);
uniform vec3 u_color_b : source_color = vec3(1.0, 0.16, 0.68);
uniform vec3 u_color_c : source_color = vec3(1.0, 0.72, 0.15);

varying vec3 v_world_pos;

mat2 rot2(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, -s), vec2(s, c));
}

float sd_octahedron(vec3 p, float s) {
	p = abs(p);
	return (p.x + p.y + p.z - s) * 0.57735027;
}

float sd_torus(vec3 p, vec2 t) {
	vec2 q = vec2(length(p.xz) - t.x, p.y);
	return length(q) - t.y;
}

float map_sdf(vec3 p, float t) {
	vec3 q = p;
	q.xz = rot2(t * 0.42 + u_morph * 0.5) * q.xz;
	q.xy = rot2(t * 0.27) * q.xy;

	// KIFS folding for intricate alien fractal silhouette
	float scale = 1.0;
	vec3 fp = q;
	int folds = 4;
	for (int i = 0; i < folds; i++) {
		fp = abs(fp) - vec3(0.32 + 0.12 * sin(t * 0.6 + float(i)), 0.28 + 0.10 * u_bass, 0.34);
		fp.xz = rot2(0.45 + 0.18 * sin(t * 0.35 + u_morph)) * fp.xz;
		fp.yz = rot2(0.35 + 0.15 * cos(t * 0.41)) * fp.yz;
		float k = 1.38;
		fp *= k;
		scale *= k;
	}
	float d_fractal = sd_octahedron(fp, 0.65) / scale;

	// Relativistic swirling accretion torus
	vec3 tp = p;
	tp.xy = rot2(0.35 * sin(t * 0.5)) * tp.xy;
	float swirl = sin(atan(tp.z, tp.x) * 6.0 - t * 3.5) * 0.08 * (1.0 + u_mid);
	float d_ring = sd_torus(tp, vec2(2.35 + 0.35 * u_kick, 0.11 + 0.06 * u_bass)) + swirl;

	// Inner event horizon sphere
	float d_core = length(p) - (0.95 + 0.22 * u_kick);

	// Smooth blend across acts
	float m = clamp(u_morph / 3.0, 0.0, 1.0);
	float d_shape = mix(min(d_fractal, d_ring), min(d_ring, max(-d_core * 0.6, d_fractal)), m);
	return min(d_shape, abs(d_core) + 0.04);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	mat4 inv_model = inverse(MODEL_MATRIX);
	vec3 ro = (inv_model * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 hit_local = (inv_model * vec4(v_world_pos, 1.0)).xyz;
	vec3 rd = normalize(hit_local - ro);

	// Ray-sphere intersection with bounding volume radius 5.5
	float bound_r = 5.5;
	float b = dot(ro, rd);
	float c = dot(ro, ro) - bound_r * bound_r;
	float h = b * b - c;
	if (h < 0.0) {
		discard;
	}
	h = sqrt(h);
	float t_near = max(0.0, -b - h);
	float t_far = min(length(hit_local - ro), -b + h);
	if (t_far <= t_near) {
		discard;
	}

	float t = t_near;
	vec3 accum = vec3(0.0);
	float t_anim = u_time;

	// 42-step volumetric SDF raymarch with glowing field accumulation
	for (int i = 0; i < 42; i++) {
		vec3 pos = ro + rd * t;
		float d = map_sdf(pos, t_anim);

		// Volumetric glow falloff near SDF surface
		float glow = exp(-abs(d) * 7.5) * 0.095;
		float radial = clamp(length(pos) / 4.2, 0.0, 1.0);
		vec3 grad_col = mix(u_color_a, u_color_b, radial);
		grad_col = mix(grad_col, u_color_c, smoothstep(0.55, 1.0, sin(length(pos) * 2.5 - t_anim * 2.2) * 0.5 + 0.5) * (0.35 + 0.65 * u_high));

		accum += grad_col * glow * (0.75 + 0.85 * u_kick + 0.5 * u_mid);

		t += max(abs(d) * 0.52, 0.075);
		if (t > t_far) {
			break;
		}
	}

	// Fade smoothly near sphere boundary to avoid hard edges
	float edge_fade = smoothstep(0.0, 1.8, t_far - t_near);
	vec3 final_col = accum * u_intensity * edge_fade;
	ALBEDO = final_col;
	ALPHA = clamp(length(final_col) * 0.85, 0.0, 1.0);
}
