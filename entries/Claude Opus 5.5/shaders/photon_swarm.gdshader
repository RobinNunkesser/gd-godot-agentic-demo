// ORBITAL CANTICLE -- GPU photon swarm.
// Per instance: transform origin = galactic "scatter" position,
// INSTANCE_CUSTOM.xyz = target direction on the star sphere, .w = random seed.
// All motion (spiral, condensation, burst, collapse) is a pure function of demo time.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float u_time = 0.0;
uniform float u_morph = 0.0;
uniform float u_burst = 0.0;
uniform float u_collapse = 0.0;
uniform float u_radius = 6.0;
uniform float u_kick = 0.0;
uniform float u_high = 0.0;
uniform float u_low = 0.0;
uniform float u_fade = 1.0;
uniform float u_size = 0.12;
uniform vec3 u_col_a : source_color = vec3(0.35, 0.65, 1.0);
uniform vec3 u_col_b : source_color = vec3(1.0, 0.45, 0.75);
uniform vec3 u_col_hot : source_color = vec3(1.0, 0.85, 0.55);

varying float v_seed;
varying float v_m;

void vertex() {
	vec3 scatter = MODEL_MATRIX[3].xyz;
	vec3 dir = INSTANCE_CUSTOM.xyz;
	float seed = INSTANCE_CUSTOM.w;

	float rr = length(scatter.xz);
	float ang = u_time * (0.04 + 0.6 / (4.0 + rr));
	float c = cos(ang);
	float s = sin(ang);
	scatter.xz = vec2(c * scatter.x - s * scatter.z, s * scatter.x + c * scatter.z);
	scatter.y += sin(u_time * 0.7 + seed * 30.0) * 0.4;

	float m = clamp(u_morph * 1.5 - seed * 0.5, 0.0, 1.0);
	m = m * m * (3.0 - 2.0 * m);

	float wave = sin(dir.y * 9.0 + u_time * 2.2) * sin(atan(dir.z, dir.x) * 5.0 - u_time * 1.4);
	vec3 sph = dir * u_radius * (1.0 + 0.06 * wave + 0.12 * u_kick * (0.5 + seed) + 0.08 * u_low);
	vec3 p = mix(scatter, sph, m);
	p += dir * u_burst * (6.0 + seed * 34.0);
	float cl = clamp(u_collapse * 1.3 - seed * 0.3, 0.0, 1.0);
	p = mix(p, dir * 0.15, cl * cl);

	float sz = u_size * (0.5 + seed) * (1.0 + 0.9 * u_kick * m) * (1.0 - 0.6 * cl) * mix(2.6, 1.0, m);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 wp = p + (right * VERTEX.x + up * VERTEX.y) * sz;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
	v_seed = seed;
	v_m = m;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float d = dot(q, q);
	if (d > 1.0) {
		discard;
	}
	float core = exp(-d * 14.0);
	float halo = exp(-d * 3.5) * 0.3;
	vec3 col = mix(u_col_a, u_col_b, smoothstep(0.2, 0.9, v_seed));
	col = mix(col, u_col_hot, clamp(v_m * u_kick, 0.0, 1.0));
	float tw = 0.75 + 0.25 * sin(u_time * 7.0 + v_seed * 120.0) * (0.4 + u_high);
	ALBEDO = col * (core * 3.5 + halo) * tw * mix(1.7, 1.0, v_m);
	ALPHA = clamp(core + halo, 0.0, 1.0) * u_fade;
}
