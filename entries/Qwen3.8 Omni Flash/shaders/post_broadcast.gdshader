shader_type canvas_item;
render_mode blend_mix;

// Final stage: the lens, the tape and the room. Chroma from the analysed
// centroid, gate pulses on the onset curve, and a fade the director owns.

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;

uniform float u_time = 0.0;
uniform float u_rms = 0.0;
uniform float u_kick = 0.0;
uniform float u_snare = 0.0;
uniform float u_onset = 0.0;
uniform float u_centroid = 0.0;
uniform float u_glitch = 0.0;
uniform float u_flash = 0.0;
uniform float u_fade = 1.0;
uniform float u_scanroll = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float dist = length(c);

	// lens barrel: the frame bows outward towards the corners
	vec2 warped = c * (1.0 + dist * dist * 0.055);
	vec2 suv = warped + 0.5;

	// tape head shake: a small vertical jitter that grows with the glitch level.
	// Clamp rather than wrap -- fract() on a [0,1] UV folds the frame in half and
	// splits the picture into two offset panels, which is not a look, it is a bug.
	suv.y = clamp(suv.y + u_glitch * 0.012 * sin(u_time * 47.0 + suv.x * 6.0), 0.0, 1.0);

	// horizontal tearing on onset transients — the sync is genuinely slipping
	float tear_band = step(0.5, hash12(vec2(floor(suv.y * 90.0), floor(u_time * 24.0))));
	suv.x = clamp(suv.x + tear_band * u_glitch * 0.035 * (0.4 + u_onset), 0.0, 1.0);

	// chromatic aberration scaled by spectral centroid: bright mixes split harder
	float ca = (0.0008 + u_centroid * 0.0035 + u_kick * 0.0028 + u_glitch * 0.004) * dist;
	vec2 dir = normalize(c + vec2(1e-6));
	vec3 col;
	col.r = texture(screen_texture, suv + dir * ca).r;
	col.g = texture(screen_texture, suv).g;
	col.b = texture(screen_texture, suv - dir * ca).b;

	// scanline gate + the slow roll of the vertical retrace bar
	float gate = 0.90 + 0.10 * sin(suv.y * 760.0 + u_scanroll);
	col *= gate;
	float roll = fract(suv.y * 1.0 - u_time * 0.12);
	col += vec3(0.045, 0.055, 0.050) * smoothstep(0.86, 1.0, roll) * (0.35 + u_rms);

	// bloom-ish lift on the loudest moments, then a filmic-ish rolloff
	float energy = u_rms * 0.55 + u_kick * 0.45 + u_flash * 1.6;
	col += col * energy * 0.45;
	col = col / (1.0 + col * 0.30);

	// lightning flash washes the whole frame cold
	col += vec3(0.42, 0.52, 0.68) * u_flash * (0.35 + 0.65 * (1.0 - dist));

	// phosphor grain, heavier when the carrier is losing
	float g = hash12(suv * vec2(1920.0, 1080.0) + fract(u_time * 53.0) * 977.0);
	col += (g - 0.5) * (0.012 + u_glitch * 0.038);

	// occasional dropout: short horizontal tape faults, not opaque slabs. They
	// only appear once the carrier is genuinely failing and stay translucent so
	// the picture underneath still reads through them.
	float fault_row = floor(suv.y * 220.0);
	float fault = step(0.9955 - u_glitch * 0.020,
		hash12(vec2(fault_row, floor(u_time * 14.0))));
	float fault_noise = hash21(vec2(suv.x * 900.0, fault_row));
	col = mix(col, col * 0.55 + vec3(fault_noise * 0.45), fault * u_glitch * 0.75);

	// corner vignette and a faint interlace shimmer
	col *= smoothstep(1.02, 0.30, dist) * 0.85 + 0.15;
	col *= 1.0 - 0.03 * sin(suv.y * 2400.0);

	col *= clamp(u_fade, 0.0, 1.0);

	COLOR = vec4(col, 1.0);
}
