// ORBITAL CANTICLE -- crystal shards orbiting the torus knot.
// Instance transforms stay identity; the knot curve is re-evaluated on the GPU.
// INSTANCE_CUSTOM: x = curve parameter seed, y = orbit angle, z = orbit radius, w = speed.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform float u_time = 0.0;
uniform float u_scale = 2.2;
uniform float u_reveal = 1.0;
uniform float u_kick = 0.0;
uniform float u_burst = 0.0;
uniform float u_size = 0.09;
uniform float u_glow = 1.0;
uniform vec3 u_col : source_color = vec3(0.15, 0.55, 1.0);

varying float v_seed;

vec3 knot(float s) {
	float ph = s * 6.2831853;
	float r = cos(5.0 * ph) + 2.0;
	return vec3(r * cos(3.0 * ph), -sin(5.0 * ph), r * sin(3.0 * ph)) * u_scale;
}

mat3 axis_rot(vec3 a, float ang) {
	float c = cos(ang);
	float s = sin(ang);
	float t = 1.0 - c;
	return mat3(
			vec3(t * a.x * a.x + c, t * a.x * a.y + s * a.z, t * a.x * a.z - s * a.y),
			vec3(t * a.x * a.y - s * a.z, t * a.y * a.y + c, t * a.y * a.z + s * a.x),
			vec3(t * a.x * a.z + s * a.y, t * a.y * a.z - s * a.x, t * a.z * a.z + c));
}

void vertex() {
	float seed = INSTANCE_CUSTOM.x;
	float spd = INSTANCE_CUSTOM.w;
	float s = fract(seed + u_time * spd * 0.012);
	vec3 c = knot(s);
	vec3 tng = normalize(knot(s + 0.0015) - c);
	vec3 ref = abs(tng.y) > 0.95 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
	vec3 nrm = normalize(cross(tng, ref));
	vec3 bin = cross(tng, nrm);
	float a = INSTANCE_CUSTOM.y + u_time * (0.6 + spd);
	float rad = INSTANCE_CUSTOM.z * (1.0 + u_kick * 0.7) + u_burst * (4.0 + seed * 18.0);
	vec3 center = c + (nrm * cos(a) + bin * sin(a)) * rad;

	vec3 axis = normalize(vec3(sin(seed * 12.9), cos(seed * 7.3), 0.45));
	mat3 rot = axis_rot(axis, u_time * (1.5 + spd * 2.0) + seed * 40.0);
	float vis = 1.0 - smoothstep(u_reveal - 0.02, u_reveal, s);
	float sz = u_size * (0.4 + fract(seed * 17.0)) * vis * (1.0 + u_kick * 0.5);
	VERTEX = rot * (VERTEX * sz) + center;
	NORMAL = rot * NORMAL;
	v_seed = seed;
}

void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	vec3 tint = mix(u_col, vec3(1.0, 0.25, 0.6), step(0.75, fract(v_seed * 31.0)));
	ALBEDO = tint * 0.2;
	METALLIC = 0.6;
	ROUGHNESS = 0.08;
	EMISSION = tint * (0.12 + fres * 1.1 + u_kick * 0.6) * u_glow;
}
