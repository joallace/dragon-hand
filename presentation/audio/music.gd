extends Node
## Autoload "Music": plays songs written in Strudel code (https://strudel.cc)
## on Tuning.music.bus. Presentation only; never read by the sim.
##
## Tracks (Tuning.music.tracks) are text files in res://data/music/; the
## track for the current scene (its `music_track()` if it has one, e.g. the
## match picking its stage's via Tuning.music.arena_tracks, else
## Tuning.music.scene_tracks: menus, match) starts by itself. A file with the same name in Tuning.music.user_dir
## (user://music/menu.strudel, .../match.strudel) replaces the built-in one.
##
##   Music.play_track(&"match")
##   Music.play_file("res://data/music/demo.strudel")
##   Music.play(code)      # e.g. text the player typed; errors -> song_failed
##   Music.stop()
##
## Songs can follow the game (docs/music_hooks.md): publish named values
## and a song reads them while it plays.
##   Music.set_signal(&"health_min", 0.4)   # song: game("health_min")
##   Music.fire(&"ko")                      # song: on("ko", ...), since("ko")
##   cues (Tuning.music.cues: conditions over the signals) -> cue("danger")
## MatchMusic publishes the match's; whoever sets signals clears them when it
## goes (clear_signals), which puts songs back on their fallbacks.
##
## Behind the pause menu (signal Tuning.music.pause_signal) every track is
## turned down and low-passed here, after the synth, so no song does it:
## desktop through the player volume and a low-pass on the music bus, the
## browser engine through set_output_gain / set_output_lowpass.
##
## A song replaces the current one on the beat grid (after about
## Tuning.music.lookahead seconds) unless `from_start` is set. A song that
## fails to evaluate leaves the current one playing. Engines: MusicEngine
## (desktop extension or browser); where there is none available() is false
## and every call does nothing. The desktop engine is pulled into an
## AudioStreamGenerator on the bus; the browser one plays by itself (see
## WebMusicEngine) and is given the bus's volume every frame instead.

## The song is now the one playing. `warnings` lists what it uses that the
## synth doesn't have (e.g. sample names).
signal song_started(warnings: PackedStringArray)
signal song_failed(error: String)
## A cue (Tuning.music.cues) went on or off.
signal cue_changed(name: StringName, on: bool)

const SONG_EXTENSION := ".strudel"

## Start the scene's track on scene changes. Off headless (tests and tools
## would all start a music thread); tests may turn it on.
var auto_play := DisplayServer.get_name() != "headless"
## The track asked for last ("" after stop() or a plain play()).
var current_track: StringName = &""

## Built-in file to fall back to if the user's replacement fails to load.
var _fallback_path := ""
## The current track's built-in file may still be tried once more if it
## fails (a browser can cut a load short when the page stalls).
var _retry_track := false
## The song asked for last started from silence: if it fails, nothing plays.
var _from_start := false
var _engine: MusicEngine
## The engine plays by itself: no _player, `_playing` instead.
var _direct := false
var _playing := false
var _player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _state := MusicState.new(Tuning.music.cues)
var _state_wait := 0.0
var _state_sent: Dictionary = {}
## How far the pause duck is in (0..1), eased toward the pause signal.
var _duck := 0.0
## The low-pass this autoload put on the music bus (desktop).
var _lowpass: AudioEffectLowPassFilter


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_state.cue_changed.connect(func(cue: StringName, on: bool) -> void: cue_changed.emit(cue, on))
	if not available():
		return
	var rate := AudioServer.get_mix_rate()
	_engine = MusicEngine.create(rate)
	_direct = _engine.plays_itself()
	if _direct:
		_engine.set_output_gain(_bus_gain())
	else:
		var stream := AudioStreamGenerator.new()
		stream.mix_rate = rate
		stream.buffer_length = Tuning.music.buffer_length
		_player = AudioStreamPlayer.new()
		_player.name = "Player"
		_player.stream = stream
		_player.bus = Tuning.music.bus
		_player.volume_db = Tuning.music.volume_db
		add_child(_player)
		_add_lowpass()
	_engine.song_loaded.connect(_on_song_loaded)
	_engine.start()
	get_tree().scene_changed.connect(_on_scene_changed)
	_on_scene_changed.call_deferred()


func _exit_tree() -> void:
	if _engine != null:
		_playback = null
		if _player != null:
			_player.stop()
		_engine.stop()


static func available() -> bool:
	return Tuning.music.enabled and MusicEngine.backend_available()


## The match track for a stage (MatchConfig.arena_id).
static func track_for_arena(arena_id: StringName) -> StringName:
	return Tuning.music.arena_tracks.get(arena_id, Tuning.music.match_track)


## The built-in file of a track ("" for an unknown track).
static func track_path(track: StringName) -> String:
	return Tuning.music.tracks.get(track, "")


## Where a replacement for `track` goes.
static func user_track_path(track: StringName) -> String:
	return Tuning.music.user_dir.path_join(String(track) + SONG_EXTENSION)


## Plays a named track from its start: the user's replacement if there is
## one, else the built-in file. Asking for the track already playing does
## nothing, so it carries on across screens.
func play_track(track: StringName) -> void:
	if _engine == null or (track == current_track and is_playing()):
		return
	var built_in := track_path(track)
	if built_in.is_empty():
		song_failed.emit("no such track: " + String(track))
		return
	var user := user_track_path(track)
	var use_user := FileAccess.file_exists(user)
	print_verbose("Music: track %s from %s" % [track, user if use_user else built_in])
	play_file(user if use_user else built_in, true)
	current_track = track
	_fallback_path = built_in if use_user else ""
	_retry_track = true


func play(code: String, from_start: bool = false) -> void:
	if _engine == null:
		return
	current_track = &""
	_fallback_path = ""
	_retry_track = false
	_from_start = from_start
	# A song that failed from silence turned processing off (_on_song_loaded).
	set_process(true)
	if from_start:
		_engine.restart()
	_engine.load_song(code)
	if _direct:
		_playing = true
	elif not _player.playing:
		_player.play()
		_playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback


func play_file(path: String, from_start: bool = false) -> void:
	if not FileAccess.file_exists(path):
		song_failed.emit("no such song: " + path)
		return
	play(FileAccess.get_file_as_string(path), from_start)


func stop() -> void:
	if _engine == null:
		return
	current_track = &""
	_fallback_path = ""
	_retry_track = false
	_engine.halt()
	_playing = false
	if _player != null:
		_player.stop()
	_playback = null


func is_playing() -> bool:
	return _playing if _direct else (_player != null and _player.playing)


## Seconds of music rendered into the audio stream so far (the synth clock;
## restarts at 0 with a song started from the beginning). It only advances
## while the audio output is actually pulling frames.
func playback_time() -> float:
	return _engine.synth_time() if _engine != null else 0.0


## Publishes a value for songs to follow: game("<name>"), and the cue
## conditions in Tuning.music.cues.
func set_signal(signal_name: StringName, value: float) -> void:
	_state.set_signal(signal_name, value)


func signal_value(signal_name: StringName, fallback: float = 0.0) -> float:
	return _state.signal_value(signal_name, fallback)


## Something happened: songs play their on("<name>", ...) one-shots.
func fire(event_name: StringName) -> void:
	_state.fire(event_name)


func is_cue_on(cue_name: StringName) -> bool:
	return _state.is_cue_on(cue_name)


## Drops every signal (cues go off, songs use their fallbacks).
func clear_signals() -> void:
	_state.clear()


## True while a sound over a menu needs the room (StoryBoonPanel's choir):
## the same duck as the pause, without a signal for the cues to read.
var hushed := false


## How far the pause duck is in: 0 = normal, 1 = fully turned down and
## muffled.
func pause_duck() -> float:
	return _duck


## The pause low-pass cutoff at duck `amount` (0..1): from pause_open_hz to
## pause_lowpass_hz on a log scale, so the sweep sounds even.
static func duck_cutoff_hz(amount: float) -> float:
	var t := Tuning.music
	return t.pause_open_hz * pow(t.pause_lowpass_hz / t.pause_open_hz, clampf(amount, 0.0, 1.0))


func _process(delta: float) -> void:
	_push_state(delta)
	_update_duck(delta)
	if _direct:
		_engine.set_output_gain(_bus_gain() * db_to_linear(Tuning.music.pause_duck_db * _duck))
		return
	if _engine == null or _playback == null:
		return
	var frames := _playback.get_frames_available()
	if frames > 0:
		_playback.push_buffer(_engine.render(frames))


## Cues (also with no engine or no song: is_cue_on / cue_changed stay
## true to the signals), then the state to the engine when it has changed.
func _push_state(delta: float) -> void:
	_state.update(delta)
	_state_wait -= delta
	# An event or a cue change goes out at once (the song may take back what
	# it had queued for it); signals that only moved wait for state_interval.
	var moments := _state.take_moments()
	if _engine == null or (_state_wait > 0.0 and moments.is_empty()):
		return
	var snapshot := _state.snapshot(Tuning.music.state_precision)
	if snapshot == _state_sent:
		return
	_state_sent = snapshot
	_state_wait = Tuning.music.state_interval
	_engine.set_state(snapshot, moments)


## Eases the duck toward the pause signal and applies it (only on a change).
func _update_duck(delta: float) -> void:
	var t := Tuning.music
	var target := 1.0 if hushed else clampf(_state.signal_value(t.pause_signal), 0.0, 1.0)
	var step := delta / t.pause_fade_seconds if t.pause_fade_seconds > 0.0 else 1.0
	var duck := move_toward(_duck, target, step)
	if duck == _duck:
		return
	_duck = duck
	if _engine == null:
		return
	var on := _duck > 0.0
	if _direct:
		# 0: open (the engine takes the filter out of the way).
		_engine.set_output_lowpass(duck_cutoff_hz(_duck) if on else 0.0)
		return
	_player.volume_db = t.volume_db + t.pause_duck_db * _duck
	if _lowpass != null:
		_lowpass.cutoff_hz = duck_cutoff_hz(_duck)
		var index := _lowpass_index()
		if index >= 0:
			AudioServer.set_bus_effect_enabled(_bus_index(), index, on)


## Puts the pause low-pass on the music bus, switched off until a pause.
func _add_lowpass() -> void:
	var bus := _bus_index()
	if bus < 0:
		return
	_lowpass = AudioEffectLowPassFilter.new()
	_lowpass.cutoff_hz = duck_cutoff_hz(0.0)
	AudioServer.add_bus_effect(bus, _lowpass)
	AudioServer.set_bus_effect_enabled(bus, _lowpass_index(), false)


func _bus_index() -> int:
	return AudioServer.get_bus_index(Tuning.music.bus)


## Where our low-pass sits among the bus effects (-1 if it was removed, e.g.
## by a bus layout change).
func _lowpass_index() -> int:
	var bus := _bus_index()
	if bus < 0:
		return -1
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i) == _lowpass:
			return i
	return -1


## What the music bus would do to the player's volume (linear): the track
## volume and every bus down to Master, for an engine that bypasses them.
func _bus_gain() -> float:
	var db := Tuning.music.volume_db
	var bus := maxi(AudioServer.get_bus_index(Tuning.music.bus), 0)
	for _hop in AudioServer.bus_count:
		if AudioServer.is_bus_mute(bus):
			return 0.0
		db += AudioServer.get_bus_volume_db(bus)
		if bus == 0:
			break
		bus = maxi(AudioServer.get_bus_index(AudioServer.get_bus_send(bus)), 0)
	return db_to_linear(db)


## Play what the current scene asks for, as on a scene change: for a scene
## made current by hand (Game puts a parked match back), which SceneTree's
## scene_changed doesn't report.
func follow_scene() -> void:
	_on_scene_changed()


func _on_scene_changed() -> void:
	var scene := get_tree().current_scene
	if scene == null or not auto_play or not Tuning.music.auto_play:
		return
	# A scene can pick its own track (the match: its stage's).
	if scene.has_method(&"music_track"):
		var own: StringName = scene.call(&"music_track")
		if not own.is_empty():
			play_track(own)
			return
	for prefix: String in Tuning.music.scene_tracks:
		if scene.scene_file_path.begins_with(prefix):
			play_track(Tuning.music.scene_tracks[prefix])
			return


func _on_song_loaded(ok: bool, message: String) -> void:
	if ok:
		_fallback_path = ""
		_retry_track = false
		_from_start = false
		song_started.emit(message.split("\n", false))
		return
	song_failed.emit(message)
	var track := current_track
	if not _fallback_path.is_empty():
		# The user's replacement track is broken: play the built-in one.
		var path := _fallback_path
		push_warning("Music: %s failed (%s); playing the built-in track" % [user_track_path(track), message])
		play_file(path, true)
		current_track = track
		_retry_track = true
	elif _retry_track and track != &"":
		push_warning("Music: track %s failed (%s); trying once more" % [track, message])
		play_file(track_path(track), true)
		current_track = track
	elif _from_start:
		# Nothing is playing: forget the track, so asking for it again (the
		# next scene) loads it instead of finding it "already playing".
		current_track = &""
		_from_start = false
		_playing = false
		if _player != null:
			_player.stop()
		_playback = null
		set_process(false)
