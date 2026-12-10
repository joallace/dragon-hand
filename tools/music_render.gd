extends Node
## Renders a Strudel song to a WAV file, offline (faster than real time), to
## listen to a song or to the synth without running the game:
##   godot --headless res://tools/music_render.tscn -- \
##       song=res://data/music/demo.strudel seconds=30 out=/tmp/demo.wav [rate=44100]
## `state=danger:1,intensity:0.8` renders it as the game would have it sound
## in that state (the names songs read: docs/music_hooks.md).
## Prints MUSIC_RENDER lines (peak, RMS, voices, render speed, the slowest
## scheduling pass: a song's queries must stay well under
## Tuning.music.query_time_limit_msec); exit 1 on error.
## `live=1` plays the song through the Music autoload instead (the real-time
## path the game uses; run without --headless to hear it) for `seconds`.
## Pipeline options (tools/music/): `solo=2,3` / `mute=1` keep or drop `$:`
## blocks by their 1-based order in the file (printed as MUSIC_RENDER layer
## lines); `events=<file.json>` writes every scheduled note (seconds, length,
## source, MIDI pitch, gain) for the harmony checker.
## `story=<file.json>` (tools/music/match_story.json) plays the song through
## a scripted match instead of a fixed state: its moments set signals and
## fire events in a MusicState with the game's cues, handed to the engine
## the way the Music autoload does, a game frame at a time (`seconds`
## defaults to the story's). `marks=<file.json>` then writes the marked
## moments and the level every MARK_STEP seconds, for the listening page.

const DEFAULT_SECONDS := 20.0
const DEFAULT_RATE := 44100
const PCM_SCALE := 32767.0
## A story is rendered a game frame at a time, as the game does.
const STORY_FRAME_RATE := 60.0
## Level envelope resolution in `marks` (seconds) and its floor (dB).
const MARK_STEP := 0.05
const SILENCE_DB := -100.0

var _error := ""
var _warnings := ""


func _ready() -> void:
	var args := {}
	for arg in OS.get_cmdline_user_args():
		var parts := arg.split("=", true, 1)
		if parts.size() == 2:
			args[parts[0]] = parts[1]
	var song: String = args.get("song", "res://data/music/demo.strudel")
	var seconds := float(args.get("seconds", DEFAULT_SECONDS))
	var rate := int(args.get("rate", DEFAULT_RATE))
	var out: String = args.get("out", "")
	if not StrudelEngine.available() or not FileAccess.file_exists(song):
		_fail("engine unavailable or song not found: " + song)
		return

	if args.get("live", "0") == "1":
		Music.song_started.connect(func(warnings: PackedStringArray) -> void:
			print("MUSIC_RENDER live: playing, warnings=", warnings))
		Music.song_failed.connect(func(error: String) -> void: print("MUSIC_RENDER error: ", error))
		Music.play_file(song)
		await get_tree().create_timer(seconds).timeout
		Music.stop()
		get_tree().quit(0)
		return

	var story := {}
	if args.has("story"):
		story = _load_story(args["story"])
		if story.is_empty():
			_fail("story not readable: " + args["story"])
			return
		if not args.has("seconds"):
			seconds = story["seconds"]
	var code := _select_layers(FileAccess.get_file_as_string(song), _numbers(args.get("solo", "")),
			_numbers(args.get("mute", "")))
	var engine := StrudelEngine.new(rate)
	engine.song_loaded.connect(func(ok: bool, message: String) -> void:
		if ok:
			_warnings = message
		else:
			_error = message)
	var events_path: String = args.get("events", "")
	if not events_path.is_empty():
		engine.record_sink = _collect_events
	engine.start(false)
	var state := {}
	for pair: String in String(args.get("state", "")).split(",", false):
		state[pair.get_slice(":", 0)] = float(pair.get_slice(":", 1))
	var game: MusicState = null
	var moments: Array = story.get("moments", [])
	var next_moment := 0
	if not story.is_empty():
		# Where things stand at the start is not news to the song.
		game = MusicState.new(Tuning.music.cues)
		next_moment = _play_story(game, moments, 0, 0.0)
		game.update(0.0)
		game.take_moments()
		state = game.snapshot(Tuning.music.state_precision)
	engine.set_state(state)
	engine.load_song(code)
	engine.pump()
	await get_tree().process_frame
	if not _error.is_empty():
		_fail(_error)
		return
	for line in _warnings.split("\n", false):
		print("MUSIC_RENDER warning: ", line)

	# Each pass schedules `lookahead` ahead, so render less than that per pass;
	# a story a game frame at a time, so its moments find the queue as full
	# as it is in the game.
	var chunk := int(rate * Tuning.music.lookahead * 0.5)
	if game != null:
		chunk = int(rate / STORY_FRAME_RATE)
	var frame_seconds := float(chunk) / rate
	var total := int(seconds * rate)
	var data := PackedByteArray()
	data.resize(total * 4)
	var peak := 0.0
	var sum := 0.0
	var max_voices := 0
	var step_frames := maxi(int(rate * MARK_STEP), 1)
	var levels := PackedFloat64Array()  # sum of squares per MARK_STEP
	levels.resize(ceili(float(total) / step_frames))
	var sent := state
	var state_wait := 0.0
	var slowest_pump := 0
	var start := Time.get_ticks_usec()
	var done := 0
	while done < total:
		if game != null:
			# The game's synth runs an output buffer ahead of what is heard: a
			# moment heard at t reaches the engine with the synth at t + buffer.
			next_moment = _play_story(game, moments, next_moment, engine.synth_time() - Tuning.music.buffer_length)
			game.update(frame_seconds)
			# As Music._push_state: events and cue changes at once, moving
			# signals every state_interval.
			state_wait -= frame_seconds
			var fresh := game.take_moments()
			if state_wait <= 0.0 or not fresh.is_empty():
				var snapshot := game.snapshot(Tuning.music.state_precision)
				if snapshot != sent:
					sent = snapshot
					state_wait = Tuning.music.state_interval
					engine.set_state(snapshot, fresh)
		var pump_start := Time.get_ticks_usec()
		engine.pump()
		slowest_pump = maxi(slowest_pump, Time.get_ticks_usec() - pump_start)
		var frames := engine.render(mini(chunk, total - done))
		max_voices = maxi(max_voices, engine.active_voices())
		for i in frames.size():
			var f := frames[i]
			var power := f.x * f.x + f.y * f.y
			peak = maxf(peak, maxf(absf(f.x), absf(f.y)))
			sum += power
			levels[(done + i) / step_frames] += power
			data.encode_s16((done + i) * 4, int(clampf(f.x, -1.0, 1.0) * PCM_SCALE))
			data.encode_s16((done + i) * 4 + 2, int(clampf(f.y, -1.0, 1.0) * PCM_SCALE))
		done += frames.size()
	var elapsed := float(Time.get_ticks_usec() - start) / 1e6
	print("MUSIC_RENDER seconds=%.1f rate=%d peak=%.3f rms=%.3f max_voices=%d speed=%.1fx realtime slowest_pump=%.1fms" % [
			seconds, rate, peak, sqrt(sum / maxf(total * 2.0, 1.0)), max_voices, seconds / maxf(elapsed, 1e-6),
			slowest_pump / 1000.0])
	if not out.is_empty():
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.stereo = true
		wav.mix_rate = rate
		wav.data = data
		var err := wav.save_to_wav(out)
		print("MUSIC_RENDER wrote %s (%s)" % [out, error_string(err)])
	if not events_path.is_empty():
		var kept := _events.filter(func(e: Dictionary) -> bool: return e.t < seconds)
		var file := FileAccess.open(events_path, FileAccess.WRITE)
		file.store_string(JSON.stringify({"cps": engine.get("_cps"), "events": kept}))
		print("MUSIC_RENDER wrote %s (%d events)" % [events_path, kept.size()])
	var marks_path: String = args.get("marks", "")
	if not marks_path.is_empty():
		var db := PackedFloat64Array()
		for i in levels.size():
			var frames_in := mini(step_frames, total - i * step_frames)
			var rms := sqrt(levels[i] / maxf(frames_in * 2.0, 1.0))
			db.append(snappedf(maxf(20.0 * log(rms) / log(10.0), SILENCE_DB) if rms > 0.0 else SILENCE_DB, 0.1))
		var marked: Array[Dictionary] = []
		for moment: Dictionary in moments:
			if moment.get("mark", true):
				marked.append({"t": moment["t"], "label": moment.get("label", "")})
		var file := FileAccess.open(marks_path, FileAccess.WRITE)
		file.store_string(JSON.stringify({"seconds": seconds, "cps": engine.get("_cps"), "moments": marked,
				"step": MARK_STEP, "db": db}))
		print("MUSIC_RENDER wrote %s (%d moments)" % [marks_path, marked.size()])
	get_tree().quit(0)


## {seconds, moments: [{t, label, mark, set: {name: value}, fire: [name]}]}
## by time, or {} when the file can't be read.
static func _load_story(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or not (parsed as Dictionary).get("moments") is Array:
		return {}
	var story: Dictionary = parsed
	var moments: Array = story["moments"].filter(func(m: Variant) -> bool: return m is Dictionary and m.has("t"))
	moments.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["t"]) < float(b["t"]))
	var last := 0.0 if moments.is_empty() else float(moments[-1]["t"])
	return {"seconds": float(story.get("seconds", last + DEFAULT_SECONDS)), "moments": moments}


## Plays the story's moments from `index` up to `until` (seconds as heard)
## into `state`; returns the index of the next one.
static func _play_story(state: MusicState, moments: Array, index: int, until: float) -> int:
	while index < moments.size() and float(moments[index]["t"]) <= until:
		var moment: Dictionary = moments[index]
		var values: Dictionary = moment.get("set", {})
		for name: String in values:
			state.set_signal(StringName(name), float(values[name]))
		for name: Variant in moment.get("fire", []):
			state.fire(StringName(str(name)))
		index += 1
	return index


var _events: Array[Dictionary] = []


func _collect_events(batch: PackedFloat64Array) -> void:
	const FIELDS := 59  # native/strudel/src/synth.h SYN_EVENT_FIELDS
	const START := 0
	const DURATION := 1
	const SOURCE := 2
	const FREQ := 3
	const GAIN := 4
	const A4_HZ := 440.0
	const A4_MIDI := 69.0
	for i in range(0, batch.size(), FIELDS):
		var freq := batch[i + FREQ]
		var midi := A4_MIDI + 12.0 * log(freq / A4_HZ) / log(2.0) if freq > 0.0 else -1.0
		_events.append({"t": batch[i + START], "dur": batch[i + DURATION], "src": int(batch[i + SOURCE]),
				"midi": snappedf(midi, 0.01), "gain": snappedf(batch[i + GAIN], 0.0001)})


static func _numbers(text: String) -> Array[int]:
	var out: Array[int] = []
	for part in text.split(",", false):
		out.append(int(part))
	return out


## Mutes `$:` blocks (rewrites them to `_$:`): every block not in `solo`
## when it is given, and every block in `mute`. Prints the block list.
static func _select_layers(code: String, solo: Array[int], mute: Array[int]) -> String:
	var lines := code.split("\n")
	var block := 0
	var comment := ""  # the first comment line above a block names it
	for i in lines.size():
		var stripped := lines[i].strip_edges(true, false)
		if stripped.begins_with("//"):
			if comment.is_empty():
				comment = stripped.trim_prefix("//").strip_edges()
			continue
		if not (stripped.begins_with("$:") or stripped.begins_with("_$:")):
			if stripped.is_empty() or not stripped.begins_with("."):
				comment = "" if stripped.is_empty() else comment
			continue
		block += 1
		print("MUSIC_RENDER layer %d: %s" % [block, (comment if not comment.is_empty() else stripped).substr(0, 72)])
		comment = ""
		var silence := (not solo.is_empty() and block not in solo) or block in mute
		if silence and stripped.begins_with("$:"):
			lines[i] = lines[i].substr(0, lines[i].length() - stripped.length()) + "_" + stripped
	return "\n".join(lines)


func _fail(message: String) -> void:
	print("MUSIC_RENDER error: ", message)
	get_tree().quit(1)
