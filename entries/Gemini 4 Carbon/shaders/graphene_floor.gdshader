shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

// ALLOTROPE // C-6 — Procedural sp2 Hexagonal Graphene Acoustic Lattice Floor

uniform float u_time = 0.0;
uniform float u_bass : hint_range(0.0, 2.0) = 0.0;
uniform float u_mid : hint_range(0.0, 2.0) = 0.0;
uniform float u_high : hint_range(0.0, 2.0) = 0.0;
uniform float u_kick : hint_range(0.0, 2.0) = 0.0;
uniform float u_grid_scale = 1.35;
uniform vec3 u_color_primary : source_color = vec3(0.05, 0.88, 1.0);
uniform vec3 u_color_secondary : source_color = vec3(1.0, 0.50, 0.12);

varying vec3 v_local_pos;

// Exact hexagonal lattice distance to nearest edge (0 at honeycomb covalent bond, >0 inside hex cell)
vec4 hex_coords(vec2 p) {
	const vec2 s = vec2(1.0, 1.7320508);
	vec4 hC = floor(vec4(p, p - vec2(0.5, 1.0)) / s.xyxy) + 0.5;
	vec4 h = vec4(p - hC.xy * s, p - (hC.zw + 0.5) * s);
	vec4 chosen = (dot(h.xy, h.xy) < dot(h.zw, h.zw)) ? vec4(h.xy, hC.xy) : vec4(h.zw, hC.zw + 0.5);
	vec2 ap = abs(chosen.xy);
	float edge_d = 0.5 - max(dot(ap, s * 0.5), ap.x);
	return vec4(edge_d, length(chosen.xy), chosen.z, chosen.w);
}

float wave_height(vec2 xz) {
	float r = length(xz);
	float ripple = sin(r * 0.85 - u_time * 4.8) * exp(-r * 0.045);
	float hex_mode = sin(xz.x * 0.35 + u_time * 1.4) * cos(xz.y * 0.35 - u_time * 1.2);
	return ripple * (0.18 + 0.45 * u_bass + 0.35 * u_kick) + hex_mode * (0.08 + 0.12 * u_mid);
}

void vertex() {
	float h = wave_height(VERTEX.xz);
	VERTEX.y += h;
	// Finite-difference normal for realistic dynamic PBR specular ripples
	float eps = 0.18;
	float hx = wave_height(VERTEX.xz + vec2(eps, 0.0));
	float hz = wave_height(VERTEX.xz + vec2(0.0, eps));
	NORMAL = normalize(vec3(h - hx, eps, h - hz));
	v_local_pos = VERTEX;
}

void fragment() {
	float r = length(v_local_pos.xz);
	float horizon_fade = 1.0 - smoothstep(20.0, 44.0, r);

	vec4 hc = hex_coords(v_local_pos.xz * u_grid_scale);
	float edge_d = hc.x;
	float center_d = hc.y;
	float cell_hash = fract(sin(dot(hc.zw, vec2(127.1, 311.7))) * 43758.5453);

	// Covalent sp2 bond lines + carbon vertex nodes
	float bond_line = 1.0 - smoothstep(0.012, 0.048, edge_d);
	float sub_hex = 1.0 - smoothstep(0.005, 0.020, abs(edge_d - 0.14));

	// Concentric beat-driven energy wave rings
	float ring_wave = 0.5 + 0.5 * sin(r * 0.9 - u_time * 5.2);
	ring_wave = pow(ring_wave, 4.0);
	float shock = exp(-abs(r - mod(u_time * 14.0, 38.0)) * 0.55) * (0.6 + 1.4 * u_kick);

	float cell_active = smoothstep(0.78, 0.98, sin(cell_hash * 25.0 + u_time * 2.2) * 0.5 + 0.5) * u_high;

	vec3 base_col = mix(vec3(0.022, 0.028, 0.042), vec3(0.05, 0.065, 0.095), 1.0 - center_d);
	ALBEDO = base_col * horizon_fade;
	METALLIC = 0.88;
	ROUGHNESS = mix(0.13, 0.34, bond_line);
	SPECULAR = 0.75;

	vec3 glow_col = mix(u_color_primary, u_color_secondary, clamp(0.25 + 0.65 * ring_wave + 0.3 * cell_hash, 0.0, 1.0));
	float glow_intensity = bond_line * (0.55 + 1.45 * ring_wave * (0.4 + u_bass) + shock * 2.2);
	glow_intensity += sub_hex * (0.22 + 0.55 * u_mid);
	glow_intensity += (1.0 - smoothstep(0.0, 0.24, center_d)) * cell_active * 1.8;

	EMISSION = glow_col * glow_intensity * horizon_fade;
}
