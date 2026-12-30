extends Node
## Headless test for where fight sounds come from (Tuning.sfx "Position"):
## the placement rule, the real left / right levels a panned voice mixes,
## no tick of delay, and MatchSfx on a real match scene: panned with one
## view, centred in split screen, for KOs and for the Phantom's doubles.
##   godot --headless res://tests/sfx_position_test.tscn

const PAN := 0.5
## dB slack on mixed levels.
const SLACK := 0.6

var _ok := true
## Sounds to play in the next physics step, and the voices they got.
var _queued: Array[float] = []
var _voices: Array[AudioStreamPlayer2D] = []


func _check(cond: bool, what: String) -> void:
	if not cond:
		_ok = false
		printerr("FAIL: ", what)


func _ready() -> void:
	_test_placement()
	await _test_levels()
	await _test_no_delay()
	await _test_match(MatchConfig.Mode.VERSUS_CPU, true)
	await _test_match(MatchConfig.Mode.LOCAL_VERSUS, false)
	await get_tree().create_timer(Tuning.sfx.loop_fade_out + 0.5).timeout
	print("SFX POSITION TEST %s" % ("PASS" if _ok else "FAIL"))
	get_tree().quit(0 if _ok else 1)


func _test_placement() -> void:
	var t := Tuning.sfx
	var cam := Transform3D(Basis.IDENTITY, Vector3(0, 2, 0))  # looks along -Z
	var near := t.pos_near_distance * 0.5
	_check(MatchSfx.placement(cam, Vector3(0, 0, -near)).is_zero_approx(), "ahead: centred, full volume")
	_check(is_equal_approx(MatchSfx.placement(cam, Vector3(near, 0, 0)).x, t.pan_max), "right side: pan_max")
	_check(is_equal_approx(MatchSfx.placement(cam, Vector3(-near, 0, 0)).x, -t.pan_max), "left side: -pan_max")
	_check(is_zero_approx(MatchSfx.placement(cam, Vector3(0, 0, near)).x), "behind: centred")
	_check(MatchSfx.placement(cam, cam.origin).is_zero_approx(), "on the camera: centred")
	_check(is_equal_approx(MatchSfx.placement(cam, Vector3(0, 0, -t.pos_far_distance * 2.0)).y, t.pos_far_db), "far: pos_far_db")
	var turned := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	_check(MatchSfx.placement(turned, Vector3(near, 0, 0)).x < 0.0, "camera turned round: sides swap")


## Peak dB (left, right) on the SFX bus while the charge loop plays at `pan`
## (NAN = the plain centred voice).
func _levels(pan: float) -> Vector2:
	var bus := AudioServer.get_bus_index(Tuning.sfx.bus)
	Sfx.start_loop(self, &"ki_charge_loop", not is_nan(pan))
	if not is_nan(pan):
		Sfx.place_loop(self, pan)
	var peak := Vector2(-200, -200)
	await get_tree().create_timer(0.3).timeout
	for i in 60:
		await get_tree().create_timer(0.01).timeout
		peak.x = maxf(peak.x, AudioServer.get_bus_peak_volume_left_db(bus, 0))
		peak.y = maxf(peak.y, AudioServer.get_bus_peak_volume_right_db(bus, 0))
	Sfx.stop_loop(self)
	await get_tree().create_timer(Tuning.sfx.loop_fade_out + 0.3).timeout
	return peak


func _test_levels() -> void:
	var plain := await _levels(NAN)
	var centre := await _levels(0.0)
	var right := await _levels(PAN)
	var left := await _levels(-PAN)
	print("levels L/R dB: plain %s centre %s right %s left %s" % [plain, centre, right, left])
	_check(plain.x > -60.0, "the loop is heard")
	_check(centre.distance_to(plain) < SLACK, "a centred panned voice is as loud as a plain one")
	var want := linear_to_db((1.0 + PAN) / (1.0 - PAN))
	_check(absf(right.y - right.x - want) < SLACK, "panned right by %.1f dB" % want)
	_check(absf(left.x - left.y - want) < SLACK, "panned left by %.1f dB" % want)


## Like the sim: plays from a physics step (after the Sfx autoload's own).
func _physics_process(_delta: float) -> void:
	for pan in _queued:
		_voices.append(Sfx.play_panned(&"hit_heavy", pan))
	_queued.clear()


## Played from a sim tick, a panned voice starts in that same physics step.
func _test_no_delay() -> void:
	_queued = [PAN, -PAN]
	while _voices.is_empty():
		await get_tree().physics_frame  # (emitted before the nodes' step)
		if not _voices.is_empty():
			break
		await get_tree().process_frame  # right after that step
	_check(_voices[0] != _voices[1], "two sounds in a tick take two voices")
	OS.delay_msec(100)  # no frame passes, the mixer goes on
	for v in _voices:
		_check(v.get_playback_position() > 0.0, "started within the same physics step")
	await get_tree().create_timer(_voices[0].stream.get_length() * 1.2 + 0.2).timeout
	_check(not _voices[0].playing, "a voice is free again once its sound ends")
	for i in Tuning.sfx.voices + 4:
		_check(Sfx.play_panned(&"hit_light", 0.0) != null, "more than the pool still plays")
	_check(Sfx.play_panned(&"no_such_sound", 0.0) == null, "missing sound is skipped")


## Panned voices playing `id`.
func _panned(id: StringName) -> Array:
	return Sfx.find_children("Panned*", "AudioStreamPlayer2D", false, false).filter(
			func(p: AudioStreamPlayer2D) -> bool: return p.playing and p.stream == Sfx._streams[id])


func _silence() -> void:
	for p in Sfx.get_children():
		p.call(&"stop")


func _offset(p: AudioStreamPlayer2D) -> float:
	return p.global_position.x - p.get_viewport_rect().size.x * 0.5


func _test_match(mode: MatchConfig.Mode, one_view: bool) -> void:
	var cfg := MatchConfig.from_defaults(mode)
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.device_kind = Bindings.Kind.KEYBOARD
		if one_view and i == 1:
			p.input_kind = PlayerSlotConfig.InputKind.CPU
		cfg.players.append(p)
	Game.current_config = cfg
	var m: MatchScene = (load(Game.SCENE_MATCH) as PackedScene).instantiate()
	add_child(m)
	m.director.auto_step = false
	await get_tree().process_frame
	_check((m.views.cameras.size() == 1) == one_view, "one view: %s" % one_view)
	var f := m.director.fighters[1]
	var cam: Camera3D = m.views.cameras.values()[0]
	var right := Vector3(cam.global_basis.x.x, 0.0, cam.global_basis.x.z).normalized()
	for side: float in [1.0, -1.0]:
		_silence()
		f.global_position = cam.global_position + right * side * 5.0
		f.event.emit(&"stagger", {})
		var v := _panned(&"stagger")
		_check(v.size() == (1 if one_view else 0), "one view %s: panned stagger (%d)" % [one_view, v.size()])
		if one_view and v.size() == 1:
			_check(_offset(v[0]) * side > 0.0, "heard on the fighter's side (%.0f)" % side)
	f.state_changed.emit(&"charge")
	var loop: Node = Sfx._loops.get(f)
	_check(loop is AudioStreamPlayer2D == one_view, "one view %s: the ki loop's voice" % one_view)
	f.state_changed.emit(&"idle")
	_silence()
	f.event.emit(&"ko", {})
	_check(_panned(&"ko").is_empty(), "KO is centred")
	if one_view:
		m.director.fighters[0].illusion_of = f.slot
		f.event.emit(&"stagger", {})
		_check(is_zero_approx(_offset(_panned(&"stagger")[0])), "a fighter with doubles out is centred")
		m.director.fighters[0].illusion_of = -1
	_silence()
	m.queue_free()
	await get_tree().process_frame
