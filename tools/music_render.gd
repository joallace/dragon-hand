extends Node
## Renders a Strudel song to a WAV file, offline (faster than real time), to
## listen to a song or to the synth without running the game:
##   godot --headless res://tools/music_render.tscn -- \
##       song=res://data/music/demo.strudel seconds=30 out=/tmp/demo.wav [rate=44100]
## `state=danger:1,intensity:0.8` renders it as the game would have it sound
## in that state (the names songs read: docs/music_hooks.md).
## Prints MUSIC_RENDER lines (peak, RMS, voices, render speed); exit 1 on error.
## `live=1` plays the song through the Music autoload instead (the real-time
## path the game uses; run without --headless to hear it) for `seconds`.
## Pipeline options (tools/music/): `solo=2,3` / `mute=1` keep or drop `$:`
## blocks by their 1-based order in the file (printed as MUSIC_RENDER layer
## lines); `events=<file.json>` writes every scheduled note (seconds, length,
## source, MIDI pitch, gain) for the harmony checker.

const DEFAULT_SECONDS := 20.0
const DEFAULT_RATE := 44100
const PCM_SCALE := 32767.0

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
	engine.set_state(state)
	engine.load_song(code)
	engine.pump()
	await get_tree().process_frame
	if not _error.is_empty():
		_fail(_error)
		return
	for line in _warnings.split("\n", false):
		print("MUSIC_RENDER warning: ", line)

	# Each pass schedules `lookahead` ahead, so render less than that per pass.
	var chunk := int(rate * Tuning.music.lookahead * 0.5)
	var total := int(seconds * rate)
	var data := PackedByteArray()
	data.resize(total * 4)
	var peak := 0.0
	var sum := 0.0
	var max_voices := 0
	var start := Time.get_ticks_usec()
	var done := 0
	while done < total:
		engine.pump()
		var frames := engine.render(mini(chunk, total - done))
		max_voices = maxi(max_voices, engine.active_voices())
		for i in frames.size():
			var f := frames[i]
			peak = maxf(peak, maxf(absf(f.x), absf(f.y)))
			sum += f.x * f.x + f.y * f.y
			data.encode_s16((done + i) * 4, int(clampf(f.x, -1.0, 1.0) * PCM_SCALE))
			data.encode_s16((done + i) * 4 + 2, int(clampf(f.y, -1.0, 1.0) * PCM_SCALE))
		done += frames.size()
	var elapsed := float(Time.get_ticks_usec() - start) / 1e6
	print("MUSIC_RENDER seconds=%.1f rate=%d peak=%.3f rms=%.3f max_voices=%d speed=%.1fx realtime" % [
			seconds, rate, peak, sqrt(sum / maxf(total * 2.0, 1.0)), max_voices, seconds / maxf(elapsed, 1e-6)])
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
	get_tree().quit(0)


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
