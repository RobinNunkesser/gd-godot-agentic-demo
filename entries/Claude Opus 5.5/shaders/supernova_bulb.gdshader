// ORBITAL CANTICLE -- raymarched Mandelbulb inside a proxy cube.
// The cube is drawn with front-face culling so the march also works from inside.
// Ray origin/direction are evaluated in object space -> node transform = fractal transform.
// Writes DEPTH so the fractal correctly intersects other geometry.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_always, shadows_disabled, fog_disabled;

uniform float u_time = 0.0;
uniform float u_power = 8.0;
uniform float u_kick = 0.0;
uniform float u_low = 0.0;
uniform float u_high = 0.0;
uniform float u_glow = 1.0;
uniform float u_hue = 0.0;
uniform float u_dissolve = 0.0;

const float HALF = 1.3;

varying vec3 v_obj;
varying vec3 v_ro;

void vertex() {
	v_obj = VERTEX;
	v_ro = (inverse(MODEL_MATRIX) * vec4(INV_VIEW_MATRIX[3].xyz, 1.0)).xyz;
}

float de(vec3 p, out float trap) {
	vec3 z = p;
	float dr = 1.0;
	float r = 0.0;
	trap = 1e9;
	for (int i = 0; i < 7; i++) {
		r = length(z);
		if (r > 2.0) {
			break;
		}
		r = max(r, 1e-6);
		float theta = acos(clamp(z.y / r, -1.0, 1.0)) * u_power;
		float phi = atan(z.z, z.x) * u_power + u_time * 0.2;
		dr = pow(r, u_power - 1.0) * u_power * dr + 1.0;
		float zr = pow(r, u_power);
		z = zr * vec3(sin(theta) * cos(phi), cos(theta), sin(theta) * sin(phi)) + p;
		trap = min(trap, dot(z, z));
	}
	return 0.5 * log(max(r, 1e-6)) * r / dr;
}

float de0(vec3 p) {
	float t;
	return de(p, t);
}

vec3 palette(float t) {
	return 0.5 + 0.5 * cos(6.2831853 * (vec3(1.0, 0.8, 0.55) * t + vec3(0.62, 0.85, 0.1) + u_hue));
}

void fragment() {
	vec3 ro = v_ro;
	vec3 rd = normalize(v_obj - ro);
	vec3 inv = 1.0 / (rd + vec3(1e-6));
	vec3 t0 = (vec3(-HALF) - ro) * inv;
	vec3 t1 = (vec3(HALF) - ro) * inv;
	vec3 tmin = min(t0, t1);
	vec3 tmax = max(t0, t1);
	float tn = max(max(max(tmin.x, tmin.y), tmin.z), 0.0);
	float tf = min(min(tmax.x, tmax.y), tmax.z);

	float t = tn;
	float trap = 0.0;
	bool hit = false;
	int steps = 0;
	for (int i = 0; i < 100; i++) {
		vec3 p = ro + rd * t;
		float d = de(p, trap);
		if (d < 0.0006 + 0.0012 * t) {
			hit = true;
			break;
		}
		t += d * 0.85;
		steps = i;
		if (t > tf) {
			break;
		}
	}
	if (!hit) {
		discard;
	}
	vec3 p = ro + rd * t;
	float e = 0.0008;
	vec2 k = vec2(1.0, -1.0);
	vec3 n = normalize(k.xyy * de0(p + k.xyy * e) + k.yyx * de0(p + k.yyx * e)
			+ k.yxy * de0(p + k.yxy * e) + k.xxx * de0(p + k.xxx * e));

	// dissolve for the coda: hash-based holes that grow
	float hsh = fract(sin(dot(floor(p * 40.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	if (hsh < u_dissolve) {
		discard;
	}

	vec3 l = normalize(vec3(0.6, 0.8, 0.3));
	float dif = clamp(dot(n, l), 0.0, 1.0);
	float ao = clamp(1.0 - float(steps) / 100.0, 0.0, 1.0);
	float rim = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 3.0);
	vec3 base = palette(sqrt(trap) * 0.55 + u_time * 0.03);
	vec3 col = base * (0.15 + 0.85 * dif) * ao * ao;
	col += palette(0.6 + u_time * 0.05) * rim * (0.5 + 1.2 * u_high);
	col += base * exp(-trap * 3.0) * (0.2 + 1.4 * u_kick) * u_glow;
	col *= 1.0 + u_low * 0.5;
	ALBEDO = col;

	vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * MODEL_MATRIX * vec4(p, 1.0);
	DEPTH = clip.z / clip.w;
}
