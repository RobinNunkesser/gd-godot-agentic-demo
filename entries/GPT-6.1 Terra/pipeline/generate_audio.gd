extends SceneTree

const SAMPLE_RATE := 32000
const DURATION := 72
const OUTPUT := "res://entries/GPT-6.1 Terra/assets/phase.wav"
const TAU_F := 6.283185307179586
const NOTES := [0, 3, 7, 10, 12, 10, 7, 3]
const ROOTS := [0, -5, -3, -7]


func _init() -> void:
	var samples := PackedByteArray()
	samples.resize(SAMPLE_RATE * DURATION * 2)
	var noise_state := 1234567
	for i in SAMPLE_RATE * DURATION:
		var t := float(i) / SAMPLE_RATE
		var beat := t * 2.0
		var beat_phase := fmod(beat, 1.0)
		var half_phase := fmod(beat * 2.0, 1.0)
		var beat_index := int(beat)
		var bar := int(beat / 4.0)
		var root: int = ROOTS[int(bar / 2) % ROOTS.size()]
		var kick := sin(TAU_F * (48.0 * beat_phase * 0.5 + 6.0 * (1.0 - exp(-beat_phase * 18.0))))
		kick *= exp(-beat_phase * 10.0) * 0.55
		noise_state = (noise_state * 1103515245 + 12345) & 0x7fffffff
		var noise := float(noise_state) / 1073741824.0 - 1.0
		var snare := noise * exp(-beat_phase * 19.0) * 0.20 if beat_index % 4 == 1 or beat_index % 4 == 3 else 0.0
		var hat := noise * exp(-half_phase * 35.0) * 0.075
		var bass_frequency := 55.0 * pow(2.0, float(root) / 12.0)
		var bass := (sin(TAU_F * bass_frequency * t) + 0.35 * sin(TAU_F * bass_frequency * 2.0 * t))
		bass *= exp(-beat_phase * 3.6) * 0.18
		var note: int = NOTES[int(beat * 2.0) % NOTES.size()] + root
		var frequency := 220.0 * pow(2.0, float(note) / 12.0)
		var pluck := sin(TAU_F * frequency * t + 0.4 * sin(TAU_F * frequency * 2.0 * t))
		pluck *= exp(-half_phase * 5.5) * 0.12
		var pad_freq := 110.0 * pow(2.0, float(root) / 12.0)
		var pad := sin(TAU_F * pad_freq * t) + sin(TAU_F * pad_freq * 1.189207 * t)
		pad += sin(TAU_F * pad_freq * 1.498307 * t)
		pad *= 0.025 * (0.7 + 0.3 * sin(TAU_F * 0.13 * t))
		var arrangement := smoothstep(0.0, 4.0, t) * (1.0 - smoothstep(68.0, 72.0, t))
		var drums := smoothstep(2.0, 8.0, t)
		if t >= 46.0 and t < 48.0:
			drums *= 1.0 - smoothstep(46.0, 48.0, t)
		var sample := clampf((pad + pluck + (kick + snare + hat + bass) * drums) * arrangement, -0.95, 0.95)
		samples.encode_s16(i * 2, int(sample * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = samples
	var error := stream.save_to_wav(OUTPUT)
	if error != OK:
		printerr("Cannot save synthesized audio: ", error)
		quit(1)
		return
	print("Generated ", OUTPUT, " (", DURATION, " seconds)")
	quit(0)
