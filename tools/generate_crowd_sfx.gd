extends SceneTree
## Renders the ringside crowd's sounds (CrowdSfx; tools/crowd/crowd_synth.gd)
## from RECIPES to assets/sfx/<id>_<take>.wav, peak-normalized like
## generate_sfx.gd's. Run --import after it.
##   godot --headless --script res://tools/generate_crowd_sfx.gd
##       [-- out=<folder> only=<id>]

const CrowdSynth := preload("res://tools/crowd/crowd_synth.gd")
const SfxrSynth := preload("res://tools/sfxr/sfxr_synth.gd")
const WAV_DIR := "res://assets/sfx/"
const NORMALIZE_PEAK := 0.8

## `takes`: how many, each from its own seed.
## Voices: `count` people; `pitch` (Hz), `start` and `length` (s) are ranges
## each picks from; `contour` (semitones over that pitch), `loudness` and
## `vowels` are spread over the shout. `leads`: the first one starts at once.
## `edge` / `breath`: CrowdSynth.SHOUT_EDGE / BREATH otherwise.
const RECIPES := {
	# "Yeah!" from most, a few "wooo" over it.
	"crowd_cheer": {"takes": 3, "seconds": 2.0, "voices": [
		{"count": 11, "leads": true, "pitch": Vector2(150, 290), "start": Vector2(0.04, 0.32),
			"length": Vector2(0.7, 1.3), "contour": [0.0, 5.0, 4.0, 2.0, -3.0],
			"loudness": [0.0, 1.0, 0.9, 0.6, 0.0], "vowels": ["ee", "eh", "ah", "ah"], "vowel_speed": 2.2},
		{"count": 4, "pitch": Vector2(270, 400), "start": Vector2(0.15, 0.5),
			"length": Vector2(0.8, 1.35), "contour": [0.0, 6.0, 8.0, 6.0, 1.0],
			"loudness": [0.0, 0.7, 0.8, 0.5, 0.0], "vowels": ["oo", "oo", "oh"]},
	]},
	# Everybody on their feet: a longer, higher "yeaaah", more "wooo", claps.
	"crowd_roar": {"takes": 2, "seconds": 3.0, "voices": [
		{"count": 17, "leads": true, "pitch": Vector2(170, 330), "start": Vector2(0.03, 0.4),
			"length": Vector2(1.3, 2.3), "contour": [0.0, 5.0, 6.0, 5.0, 3.0, -2.0],
			"loudness": [0.0, 1.0, 1.0, 0.8, 0.5, 0.0], "vowels": ["ee", "eh", "ah", "ah"], "vowel_speed": 3.0},
		{"count": 7, "pitch": Vector2(280, 430), "start": Vector2(0.2, 1.1),
			"length": Vector2(0.9, 1.6), "contour": [0.0, 6.0, 9.0, 7.0, 1.0],
			"loudness": [0.0, 0.7, 0.8, 0.5, 0.0], "vowels": ["oo", "oo", "oh"]},
	], "claps": {"count": 6, "start": Vector2(0.4, 1.0), "stop": Vector2(2.0, 2.8),
			"gap": Vector2(0.17, 0.26), "tone": Vector2(850, 2100)}},
	# "Ohhh": together, sinking.
	"crowd_groan": {"takes": 3, "seconds": 1.9, "voices": [
		{"count": 13, "leads": true, "pitch": Vector2(115, 215), "start": Vector2(0.03, 0.22),
			"length": Vector2(0.9, 1.5), "contour": [2.0, 3.0, 0.0, -4.0, -7.0],
			"loudness": [0.0, 1.0, 0.8, 0.45, 0.0], "vowels": ["ah", "aw", "oh", "oh"]},
	]},
	# Applause: no two in step, a few last ones on their own.
	"crowd_applause": {"takes": 2, "seconds": 2.8, "claps": {"count": 13, "start": Vector2(0.0, 0.45),
			"stop": Vector2(1.5, 2.6), "gap": Vector2(0.19, 0.29), "tone": Vector2(850, 2100)}},
	# Two of them exchanging a few words nobody can make out.
	"crowd_mumble": {"takes": 3, "seconds": 1.9, "voices": [
		{"count": 1, "pitch": Vector2(95, 135), "start": Vector2(0.0, 0.05), "length": Vector2(0.8, 1.1),
			"contour": [2.0, 3.0, 1.0, 2.0, 0.0, -1.0, -4.0], "edge": 0.4,
			"loudness": [0.0, 0.9, 0.25, 1.0, 0.3, 0.8, 0.15, 0.6, 0.0],
			"vowels": ["oh", "eh", "ah", "oo", "eh", "aw"]},
		{"count": 1, "pitch": Vector2(120, 170), "start": Vector2(0.75, 1.0), "length": Vector2(0.5, 0.8),
			"contour": [0.0, 2.0, 1.0, 3.0, -2.0], "edge": 0.4,
			"loudness": [0.0, 0.8, 0.2, 0.9, 0.3, 0.6, 0.0],
			"vowels": ["ah", "ee", "oh", "eh"]},
	]},
	# A cough, and a smaller one after it: mostly air.
	"crowd_cough": {"takes": 2, "seconds": 0.9, "voices": [
		{"count": 1, "pitch": Vector2(105, 160), "start": Vector2(0.0, 0.0), "length": Vector2(0.18, 0.24),
			"contour": [3.0, 0.0, -4.0], "breath": Vector2(1.6, 2.4),
			"loudness": [0.0, 1.0, 0.7, 0.4, 0.25, 0.12, 0.0], "vowels": ["ah", "eh"]},
		{"count": 1, "pitch": Vector2(105, 160), "start": Vector2(0.27, 0.36), "length": Vector2(0.14, 0.2),
			"contour": [1.0, -1.0, -5.0], "breath": Vector2(1.6, 2.4),
			"loudness": [0.0, 0.7, 0.45, 0.25, 0.12, 0.05, 0.0], "vowels": ["ah", "eh"]},
	]},
	# One of them, a few slow claps.
	"crowd_clap": {"takes": 2, "seconds": 1.6, "claps": {"count": 1, "start": Vector2(0.0, 0.02),
			"stop": Vector2(0.9, 1.3), "gap": Vector2(0.3, 0.38), "tone": Vector2(900, 1500)}},
}


func _init() -> void:
	var out := WAV_DIR
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			out = arg.trim_prefix("out=")
		elif arg.begins_with("only="):
			only = arg.trim_prefix("only=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var failed := false
	for id: String in RECIPES:
		if only != "" and id != only:
			continue
		for take in range(1, int(RECIPES[id].takes) + 1):
			failed = not _render(id, take, out) or failed
	quit(1 if failed else 0)


func _render(id: String, take: int, out: String) -> bool:
	var file := "%s_%d" % [id, take]
	var synth := CrowdSynth.new(hash(id if take == 1 else file))
	var samples: PackedFloat32Array = synth.render(RECIPES[id])
	var pk := SfxrSynth.peak(samples)
	var path := out.path_join(file + ".wav")
	var err := SfxrSynth.to_stream(samples, NORMALIZE_PEAK / maxf(pk, 0.0001)).save_to_wav(path)
	print("render %s (%.2fs, peak %.3f) -> %s" % [path, samples.size() / float(CrowdSynth.SAMPLE_RATE), pk, error_string(err)])
	return err == OK
