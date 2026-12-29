extends SceneTree
## Renders the choir that sings when a power is taken from a beaten general
## (StoryBoonPanel; tools/crowd/choir_synth.gd) to assets/sfx/<id>.wav,
## peak-normalized like generate_sfx.gd's. Run --import after it.
##   godot --headless --script res://tools/generate_choir_sfx.gd [-- out=<folder>]

const ChoirSynth := preload("res://tools/crowd/choir_synth.gd")
const SfxrSynth := preload("res://tools/sfxr/sfxr_synth.gd")
const WAV_DIR := "res://assets/sfx/"
const NORMALIZE_PEAK := 0.8
const SEED := 20261229
const SECONDS := 5.2
## How far (ratio) singers of one part are apart in pitch.
const SPREAD := 0.004

## Each part: [MIDI note, singers, start (s), length (s), loudness over the
## note, vowels over it]. A hushed "ooh" on the fourth (G/D), opening into a
## bright "aah" on D major with the high voices arriving on top.
const HUSH := [0.0, 0.7, 0.9, 0.0]
const BLOOM := [0.0, 0.75, 1.0, 0.95, 0.8, 0.5, 0.2, 0.0]
const PARTS := {
	"ui_power_chosen": [
		[50, 3, 0.0, 1.15, HUSH, ["oo", "oo", "oh"]], [55, 3, 0.05, 1.1, HUSH, ["oo", "oo", "oh"]],
		[59, 3, 0.1, 1.05, HUSH, ["oo", "oo", "oh"]], [67, 3, 0.2, 0.95, HUSH, ["oo", "oo", "oh"]],
		[38, 2, 0.8, 3.4, BLOOM, ["oh", "ah", "ah", "ah", "oh"]],
		[50, 4, 0.8, 3.4, BLOOM, ["oh", "ah", "ah", "ah", "oh"]],
		[57, 4, 0.8, 3.4, BLOOM, ["oh", "ah", "ah", "ah", "oh"]],
		[62, 4, 0.85, 3.4, BLOOM, ["oh", "ah", "ah", "ah", "oh"]],
		[66, 4, 0.9, 3.3, BLOOM, ["oh", "ah", "ah", "ah", "oh"]],
		[69, 4, 1.0, 3.2, BLOOM, ["oh", "ah", "ah", "ah", "oh"]],
		[74, 4, 1.25, 2.9, BLOOM, ["oo", "ah", "ah", "ah", "oh"]],
	],
}
## [start, MIDI note, gain, ring]: a run of small bells up to the bloom.
const BELLS := {
	"ui_power_chosen": [
		[0.0, 74, 0.2, 1.2], [0.14, 79, 0.2, 1.2], [0.28, 83, 0.2, 1.2], [0.42, 86, 0.22, 1.3], [0.8, 81, 0.24, 1.8],
		[0.9, 86, 0.26, 2.0], [1.0, 90, 0.26, 2.2], [1.12, 93, 0.24, 2.4],
	],
}


func _init() -> void:
	var out := WAV_DIR
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			out = arg.trim_prefix("out=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var failed := false
	for id: String in PARTS:
		failed = not _render(id, out) or failed
	quit(1 if failed else 0)


func _render(id: String, out: String) -> bool:
	var voices := []
	for p: Array in PARTS[id]:
		var hz := _hz(p[0])
		voices.append({"count": p[1], "leads": false, "pitch": Vector2(hz * (1.0 - SPREAD), hz * (1.0 + SPREAD)),
			"start": Vector2(p[2], float(p[2]) + 0.05), "length": Vector2(p[3], float(p[3]) + 0.12),
			"contour": [0.0, 0.0], "loudness": p[4], "vowels": p[5], "edge": 0.55, "breath": Vector2(0.08, 0.16)})
	var bells := (BELLS[id] as Array).map(func(b: Array) -> Array: return [b[0], _hz(b[1]), b[2], b[3]])
	var synth := ChoirSynth.new(SEED)
	var samples: PackedFloat32Array = synth.render({"seconds": SECONDS, "voices": voices, "bells": bells})
	var pk := SfxrSynth.peak(samples)
	var path := out.path_join(id + ".wav")
	var err := SfxrSynth.to_stream(samples, NORMALIZE_PEAK / maxf(pk, 0.0001)).save_to_wav(path)
	print("render %s (%.2fs, peak %.3f) -> %s" % [path, SECONDS, pk, error_string(err)])
	return err == OK


static func _hz(note: int) -> float:
	return 440.0 * pow(2.0, (note - 69) / 12.0)
