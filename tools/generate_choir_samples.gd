extends SceneTree
## Renders the choir the songs sing with (Strudel sounds choir_ah, choir_oh):
## the power choir's singers (tools/crowd/) holding one vowel, one seamless
## loop per recorded note, into the file the music synth reads (layout:
## native/strudel/src/synth.h, syn_load_samples).
##   godot --headless --script res://tools/generate_choir_samples.gd [-- wav=<folder>]
## `wav`: also each loop as a .wav, to listen to.

const SectionSynth := preload("res://tools/crowd/choir_section_synth.gd")
const OUT := "res://presentation/audio/music/choir.samples"
const MAGIC := "GHS1"
const SEED := 20261230
## Bank (SYN_SRC_SAMPLE + index; `SRC` in native/strudel/js/host.mjs) -> vowel.
const VOWELS: Array[String] = ["ah", "oh"]
## MIDI notes recorded: a fifth apart, so none is moved over 3.5 semitones.
const NOTES: Array[int] = [40, 47, 54, 61, 68, 75]
const SINGERS := 9
## How far (ratio) the singers are apart in pitch.
const SPREAD := 0.009
const BREATH := Vector2(0.06, 0.13)
const EDGE := 0.6
## Seconds: a loop, the stretch its ends are crossfaded over, and what is
## dropped at the start while the voices ring up.
const LOOP := 2.0
const CROSSFADE := 0.5
const SKIP := 0.15
## Stored at a third of the render rate: a sung vowel has little above 7 kHz.
const DECIMATE := 3
const FILTER_TAPS := 63
## Every note at the same loudness (RMS), as far as its peaks allow.
const RMS := 0.2
const PEAK := 0.95


func _init() -> void:
	var wav := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("wav="):
			wav = arg.trim_prefix("wav=")
			DirAccess.make_dir_recursive_absolute(wav)
	var rate := float(SectionSynth.SAMPLE_RATE) / DECIMATE
	var head := StreamPeerBuffer.new()
	head.put_data(MAGIC.to_ascii_buffer())
	head.put_u32(VOWELS.size() * NOTES.size())
	var pcm := PackedByteArray()
	for bank in VOWELS.size():
		for note in NOTES:
			var hz := 440.0 * pow(2.0, (note - 69) / 12.0)
			var loop := _to_pcm(_loop(VOWELS[bank], hz))
			head.put_u32(bank)
			head.put_u32(loop.size() / 2)
			head.put_float(rate)
			head.put_float(hz)
			pcm.append_array(loop)
			if not wav.is_empty():
				var stream := AudioStreamWAV.new()
				stream.format = AudioStreamWAV.FORMAT_16_BITS
				stream.mix_rate = int(rate)
				stream.data = loop
				stream.save_to_wav(wav.path_join("%s_%d.wav" % [VOWELS[bank], note]))
	var bytes := head.data_array
	bytes.append_array(pcm)
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	if file == null or not file.store_buffer(bytes):
		printerr("cannot write ", OUT)
		quit(1)
		return
	file.close()
	print("render %s: %d notes, %d KB" % [OUT, VOWELS.size() * NOTES.size(), bytes.size() / 1024])
	quit(0)


## One held note as a loop, at the stored rate.
func _loop(vowel: String, hz: float) -> PackedFloat32Array:
	var seconds := SKIP + LOOP + CROSSFADE
	var voices := [{"count": SINGERS, "pitch": Vector2(hz * (1.0 - SPREAD), hz * (1.0 + SPREAD)),
		"start": Vector2.ZERO, "length": Vector2(seconds, seconds), "contour": [0.0, 0.0],
		"loudness": [1.0, 1.0], "vowels": [vowel, vowel], "edge": EDGE, "breath": BREATH}]
	var raw := _decimate(SectionSynth.new(SEED).render({"seconds": seconds, "voices": voices}))
	var rate := float(SectionSynth.SAMPLE_RATE) / DECIMATE
	var skip := int(SKIP * rate)
	var frames := int(LOOP * rate)
	var fade := int(CROSSFADE * rate)
	var out := raw.slice(skip, skip + frames)
	for i in mini(fade, raw.size() - skip - frames):
		# The start comes in over what follows the end (equal power).
		var x := float(i) / fade * PI * 0.5
		out[i] = out[i] * sin(x) + raw[skip + frames + i] * cos(x)
	return out


## Low-passed (windowed sinc) and thinned out by DECIMATE.
func _decimate(from: PackedFloat32Array) -> PackedFloat32Array:
	var taps := PackedFloat32Array()
	var middle := (FILTER_TAPS - 1) / 2
	var cutoff := 0.45 / DECIMATE
	var total := 0.0
	for i in FILTER_TAPS:
		var x := float(i - middle)
		var tap := 2.0 * cutoff if i == middle else sin(TAU * cutoff * x) / (PI * x)
		tap *= 0.5 - 0.5 * cos(TAU * (i + 1) / (FILTER_TAPS + 1))
		taps.append(tap)
		total += tap
	var out := PackedFloat32Array()
	out.resize(from.size() / DECIMATE)
	for i in out.size():
		var sum := 0.0
		var at := i * DECIMATE - middle
		for k in FILTER_TAPS:
			var j := at + k
			if j >= 0 and j < from.size():
				sum += from[j] * taps[k]
		out[i] = sum / total
	return out


func _to_pcm(samples: PackedFloat32Array) -> PackedByteArray:
	var sum := 0.0
	var peak := 0.0001
	for x in samples:
		sum += x * x
		peak = maxf(peak, absf(x))
	var gain := minf(RMS / maxf(sqrt(sum / samples.size()), 0.0001), PEAK / peak)
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(round(samples[i] * gain * 32767.0)))
	return bytes
