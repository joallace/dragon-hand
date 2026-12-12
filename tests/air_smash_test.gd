extends Node
## Air smash: stick back + HEAVY while the target is airborne teleports above
## them and hammers them down into a ground bounce (Fighter._try_air_smash).
##   godot --headless res://tests/air_smash_test.tscn

const B := InputFrame.Btn
const BACK := Vector2(0, -1)
const FORWARD := Vector2(0, 1)

var _failures := 0
var _events: Array = []  # [slot, kind, data]


func _ready() -> void:
	Tuning.fighter.ki_regen_per_frame = 0.0  # exact ki accounting
	for t: Callable in [_test_juggle_smash, _test_jump_in_smash, _test_grounded_sweeps, _test_out_of_range,
			_test_not_enough_ki, _test_combo_cap, _test_from_jump, _test_save_load, _test_roster, _test_failed_smash_keeps_cancel,
			_test_no_second_smash]:
		t.call()
	print("AIR SMASH TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


# --- harness ------------------------------------------------------------------

func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _new_match(distance: float = 1.4, chars: Array[StringName] = [&"brawler", &"brawler"]) -> MatchDirector:
	for c in get_children():
		c.queue_free()
	_events.clear()
	var cfg := MatchConfig.from_defaults()
	cfg.round_time_seconds = 0
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		p.character_id = chars[i]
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
		d.fighters[i].ki = d.fighters[i].ki_max()
		d.fighters[i].event.connect(func(kind: StringName, data: Dictionary) -> void:
			_events.append([i, kind, data]))
		(d.sources[i] as ScriptedInput).start_tick = d.tick + 1
	return d


func _src(d: MatchDirector, i: int) -> ScriptedInput:
	return d.sources[i] as ScriptedInput


## Index of the next tick in `i`'s script.
func _now(d: MatchDirector, i: int = 0) -> int:
	return d.tick + 1 - _src(d, i).start_tick


func _run_until(d: MatchDirector, cond: Callable, max_ticks: int) -> bool:
	for i in max_ticks:
		if cond.call():
			return true
		d.step()
	return cond.call()


func _event_count(kind: StringName, slot: int = -1) -> int:
	var n := 0
	for e: Array in _events:
		if e[1] == kind and (slot < 0 or e[0] == slot):
			n += 1
	return n


func _back_heavy(d: MatchDirector, i: int = 0) -> void:
	var at := _now(d, i)
	_src(d, i).press(at, B.HEAVY).stick(at, at + 1, BACK)


## Launch p2 with p1's upper hook (stick forward + HEAVY); true once p2 is up.
func _launch(d: MatchDirector) -> bool:
	_src(d, 0).press(0, B.HEAVY).stick(0, 1, FORWARD)
	var p2 := d.fighters[1]
	return _run_until(d, func() -> bool: return p2.current_state_name() == &"knockdown" \
		and p2.global_position.y > 0.4, 60)  # Bulk shrugs off most of the launch


# --- tests --------------------------------------------------------------------

## Launcher, then back + HEAVY: teleport (1 bar), the victim hangs in the air,
## the attacker comes back above them and slams them into a ground bounce.
func _test_juggle_smash() -> void:
	var d := _new_match()
	var p1 := d.fighters[0]
	var p2 := d.fighters[1]
	if not _check(_launch(d), "upper hook launches the victim"):
		return
	var ki_before := p1.ki
	_back_heavy(d)
	var tp := _run_until(d, func() -> bool: return p1.current_state_name() == &"teleport", 5)
	_check(tp and _event_count(&"teleport", 0) == 1, "back + HEAVY at an airborne target teleports")
	_check(is_equal_approx(p1.ki, ki_before - p1.tuning.air_smash_cost_bars * p1.tuning.ki_bar_size),
		"air smash costs %.1f bars (ki %.1f -> %.1f)" % [p1.tuning.air_smash_cost_bars, ki_before, p1.ki])
	var y0 := p2.global_position.y
	var back := _run_until(d, func() -> bool: return p1.current_state_name() != &"teleport", 30)
	_check(back and p1.current_move() != null and p1.current_move().id == p1.def.air_smash,
		"reappears straight into the air smash (%s)" % p1.current_state_name())
	_check(absf(p2.global_position.y - y0) < 0.05, "victim hangs in the air through the teleport (%.2f -> %.2f)"
		% [y0, p2.global_position.y])
	var above := p1.global_position.y - p2.global_position.y
	_check(above >= p2.tuning.body_height, "attacker reappears above the victim's head (%.2f m above)" % above)
	var flat := Vector2(p1.global_position.x - p2.global_position.x, p1.global_position.z - p2.global_position.z)
	_check(flat.length() <= p1.tuning.air_smash_back + 0.01,
		"attacker reappears on top of the victim (%.2f m off)" % flat.length())
	var rel := p1.global_position - p2.global_position
	rel.y = 0.0
	_check(rel.dot(p2._fwd()) < 0.0, "attacker reappears on the victim's back")
	_check(above - p2.tuning.body_height < 0.1, "feet just over the head (%.2f m)" % (above - p2.tuning.body_height))
	var hit := _run_until(d, func() -> bool: return _event_count(&"hit", 1) >= 2, 40)
	_check(hit and p2.current_state_name() == &"knockdown" and p2._vel.y < 0.0,
		"the smash hits and drives the victim down (%s, vy %.1f)" % [p2.current_state_name(), p2._vel.y])
	var bounce := _run_until(d, func() -> bool: return _event_count(&"ground_bounce", 1) >= 1, 60)
	_check(bounce, "the victim ground-bounces")
	var landed := _run_until(d, func() -> bool: return not p1.is_airborne() \
		and p1.current_state_name() in [&"idle", &"walk"], 120)
	_check(landed, "attacker lands and recovers (%s)" % p1.current_state_name())


## A target that just jumped (not hit) can be smashed out of the air too.
func _test_jump_in_smash() -> void:
	var d := _new_match(5.0)
	var p1 := d.fighters[0]
	var p2 := d.fighters[1]
	_src(d, 1).press(0, B.JUMP)
	_run_until(d, func() -> bool: return p2.global_position.y > 0.8, 30)
	_back_heavy(d)
	var tp := _run_until(d, func() -> bool: return p1.current_state_name() == &"teleport", 5)
	_check(tp, "back + HEAVY at a jumping target teleports")
	var hit := _run_until(d, func() -> bool: return _event_count(&"hit", 1) >= 1, 60)
	_check(hit and p2.current_state_name() == &"knockdown", "the smash catches the jumper (%s)" % p2.current_state_name())


## Every attacker / victim pairing connects (reach and body heights differ),
## from a launcher juggle and against a jump.
func _test_roster() -> void:
	var ids := CharacterRegistry.ids()
	for a in ids:
		for b in ids:
			var d := _new_match(1.4, [a, b] as Array[StringName])
			var hit := _launch(d)
			_back_heavy(d)
			hit = hit and _run_until(d, func() -> bool: return _event_count(&"hit", 1) >= 2, 60)
			_check(hit and _event_count(&"teleport", 0) == 1, "%s air smashes a juggled %s" % [a, b])
			d = _new_match(5.0, [a, b] as Array[StringName])
			_src(d, 1).press(0, B.JUMP)
			var p2 := d.fighters[1]
			_run_until(d, func() -> bool: return p2.global_position.y > 0.6, 30)
			_back_heavy(d)
			_check(_run_until(d, func() -> bool: return _event_count(&"hit", 1) >= 1, 60),
				"%s air smashes a jumping %s" % [a, b])


## On the ground back + HEAVY is still the sweep.
func _test_grounded_sweeps() -> void:
	var d := _new_match()
	var p1 := d.fighters[0]
	_back_heavy(d)
	_run_until(d, func() -> bool: return p1.current_state_name() == &"attack", 5)
	_check(_event_count(&"teleport") == 0 and p1.current_move() != null and p1.current_move().id == p1.def.heavy_low,
		"back + HEAVY at a grounded target sweeps")


## Out of air_smash_range: no teleport.
func _test_out_of_range() -> void:
	var range := Tuning.fighter.air_smash_range
	var d := _new_match(range + 3.0)
	var p1 := d.fighters[0]
	var p2 := d.fighters[1]
	_src(d, 1).press(0, B.JUMP)
	_run_until(d, func() -> bool: return p2.global_position.y > 0.8, 30)
	_back_heavy(d)
	_run_until(d, func() -> bool: return p1.current_state_name() != &"idle", 5)
	_check(_event_count(&"teleport") == 0, "no air smash beyond %.1f m" % range)


## Short of ki: no teleport. From neutral the &"not_enough_ki" nag and the
## normal HEAVY; after a hit (a juggle) nothing at all.
func _test_not_enough_ki() -> void:
	var d := _new_match(1.4)
	var p1 := d.fighters[0]
	var p2 := d.fighters[1]
	p1.ki = 0.0
	_src(d, 1).press(0, B.JUMP)
	_run_until(d, func() -> bool: return p2.global_position.y > 0.6, 30)
	_back_heavy(d)
	_run_until(d, func() -> bool: return p1.current_state_name() == &"attack", 5)
	_check(_event_count(&"teleport") == 0 and _event_count(&"not_enough_ki", 0) > 0
		and p1.current_move() != null and p1.current_move().id == p1.def.heavy_low,
		"no air smash without the ki: nag, then the sweep")
	d = _new_match()
	p1 = d.fighters[0]
	if not _launch(d):
		_check(false, "launch for the ki test")
		return
	p1.ki = 0.0
	_back_heavy(d)
	for i in 10:
		d.step()
	_check(_event_count(&"teleport") == 0, "no air smash without the ki after a hit")


## Mid-string after a hit on a juggled victim, an air smash that can't go
## (no ki / capped) leaves back + HEAVY to the string's sweep cancel.
func _test_failed_smash_keeps_cancel() -> void:
	for capped: bool in [false, true]:
		var d := _new_match()
		var p1 := d.fighters[0]
		if not _launch(d):
			_check(false, "launch for the cancel test")
			return
		_src(d, 0).press(_now(d), B.LIGHT)
		var jab := _run_until(d, func() -> bool: return p1.current_move() != null \
			and p1.current_move().id == p1.def.light_string[0] and _event_count(&"hit", 1) >= 2, 40)
		if not _check(jab, "jab connects on the juggled victim"):
			return
		if capped:
			p1._teleports_in_combo = p1.tuning.teleport_max_per_combo
		else:
			p1.ki = 0.0
		var m := p1.current_move()
		_run_until(d, func() -> bool: return p1.state_frame() >= m.cancel_start - 1, 30)
		_back_heavy(d)
		var swept := _run_until(d, func() -> bool: return p1.current_move() != null \
			and p1.current_move().id == p1.def.heavy_low, 10)
		_check(swept and _event_count(&"teleport") == 0,
			"%s air smash leaves back + HEAVY to the sweep cancel" % ("a capped" if capped else "an unaffordable"))


## One air smash per combo: the bounce off a landed one can't be air smashed
## again (juggle, and a jump-in, whose hit opens the combo), until the combo
## ends.
func _test_no_second_smash() -> void:
	for jump_in: bool in [false, true]:
		var label := "jump-in" if jump_in else "juggle"
		var d := _new_match(5.0 if jump_in else 1.4)
		var p1 := d.fighters[0]
		var p2 := d.fighters[1]
		if jump_in:
			_src(d, 1).press(0, B.JUMP)
			_run_until(d, func() -> bool: return p2.global_position.y > 0.6, 30)
		elif not _launch(d):
			_check(false, "launch for the second smash test")
			return
		var hits := _event_count(&"hit", 1)
		_back_heavy(d)
		var landed := _run_until(d, func() -> bool: return _event_count(&"hit", 1) > hits, 40)
		var bounced := _run_until(d, func() -> bool: return _event_count(&"ground_bounce", 1) >= 1, 60)
		d.step()
		if not _check(landed and bounced and p2.is_airborne(), "%s: smash lands, victim bounces up" % label):
			continue
		var ki_before := p1.ki
		_back_heavy(d)
		for i in 5:
			d.step()
		_check(_event_count(&"teleport", 0) == 1 and p1.ki == ki_before,
			"%s: no second air smash on the bounce (%d teleports)" % [label, _event_count(&"teleport", 0)])
	# Once that combo is over, the next one gets its air smash back.
	var d2 := _new_match()
	var a := d2.fighters[0]
	a._air_smashed_in_combo = true
	if not _launch(d2):
		_check(false, "launch for the fresh combo test")
		return
	_back_heavy(d2)
	_check(_run_until(d2, func() -> bool: return a.current_state_name() == &"teleport", 5),
		"a new combo can air smash again")


## A combo already at teleport_max_per_combo can't air smash again.
func _test_combo_cap() -> void:
	var d := _new_match()
	var p1 := d.fighters[0]
	if not _launch(d):
		_check(false, "launch for the cap test")
		return
	p1._teleports_in_combo = p1.tuning.teleport_max_per_combo
	_back_heavy(d)
	for i in 5:
		d.step()
	_check(_event_count(&"teleport") == 0, "air smash counts toward teleport_max_per_combo")


## From a jump: back + HEAVY (the air action) also air smashes.
func _test_from_jump() -> void:
	var d := _new_match(5.0)
	var p1 := d.fighters[0]
	var p2 := d.fighters[1]
	_src(d, 1).press(0, B.JUMP)
	_src(d, 0).press(0, B.JUMP)
	_run_until(d, func() -> bool: return p2.global_position.y > 0.8, 30)
	_back_heavy(d)
	var tp := _run_until(d, func() -> bool: return p1.current_state_name() == &"teleport", 5)
	_check(tp, "back + HEAVY in a jump air smashes")


## Save mid-teleport (victim held in the air), re-simulate: same end state.
func _test_save_load() -> void:
	var d := _new_match()
	var p1 := d.fighters[0]
	if not _launch(d):
		_check(false, "launch for the save/load test")
		return
	_back_heavy(d)
	_run_until(d, func() -> bool: return p1.current_state_name() == &"teleport", 5)
	d.step()
	d.step()
	var snap := d.save_state()
	var prev := [_src(d, 0).snapshot(), _src(d, 1).snapshot()]
	for i in 90:
		d.step()
	var first := var_to_str(d.save_state())
	d.load_state(snap)
	_src(d, 0).restore(prev[0])
	_src(d, 1).restore(prev[1])
	for i in 90:
		d.step()
	_check(first == var_to_str(d.save_state()), "save/load mid air smash re-simulates the same")
