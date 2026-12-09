extends Node
## FighterVisual procedural polish (docs/animation_roadmap.md step 6):
## - head look-at: FighterVisual.look_want's angles and limits; in a match,
##   a free-roaming fighter's head turns to its soft target (not where the
##   body faces), and faces ahead again with no target to look at;
## - hitstop shake: a hit with hitstop shakes the victim's drawn body
##   (alternating, fading) while the freeze lasts, and nothing after it; the
##   attacker, frozen too, holds still.
##   godot --headless res://tests/look_shake_test.tscn

const B := InputFrame.Btn
const DT := 1.0 / 60.0

var _ok := true


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["PASS" if cond else "FAIL", what])
	if not cond:
		_ok = false


func _ready() -> void:
	_test_look_want()
	_test_free_roam_looks_at_soft_target()
	_test_look_no_roll()
	_test_hitstop_shake()
	print("LOOK SHAKE TEST %s" % ("PASS" if _ok else "FAIL"))
	get_tree().quit(0 if _ok else 1)


func _test_look_want() -> void:
	var a := Tuning.anim
	var ahead := FighterVisual.look_want(Vector3(0, 0, -3))
	_check(ahead.is_zero_approx(), "look_want: straight ahead is no turn (%s)" % ahead)
	var left := FighterVisual.look_want(Vector3(-sin(deg_to_rad(40.0)), 0, -cos(deg_to_rad(40.0))))
	_check(absf(left.x - 40.0) < 0.01 and absf(left.y) < 0.01, "look_want: 40 deg left = yaw +40 (%s)" % left)
	var right := FighterVisual.look_want(Vector3(3, 0, -0.1))
	_check(absf(right.x + a.look_max_yaw_deg) < 0.01, "look_want: far right clamps to -look_max_yaw_deg (%s)" % right)
	var up := FighterVisual.look_want(Vector3(0, 3, -1))
	_check(absf(up.y - a.look_max_pitch_deg) < 0.01, "look_want: high up clamps to +look_max_pitch_deg (%s)" % up)
	var low := FighterVisual.look_want(Vector3(0, -0.3, -2))
	_check(low.y < 0.0, "look_want: lower target pitches down (%s)" % low)
	var behind := FighterVisual.look_want(Vector3(0.3, 0, 3))
	_check(behind.is_zero_approx(), "look_want: a target behind is let go (%s)" % behind)


## Match in FIGHT with two fighters on ScriptedInput, no round timer.
func _new_match() -> MatchDirector:
	for c in get_children():
		c.free()
	var cfg := MatchConfig.from_defaults()
	cfg.round_time_seconds = 0
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	d.setup(cfg)
	for i in 2:
		d.sources[i] = ScriptedInput.new()
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	for i in 2:
		(d.sources[i] as ScriptedInput).start_tick = d.tick + 1
	return d


func _visual(f: Fighter) -> FighterVisual:
	return f.get_node(^"Visual") as FighterVisual


## One sim tick and one 60 Hz drawn frame for every fighter (driven by
## hand: headless frames would run at an arbitrary rate).
func _tick(d: MatchDirector, n := 1) -> void:
	for i in n:
		d.step()
		for f in d.fighters:
			_visual(f).record()  # the physics frame's SmoothedVisual record
			_visual(f)._process(DT)


## Signed yaw (deg, + = left) from `node`'s forward (-Z) to the direction `to`.
func _yaw_to(node: Node3D, to: Vector3) -> float:
	var fwd := -node.global_basis.z
	return rad_to_deg(Vector2(fwd.x, fwd.z).angle_to(Vector2(to.x, to.z))) * -1.0


func _test_free_roam_looks_at_soft_target() -> void:
	var d := _new_match()
	var f := d.fighters
	# P2 35 degrees to P1's right, 2.5 m off; both facing -Z.
	var a := deg_to_rad(35.0)
	f[0].reset_for_round(Transform3D(Basis.looking_at(Vector3.FORWARD), Vector3.ZERO))
	f[1].reset_for_round(Transform3D(Basis.looking_at(Vector3.FORWARD), Vector3(sin(a), 0, -cos(a)) * 2.5))
	f[0].target = f[1]
	f[1].target = f[0]
	f[0]._free_roam = true
	_tick(d, 60)
	_check(f[0].is_free_roaming() and f[0].soft_target() == f[1], "P1 free roams with P2 soft-locked")
	var v := _visual(f[0])
	var to: Vector3 = FighterVisual.look_point(f[1]) - (v._joints[&"head"] as Node3D).global_position
	var body_off := _yaw_to(v, to)
	var head_off := _yaw_to(v._joints[&"head"], to)
	print("soft target: body off by %.1f deg, head off by %.1f deg, look %s" % [body_off, head_off, v.look_angles()])
	_check(absf(body_off) > 25.0, "the body still faces ahead in free roam (%.1f deg off the target)" % body_off)
	_check(absf(head_off) < 8.0, "the head turns to the soft target (%.1f deg off)" % head_off)
	_check(v.look_angles().x < -25.0, "the look turns right, toward P2 (%s)" % v.look_angles())
	# The enemy walks around behind (outside the soft lock cone): no soft
	# target, the head faces ahead again.
	f[1].reset_for_round(Transform3D(Basis.looking_at(Vector3.FORWARD), Vector3(0.5, 0, 3.0)))
	_tick(d, 60)
	_check(f[0].soft_target() == null, "an enemy behind is no soft target")
	_check(v.look_angles().length() < 2.0, "no soft target: the head faces ahead (%s)" % v.look_angles())
	# In hitstun the head doesn't track (it reels with the blow).
	f[1].reset_for_round(Transform3D(Basis.looking_at(Vector3.FORWARD), Vector3(sin(a), 0, -cos(a)) * 2.5))
	_tick(d, 60)
	_check(v.look_angles().x < -25.0, "the soft target back in front: looked at again (%s)" % v.look_angles())
	f[0]._enter(Fighter.State.HITSTUN)
	for i in 60:
		f[0]._state_len = 600
		_tick(d)
	_check(v.look_angles().length() < 2.0, "in hitstun the head lets go of the target (%s, %s)"
		% [v.look_angles(), f[0].current_state_name()])


## Free roam guard (torso leaning 12 deg forward), enemy 40 deg right: the
## head basis after 60 ticks, with the look on or off.
func _guard_head(look_on: bool) -> Basis:
	var yaw := Tuning.anim.look_max_yaw_deg
	var pitch := Tuning.anim.look_max_pitch_deg
	if not look_on:
		Tuning.anim.look_max_yaw_deg = 0.0
		Tuning.anim.look_max_pitch_deg = 0.0
	var d := _new_match()
	var f := d.fighters
	var a := deg_to_rad(40.0)
	f[0].reset_for_round(Transform3D(Basis.looking_at(Vector3.FORWARD), Vector3.ZERO))
	f[1].reset_for_round(Transform3D(Basis.looking_at(Vector3.BACK), Vector3(sin(a), 0, -cos(a)) * 2.5))
	f[0].target = f[1]
	f[1].target = f[0]
	f[0]._free_roam = true
	(d.sources[0] as ScriptedInput).press(1, B.GUARD, 120)
	_tick(d, 60)
	var st := f[0].current_state_name()
	var b := (_visual(f[0])._joints[&"head"] as Node3D).global_basis.orthonormalized()
	Tuning.anim.look_max_yaw_deg = yaw
	Tuning.anim.look_max_pitch_deg = pitch
	_check(st == &"guard", "free roam GUARD held guards (%s)" % st)
	return b


## The look turns the head about the body's up: in a leaning pose it doesn't
## roll the head over (its side axis keeps the tilt it had looking ahead).
func _test_look_no_roll() -> void:
	var off := _guard_head(false)
	var on := _guard_head(true)
	var tilt_off := rad_to_deg(asin(clampf(off.x.y, -1.0, 1.0)))
	var tilt_on := rad_to_deg(asin(clampf(on.x.y, -1.0, 1.0)))
	var turn := rad_to_deg(Vector2(-off.z.x, -off.z.z).angle_to(Vector2(-on.z.x, -on.z.z)))
	print("guard: head turned %.1f deg, side tilt %.1f -> %.1f deg" % [turn, tilt_off, tilt_on])
	_check(absf(turn) > 25.0, "guarding, the head still turns to the soft target (%.1f deg)" % turn)
	_check(absf(tilt_on - tilt_off) < 3.0, "the leaning guard's head turns without rolling over (tilt %.1f -> %.1f deg)"
		% [tilt_off, tilt_on])


func _test_hitstop_shake() -> void:
	var d := _new_match()
	var f := d.fighters
	f[0].reset_for_round(Transform3D(Basis.looking_at(Vector3.FORWARD), Vector3(0, 0, 0.6)))
	f[1].reset_for_round(Transform3D(Basis.looking_at(Vector3.BACK), Vector3(0, 0, -0.6)))
	f[0].target = f[1]
	f[1].target = f[0]
	_tick(d, 5)
	var hits := []
	f[1].event.connect(func(kind: StringName, data: Dictionary) -> void:
		if kind == &"hit" and data.get("slot") == 1:
			hits.append(data))
	(d.sources[0] as ScriptedInput).press(d.tick - (d.sources[0] as ScriptedInput).start_tick + 1, B.HEAVY)
	var v1 := _visual(f[1])
	var v0 := _visual(f[0])
	for i in 60:
		d.step()
		for f_i in f:
			_visual(f_i).record()
		if not hits.is_empty():
			break  # the hit tick: its first frozen frame isn't drawn yet
		for f_i in f:
			_visual(f_i)._process(DT)
	_check(hits.size() == 1 and not hits[0]["blocked"], "P1's close HEAVY hits P2 unblocked")
	var stop := f[1].hitstop_left()
	_check(stop > 0, "the heavy hit freezes P2 (%d hitstop frames)" % stop)
	var offsets: Array[float] = []
	var attacker_still := true
	var same_tick_same := true
	var dir := Vector3.ZERO
	while f[1].hitstop_left() > 0:
		v1._process(DT)
		v0._process(DT)
		var o := v1.hitstop_shake_offset()
		# A faster display draws the tick again: the same swing, not a new one.
		v1._process(DT * 0.5)
		same_tick_same = same_tick_same and v1.hitstop_shake_offset().is_equal_approx(o)
		if dir == Vector3.ZERO and o.length() > 0.0:
			dir = o.normalized()
		offsets.append(o.dot(dir) if dir != Vector3.ZERO else 0.0)
		attacker_still = attacker_still and v0.hitstop_shake_offset().is_zero_approx()
		d.step()
	print("hitstop %d frames, shake offsets %s" % [stop, offsets])
	_check(offsets.size() >= 2 and absf(offsets[0]) > Tuning.anim.hitstop_shake_amplitude * 0.5,
		"the victim's body jumps on the first frozen frame (%s)" % [offsets])
	var flips := 0
	for i in range(1, offsets.size()):
		if signf(offsets[i]) != signf(offsets[i - 1]) and absf(offsets[i]) > 1e-4:
			flips += 1
	_check(flips >= offsets.size() / 2, "the shake alternates sides (%d flips in %d frames)" % [flips, offsets.size()])
	_check(absf(offsets[offsets.size() - 1]) < absf(offsets[0]), "the shake fades through the freeze")
	# Away from the blow: P1 stands in front of P2, so the shake runs front to
	# back (fighter Z) and its first swing goes back (+Z, away from P1).
	_check(dir.z > 0.9, "a frontal blow shakes front to back, back first (axis %s)" % dir)
	_check(attacker_still, "the attacker, frozen too, doesn't shake")
	_check(same_tick_same, "the shake steps per sim tick: frames drawn on one tick show the same swing")
	v1._process(DT)
	_check(v1.hitstop_shake_offset().is_zero_approx(), "the shake ends with the hitstop")
