extends Node
## Autoload "Sfx": plays the sfxr-generated sounds in assets/sfx/ by name
## (file basename, e.g. &"hit_heavy"). One-shots share a small voice pool;
## loops are keyed so callers can stop them (e.g. one ki charge per fighter).
## Mixing comes from Tuning.sfx; menu sounds play on Tuning.sfx.ui_bus, the
## rest on Tuning.sfx.bus (player volumes per bus: Settings.audio). Missing
## sounds are silently skipped.
##
## Panned sounds (play_panned, start_loop with `panned`) have voices of their
## own, AudioStreamPlayer2D: the only way to pan that web samples keep (they
## skip bus effects). Those would start a physics tick late: _start().
##
## Menus get a focus-move blip automatically; buttons/back call play().
## Regenerate sounds with: godot --headless --script res://tools/generate_sfx.gd

const DIR := "res://assets/sfx/"
## Sounds whose stream is set to loop on load.
const LOOPED: Array[StringName] = [&"ki_charge_loop"]
const SILENT_DB := -80.0
## AudioStreamPlayer2D splits a sound over the ears as 0.5 -+ offset, so one
## in the centre plays at half: gain that brings it level with a plain voice.
const PANNED_GAIN := 2.0

var _streams: Dictionary = {}  # StringName -> AudioStream
var _pool: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _panned_pool: Array[AudioStreamPlayer2D] = []
var _next_panned := 0
var _last_take: Dictionary[StringName, int] = {}
var _loops: Dictionary = {}  # Variant key -> AudioStreamPlayer / AudioStreamPlayer2D
var _last_focus: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_streams()
	for i in maxi(Tuning.sfx.voices, 1):
		var p := AudioStreamPlayer.new()
		p.name = "Voice%d" % i
		p.bus = Tuning.sfx.bus
		add_child(p)
		_pool.append(p)
		var p2 := _new_panned("Panned%d" % i)
		p2.bus = Tuning.sfx.bus
		_panned_pool.append(p2)
	get_viewport().gui_focus_changed.connect(_on_focus_changed)


func _load_streams() -> void:
	for file in ResourceLoader.list_directory(DIR):
		if file.get_extension() != "wav":
			continue
		var id := StringName(file.get_basename())
		var s := load(DIR + file) as AudioStream
		if s is AudioStreamWAV and id in LOOPED:
			var w := (s as AudioStreamWAV).duplicate() as AudioStreamWAV
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = 0
			w.loop_end = int(w.get_length() * w.mix_rate)
			s = w
		if s != null:
			_streams[id] = s
			_register_sample(s)


## Web plays sounds as Web Audio samples: a stream's first play() registers
## it (decodes it into a JS buffer), ~1-3 ms more than later plays, which
## lands on the first hit, KO or pause of a session. Done for every sound
## here instead, at boot (behind the boot splash).
static func _register_sample(s: AudioStream) -> void:
	if OS.has_feature("web") and not AudioServer.is_stream_registered_as_sample(s):
		AudioServer.register_stream_as_sample(s)


func has(id: StringName) -> bool:
	return _streams.has(id)


func volume_for(id: StringName) -> float:
	var t := Tuning.sfx
	return t.master_volume_db + t.volume_db.get(id, 0.0)


## The bus `id` plays on (menu sounds vs gameplay).
func bus_for(id: StringName) -> StringName:
	var t := Tuning.sfx
	return t.ui_bus if String(id).begins_with(t.ui_sound_prefix) or id in t.ui_sounds else t.bus


## Play a one-shot, `volume_db` over its mix volume. Returns the voice (or
## null if muted/missing).
func play(id: StringName, pitch: float = 1.0, volume_db: float = 0.0) -> AudioStreamPlayer:
	var s: AudioStream = _streams.get(id)
	if s == null or not Tuning.sfx.enabled:
		return null
	var p := _free_voice()
	p.stream = s
	p.bus = bus_for(id)
	p.volume_db = volume_for(id) + volume_db
	p.pitch_scale = maxf(pitch, 0.01)
	p.play()
	return p


## play() with a small random pitch variation (Tuning.sfx.pitch_jitter).
func play_varied(id: StringName, pitch: float = 1.0, volume_db: float = 0.0) -> AudioStreamPlayer:
	return play(id, pitch * jitter(), volume_db)


## A random pitch factor for one gameplay sound (Tuning.sfx.pitch_jitter).
func jitter() -> float:
	var j := Tuning.sfx.pitch_jitter
	return randf_range(1.0 - j, 1.0 + j)


## play() heard from `pan`: -1 = left ear only, 0 = centre, 1 = right.
func play_panned(id: StringName, pan: float, pitch: float = 1.0, volume_db: float = 0.0) -> AudioStreamPlayer2D:
	var s: AudioStream = _streams.get(id)
	if s == null or not Tuning.sfx.enabled:
		return null
	var p := _free_panned()
	p.stream = s
	p.bus = bus_for(id)
	p.pitch_scale = maxf(pitch, 0.01)
	_place(p, pan, volume_for(id) + volume_db)
	_start(p)
	p.set_physics_process_internal(false)  # it stays put: no work per tick
	return p


## play_varied() one of the takes of `id` (files <id>_1, <id>_2...; mixed as
## `id`), never the same one twice running.
func play_take(id: StringName) -> AudioStreamPlayer:
	var n := takes(id)
	if n == 0:
		return null
	var last: int = _last_take.get(id, 0)
	var take := randi_range(1, n if last == 0 or n == 1 else n - 1)
	if n > 1 and last > 0 and take >= last:
		take += 1
	_last_take[id] = take
	return play_varied(StringName("%s_%d" % [id, take]), 1.0, Tuning.sfx.volume_db.get(id, 0.0))


## How many takes `id` has.
func takes(id: StringName) -> int:
	var n := 0
	while has(StringName("%s_%d" % [id, n + 1])):
		n += 1
	return n


## Start a looping sound under `key` (no-op if that key is already playing).
## Loop voices pause with the scene tree, unlike one-shots. A `panned` one
## can be moved with place_loop().
func start_loop(key: Variant, id: StringName, panned: bool = false) -> void:
	var s: AudioStream = _streams.get(id)
	if _loops.has(key) or s == null or not Tuning.sfx.enabled:
		return
	if panned:
		var p2 := _new_panned("Loop")
		p2.process_mode = Node.PROCESS_MODE_PAUSABLE
		p2.bus = bus_for(id)
		p2.stream = s
		p2.set_meta(&"mix_db", volume_for(id))
		_place(p2, 0.0, volume_for(id))
		_start(p2)
		_loops[key] = p2
		return
	var p := AudioStreamPlayer.new()
	p.name = "Loop"
	p.process_mode = Node.PROCESS_MODE_PAUSABLE
	p.bus = bus_for(id)
	p.stream = s
	p.volume_db = volume_for(id)
	add_child(p)
	p.play()
	_loops[key] = p


## Move the panned loop under `key` to `pan`, `volume_db` over its mix volume.
func place_loop(key: Variant, pan: float, volume_db: float = 0.0) -> void:
	var p := _loops.get(key) as AudioStreamPlayer2D
	if p != null:
		_place(p, pan, p.get_meta(&"mix_db") + volume_db)


func is_looping(key: Variant) -> bool:
	return _loops.has(key)


## Fade out and free the loop under `key`.
func stop_loop(key: Variant) -> void:
	var p: Node = _loops.get(key)
	if p == null:
		return
	_loops.erase(key)
	var tw := p.create_tween()
	tw.tween_property(p, "volume_db", SILENT_DB, Tuning.sfx.loop_fade_out)
	tw.tween_callback(p.queue_free)


func stop_all_loops() -> void:
	for key: Variant in _loops.keys():
		stop_loop(key)


## An idle voice, else the next one round-robin (cuts the oldest sound).
func _free_voice() -> AudioStreamPlayer:
	for p in _pool:
		if not p.playing:
			return p
	_next_voice = (_next_voice + 1) % _pool.size()
	return _pool[_next_voice]


func _free_panned() -> AudioStreamPlayer2D:
	for p in _panned_pool:
		if not p.playing:
			return p
	_next_panned = (_next_panned + 1) % _panned_pool.size()
	return _panned_pool[_next_panned]


## A 2D voice whose volume ignores distance and whose pan is its offset from
## the screen centre in screen widths (see _place).
func _new_panned(p_name: String) -> AudioStreamPlayer2D:
	var p := AudioStreamPlayer2D.new()
	p.name = p_name
	p.attenuation = 0.0
	p.max_distance = 1e6
	p.area_mask = 0
	p.panning_strength = 1.0 / float(ProjectSettings.get_setting("audio/general/2d_panning_strength"))
	add_child(p)
	return p


## play() now: a 2D voice waits for its next physics step to start, which
## after a sim tick is the one of the tick after (~16 ms late on every hit).
func _start(p: AudioStreamPlayer2D) -> void:
	p.play()
	p.notification(NOTIFICATION_INTERNAL_PHYSICS_PROCESS)


## Pan (it plays 1 - pan left, 1 + pan right) and volume, evened out
## so a sound is as loud at the side as in the centre.
func _place(p: AudioStreamPlayer2D, pan: float, volume_db: float) -> void:
	pan = clampf(pan, -1.0, 1.0)
	var screen := p.get_viewport_rect().size
	var centre := p.get_canvas_transform().affine_inverse() * (screen * 0.5)
	p.global_position = centre + Vector2(pan * screen.x, 0.0)
	p.volume_db = volume_db + linear_to_db(PANNED_GAIN / sqrt(1.0 + pan * pan))


## Blip when focus moves between controls (not on a screen's initial focus).
func _on_focus_changed(c: Control) -> void:
	var had_focus := is_instance_valid(_last_focus) and _last_focus.is_visible_in_tree()
	_last_focus = c
	if had_focus:
		play(&"ui_move")
