shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Wet tarmac under the transmitter. Ripples are pushed out by the analysed kick
// and snare envelopes; the puddle specular picks up the colour of the current act.

uniform float u_time = 0.0;
uniform float u_rms = 0.0;
uniform float u_kick = 0.0;
uniform float u_snare = 0.0;
uniform float u_act = 0.0;
uniform float u_glitch = 0.0;

uniform sampler2D u_field;
uniform float u_has_field = 0.0;

varying vec3 v_world;
varying float v_cam_dist;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 5; i++) {
		s += a * vnoise(p);
		p = p * 2.11 + vec2(5.3, 1.7);
		a *= 0.5;
	}
	return s;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_cam_dist = length(v_world - INV_VIEW_MATRIX[3].xyz);
	vec2 q = v_world.xz * 0.055;
	// heaved, rain-sodden ground; the field texture adds audio-driven swell
	float h = fbm(q * 3.0) * 0.42 + fbm(q * 11.0) * 0.10;
	if (u_has_field > 0.5) {
		vec2 tuv = v_world.xz * 0.02 + 0.5;
		h += (texture(u_field, tuv).a - 0.5) * 1.7 * (0.4 + u_rms * 1.6);
	}
	VERTEX.y += h;
}

void fragment() {
	vec2 w = v_world.xz;
	float scale = 0.16;

	// ---- ripples: expanding rings launched by kick and snare ----------------
	float rings = 0.0;
	float r = length(w) * scale;
	rings += sin(r * 46.0 - u_time * 5.2) * u_kick * 0.55;
	rings += sin(r * 78.0 - u_time * 9.0 + 1.7) * u_snare * 0.35;
	rings += sin((w.x * 0.9 + w.y * 0.44) * 12.0 - u_time * 3.1) * u_rms * 0.22;

	// ---- puddles: patches of mirror standing in the tarmac ------------------
	float patch = fbm(w * 0.075);
	float puddle = smoothstep(0.52, 0.66, patch);

	// ---- surface relief -----------------------------------------------------
	float grain = fbm(w * 2.4);
	float normal_bump = rings * 0.9 + (grain - 0.5) * 0.35;
	NORMAL = normalize(vec3(normal_bump * 0.35, 1.0, normal_bump * 0.22));

	vec3 asphalt = mix(vec3(0.020, 0.022, 0.028), vec3(0.048, 0.052, 0.062), grain);
	asphalt = mix(asphalt, vec3(0.010, 0.012, 0.016), puddle);

	// act palette reflected in the water
	vec3 tint0 = vec3(0.10, 0.32, 0.26);
	vec3 tint1 = vec3(0.14, 0.44, 0.62);
	vec3 tint2 = vec3(0.62, 0.22, 0.48);
	vec3 tint3 = vec3(0.86, 0.82, 0.72);
	vec3 tint = mix(tint0, tint1, clamp(u_act, 0.0, 1.0));
	tint = mix(tint, tint2, clamp(u_act - 1.0, 0.0, 1.0));
	tint = mix(tint, tint3, clamp(u_act - 2.0, 0.0, 1.0));

	ALBEDO = asphalt;
	METALLIC = puddle * 0.55;
	ROUGHNESS = mix(0.72 - grain * 0.12, 0.045, puddle);
	SPECULAR = mix(0.25, 0.95, puddle);

	// the reflected programme colour, brightest right where the screen faces us.
	// The compute field already carries the act-tinted glow in its RGB channels.
	vec3 glow = tint * (0.10 + u_rms * 0.55 + abs(rings) * 0.85) * puddle;
	if (u_has_field > 0.5) {
		vec2 tuv = v_world.xz * 0.02 + 0.5;
		glow += texture(u_field, tuv).rgb * puddle * 0.85;
	}
	EMISSION = glow * (1.0 - u_glitch * 0.35);

	// distance haze so the field dissolves into the night
	float haze = 1.0 - exp(-v_cam_dist * 0.018);
	ALBEDO = mix(ALBEDO, vec3(0.028, 0.040, 0.062), haze * 0.85);
}
