class_name StrudelEngine
extends MusicEngine
## The desktop music engine. Plays Strudel code: Strudel's own pattern engine
## (strudel_bundle.mjs, run by the JsRuntime extension) is asked for note
## events a few hundred ms ahead of the audio (Tuning.music.lookahead); they
## are held here and handed to StrudelSynth just before render() makes the
## audio they start in.
##
## Holding them is what lets a song react quickly: when an event or a cue
## the song reads changes (set_state's `moments`), the held events past a
## point just ahead of the audio are dropped and that stretch is asked for
## again with the new state (_take_back), so the reaction is heard after the
## output buffer and Tuning.music.take_back_margin, not the whole lookahead.
##
## Everything JavaScript runs on a worker thread (evaluating a song or
## querying a cycle takes milliseconds); the owner only calls render().
## Without the extension library available() is false (the browser has
## WebMusicEngine instead).
##
## Song changes keep the cycle position, so a new section comes in on the
## grid; restart() rewinds to cycle 0.
##
## Song code is untrusted (players may type it). Every song gets its own
## fresh JsRuntime, swapped in only if the song loads, so a song that fails,
## times out or tampers with the host cannot affect the one playing or the
## next; the tempo it asks for is clamped; one scheduling pass is bounded.

## Strudel's pattern engine + the host glue, built by native/strudel/js.
const BUNDLE := "res://presentation/audio/music/strudel_bundle.mjs"
## The synth's recorded sounds (choir_ah, choir_oh), rendered by
## tools/generate_choir_samples.gd; layout in native/strudel/src/synth.h.
const SAMPLES := "res://presentation/audio/music/choir.samples"
const BUNDLE_MODULE := "music/bundle.mjs"
const BOOT := "import '%s';" % BUNDLE_MODULE
## Finest query slice (a power of two), reached only at the slowest tempos.
const MAX_STEPS_PER_CYCLE := 1 << 16
## Seconds: event starts are sums of floats, so "from this point on" allows
## this much rounding.
const TIME_EPSILON := 1e-6

## Offline tools only (tools/music_render): called with every batch of synth
## records as it reaches the synth, on the thread that renders (never set in
## game).
var record_sink := Callable()

var _js: RefCounted  # JsRuntime
var _synth: RefCounted  # StrudelSynth
var _fields := 0
var _rate := 0.0
var _thread: Thread
var _lock := Mutex.new()  # guards the fields below
var _running := false
var _pending_song := ""
var _has_pending := false
var _restart := false
var _playing := false
var _state: Dictionary = {}
var _state_dirty := false
## Names of events / cues that changed since the last pump.
var _moments: Dictionary[String, bool] = {}
## Queried events not handed to the synth yet, one record each, by start
## time.
var _held: Array[PackedFloat64Array] = []
## Synth seconds before which every event has been handed over.
var _released_until := 0.0
# Worker-only state.
var _state_to_send: Variant = null  # for the next query, or null
var _song_names: Dictionary[String, bool] = {}  # the state names the playing song reads
var _cps := 1.0
var _cycle := 0.0  # scheduled through this cycle (a dyadic fraction, so sums stay exact)
var _scheduled_until := 0.0  # synth seconds


static func available() -> bool:
	return ClassDB.class_exists(&"JsRuntime") and ClassDB.class_exists(&"StrudelSynth")


func _init(sample_rate: float) -> void:
	if not available():
		return
	_synth = ClassDB.instantiate(&"StrudelSynth")
	_synth.setup(sample_rate)
	if _synth.load_samples(FileAccess.get_file_as_bytes(SAMPLES)) == 0:
		push_warning("music: no samples in " + SAMPLES)
	_rate = sample_rate
	_synth.set_master_gain(Tuning.music.master_gain)
	_fields = _synth.get_event_fields()


## Starts the worker thread; `threaded = false` is for tests and offline
## rendering, which drive it with pump().
func start(threaded: bool = true) -> void:
	if _synth == null or _running:
		return
	_running = true
	if threaded:
		_thread = Thread.new()
		_thread.start(_worker)


func stop() -> void:
	_lock.lock()
	_running = false
	_lock.unlock()
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null


## Queues `code` to replace the current song; song_loaded reports the result.
func load_song(code: String) -> void:
	_lock.lock()
	_pending_song = code
	_has_pending = true
	_lock.unlock()


## Silence, and the next song starts from cycle 0.
func restart() -> void:
	_lock.lock()
	_restart = true
	_lock.unlock()


## restart(), and a song still waiting to be loaded is dropped.
func halt() -> void:
	_lock.lock()
	_restart = true
	_has_pending = false
	_pending_song = ""
	_lock.unlock()


func set_state(values: Dictionary, moments: PackedStringArray = PackedStringArray()) -> void:
	var copy := values.duplicate()
	_lock.lock()
	_state = copy
	_state_dirty = true
	for moment in moments:
		_moments[moment] = true
	_lock.unlock()


## Stereo frames at the sample rate given to _init (silence when unavailable).
func render(frames: int) -> PackedVector2Array:
	if _synth == null:
		var silence := PackedVector2Array()
		silence.resize(maxi(frames, 0))
		return silence
	_release(maxi(frames, 0))
	return _synth.render(frames)


## Hands the synth every held event that starts in the next `frames` frames
## (or earlier). All under the lock, so a restart on the worker can't reset
## the synth between reading its clock and handing it the old song's events.
func _release(frames: int) -> void:
	var batch := PackedFloat64Array()
	_lock.lock()
	var until: float = _synth.get_time() + frames / _rate
	var due := 0
	while due < _held.size() and _held[due][0] < until:
		batch.append_array(_held[due])
		due += 1
	if due > 0:
		_held = _held.slice(due)
		_synth.schedule(batch)
	_released_until = maxf(_released_until, until)
	_lock.unlock()
	if not batch.is_empty() and record_sink.is_valid():
		record_sink.call(batch)


func synth_time() -> float:
	return _synth.get_time() if _synth != null else 0.0


func active_voices() -> int:
	return _synth.get_active_voices() if _synth != null else 0


## One scheduling pass: pending commands, then events up to the lookahead.
## The worker thread loops on this; unthreaded owners call it themselves.
func pump() -> void:
	if _synth == null:
		return
	_lock.lock()
	var song := _pending_song
	var has_song := _has_pending
	var rewind := _restart
	_has_pending = false
	_pending_song = ""
	_restart = false
	if _state_dirty:
		_state_to_send = _state
		_state_dirty = false
	var moments := _moments
	_moments = {}
	_lock.unlock()

	if rewind:
		_lock.lock()
		_synth.reset()
		_held.clear()
		_released_until = 0.0
		_lock.unlock()
		_cycle = 0.0
		_scheduled_until = 0.0
		_playing = false
	if has_song:
		_load(song)
	if _playing:
		for moment in moments:
			if _song_names.has(moment):
				_take_back()
				break
		_schedule_ahead()


func _worker() -> void:
	while true:
		_lock.lock()
		var keep_going := _running
		_lock.unlock()
		if not keep_going:
			break
		pump()
		OS.delay_msec(Tuning.music.worker_idle_msec)


func _is_running() -> bool:
	_lock.lock()
	var running := _running
	_lock.unlock()
	return running


## A booted runtime, or null with `error[0]` set.
func _new_runtime(error: Array[String]) -> RefCounted:
	var js: RefCounted = ClassDB.instantiate(&"JsRuntime")
	js.set_memory_limit(Tuning.music.memory_limit_bytes)
	js.set_time_limit_msec(Tuning.music.load_time_limit_msec)
	js.add_module(BUNDLE_MODULE, FileAccess.get_file_as_string(BUNDLE))
	if not js.run_module(BOOT, "music/boot.mjs"):
		error.append("music engine failed to start: " + js.get_error())
		return null
	if js.call_global("music_fields", []) != _fields:
		error.append("music host and synth disagree on the event layout")
		return null
	return js


func _load(code: String) -> void:
	if code.to_utf8_buffer().size() > Tuning.music.max_song_bytes:
		_report(false, "song is larger than %d bytes" % Tuning.music.max_song_bytes)
		return
	var error: Array[String] = []
	var js := _new_runtime(error)
	if js == null:
		_report(false, error[0])
		return
	js.set_time_limit_msec(Tuning.music.load_time_limit_msec)
	var result: Variant = js.call_global("music_load", [code])
	if js.has_error() or not result is Dictionary:
		# `js` is dropped; the current song and its runtime are untouched.
		_report(false, js.get_error().get_slice("\n", 0))
		return
	var info: Dictionary = result
	var cps: Variant = info.get("cps")
	_cps = Tuning.music.default_cps
	if (cps is float or cps is int) and is_finite(cps) and cps > 0.0:
		_cps = clampf(cps, Tuning.music.min_cps, Tuning.music.max_cps)
	_js = js
	_playing = true
	_song_names.clear()
	for name: Variant in info.get("names", []):
		_song_names[str(name)] = true
	# A new runtime knows nothing yet.
	_lock.lock()
	_state_to_send = _state
	_state_dirty = false
	_lock.unlock()
	var warnings := PackedStringArray()
	for warning: Variant in info.get("warnings", []):
		warnings.append(str(warning))
	_report(true, "\n".join(warnings))


## Query slices per cycle: halved (boundaries stay exact floats) until one
## lasts at most half the lookahead, so even a very slow song is queued only
## a moment ahead and a song change is heard within the lookahead.
func _steps_per_cycle() -> int:
	var steps := maxi(Tuning.music.query_steps_per_cycle, 1)
	while 1.0 / (steps * _cps) > Tuning.music.lookahead * 0.5 and steps < MAX_STEPS_PER_CYCLE:
		steps *= 2
	return steps


func _schedule_ahead() -> void:
	var target: float = _synth.get_time() + Tuning.music.lookahead
	# After a stall (or the first song), don't burst through the missed time.
	_scheduled_until = maxf(_scheduled_until, _synth.get_time())
	var slice := 1.0 / _steps_per_cycle()
	_js.set_time_limit_msec(Tuning.music.query_time_limit_msec)
	var passes := 0
	# Bounded: a fast tempo takes several pumps to catch up instead of
	# holding the thread (and stop() waiting on it).
	while _scheduled_until < target and passes < Tuning.music.max_steps_per_pump and _is_running():
		var records: Variant = _js.call_global("music_query",
				[_cycle, _cycle + slice, _scheduled_until, _cps, _state_to_send])
		_state_to_send = null
		if not _js.has_error() and records is Array and (records as Array).size() % _fields == 0 \
				and not (records as Array).is_empty():
			_hold(PackedFloat64Array(records as Array))
		_cycle += slice
		_scheduled_until += slice / _cps
		passes += 1


## Keeps a query's events, by start time, until render() needs them.
func _hold(batch: PackedFloat64Array) -> void:
	_lock.lock()
	for i in range(0, batch.size(), _fields):
		var event := batch.slice(i, i + _fields)
		_held.insert(_held.bsearch_custom(event, _starts_before, false), event)
	_lock.unlock()


static func _starts_before(a: PackedFloat64Array, b: PackedFloat64Array) -> bool:
	return a[0] < b[0]


## Something the song reads has just happened: everything held from a point
## just ahead of the audio (not before what the synth already has) is
## dropped, and the scheduler goes back there to ask for it again, with the
## whole state (the song forgets what it was told from that point on).
func _take_back() -> void:
	var slice := 1.0 / _steps_per_cycle()
	_lock.lock()
	var cut := maxf(_synth.get_time() + Tuning.music.take_back_margin, _released_until)
	var begin := ceilf((_cycle - (_scheduled_until - cut) * _cps) / slice - TIME_EPSILON) * slice
	if begin < _cycle:
		var seconds := _scheduled_until - (_cycle - begin) / _cps
		var keep := _held.size()
		while keep > 0 and _held[keep - 1][0] >= seconds - TIME_EPSILON:
			keep -= 1
		_held.resize(keep)
		_cycle = begin
		_scheduled_until = seconds
		_state_to_send = _state
	_lock.unlock()


func _report(ok: bool, message: String) -> void:
	song_loaded.emit.call_deferred(ok, message)
