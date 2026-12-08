extends Control

## ALLOTROPE // C-6 — Procedural Demoscene Telemetry, FFT Spectrum & Title Card HUD

var demo_time: float = 0.0
var duration_sec: float = 63.75
var bpm: float = 128.0
var act_id: int = 1
var act_name: String = "ACT I // GRAPHENE HORIZON"
var act_subtitle: String = "sp2 Hexagonal Emergence"
var env_sub: float = 0.0
var env_bass: float = 0.0
var env_mid: float = 0.0
var env_high: float = 0.0
var env_rms: float = 0.0
var kick_pulse: float = 0.0
var snare_pulse: float = 0.0
var is_paused: bool = false
var is_freecam: bool = false
var banner_alpha: float = 0.0

var _spectrum_bars: PackedFloat32Array = PackedFloat32Array()
var _wave_history: PackedFloat32Array = PackedFloat32Array()
const NUM_SPEC_BARS := 20
const WAVE_POINTS := 72

const SCROLLER_TEXT := "   *** ALLOTROPE // C-6 ***   REALTIME GODOT 4.7 FORWARD+ DEMOSCENE PRODUCTION BY GEMINI 4 CARBON   ---   60-ATOM BUCKYBALL C60 & CHIRAL NANOTUBE CATHEDRAL GENERATED IN BLENDER 5.2 BPY   ---   72-STEP SDF RAYMARCHED GYROID/DIAMOND SINGULARITY WITH HARDWARE DEPTH   ---   3600X SP3 MULTIMESH SWARM   ---   PURE NUMPY POLYPHONIC SYNTH + 50HZ SID ARPEGGIO TRIBUTE   ---   GREETINGS TO ALL DEMOSCENERS & AGENTIC CODERS!   "


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_spectrum_bars.resize(NUM_SPEC_BARS)
	_spectrum_bars.fill(0.0)
	_wave_history.resize(WAVE_POINTS)
	_wave_history.fill(0.0)


func update_telemetry(state: Dictionary, delta: float) -> void:
	demo_time = float(state.get("time", 0.0))
	duration_sec = maxf(float(state.get("duration", 63.75)), 1.0)
	bpm = float(state.get("bpm", 128.0))
	act_id = int(state.get("act_id", 1))
	act_name = str(state.get("act_name", act_name))
	act_subtitle = str(state.get("act_subtitle", act_subtitle))
	env_sub = float(state.get("sub", 0.0))
	env_bass = float(state.get("bass", 0.0))
	env_mid = float(state.get("mid", 0.0))
	env_high = float(state.get("high", 0.0))
	env_rms = float(state.get("rms", 0.0))
	kick_pulse = float(state.get("kick", 0.0))
	snare_pulse = float(state.get("snare", 0.0))
	is_paused = bool(state.get("paused", false))
	is_freecam = bool(state.get("freecam", false))
	banner_alpha = float(state.get("banner_alpha", 0.0))

	# Synthesize 20-band visual spectrum interpolation from 5 FFT envelopes + harmonic modulation
	for i in range(NUM_SPEC_BARS):
		var frac := float(i) / float(NUM_SPEC_BARS - 1)
		var target := 0.0
		if frac < 0.25:
			target = lerpf(env_sub, env_bass, frac / 0.25)
		elif frac < 0.6:
			target = lerpf(env_bass, env_mid, (frac - 0.25) / 0.35)
		else:
			target = lerpf(env_mid, env_high, (frac - 0.6) / 0.4)
		var ripple := 0.82 + 0.28 * sin(demo_time * (9.0 + float(i) * 0.7) + float(i) * 1.1)
		target = clampf(target * ripple + kick_pulse * (1.0 - frac) * 0.35, 0.0, 1.25)
		var cur := _spectrum_bars[i]
		var rate := 22.0 if target > cur else 8.5
		_spectrum_bars[i] = lerpf(cur, target, clampf(delta * rate, 0.0, 1.0))

	# Push waveform scope sample
	for i in range(WAVE_POINTS - 1):
		_wave_history[i] = _wave_history[i + 1]
	var synth_osc := sin(demo_time * 34.0) * env_bass * 0.55 + sin(demo_time * 97.0) * env_mid * 0.32 + cos(demo_time * 183.0) * env_high * 0.22
	_wave_history[WAVE_POINTS - 1] = clampf(synth_osc + kick_pulse * 0.35 * sin(demo_time * 55.0), -1.0, 1.0)

	queue_redraw()


func _draw() -> void:
	var vp := size
	if vp.x < 64.0 or vp.y < 64.0:
		return
	var font := ThemeDB.fallback_font
	if font == null:
		return

	var col_cyan := Color(0.10, 0.88, 1.0, 0.92)
	var col_amber := Color(1.0, 0.56, 0.16, 0.92)
	var col_panel := Color(0.025, 0.04, 0.075, 0.70)
	var col_border := Color(0.12, 0.72, 0.95, 0.45 + 0.35 * kick_pulse)
	var col_muted := Color(0.62, 0.76, 0.88, 0.82)
	var col_white := Color(0.95, 0.98, 1.0, 0.96)

	# 1. TOP-LEFT CARBON-6 TELEMETRY PANEL
	var card_rect := Rect2(20.0, 18.0, 448.0, 102.0)
	draw_rect(card_rect, col_panel, true)
	draw_rect(card_rect, col_border, false, 1.5)
	draw_rect(Rect2(20.0, 18.0, 4.0, 102.0), col_cyan.lerp(col_amber, kick_pulse), true)

	# Rotating C-6 Hexagonal Atom Emblem
	var hex_center := Vector2(58.0, 69.0)
	var hex_rad := 22.0 + 4.0 * kick_pulse
	var hex_pts := PackedVector2Array()
	for k in range(7):
		var ang := demo_time * 0.9 + float(k % 6) * (TAU / 6.0)
		hex_pts.append(hex_center + Vector2(cos(ang), sin(ang)) * hex_rad)
	draw_polyline(hex_pts, col_cyan, 1.8, true)
	for k in range(6):
		var dot_col := col_amber if (k % 2 == 0) else col_cyan
		draw_circle(hex_pts[k], 2.8 + 1.2 * env_high, dot_col)
	draw_circle(hex_center, 5.0 + 2.5 * env_bass, col_amber)

	# Title & Act Typography
	draw_string(font, Vector2(96.0, 44.0), "ALLOTROPE // C-6", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, col_white)
	draw_string(font, Vector2(310.0, 43.0), "GEMINI 4 CARBON", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col_amber)
	draw_string(font, Vector2(96.0, 66.0), act_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col_cyan)
	draw_string(font, Vector2(96.0, 84.0), act_subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col_muted)

	var beat_total := demo_time * (bpm / 60.0)
	var bar_num := int(beat_total / 4.0) + 1
	var beat_in_bar := int(beat_total) % 4 + 1
	var cam_tag := "FREE-CAM [RMB/ARROWS+WASD]" if is_freecam else ("PAUSED" if is_paused else "DIRECTOR CAM")
	var fps := Engine.get_frames_per_second()
	var stats_line := "%03d BPM  |  BAR %02d.%d  |  %05.2fs / %.1fs  |  %s  |  %d FPS" % [
		int(bpm), bar_num, beat_in_bar, demo_time, duration_sec, cam_tag, fps
	]
	draw_string(font, Vector2(96.0, 106.0), stats_line, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col_muted)

	# 2. BOTTOM-RIGHT FFT SPECTRUM & OSCILLOSCOPE PANEL
	var spec_w := 286.0
	var spec_h := 84.0
	var spec_x := vp.x - spec_w - 20.0
	var spec_y := vp.y - spec_h - 46.0
	var spec_rect := Rect2(spec_x, spec_y, spec_w, spec_h)
	draw_rect(spec_rect, col_panel, true)
	draw_rect(spec_rect, col_border, false, 1.2)
	draw_string(font, Vector2(spec_x + 10.0, spec_y + 16.0), "FFT SPECTRUM // C-6 ACOUSTICS", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col_muted)

	var bar_area_x := spec_x + 10.0
	var bar_area_y := spec_y + 74.0
	var bar_step := 7.6
	for i in range(NUM_SPEC_BARS):
		var v := clampf(_spectrum_bars[i], 0.02, 1.15)
		var bh := v * 46.0
		var bx := bar_area_x + float(i) * bar_step
		var bcol := col_cyan.lerp(col_amber, clampf(float(i) / float(NUM_SPEC_BARS) + v * 0.25, 0.0, 1.0))
		draw_rect(Rect2(bx, bar_area_y - bh, 5.2, bh), bcol, true)

	# Mini Oscilloscope on right half of spectrum panel
	var scope_x0 := spec_x + 170.0
	var scope_w := 104.0
	var scope_cy := spec_y + 48.0
	var wave_pts := PackedVector2Array()
	for i in range(WAVE_POINTS):
		var wx := scope_x0 + (float(i) / float(WAVE_POINTS - 1)) * scope_w
		var wy := scope_cy - _wave_history[i] * 22.0
		wave_pts.append(Vector2(wx, wy))
	draw_polyline(wave_pts, col_amber, 1.6, true)

	# 3. BOTTOM TIMELINE PROGRESS BAR, CONTROLS HINT & DEMOSCENE SCROLLER
	var bar_y := vp.y - 34.0
	draw_rect(Rect2(0.0, bar_y, vp.x, 34.0), Color(0.015, 0.024, 0.048, 0.84), true)
	var prog := clampf(demo_time / duration_sec, 0.0, 1.0)
	draw_rect(Rect2(0.0, bar_y, vp.x * prog, 2.5), col_cyan.lerp(col_amber, prog), true)

	# Act tick markers along timeline bar (0s, 15s, 30s, 48.75s)
	var act_starts := [0.0, 15.0, 30.0, 48.75]
	for a_t in act_starts:
		var tx := (float(a_t) / duration_sec) * vp.x
		draw_line(Vector2(tx, bar_y), Vector2(tx, bar_y + 7.0), col_white, 1.5)

	# Classic Demoscene Sine-Wave Marquee Scroller (left 58% of bottom bar)
	var scroll_speed := 68.0
	var char_advance := 8.2
	var total_scroll_px := float(SCROLLER_TEXT.length()) * char_advance
	var scroll_offset := fmod(demo_time * scroll_speed, total_scroll_px)
	var max_scroll_x := vp.x - 455.0
	var first_idx := int(scroll_offset / char_advance)
	var sub_px := fmod(scroll_offset, char_advance)
	var visible_chars := int(maxf(max_scroll_x, 120.0) / char_advance) + 2
	for c_i in range(visible_chars):
		var str_idx := (first_idx + c_i) % SCROLLER_TEXT.length()
		var ch := SCROLLER_TEXT.substr(str_idx, 1)
		var cx := 20.0 + float(c_i) * char_advance - sub_px
		if cx < 14.0 or cx > max_scroll_x:
			continue
		var wave_y := sin(demo_time * 4.5 + float(first_idx + c_i) * 0.22) * 3.0
		var c_col := col_cyan.lerp(col_amber, 0.5 + 0.5 * sin(float(first_idx + c_i) * 0.12 + demo_time * 2.0))
		draw_string(font, Vector2(cx, bar_y + 22.0 + wave_y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, c_col)

	var ctrl_hint := "[1-4] Act  [Space] Pause  [C] Free-Cam  [R] Restart  [H] HUD"
	draw_string(font, Vector2(vp.x - 435.0, bar_y + 22.0), ctrl_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col_muted)

	# 4. CINEMATIC ACT TITLE BANNER (Fades in on Act transitions)
	if banner_alpha > 0.01:
		var ba := clampf(banner_alpha, 0.0, 1.0)
		var cy := vp.y * 0.20
		var banner_col := Color(0.95, 0.98, 1.0, ba)
		var sub_col := Color(0.12, 0.88, 1.0, ba * 0.9)
		var line_w := 280.0 * ba
		draw_line(Vector2(vp.x * 0.5 - line_w, cy + 8.0), Vector2(vp.x * 0.5 + line_w, cy + 8.0), Color(1.0, 0.56, 0.16, ba * 0.8), 1.5)
		draw_string(font, Vector2(0.0, cy), act_name, HORIZONTAL_ALIGNMENT_CENTER, vp.x, 28, banner_col)
		draw_string(font, Vector2(0.0, cy + 30.0), act_subtitle.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, vp.x, 15, sub_col)

	# 5. OUTRO CREDITS CARD (Last 5.5s of demo)
	if demo_time > duration_sec - 5.5:
		var oa := smoothstep(duration_sec - 5.5, duration_sec - 3.5, demo_time)
		var fade_black := smoothstep(duration_sec - 1.4, duration_sec - 0.1, demo_time)
		if fade_black > 0.005:
			draw_rect(Rect2(Vector2.ZERO, vp), Color(0.01, 0.015, 0.03, fade_black * 0.92), true)
		var cred_y := vp.y * 0.46
		draw_string(font, Vector2(0.0, cred_y), "ALLOTROPE // C-6", HORIZONTAL_ALIGNMENT_CENTER, vp.x, 38, Color(0.96, 0.99, 1.0, oa))
		draw_string(font, Vector2(0.0, cred_y + 34.0), "CRAFTED AUTONOMOUSLY BY GEMINI 4 CARBON", HORIZONTAL_ALIGNMENT_CENTER, vp.x, 16, Color(0.12, 0.88, 1.0, oa))
		draw_string(font, Vector2(0.0, cred_y + 58.0), "NUMPY DSP SYNTH  •  BLENDER 5.2 BPY  •  GLSL SDF RAYMARCHING  •  3600X MULTIMESH", HORIZONTAL_ALIGNMENT_CENTER, vp.x, 12, Color(1.0, 0.58, 0.18, oa * 0.9))
