extends Node
## Throws carry the victim (ThrowPath): from the grab to the release it never
## jumps, whoever throws, forward or back; the hold is a real one (hands on
## the body, drawn turned over); a hold after a back throw still lets go in
## front; mid-heave state survives a save / load.
##   godot --headless res://tests/throw_path_test.tscn

const B := InputFrame.Btn
const DT := 1.0 / 60.0
## Furthest a held victim may move in a tick (m, past what its thrower moves;
## a slam comes down fast), and the least a throw
## has to lift it overhead.
const MAX_STEP := 0.6
const MIN_LIFT := 0.8
## Furthest a holding wrist may be from the held body's nearest joint (m; the
## widest hands, on the biggest bodies).
const MAX_GRIP_GAP := 0.8
const MAX_TICKS := 260
const THROWERS: Array[StringName] = [&"brawler", &"titan", &"bulk", &"sprite", &"dragon_clawer",
	&"dragon_grappler", &"dragon_zoner", &"dragon_warden", &"dragon_bulwark", &"dragon_emperor"]
const HOLDS: Array[StringName] = [&"dragon_grappler_title_match", &"dragon_grappler_giant_swing",
	&"dragon_grappler_mountain_carry", &"dragon_grappler_reversal", &"dragon_grappler_leg_pick",
	&"dragon_grappler_bull_catch"]

var _failures := 0


func _ready() -> void:
	SmoothedVisual.enabled = false
	for path: StringName in ThrowPath.KEYS:
		_check(ThrowTracks.has(path), "%s has the thrower's poses" % path)
		for k: Array in ThrowTracks.TRACKS.get(path, []):
			_check(FighterVisual.POSES.has(k[1]), "%s: pose %s exists" % [path, k[1]])
	for id in THROWERS:
		for back: bool in [false, true]:
			_test_throw(id, back)
	for move in HOLDS:
		_test_hold(move)
	_test_chain()
	_test_escape()
	_test_camera()
	_test_save_load()
	print("THROW PATH TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> void:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1


func _match(id: StringName) -> MatchDirector:
	for c in get_children():
		remove_child(c)
		c.free()
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.LOCAL_VERSUS)
	cfg.round_time_seconds = 0
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.character_id = id if i == 0 else &"brawler"
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	d.source_factory = func(_p: PlayerSlotConfig) -> InputSource: return ScriptedInput.new()
	add_child(d)
	d.setup(cfg)
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	d.fighters[0].global_position = Vector3(0, 0, 0.6)
	d.fighters[1].global_position = Vector3(0, 0, -0.6)
	for i in 12:
		d.step()
	return d


func _throw(d: MatchDirector, back: bool) -> void:
	var src := d.sources[0] as ScriptedInput
	src.press_at_tick(d.tick + 1, B.THROW)
	if back:
		src.stick_at_tick(d.tick + 1, d.tick + 2, Vector2(0, -1))


## Steps until the victim is let go: its longest move in a tick, how high it
## got, and which side of the thrower it was let go on.
func _follow(d: MatchDirector) -> Dictionary:
	var a := d.fighters[0]
	var v := d.fighters[1]
	var out := {"step": 0.0, "top": 0.0, "held": false, "gap": 0.0, "turn": 0.0}
	var grip := 0
	var was := v.global_position
	var at := a.global_position
	for i in MAX_TICKS:
		var held := v.current_state_name() == &"thrown"
		d.step()
		for f in d.fighters:
			var fv := SmoothedVisual.of(f) as FighterVisual
			fv.record()
			fv._process(DT)
		var now := v.current_state_name() == &"thrown"
		if held or now:
			out["held"] = true
			out["step"] = maxf(out["step"], v.global_position.distance_to(was) - a.global_position.distance_to(at))
			out["top"] = maxf(out["top"], v.global_position.y)
		if now:
			grip += 1
			var av := SmoothedVisual.of(a) as FighterVisual
			var vv := SmoothedVisual.of(v) as FighterVisual
			out["turn"] = maxf(out["turn"], absf((vv._joints[&"spin"] as Node3D).rotation_degrees.x))
			if grip > 8:
				var hand := (av._joints[&"wr_l"] as Node3D).global_position
				var body := INF
				for j: StringName in [&"torso", &"chest", &"an_l", &"an_r"]:
					body = minf(body, hand.distance_to((vv._joints[j] as Node3D).global_position))
				out["gap"] = maxf(out["gap"], body)
		elif out["held"]:
			break
		was = v.global_position
		at = a.global_position
	var fwd := -a.global_transform.basis.z
	out["side"] = signf((v.global_position - a.global_position).dot(fwd))
	return out


func _test_throw(id: StringName, back: bool) -> void:
	var d := _match(id)
	_throw(d, back)
	var r := _follow(d)
	var label := "%s %s throw" % [id, "back" if back else "forward"]
	_check(r["held"] and r["step"] < MAX_STEP, "%s: the victim is carried, no jump (%.2f m in a tick)" % [label, r["step"]])
	_check(r["top"] > MIN_LIFT and r["turn"] > 60.0, "%s: lifted and turned over (%.2f m, %.0f deg)" % [label, r["top"], r["turn"]])
	_check(r["side"] == (-1.0 if back else 1.0), "%s: let go on the right side" % label)
	_check(r["gap"] < MAX_GRIP_GAP, "%s: a hand on the body (%.2f m off at worst)" % [label, r["gap"]])


## Started after a back throw: that stick is not the hold's.
func _test_hold(move: StringName) -> void:
	var d := _match(&"dragon_grappler")
	var a := d.fighters[0]
	a._throw_back = true
	a._start_move_id(move)
	if a.current_move().anti_air_grab:
		(d.sources[1] as ScriptedInput).press_at_tick(d.tick + 1, B.JUMP, 2)
	var r := _follow(d)
	_check(r["held"] and r["step"] < MAX_STEP, "%s: the victim is carried, no jump (%.2f m in a tick)" % [move, r["step"]])
	_check(r["side"] > 0.0, "%s after a back throw: let go in front" % move)


func _test_chain() -> void:
	for back: bool in [false, true]:
		var d := _match(&"dragon_grappler")
		d.fighters[0].boss_phase = 1
		_throw(d, back)
		var r := _follow(d)
		_check(d.fighters[0].throw_chain_count() == 1 and r["step"] < MAX_STEP and r["side"] == (-1.0 if back else 1.0),
			"Heel turn chain (back %s): slam into a second throw, no jump (%.2f m in a tick)" % [back, r["step"]])


## Mashed out as the suplex ends, the victim behind the thrower.
func _test_escape() -> void:
	var d := _match(&"dragon_grappler")
	var a := d.fighters[0]
	var v := d.fighters[1]
	a._start_move_id(&"dragon_grappler_title_match")
	for i in MAX_TICKS:
		d.step()
		if a.is_holding():
			a._hold_struggles = Tuning.boss.title_match_mash_escape
		if v.current_state_name() == &"recoil":
			break
	var gap := v.global_position.distance_to(a.global_position)
	for i in 8:
		d.step()
	_check(v.current_state_name() == &"recoil" and v.global_position.distance_to(a.global_position) > gap + 0.3,
		"Title match escape: pushed apart (%.2f -> %.2f m)" % [gap, v.global_position.distance_to(a.global_position)])


## Both players' views stay put while the victim is carried over.
func _test_camera() -> void:
	for slot in 2:
		var d := _match(&"dragon_grappler")
		var cam := FighterCamera.new()
		add_child(cam)
		cam.fighter = d.fighters[slot]
		cam._desired(0.0)
		var from := cam._yaw
		var most := 0.0
		var carried := false
		d.fighters[0]._start_move_id(&"dragon_grappler_title_match")
		for i in MAX_TICKS:
			d.step()
			cam._desired(DT)
			if d.fighters[1].current_state_name() == &"thrown":
				carried = true
				most = maxf(most, absf(rad_to_deg(angle_difference(from, cam._yaw))))
			elif carried:
				break
		_check(carried and most < 5.0, "camera %d holds still through a Title match (%.1f deg)" % [slot, most])


func _test_save_load() -> void:
	var d := _match(&"dragon_clawer")
	_throw(d, true)
	for i in 60:
		d.step()
		if d.fighters[0].throw_path() == ThrowPath.SUPLEX and d.fighters[0].throw_progress() > 0.4:
			break
	_check(d.fighters[0].throw_path() == ThrowPath.SUPLEX, "mid-heave")
	var s := d.save_state()
	var ends: Array[Vector3] = []
	for pass_i in 2:
		d.load_state(s)
		for i in 40:
			d.step()
		ends.append(d.fighters[1].global_position)
	_check(ends[0] == ends[1], "a load mid-heave plays out the same (%s)" % [ends])
