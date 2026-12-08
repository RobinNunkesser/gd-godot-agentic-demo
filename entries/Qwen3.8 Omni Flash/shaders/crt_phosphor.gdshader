shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

// The picture tube itself. Everything the demo "broadcasts" is drawn here:
// static, colour bars, test card, programme content and the sign-off circle.
// The director drives it entirely from the analysed audio envelopes.

uniform float u_time = 0.0;
uniform float u_act = 0.0;        // continuous 0..3, fractional during a crossfade
uniform float u_rms = 0.0;
uniform float u_kick = 0.0;
uniform float u_snare = 0.0;
uniform float u_hat = 0.0;
uniform float u_onset = 0.0;
uniform float u_centroid = 0.0;
uniform float u_glitch = 0.0;     // 0 = locked, 1 = the picture is falling apart
uniform float u_hold = 0.0;       // horizontal hold slip, grows in act 1
uniform float u_whiteout = 0.0;
uniform float u_fade = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float hash11(float p) {
	p = fract(p * 0.1031);
	p += dot(p, p + 33.33);
	return fract(p * p);
}

float vnoise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// SMPTE-ish colour bars, the universal "the transmitter is alive" signal.
vec3 colour_bars(vec2 uv) {
	vec3 bars[8];
	bars[0] = vec3(0.76, 0.76, 0.76);
	bars[1] = vec3(0.76, 0.76, 0.00);
	bars[2] = vec3(0.00, 0.76, 0.76);
	bars[3] = vec3(0.00, 0.76, 0.00);
	bars[4] = vec3(0.76, 0.00, 0.76);
	bars[5] = vec3(0.76, 0.00, 0.00);
	bars[6] = vec3(0.00, 0.00, 0.76);
	bars[7] = vec3(0.09, 0.09, 0.11);
	float idx = floor(clamp(uv.x, 0.0, 0.999) * 8.0);
	int i = int(idx);
	vec3 c = bars[7];
	if (i == 0) { c = bars[0]; }
	else if (i == 1) { c = bars[1]; }
	else if (i == 2) { c = bars[2]; }
	else if (i == 3) { c = bars[3]; }
	else if (i == 4) { c = bars[4]; }
	else if (i == 5) { c = bars[5]; }
	else if (i == 6) { c = bars[6]; }
	// the low-amplitude strip under the bars
	if (uv.y < 0.14) {
		float s = floor(clamp(uv.x, 0.0, 0.999) * 4.0);
		if (s < 1.0) { c = vec3(0.06, 0.02, 0.10); }
		else if (s < 2.0) { c = vec3(0.10, 0.10, 0.12); }
		else if (s < 3.0) { c = vec3(0.02, 0.08, 0.12); }
		else { c = vec3(0.12, 0.02, 0.06); }
	}
	return c;
}

// Test card: concentric circles, a radiale graticule and a centre cross.
float test_card(vec2 p, float scale) {
	float r = length(p) * scale;
	float ring = abs(fract(r * 3.0) - 0.5);
	ring = smoothstep(0.03, 0.0, ring);
	float ang = atan(p.y, p.x) / PI;
	float spoke = abs(fract(ang * 12.0) - 0.5);
	spoke = smoothstep(0.06, 0.0, spoke) * step(0.12, r);
	float cross = min(smoothstep(0.012, 0.0, abs(p.x * scale)),
					  smoothstep(0.012, 0.0, abs(p.y * scale)));
	return max(ring + spoke * 0.7, cross);
}

// A scrolling block ticker: reads as text without pretending to be legible.
float ticker(vec2 uv, float speed) {
	float row = uv.y;
	if (row < 0.0 || row > 0.10) {
		return 0.0;
	}
	float x = uv.x * 34.0 + u_time * speed * 9.0;
	float cell = floor(x);
	float h = hash21(vec2(cell, 7.0));
	if (h < 0.28) {
		return 0.0;
	}
	vec2 f = fract(vec2(x, row * 34.0));
	float glyph = step(0.18, f.x) * step(0.18, f.y) * (1.0 - step(0.86, f.x)) * (1.0 - step(0.86, f.y));
	return glyph * (0.6 + 0.4 * h);
}

// Analyser bars along the bottom — the most direct audio-visual link on screen.
float analyser(vec2 uv, out float level) {
	level = 0.0;
	if (uv.y > 0.30) {
		return 0.0;
	}
	float cells = 48.0;
	float x = uv.x * cells;
	float cell = floor(x);
	// each bar reads a different slice of the spectrum via the centroid envelope
	float phase = cell * 0.21 + u_time * 1.7;
	float v = u_rms * (0.45 + 0.55 * abs(sin(phase)))
			+ u_kick * 0.55 * exp(-abs(cell - 4.0) * 0.22)
			+ u_snare * 0.45 * exp(-abs(cell - cells * 0.55) * 0.10)
			+ u_hat * 0.40 * smoothstep(cells * 0.6, cells, cell)
			+ u_centroid * 0.30 * smoothstep(cells * 0.25, cells, cell);
	v = clamp(v, 0.0, 1.0);
	level = v;
	float h = v * 0.28;
	float bar = step(h, uv.y) * step(fract(x), 0.80);
	// the "peak hold" cap that analogue analysers showed
	float cap = step(h, uv.y) * (1.0 - step(h + 0.012, uv.y));
	return max(bar, cap * 0.9);
}

// Sign-off circle: the classic end-of-transmission card.
float signoff(vec2 p, float radius) {
	float r = length(p);
	float disc = 1.0 - smoothstep(radius - 0.01, radius + 0.004, r);
	float ring = smoothstep(0.016, 0.0, abs(r - radius));
	float grid = 0.0;
	grid += smoothstep(0.008, 0.0, abs(fract(p.x * 9.0) - 0.5) - 0.492);
	grid += smoothstep(0.008, 0.0, abs(fract(p.y * 9.0) - 0.5) - 0.492);
	return max(ring, disc * 0.10 + grid * 0.55 * disc);
}

void fragment() {
	vec2 uv = UV;
	vec2 p = uv - 0.5;

	// geometric barrel of the tube face
	vec2 curved = p * (1.0 + dot(p, p) * 0.30);
	vec2 suv = curved + 0.5;

	// horizontal hold slip: the whole picture tears sideways
	float slip = u_hold * 0.35;
	suv.x = clamp(suv.x + slip * sin(u_time * 5.5 + suv.y * 22.0), 0.0, 1.0);

	vec3 img = vec3(0.0);

	// ---- act 1: carrier loss, mostly static -------------------------------
	float grain = hash21(suv * vec2(520.0, 400.0) + vec2(u_time * 61.0, u_time * 17.0));
	float band = vnoise2(vec2(suv.y * 7.0, u_time * 0.9));
	vec3 static_img = vec3(grain * 0.95 + band * 0.34);
	static_img *= vec3(0.66, 0.76, 0.74);
	// a single weak carrier line fighting through the noise
	float carrier = smoothstep(0.020, 0.0, abs(suv.y - 0.5 - 0.06 * sin(u_time * 2.2))) * 0.35;
	static_img += vec3(0.30, 0.55, 0.42) * carrier * (1.0 - u_glitch * 0.5);

	// ---- act 2: colour bars locking on ------------------------------------
	vec3 bars = colour_bars(suv);
	float card = test_card(curved, 2.6);
	bars = mix(bars, vec3(0.85, 0.92, 0.88), card * 0.35);
	// the bars arrive out of the static, so they flicker while sync is acquired
	float lock = 1.0 - u_glitch;
	bars *= 0.55 + 0.45 * lock;
	bars += vec3(0.6, 0.9, 0.7) * ticker(suv - vec2(0.0, 0.06), 0.6) * 0.5 * lock;

	// ---- act 3: full programme -------------------------------------------
	// a rotating interference field stands in for the broadcast content
	float a = atan(curved.y, curved.x);
	float r = length(curved);
	float petals = sin(a * (6.0 + floor(u_centroid * 8.0)) + u_time * 1.4 - r * 14.0);
	float field = smoothstep(-0.15, 0.85, petals);
	vec3 prog = mix(vec3(0.02, 0.05, 0.10), vec3(0.10, 0.62, 0.95), field);
	prog = mix(prog, vec3(0.95, 0.32, 0.62), smoothstep(0.4, 1.0, r * 1.7 + u_onset * 0.4) * 0.55);
	prog += vec3(0.98, 0.80, 0.30) * pow(max(0.0, 1.0 - r * 2.6), 2.2) * (0.4 + u_kick * 1.6);
	// breathing concentric rings on the snare
	prog += vec3(0.35, 0.90, 1.0) * smoothstep(0.05, 0.0, abs(fract(r * 8.0 - u_time * 0.6) - 0.5) - 0.46) * u_snare;
	float level = 0.0;
	float bars_an = analyser(suv, level);
	prog += mix(vec3(0.15, 0.95, 0.65), vec3(1.0, 0.85, 0.25), smoothstep(0.0, 0.28, level)) * bars_an;
	prog += vec3(0.90, 0.95, 1.0) * ticker(suv - vec2(0.0, 0.315), 1.4) * 0.55;

	// ---- act 4: sign-off and collapse -------------------------------------
	float so = signoff(curved, 0.34 + u_whiteout * 0.10);
	vec3 off = vec3(0.80, 0.86, 0.92) * so;
	off += vec3(1.0) * u_whiteout;

	// ---- assemble by act ---------------------------------------------------
	// Each weight ramps to zero a quarter-act away from its centre, so two adjacent
	// weights always sum to exactly one and the crossfade lasts ~2.2 s.
	float w0 = clamp(1.0 - abs(u_act - 0.0) * 8.0, 0.0, 1.0);
	float w1 = clamp(1.0 - abs(u_act - 1.0) * 8.0, 0.0, 1.0);
	float w2 = clamp(1.0 - abs(u_act - 2.0) * 8.0, 0.0, 1.0);
	float w3 = clamp(1.0 - abs(u_act - 3.0) * 8.0, 0.0, 1.0);
	img = static_img * w0 + bars * w1 + prog * w2 + off * w3;

	// dropout: individual scanlines drop out while the transmitter fails
	float line_id = floor(suv.y * 300.0);
	float drop = step(0.994 - u_glitch * 0.012,
		hash11(line_id * 1.37 + floor(u_time * 12.0)));
	img = mix(img, img * 0.3 + vec3(hash21(vec2(line_id, u_time)) * 0.22),
		drop * (0.35 + u_glitch * 0.45));

	// aperture grille: the shadow mask that gives a CRT its tri-strip texture.
	// At this camera the tube is only a few hundred pixels wide, so a fixed high
	// frequency would alias into moire. fwidth measures the real pixel footprint
	// and fades the mask out whenever a triad is thinner than a pixel.
	vec2 mask_uv = suv * vec2(768.0, 540.0);
	// how many screen pixels one triad of the mask actually occupies
	float triad_px = 3.0 / max(768.0 * fwidth(suv.x), 1e-5);
	float triad_budget = clamp(triad_px / 3.0, 0.0, 1.0);
	float strip = mod(mask_uv.x, 3.0);
	// one gaussian per gun, centred on 0.5 / 1.5 / 2.5, so every channel reaches
	// a true 1.0 peak and the dark valleys stay shallow
	vec3 d = abs(vec3(strip) - vec3(0.5, 1.5, 2.5));
	vec3 mask = vec3(0.42) + vec3(0.58) * exp(-d * d * 6.5);
	img *= mix(vec3(1.0), mask, 0.45 * triad_budget);

	// scanlines and the flyback retrace bar, same derivative-driven attenuation
	float line_px = (TAU / 2640.0) / max(fwidth(suv.y), 1e-5);
	float scan_budget = clamp(line_px / 2.0, 0.0, 1.0);
	img *= 1.0 - 0.22 * scan_budget * (0.5 + 0.5 * cos(suv.y * 2640.0));
	float retrace = fract(suv.y * 1.0 + u_time * 0.55);
	img += vec3(0.10, 0.16, 0.14) * smoothstep(0.97, 1.0, retrace) * (0.4 + u_rms);

	// edge geometry: rounded tube corners fall off to black
	float edge = smoothstep(0.50, 0.455, max(abs(curved.x), abs(curved.y) * 1.14));
	img *= edge;

	// phosphor bloom around bright content, driven by the audio
	img += img * img * (0.35 + u_rms * 0.9 + u_kick * 0.5);

	// the screen is never perfectly dark, it holds a residual glow
	img += vec3(0.012, 0.020, 0.018) * (0.4 + u_onset * 2.0) * edge;

	img *= u_fade;

	// unshaded: ALBEDO is the final pixel, which is exactly what a self-lit
	// picture tube wants -- the glass makes its own light, scene lighting is
	// irrelevant and would only wash the image out
	ALBEDO = img;
}
