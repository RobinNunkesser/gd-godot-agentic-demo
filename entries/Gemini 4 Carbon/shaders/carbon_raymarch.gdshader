shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_always;

// ALLOTROPE // C-6 — Real-time SDF Raymarched Morphing Carbon Singularity
// Morphs continuously across sp2 Orbital Torus -> Gyroid Carbon Foam -> sp3 Diamond-Schwarz Lattice
// Writes exact Forward+ hardware DEPTH so surrounding 3D meshes intersect and occlude accurately.

uniform float u_time = 0.0;
uniform float u_morph : hint_range(0.0, 3.0) = 0.0;
uniform float u_bass : hint_range(0.0, 2.0) = 0.0;
uniform float u_mid : hint_range(0.0, 2.0) = 0.0;
uniform float u_high : hint_range(0.0, 2.0) = 0.0;
uniform float u_kick : hint_range(0.0, 2.0) = 0.0;
uniform vec3 u_accent_a : source_color = vec3(0.06, 0.88, 1.0);
uniform vec3 u_accent_b : source_color = vec3(1.0, 0.48, 0.12);

varying vec3 v_world_pos;
varying vec3 v_center_world;

mat2 rot2d(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, s), vec2(-s, c));
}

float smin(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / max(k, 0.0001), 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}

float sd_torus(vec3 p, vec2 t) {
	vec2 q = vec2(length(p.xz) - t.x, p.y);
	return length(q) - t.y;
}

float sd_octahedron(vec3 p, float s) {
	p = abs(p);
	return (p.x + p.y + p.z - s) * 0.57735027;
}

vec2 map_carbon(vec3 p) {
	float pulse = 1.0 + 0.14 * u_bass + 0.16 * u_kick;

	// State 0: sp2 Atomic Nucleus + 3 Orthogonal Electron Orbital Rings
	vec3 q0 = p;
	q0.xz = rot2d(u_time * 0.55) * q0.xz;
	q0.xy = rot2d(u_time * 0.37) * q0.xy;
	float core_sphere = length(q0) - (0.88 * pulse);
	float ring1 = sd_torus(q0, vec2(1.65, 0.13 + 0.05 * u_mid));
	float ring2 = sd_torus(q0.yzx, vec2(1.42, 0.12 + 0.05 * u_high));
	float ring3 = sd_torus(q0.zxy, vec2(1.88, 0.10));
	float d_sp2 = smin(core_sphere, min(ring1, min(ring2, ring3)), 0.28);

	// State 1: C60 / Gyroid Minimal Carbon Aerogel Sphere
	vec3 q1 = p;
	q1.xz = rot2d(u_time * 0.35) * q1.xz;
	q1.yz = rot2d(u_time * 0.24) * q1.yz;
	float scale_g = 3.15 + 0.35 * sin(u_time * 0.6);
	float gyr = abs(dot(sin(q1 * scale_g), cos(q1.zxy * scale_g))) / scale_g - (0.14 + 0.05 * u_bass);
	float bound_sph = length(q1) - (2.10 * pulse);
	float shell = max(bound_sph, gyr);
	float inner_sun = length(q1) - (0.72 + 0.18 * u_kick);
	float d_gyroid = smin(shell, inner_sun, 0.22);

	// State 2: sp3 Diamond-Schwarz Octahedral Crystal Lattice
	vec3 q2 = p;
	q2.xy = rot2d(u_time * 0.42) * q2.xy;
	q2.xz = rot2d(u_time * 0.31) * q2.xz;
	// Kaleidoscopic octahedral fold
	vec3 f = abs(q2);
	if (f.x < f.y) f.xy = f.yx;
	if (f.x < f.z) f.xz = f.zx;
	if (f.y < f.z) f.yz = f.zy;
	float oct = sd_octahedron(q2, 2.35 * pulse);
	float schwarz = (cos(q2.x * 3.4) + cos(q2.y * 3.4) + cos(q2.z * 3.4)) * 0.24;
	float struts = length(f.yz - vec2(0.52 + 0.12 * u_mid)) - 0.14;
	float d_diamond = max(oct, -schwarz * 0.55);
	d_diamond = smin(d_diamond, max(oct - 0.15, struts), 0.18);

	// Smooth 3-stage allotrope interpolation via u_morph in [0..2]
	float m01 = clamp(u_morph, 0.0, 1.0);
	float m12 = clamp(u_morph - 1.0, 0.0, 1.0);
	float d = mix(d_sp2, d_gyroid, smoothstep(0.0, 1.0, m01));
	d = mix(d, d_diamond, smoothstep(0.0, 1.0, m12));

	// Acoustic surface ripple
	d += 0.025 * u_high * sin(p.x * 9.0 + u_time * 8.0) * sin(p.y * 9.0 - u_time * 6.0);

	float mat_val = clamp(length(p) / 2.3, 0.0, 1.0);
	return vec2(d, mat_val);
}

vec3 calc_normal(vec3 p) {
	const vec2 k = vec2(1.0, -1.0);
	const float eps = 0.0025;
	return normalize(
		k.xyy * map_carbon(p + k.xyy * eps).x +
		k.yyx * map_carbon(p + k.yyx * eps).x +
		k.yxy * map_carbon(p + k.yxy * eps).x +
		k.xxx * map_carbon(p + k.xxx * eps).x
	);
}

float calc_ao(vec3 pos, vec3 nor) {
	float occ = 0.0;
	float sca = 1.0;
	for (int i = 0; i < 4; i++) {
		float h = 0.04 + 0.11 * float(i);
		float d = map_carbon(pos + h * nor).x;
		occ += (h - d) * sca;
		sca *= 0.72;
	}
	return clamp(1.0 - 1.8 * occ, 0.15, 1.0);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_center_world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
}

void fragment() {
	vec3 cam_world = INV_VIEW_MATRIX[3].xyz;
	vec3 rd = normalize(v_world_pos - cam_world);
	vec3 ro = cam_world - v_center_world;

	// Analytical bounding sphere intersection (radius 2.95) for fast early-out
	float b = dot(ro, rd);
	float c = dot(ro, ro) - 2.95 * 2.95;
	float disc = b * b - c;
	if (disc < 0.0) {
		discard;
	}

	float sq = sqrt(disc);
	float t_start = max(0.02, -b - sq);
	float t_end = -b + sq;
	if (t_end <= 0.0) {
		discard;
	}

	float t = t_start;
	bool hit = false;
	float glow_acc = 0.0;
	float mat_id = 0.0;

	for (int i = 0; i < 72; i++) {
		vec3 pos = ro + rd * t;
		vec2 res = map_carbon(pos);
		float d = res.x;
		glow_acc += 0.012 / (0.06 + abs(d) * abs(d) * 6.0);
		if (d < 0.0022) {
			hit = true;
			mat_id = res.y;
			break;
		}
		t += d * 0.85;
		if (t > t_end) {
			break;
		}
	}

	if (!hit) {
		// Soft volumetric plasma halo around edges; discard if negligible
		if (glow_acc < 0.18) {
			discard;
		}
		vec3 halo_col = mix(u_accent_a, u_accent_b, 0.35 + 0.35 * sin(u_time)) * glow_acc * (0.35 + 0.45 * u_kick);
		ALBEDO = clamp(halo_col, vec3(0.0), vec3(4.0));
		// Place halo depth at closest ray approach
		vec3 near_world = v_center_world + ro + rd * clamp(-b, t_start, t_end);
		vec4 clip_h = PROJECTION_MATRIX * VIEW_MATRIX * vec4(near_world, 1.0);
		DEPTH = clip_h.z / clip_h.w;
	} else {
		vec3 pos = ro + rd * t;
		vec3 nor = calc_normal(pos);
		vec3 view_dir = -rd;
		float ao = calc_ao(pos, nor);

		vec3 l1 = normalize(vec3(0.6, 0.8, 0.5));
		vec3 l2 = normalize(vec3(-0.7, -0.3, -0.6));

		float diff1 = max(dot(nor, l1), 0.0);
		float diff2 = max(dot(nor, l2), 0.0);

		vec3 h1 = normalize(l1 + view_dir);
		float spec1 = pow(max(dot(nor, h1), 0.0), 48.0);
		float fresnel = pow(1.0 - max(dot(nor, view_dir), 0.0), 3.2);

		// Iridescent diamond/graphene color shift
		vec3 base_carbon = vec3(0.035, 0.045, 0.065);
		vec3 core_plasma = mix(u_accent_b, u_accent_a, mat_id);
		vec3 col = base_carbon * (0.25 + 0.85 * diff1) * ao;
		col += u_accent_a * diff1 * 0.45 * ao;
		col += u_accent_b * diff2 * 0.35 * ao;
		col += mix(u_accent_a, vec3(1.0, 0.95, 0.9), 0.5) * spec1 * 1.4;
		col += mix(u_accent_a, u_accent_b, fresnel) * fresnel * (1.8 + 1.2 * u_bass);

		// Inner nuclear emissive core veins
		float core_glow = exp(-length(pos) * 1.35) * (1.6 + 2.2 * u_kick + 1.1 * u_mid);
		col += core_plasma * core_glow;
		col += u_accent_a * glow_acc * 0.16;

		ALBEDO = col;

		vec3 hit_world = v_center_world + pos;
		vec4 clip_pos = PROJECTION_MATRIX * VIEW_MATRIX * vec4(hit_world, 1.0);
		DEPTH = clip_pos.z / clip_pos.w;
	}
}
