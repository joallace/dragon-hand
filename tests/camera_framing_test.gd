extends Node
## Headless test for FighterCamera's side-angled BT3 / God Hand framing:
## verifies close vs far side angles, horizontal separation between the
## fighter and opponent on screen (single view and split screen), free-roam
## side framing, and arena radius / height clamping.
##   godot --headless res://tests/camera_framing_test.tscn

var _ok := true


func _ready() -> void:
	_test_side_angle_curve()
	await _test_match_framing(false)
	await _test_match_framing(true)
	Game.current_config = null
	print("CAMERA FRAMING TEST %s" % ("PASS" if _ok else "FAIL"))
	get_tree().quit(0 if _ok else 1)


func _check(cond: bool, what: String) -> void:
	if not cond:
		_ok = false
		printerr("FAIL: ", what)
	else:
		print("PASS ", what)


## A real device in a headless run must not open pause or drive the match.
func _input(_event: InputEvent) -> void:
	get_viewport().set_input_as_handled()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _on_node_added(n: Node) -> void:
	if n is MatchDirector:
		(n as MatchDirector).source_factory = func(_p: PlayerSlotConfig) -> InputSource:
			return ScriptedInput.new()


func _test_side_angle_curve() -> void:
	var t := Tuning.camera
	var a_close := FighterCamera.side_angle_deg(1.5, false)
	var a_mid := FighterCamera.side_angle_deg(5.0, false)
	var a_far := FighterCamera.side_angle_deg(12.0, false)
	var a_free := FighterCamera.side_angle_deg(1.5, true)
	_check(is_equal_approx(a_close, t.side_angle_close_deg),
		"close lock-on uses side_angle_close_deg (%.1f)" % a_close)
	_check(is_equal_approx(a_far, t.side_angle_far_deg),
		"far lock-on uses side_angle_far_deg (%.1f)" % a_far)
	_check(a_close > a_mid and a_mid > a_far and a_far > 0.0 and a_close < 80.0,
		"side angle eases smoothly from close (%.1f) -> mid (%.1f) -> far (%.1f)" % [a_close, a_mid, a_far])
	_check(is_equal_approx(a_free, t.free_roam_side_angle_deg) and a_free > 15.0 and a_free < 70.0,
		"free roam uses free_roam_side_angle_deg (%.1f)" % a_free)


func _place_fighters(m: MatchScene, sep: float, offset: Vector3 = Vector3.ZERO) -> void:
	var f0 := m.director.fighters[0]
	var f1 := m.director.fighters[1]
	f0.global_position = offset + Vector3(0.0, 0.0, sep * 0.5)
	f1.global_position = offset + Vector3(0.0, 0.0, -sep * 0.5)
	f0.look_at(f1.global_position, Vector3.UP)
	f1.look_at(f0.global_position, Vector3.UP)
	f0.target = f1
	f1.target = f0
	for f in [f0, f1]:
		var sv := SmoothedVisual.of(f)
		if sv != null:
			sv.snap()


func _proj_u(cam: FighterCamera, world_pos: Vector3) -> float:
	var vp_w := cam.get_viewport().get_visible_rect().size.x
	if vp_w <= 0.0:
		return -1.0
	return cam.unproject_position(world_pos).x / vp_w


func _test_match_framing(split: bool) -> void:
	var label := "split" if split else "single"
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.LOCAL_VERSUS if split else MatchConfig.Mode.VERSUS_CPU)
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.team = i
		p.input_kind = PlayerSlotConfig.InputKind.LOCAL if (split or i == 0) else PlayerSlotConfig.InputKind.CPU
		p.device_kind = Bindings.Kind.KEYBOARD
		cfg.players.append(p)
	Game.current_config = cfg
	get_tree().node_added.connect(_on_node_added)
	var m := (load(Game.SCENE_MATCH) as PackedScene).instantiate() as MatchScene
	add_child(m)
	get_tree().node_added.disconnect(_on_node_added)
	await _frames(4)
	m.director.auto_step = false

	var f0 := m.director.fighters[0]
	var f1 := m.director.fighters[1]
	var cam := m.views.cameras[0] as FighterCamera

	for sep: float in [1.6, 4.0, 10.0]:
		f0._free_roam = false
		_place_fighters(m, sep)
		cam.snap()
		await _frames(1)
		var to_opp := f1.global_position - f0.global_position
		var to_cam := cam.global_position - f0.global_position
		to_opp.y = 0.0
		to_cam.y = 0.0
		var back := (-to_opp).normalized()
		var right := Vector3.UP.cross(back)
		_check(to_opp.dot(to_cam) < 0.0, "%s sep=%.1f: camera behind fighter" % [label, sep])
		_check(right.dot(to_cam) > 0.0, "%s sep=%.1f: camera offset to fighter's right" % [label, sep])
		var angle_deg := rad_to_deg(atan2(right.dot(to_cam), back.dot(to_cam)))
		var want_deg := FighterCamera.side_angle_deg(sep, false)
		_check(absf(angle_deg - want_deg) < 1.0,
			"%s sep=%.1f: side angle matches tuning (%.1f vs %.1f)" % [label, sep, angle_deg, want_deg])
		var u_me := _proj_u(cam, f0.global_position + Vector3.UP * 1.0)
		var u_opp := _proj_u(cam, f1.global_position + Vector3.UP * 1.0)
		_check(not cam.is_position_behind(f0.global_position) and not cam.is_position_behind(f1.global_position),
			"%s sep=%.1f: both fighters in front of camera" % [label, sep])
		_check(u_me > 0.15 and u_me < u_opp and u_opp < 0.85,
			"%s sep=%.1f: fighter left of opponent and both framed (me=%.2f, opp=%.2f)" % [label, sep, u_me, u_opp])
		# At close melee (1.6 m), fighter's right shoulder must not eclipse opponent's center.
		if sep <= 2.0:
			var sep_u := u_opp - u_me
			_check(sep_u > 0.08,
				"%s sep=%.1f: clear horizontal separation on screen (du=%.3f)" % [label, sep, sep_u])

	# Free roam: enemy standing directly ahead at 2.2 m appears to the right of the fighter.
	f0._free_roam = true
	_place_fighters(m, 2.2)
	cam.snap()
	await _frames(1)
	var fr_me := _proj_u(cam, f0.global_position + Vector3.UP * 1.0)
	var fr_opp := _proj_u(cam, f1.global_position + Vector3.UP * 1.0)
	_check(fr_me > 0.15 and fr_me < fr_opp and fr_opp < 0.85,
		"%s free roam: enemy ahead stays framed to the right (me=%.2f, opp=%.2f)" % [label, fr_me, fr_opp])
	_check(fr_opp - fr_me > 0.06,
		"%s free roam: fighter does not eclipse enemy directly ahead (du=%.3f)" % [label, fr_opp - fr_me])

	# Arena edge clamp still holds.
	f0._free_roam = false
	var r := m.director.arena_radius
	_place_fighters(m, 4.0, Vector3(0.0, 0.0, r - 0.5))
	cam.snap()
	var cam_r := Vector2(cam.global_position.x, cam.global_position.z).length()
	_check(cam_r <= r + Tuning.camera.radius_margin + 0.05,
		"%s arena clamp holds (%.2f <= %.2f)" % [label, cam_r, r + Tuning.camera.radius_margin])
	_check(cam.global_position.y >= Tuning.camera.min_camera_height,
		"%s height clamp holds (%.2f)" % [label, cam.global_position.y])

	m.queue_free()
	await _frames(2)
