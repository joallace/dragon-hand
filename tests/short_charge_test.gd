extends Node
## Short charges (BT3): a held X released right away is a quick smash that
## lightly stuns and links with Y finishers; any guard blocks it. Run as a scene:
##   godot --headless res://tests/short_charge_test.tscn

const B := InputFrame.Btn
const CHARACTERS: Array[StringName] = [&"brawler", &"bulk", &"sprite", &"titan"]
const FWD := Vector2(0, 1)
const LEFT := Vector2(-1, 0)

var _failures := 0
var _events: Array = []  # [slot, kind, data]


func _ready() -> void:
	var tests: Array[Callable] = [
		_test_timing, _test_jab_links_into_short, _test_mixed_combo, _test_repeat_pushes_out,
		_test_blocked_by_any_pose, _test_only_short_cancels, _test_save_load, _test_newer_press_wins,
	]
	for t in tests:
		t.call()
	print("SHORT CHARGE TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


# --- harness ------------------------------------------------------------------

func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _new_match(p1: StringName = &"brawler", distance: float = 1.4) -> MatchDirector:
	for c in get_children():
		c.queue_free()
	_events.clear()
	var cfg := MatchConfig.from_defaults()
	cfg.round_time_seconds = 0
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		p.character_id = p1 if i == 0 else &"brawler"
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
		var pos := Vector3(0, 0, distance * 0.5 if i == 0 else -distance * 0.5)
		d.fighters[i].reset_for_round(Transform3D(Basis.looking_at(-pos.normalized()), pos))
		d.fighters[i].event.connect(func(kind: StringName, data: Dictionary) -> void:
			_events.append([i, kind, data]))
		(d.sources[i] as ScriptedInput).start_tick = d.tick + 1
	return d


func _src(d: MatchDirector, slot: int) -> ScriptedInput:
	return d.sources[slot] as ScriptedInput


func _count(kind: StringName, slot: int) -> int:
	var n := 0
	for e: Array in _events:
		if e[1] == kind and e[0] == slot:
			n += 1
	return n


func _run_until(d: MatchDirector, cond: Callable, max_ticks: int) -> bool:
	for i in max_ticks:
		if cond.call():
			return true
		d.step()
	return cond.call()


func _smash(f: Fighter) -> MoveData:
	return f.def.move(f.def.move(f.def.light_string[0]).charge_move)


## Shortest hold that charges.
func _short_hold(f: Fighter) -> int:
	return f.tuning.charge_hold_frames + 1


## Plays [[btn, frames held, stick], ...], each step pressed `delay` ticks
## after the previous one's hit. A held X may land its jab first (pressed
## early enough it goes straight to the smash): its hit is the smash's.
## Returns the combo count at the last step's hit, 0 if a step never hit.
func _play(d: MatchDirector, steps: Array, delay: int = 0) -> int:
	var p1 := d.fighters[0]
	for st: Array in steps:
		var held: int = st[1]
		var at := d.tick + 1 + delay
		_src(d, 0).stick_at_tick(at, at + held + 12, st[2]).press_at_tick(at, st[0], held)
		var smash: bool = st[0] == B.LIGHT and held > 1
		var landed := false
		for i in 80 + delay:
			var before := _count(&"hit", 1)
			d.step()
			if _count(&"hit", 1) > before and p1.current_move().is_charge_strike() == smash:
				landed = true
				break
		if not landed:
			return 0
	return p1.combo_hits


# --- tests --------------------------------------------------------------------

## BT3: charging from ~16 frames after the press, the hit ~8 after release.
func _test_timing() -> void:
	var f := _new_match().fighters[0]
	var m := _smash(f)
	_check(f.tuning.charge_hold_frames + m.charge_frame <= 18, "charge starts within 18 f of the press")
	_check(m.startup - m.charge_frame <= 8, "hits within 8 f of the release")


## Holding X a moment: the jab, then the short smash inside the jab's stun.
func _test_jab_links_into_short() -> void:
	for id in CHARACTERS:
		var d := _new_match(id)
		var p1 := d.fighters[0]
		var p2 := d.fighters[1]
		var best := _play(d, [[B.LIGHT, _short_hold(p1), Vector2.ZERO]])
		_check(best == 2, "%s: jab > short charge is a combo (%d)" % [id, best])
		_check(p2.current_state_name() == &"guard_break" and _count(&"knockdown", 1) == 0,
			"%s: light stun, no fall (%s)" % [id, p2.current_state_name()])


## Y and short charges alternate in one combo, with the victim still standing.
func _test_mixed_combo() -> void:
	for id in CHARACTERS:
		for delay: int in [0, 6, 12]:
			var d := _new_match(id)
			var hold := _short_hold(d.fighters[0])
			var combo := _play(d, [
				[B.LIGHT, hold, Vector2.ZERO], [B.HEAVY, 1, Vector2.ZERO],
				[B.LIGHT, hold, LEFT], [B.HEAVY, 1, Vector2.ZERO],
			], delay)
			_check(combo >= 5 and _count(&"knockdown", 1) == 0,
				"%s: short > Y > short > Y in one combo, pressed %d f after each hit (%d hits)" % [id, delay, combo])


## X held through the jab's hit then let go for a Y: the Y is what comes out.
func _test_newer_press_wins() -> void:
	var d := _new_match()
	var p1 := d.fighters[0]
	_src(d, 0).press(0, B.LIGHT).press(5, B.LIGHT, 13)
	_run_until(d, func() -> bool: return p1._charge_due, 40)
	_check(p1._charge_due and p1.current_move().id == p1.def.light_string[1], "test setup: the hold got there during jab 2's hit")
	(d.sources[0] as ScriptedInput).frames.resize(d.tick + 1 - _src(d, 0).start_tick)
	_src(d, 0).press_at_tick(d.tick + 1, B.HEAVY)
	var finisher := _run_until(d, func() -> bool: return p1.current_move() != null \
			and p1.current_move().id == &"brawler_finisher_2", 20)
	_check(finisher, "a Y pressed after letting go of X isn't swallowed by the smash")


## The same short charge twice in a combo is a loop: pushed out.
func _test_repeat_pushes_out() -> void:
	var d := _new_match()
	var hold := _short_hold(d.fighters[0])
	_play(d, [[B.LIGHT, hold, Vector2.ZERO], [B.LIGHT, hold, Vector2.ZERO]])
	_check(_count(&"knockdown", 1) == 1, "repeating a short charge ends the combo")


## Any guard pose blocks it, for no ki and no crash; the attacker is stuck
## well after the defender is free.
func _test_blocked_by_any_pose() -> void:
	for stick: Vector2 in [Vector2.ZERO, FWD, LEFT]:
		for pose: float in [0.0, 1.0, -1.0]:
			var d := _new_match()
			var p1 := d.fighters[0]
			var p2 := d.fighters[1]
			var ki := p2.ki_max()
			p2.ki = ki
			var hold := _short_hold(p1)
			_src(d, 1).press(0, B.GUARD, 200).stick(0, 200, Vector2(0, pose))
			_src(d, 0).stick(0, hold + 12, stick).press(0, B.LIGHT, hold).press(hold + 16, B.HEAVY)
			_run_until(d, func() -> bool: return _count(&"hit", 1) >= 2, 60)
			var label := "smash %s vs guard %.0f" % [stick, pose]
			_check(p2.current_state_name() == &"guard_stun" and is_equal_approx(p2.ki, ki), "%s: blocked free" % label)
			var smash := p1.current_move()
			_run_until(d, func() -> bool: return p2.current_state_name() != &"guard_stun", 60)
			_check(p1.current_move() == smash and p1.state_frame() + 20 < smash.total(),
				"%s: no cancel, punishable" % label)


## A smash that blows away keeps its long recovery (no X / Y cancel).
func _test_only_short_cancels() -> void:
	var m := _smash(_new_match().fighters[0])
	_check(not m.cancels_for(true).is_empty() and m.cancels_for(false).is_empty(), "only the short charge cancels")
	_check(m.knockback_for(false) == m.knockback and m.knockback_for(true).z < m.knockback.z, "only it stays in reach")


## Rolling back to the middle of a short charge replays the same combo.
func _test_save_load() -> void:
	var d := _new_match()
	var hold := _short_hold(d.fighters[0])
	_src(d, 0).press(0, B.LIGHT, hold).press(hold + 17, B.HEAVY)
	for i in hold + 4:
		d.step()
	var snap := d.save_state()
	var hashes: Array = []
	for pass_i in 2:
		for i in 50:
			d.step()
		hashes.append(StateHash.of(d))
		if pass_i == 0:
			_check(d.fighters[0].combo_hits >= 3, "test setup: jab, short charge and Y landed (%d)" % d.fighters[0].combo_hits)
			d.load_state(snap)
	_check(hashes[0] == hashes[1], "save / load mid short charge replays the same")
