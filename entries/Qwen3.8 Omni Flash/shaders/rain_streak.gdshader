shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never;

// Rain streaks in front of the tube. Each instance is a thin quad that falls,
// catches the act palette and dissolves on the onset transients.

uniform float u_time = 0.0;
uniform float u_act = 0.0;
uniform float u_rms = 0.0;
uniform float u_wind = 0.0;

varying vec4 v_custom;

vec3 act_palette(float act) {
	vec3 c0 = vec3(0.16, 0.62, 0.48);
	vec3 c1 = vec3(0.24, 0.72, 1.00);
	vec3 c2 = vec3(1.00, 0.36, 0.72);
	vec3 c3 = vec3(0.94, 0.96, 1.00);
	vec3 t = mix(c0, c1, clamp(act, 0.0, 1.0));
	t = mix(t, c2, clamp(act - 1.0, 0.0, 1.0));
	t = mix(t, c3, clamp(act - 2.0, 0.0, 1.0));
	return t;
}

void vertex() {
	v_custom = INSTANCE_CUSTOM;
}

void fragment() {
	// custom data: x = seed, y = fall speed, z = streak length, w = brightness
	float seed = v_custom.r;
	float speed = v_custom.g;
	float len = v_custom.z;
	float bright = v_custom.w;

	float travel = fract(UV.y + u_time * speed * 0.35 + seed);
	float streak = smoothstep(0.0, len, travel) * (1.0 - smoothstep(len, len + 0.35, travel));

	// the streak leans with the wind so the whole field shears together
	float lane = smoothstep(0.42, 0.5, UV.x + u_wind * (travel - 0.5) * 0.6)
			   * (1.0 - smoothstep(0.5, 0.58, UV.x + u_wind * (travel - 0.5) * 0.6));

	float a = streak * lane * bright * (0.16 + u_rms * 0.55);
	ALBEDO = act_palette(u_act) * (0.35 + 0.35 * seed) * a * 1.6;
}
