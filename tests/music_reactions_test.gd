extends Node
## Headless test for how the match tracks follow a fight (docs/music_hooks.md):
## each plays scripted rounds a game frame at a time, its state handed to the
## engine the way Music does (as tools/music_render.tscn plays a story), and
## the notes it schedules are compared.
##   godot --headless res://tests/music_reactions_test.tscn
## Skips (PASS) when the extension library isn't built for this platform.

## Only the scheduled notes are compared, so the synth can run at a low rate.
const RATE := 8000
const FRAME_RATE := 60.0
## native/strudel/src/synth.h SYN_EVENT_FIELDS, and the fields compared.
const FIELDS := 59
const START := 0
const DURATION := 1
const SOURCE := 2
const FREQ := 3
const GAIN := 4
## Seconds as heard. An ultimate wins round 1 (the KO 2 s after it); the next
## FIGHT! comes 6.5 s after the ultimate, as in a match (the freeze, the
## outro, the intro): inside the 8 bars of climax the ultimate started, at
## every track's tempo.
const FIGHT_1 := 1.0
const ULTIMATE := 4.0
const KO := 6.0
const FIGHT_2 := 10.5
const SECONDS := 17.0
## Compared from here: the next round's band has started at every tempo (the
## bar line after FIGHT! is under 2 s away).
const COMPARE_FROM := 13.0
## Every signal a match publishes, as it stands before round 1's FIGHT!
## (tools/music/match_story.json), so every cue condition can be worked out.
const START_SIGNALS := {"fighting": 0.0, "health_min": 1.0, "health_local": 1.0, "ki_max": 0.0,
	"charging": 0.0, "combo": 0.0, "timer": 1.0, "time_left": 99.0, "round_number": 1.0,
	"match_point": 0.0, "final_round": 0.0, "paused": 0.0, "wave": 0.0, "last_wave": 0.0,
	"breather": 0.0, "enemies_left": 0.0, "downed": 0.0, "boss_in": 0.0}

var _failures := 0
var _notes: Array[PackedFloat64Array] = []
var _loaded: Array = []  # [ok, message]


func _ready() -> void:
	if not StrudelEngine.available():
		print("PASS music_reactions_test skipped: strudel extension not built")
		get_tree().quit(0)
		return
	var engine := StrudelEngine.new(RATE)
	engine.song_loaded.connect(func(ok: bool, message: String) -> void: _loaded.append([ok, message]))
	engine.record_sink = _record
	engine.start(false)
	await _test_tracks(engine)
	engine.stop()
	print("%s: %s" % [scene_file_path.get_file().get_basename(), "FAIL" if _failures > 0 else "PASS"])
	get_tree().quit(1 if _failures > 0 else 0)


## The checks (tests/music_boss_test has its own).
func _test_tracks(engine: StrudelEngine) -> void:
	for track in _match_tracks():
		var code := FileAccess.get_file_as_string(Music.track_path(track))
		var after_ultimate := await _next_round(engine, code, true)
		var after_plain_ko := await _next_round(engine, code, false)
		_check(not after_plain_ko.is_empty() and after_ultimate == after_plain_ko,
				"%s: after an ultimate that wins a round, the next FIGHT! starts the song over as any FIGHT! does (%d vs %d notes%s)"
				% [track, after_ultimate.size(), after_plain_ko.size(), _first_difference(after_ultimate, after_plain_ko)])


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", what])


## The tracks a match can play: each stage's, and the match theme.
func _match_tracks() -> Array[StringName]:
	var tracks: Array[StringName] = [Tuning.music.match_track]
	for track: StringName in Tuning.music.arena_tracks.values():
		if track not in tracks:
			tracks.append(track)
	return tracks


## Round 1 (FIGHT!, an ultimate if asked, a KO), then round 2's FIGHT!: the
## notes the song schedules from COMPARE_FROM on, sorted, one line each.
func _next_round(engine: StrudelEngine, code: String, ultimate: bool) -> PackedStringArray:
	var moments: Array[Dictionary] = [
		{"t": 0.0, "set": START_SIGNALS},
		{"t": FIGHT_1, "set": {"fighting": 1.0}, "fire": [&"fight"]},
		{"t": KO, "set": {"fighting": 0.0}, "fire": [&"ko", &"round_end"]},
		{"t": FIGHT_2, "set": {"fighting": 1.0, "round_number": 2.0}, "fire": [&"round_start", &"fight"]},
	]
	if ultimate:
		moments.insert(2, {"t": ULTIMATE, "fire": [&"ultimate"]})
	if not await _run(engine, code, moments, SECONDS):
		return PackedStringArray()
	return _lines(COMPARE_FROM, SECONDS)


## Plays `moments` (by time) into the song for `seconds`, its notes into
## `_notes`; false (a failed check) when the song doesn't load.
func _run(engine: StrudelEngine, code: String, moments: Array[Dictionary], seconds: float) -> bool:
	_notes.clear()
	_loaded.clear()
	engine.restart()
	var game := MusicState.new(Tuning.music.cues)
	var next := _play(game, moments, 0, 0.0)
	game.update(0.0)
	game.take_moments()  # where things stand at the start is not news to the song
	var sent := game.snapshot(Tuning.music.state_precision)
	engine.set_state(sent)
	engine.load_song(code)
	engine.pump()
	await get_tree().process_frame
	if _loaded.is_empty() or not _loaded[0][0]:
		_check(false, "the song loads %s" % [_loaded])
		return false
	var chunk := int(RATE / FRAME_RATE)
	var frame := float(chunk) / RATE
	var wait := 0.0
	var rendered := 0
	while rendered < int(seconds * RATE):
		# A moment heard at t reaches the engine with the synth an output
		# buffer ahead; events and cue changes go at once, moving signals
		# every state_interval (Music._push_state).
		next = _play(game, moments, next, engine.synth_time() - Tuning.music.buffer_length)
		game.update(frame)
		wait -= frame
		var fresh := game.take_moments()
		if wait <= 0.0 or not fresh.is_empty():
			var snapshot := game.snapshot(Tuning.music.state_precision)
			if snapshot != sent:
				sent = snapshot
				wait = Tuning.music.state_interval
				engine.set_state(snapshot, fresh)
		engine.pump()
		rendered += engine.render(chunk).size()
	return true


## The notes of the last _run that start in [from, to) seconds, sorted, one
## line each.
func _lines(from: float, to: float) -> PackedStringArray:
	var lines := PackedStringArray()
	for note in _notes:
		if note[START] >= from and note[START] < to:
			lines.append("%.4f %.4f %d %.2f %.4f" % [note[START], note[DURATION], int(note[SOURCE]), note[FREQ], note[GAIN]])
	lines.sort()
	return lines


## Hands the moments from `index` up to `until` (seconds as heard) to the
## state; returns the index of the next one.
func _play(game: MusicState, moments: Array[Dictionary], index: int, until: float) -> int:
	while index < moments.size() and float(moments[index]["t"]) <= until:
		var values: Dictionary = moments[index].get("set", {})
		for signal_name: String in values:
			game.set_signal(StringName(signal_name), float(values[signal_name]))
		for event: StringName in moments[index].get("fire", []):
			game.fire(event)
		index += 1
	return index


func _record(batch: PackedFloat64Array) -> void:
	for i in range(0, batch.size(), FIELDS):
		_notes.append(batch.slice(i, i + FIELDS))


func _first_difference(a: PackedStringArray, b: PackedStringArray) -> String:
	for i in mini(a.size(), b.size()):
		if a[i] != b[i]:
			return ", first difference: %s vs %s" % [a[i], b[i]]
	return ""
