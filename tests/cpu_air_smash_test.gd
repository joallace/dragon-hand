extends Node
## The CPU and the air smash (stick back + HEAVY at an airborne target:
## teleport onto its back, slam it into a ground bounce; Fighter._try_air_smash).
## The CPU goes for one on purpose (a target seen in the air, its own
## launcher, the end of a juggle string), and a low heavy it planned for
## something else (sweep, low kick, low finisher) never turns into one.
##   godot --headless res://tests/cpu_air_smash_test.tscn

const B := InputFrame.Btn
const S := Fighter.State
## Only what a test asks for: no neutral game, punishes, defense, follow-ups
## or air smash decisions of its own.
const PASSIVE := {
	"aggression": Vector2.ZERO, "punish_chance": Vector2.ZERO, "charge_chance": Vector2.ZERO,
	"blast_chance": Vector2.ZERO, "special_chance": Vector2.ZERO, "think_interval": Vector2(100000, 100000),
	"defend_chance": Vector2.ZERO, "projectile_defend_chance": Vector2.ZERO, "combo_drop_chance": Vector2(1, 1),
	"air_smash_chance": Vector2(-1, -1), "air_smash_chase_share": 0.0,
}

var _failures := 0
var _events: Array = []  # [slot, kind, data]


func _ready() -> void:
	var tests: Array[Callable] = [
		_test_no_blind_smash, _test_no_blind_smash_in_combo, _test_juggle_smash, _test_anti_air,
		_test_launcher_into_smash, _test_juggle_string_ender, _test_chase_keeps_its_string,
		_test_once_per_air_time, _test_not_in_charge_lag, _test_not_off_a_projectile,
		_test_levels, _test_saved_state,
	]
	for t in tests:
		t.call()
	print("CPU AIR SMASH TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


# --- harness ------------------------------------------------------------------

func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


## Versus match in the FIGHT phase, both with full ki. `levels[i]` < 0 =
## scripted (ScriptedInput) slot.
func _new_match(levels: Array, seed_value: int, distance: float) -> MatchDirector:
	for c in get_children():
		c.queue_free()
	_events.clear()
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.VERSUS_CPU)
	cfg.round_time_seconds = 0
	cfg.rng_seed = seed_value
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		p.cpu_level = maxi(levels[i], 0)
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	d.setup(cfg)
	for i in 2:
		if levels[i] < 0:
			d.sources[i] = ScriptedInput.new()
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	for i in 2:
		var pos := Vector3(0, 0, distance * 0.5 if i == 0 else -distance * 0.5)
		d.fighters[i].reset_for_round(Transform3D(Basis.looking_at(-pos.normalized()), pos))
		d.fighters[i].ki = d.fighters[i].ki_max()
		d.fighters[i].event.connect(func(kind: StringName, data: Dictionary) -> void:
			_events.append([i, kind, data]))
		if d.sources[i] is ScriptedInput:
			(d.sources[i] as ScriptedInput).start_tick = d.tick + 1
	return d


func _top() -> int:
	return Tuning.cpu.level_count() - 1


func _brain(d: MatchDirector, slot: int = 1) -> CpuBrain:
	return (d.sources[slot] as CpuInput).brain


## Override CpuTuning values for this brain only.
func _tune(brain: CpuBrain, props: Dictionary) -> void:
	var c := brain.cfg.duplicate() as CpuTuning
	for k: String in props:
		c.set(k, props[k])
	brain.cfg = c


func _run(d: MatchDirector, n: int) -> void:
	for i in n:
		d.step()


func _run_until(d: MatchDirector, cond: Callable, max_ticks: int) -> bool:
	for i in max_ticks:
		if cond.call():
			return true
		d.step()
	return cond.call()


func _count(kind: StringName, slot: int = -1) -> int:
	var n := 0
	for e in _events:
		if e[1] == kind and (slot < 0 or e[0] == slot):
			n += 1
	return n


## Hits (not blocked) taken by `slot`.
func _hits_taken(slot: int) -> int:
	var n := 0
	for e in _events:
		if e[1] == &"hit" and e[0] == slot and not e[2]["blocked"]:
			n += 1
	return n


## Knock `f` into the air: an airborne knockdown, as after a launcher.
func _launch(f: Fighter, vy: float) -> void:
	f._enter(S.KNOCKDOWN)
	f._land_frame = -1
	f._vel = Vector3(0, vy, 0)
	f.global_position.y = 0.01


func _smashing(f: Fighter) -> bool:
	return f.current_move() != null and f.current_move().id == f.def.air_smash


## Steps until `stop` (or `ticks` run out); returns the ids of the moves `f`
## started, in order (after the move of serial `since`, if given).
func _record_moves(d: MatchDirector, f: Fighter, ticks: int, stop: Callable, since: int = -1) -> Array[StringName]:
	var out: Array[StringName] = []
	var serial := since
	for i in ticks:
		d.step()
		if f.current_move() != null and f.current_move_serial() != serial:
			serial = f.current_move_serial()
			out.append(f.current_move().id)
		if stop.call():
			break
	return out


# --- tests --------------------------------------------------------------------

## The bug: a low heavy the CPU planned for something else (a sweep, a low
## kick) came out as an air smash once the target was in the air, spending a
## bar it never meant to. It goes out as the mid heavy instead.
func _test_no_blind_smash() -> void:
	var d := _new_match([-1, _top()], 21, 1.6)
	var brain := _brain(d)
	_tune(brain, PASSIVE)
	var cpu := d.fighters[1]
	_run(d, 5)
	_launch(d.fighters[0], 5.0)
	_run(d, 2)
	if not _check(cpu._air_smash_affordable(), "setup: back + HEAVY would air smash now"):
		return
	brain._tap(B.HEAVY, brain._clock + 1, -1.0)
	_run(d, 3)
	_check(_count(&"teleport", 1) == 0 and is_equal_approx(cpu.ki, cpu.ki_max()),
		"a low heavy planned for something else is no air smash (%d teleports, ki %.0f / %.0f)"
		% [_count(&"teleport", 1), cpu.ki, cpu.ki_max()])
	var m := cpu.current_move()
	_check(m != null and m.id == cpu.def.heavy,
		"it goes out as the mid heavy (%s)" % (m.id if m != null else cpu.current_state_name()))


## The brain presses `btn` (stick_y) next tick; steps until the hit lands on
## slot 0 and the CPU's hitstop is over. True if it landed.
func _land(d: MatchDirector, btn: int, stick_y: float) -> bool:
	var brain := _brain(d)
	var cpu := d.fighters[1]
	var hits := _hits_taken(0)
	brain._tap(btn, brain._clock + 1, stick_y)
	if not _run_until(d, func() -> bool: return _hits_taken(0) > hits, 40):
		return false
	_run_until(d, func() -> bool: return cpu.hitstop_left() == 0, 30)
	return true


## Same inside a combo: upper hook, then a jab juggling them; a low finisher
## the CPU had planned is no air smash either (the mid finisher instead).
func _test_no_blind_smash_in_combo() -> void:
	var d := _new_match([-1, _top()], 22, 1.4)
	_tune(_brain(d), PASSIVE)
	var cpu := d.fighters[1]
	var v := d.fighters[0]
	_run(d, 5)
	var launched := _land(d, B.HEAVY, 1.0) and v.is_airborne()
	var juggled := launched and _land(d, B.LIGHT, 0.0) and v.is_airborne()
	if not _check(juggled and cpu._air_smash_affordable(),
			"setup: upper hook, a jab juggles them, back + HEAVY would air smash now"):
		return
	_brain(d)._tap(B.HEAVY, _brain(d)._clock + 1, -1.0)
	var moves := _record_moves(d, cpu, 25, func() -> bool: return _count(&"teleport", 1) > 0)
	_check(_count(&"teleport", 1) == 0 and is_equal_approx(cpu.ki, cpu.ki_max()),
		"a low finisher planned mid-juggle is no air smash (%d teleports, ki %.0f / %.0f)"
		% [_count(&"teleport", 1), cpu.ki, cpu.ki_max()])
	var fin := cpu.def.move(moves.back()) if not moves.is_empty() else null
	_check(fin != null and fin.button == B.HEAVY and fin.height == MoveData.Height.MID and fin.id != cpu.def.air_smash,
		"it cancels into a mid finisher instead (%s)" % [moves])


## A target seen in the air within reach (launched 5 m away): the CPU
## teleports onto it and slams it into a ground bounce, once (no second smash
## on the bounce, nor a back + HEAVY that would only nag "not enough ki").
func _test_juggle_smash() -> void:
	var d := _new_match([-1, _top()], 23, 5.0)
	var brain := _brain(d)
	var on := PASSIVE.duplicate()
	on["air_smash_chance"] = Vector2(1, 1)
	_tune(brain, on)
	var cpu := d.fighters[1]
	var v := d.fighters[0]
	_run(d, 5)
	_launch(v, 8.0)
	var ki0 := cpu.ki
	var smashed := _run_until(d, func() -> bool: return _smashing(cpu), 40)
	_check(smashed and _count(&"teleport", 1) == 1, "the CPU air smashes a target launched 5 m away")
	var bar := cpu.tuning.air_smash_cost_bars * cpu.tuning.ki_bar_size
	_check(ki0 - cpu.ki >= bar - 0.01, "it pays for it (ki %.0f -> %.0f)" % [ki0, cpu.ki])
	var bounce := _run_until(d, func() -> bool: return _count(&"ground_bounce", 0) >= 1, 90)
	_check(bounce and _hits_taken(0) >= 1, "the smash lands: hit, then a ground bounce")
	_run(d, 90)
	_check(_count(&"teleport", 1) == 1 and _count(&"not_enough_ki", 1) == 0 and _hits_taken(0) == 1,
		"no second try on the bounce (%d teleports)" % _count(&"teleport", 1))


## A jump in place 4 m away is caught out of the air.
func _test_anti_air() -> void:
	var d := _new_match([-1, _top()], 24, 4.0)
	var brain := _brain(d)
	var on := PASSIVE.duplicate()
	on["air_smash_chance"] = Vector2(1, 1)
	_tune(brain, on)
	var cpu := d.fighters[1]
	(d.sources[0] as ScriptedInput).press(5, B.JUMP)
	var smashed := _run_until(d, func() -> bool: return _smashing(cpu), 60)
	_check(smashed, "the CPU air smashes a jumping target")
	var hit := _run_until(d, func() -> bool: return _hits_taken(0) >= 1, 40)
	_check(hit, "and the hammer lands on the jumper")


## A string against a target that doesn't defend, from the top CPU tuned to
## always end it with the launcher (a teleport chase planned).
func _launcher_match(seed_value: int, extra: Dictionary) -> MatchDirector:
	var d := _new_match([-1, _top()], seed_value, 1.4)
	var props := {
		"aggression": Vector2(1, 1), "mixup_chance": Vector2.ZERO, "special_chance": Vector2.ZERO,
		"throw_chance": Vector2.ZERO, "combo_drop_chance": Vector2.ZERO, "teleport_chase_chance": Vector2(1, 1),
		"link_error_frames": Vector2.ZERO,
	}
	props.merge(extra, true)
	_tune(_brain(d), props)
	return d


## Its own launcher can end in the air smash straight off the hit instead of
## the teleport chase (air_smash_chase_share).
func _test_launcher_into_smash() -> void:
	var d := _launcher_match(25, {"air_smash_chase_share": 1.0, "air_smash_chance": Vector2(-1, -1)})
	var cpu := d.fighters[1]
	var moves := _record_moves(d, cpu, 600, func() -> bool: return _count(&"ground_bounce", 0) >= 1)
	var i := moves.find(cpu.def.air_smash)
	_check(i > 0 and moves[i - 1] == cpu.def.heavy_high and _count(&"ground_bounce", 0) >= 1,
		"launcher -> air smash -> ground bounce (%s)" % [moves])


## A juggle string (jabs out of a launcher, the target in the air): the
## hits before the last planned one keep juggling, the last one ends in the
## air smash (air_smash_chance). The launcher's own roll is kept off here.
func _test_juggle_string_ender() -> void:
	var d := _new_match([-1, _top()], 26, 1.4)
	var brain := _brain(d)
	var props := PASSIVE.duplicate()
	props["combo_drop_chance"] = Vector2.ZERO
	props["link_error_frames"] = Vector2.ZERO
	_tune(brain, props)
	var cpu := d.fighters[1]
	_run(d, 5)
	brain._string_left = 2  # two jabs, then the finisher slot
	brain._tap(B.HEAVY, brain._clock + 1, 1.0)
	var moves := _record_moves(d, cpu, 60, func() -> bool: return _count(&"hit", 0) >= 1 \
		and cpu.current_move() != null and cpu.current_move().button == B.LIGHT)
	brain.cfg.air_smash_chance = Vector2(1, 1)
	moves.append_array(_record_moves(d, cpu, 120, func() -> bool: return _smashing(cpu) and _count(&"ground_bounce", 0) >= 1,
		cpu.current_move_serial()))
	var lights := moves.slice(1, moves.find(cpu.def.air_smash))
	_check(moves.size() >= 3 and moves[0] == cpu.def.heavy_high and moves.back() == cpu.def.air_smash
		and lights.size() == 2 and lights.all(func(id: StringName) -> bool: return cpu.def.move(id).button == B.LIGHT)
		and _count(&"ground_bounce", 0) >= 1,
		"launcher -> juggle jab, jab -> air smash -> ground bounce (%s)" % [moves])


## A teleport chase off a launcher (air_smash_chase_share lost) strings the
## target on reappearing: the neutral opening doesn't take the air smash over
## it, though the target is still up there and its state just changed.
func _test_chase_keeps_its_string() -> void:
	var d := _launcher_match(27, {"air_smash_chase_share": 0.0, "air_smash_chance": Vector2(1, 1)})
	var cpu := d.fighters[1]
	var v := d.fighters[0]
	var back := [false, false]  # reappeared, target airborne then
	cpu.event.connect(func(kind: StringName, _data: Dictionary) -> void:
		if kind == &"reappear" and not back[0]:
			back[0] = true
			back[1] = v.is_airborne())
	var moves := _record_moves(d, cpu, 600, func() -> bool: return back[0] and cpu.current_move() != null \
		and cpu.current_move().id != cpu.def.heavy_high)
	var launch := moves.find(cpu.def.heavy_high)
	var after: StringName = moves[launch + 1] if launch >= 0 and launch + 1 < moves.size() else &""
	_check(back[0] and back[1] and after != &"" and cpu.def.move(after).button == B.LIGHT,
		"launcher -> teleport chase -> the juggle string, no air smash on reappearing (%s; up on reappearing: %s)"
		% [moves.slice(maxi(launch, 0)), back[1]])


## The neutral opening decides once per time the target is up there: a "no"
## stands while it stays up (its state changing up there included), and a
## new jump is a new decision.
func _test_once_per_air_time() -> void:
	var d := _new_match([-1, _top()], 28, 5.0)
	var brain := _brain(d)
	_tune(brain, PASSIVE)
	var cpu := d.fighters[1]
	var v := d.fighters[0]
	_run(d, 5)
	_launch(v, 9.0)
	_run(d, 20)  # seen up there, decided "no"
	brain.cfg.air_smash_chance = Vector2(1, 1)
	v._hold_for_teleport(30)  # a new state, still airborne
	var smashed := _run_until(d, func() -> bool: return _smashing(cpu), 25)
	_check(not smashed and _count(&"teleport", 1) == 0, "no second decision while the target stays up")
	_run_until(d, func() -> bool: return not v.is_airborne(), 120)
	_launch(v, 9.0)
	smashed = _run_until(d, func() -> bool: return _smashing(cpu), 40)
	_check(smashed, "up again after landing: a new decision (smashed)")


## Guarding through the charge release lag (it eats HEAVY there): no air smash
## try, and the guard stays up.
func _test_not_in_charge_lag() -> void:
	var d := _new_match([-1, _top()], 29, 5.0)
	var brain := _brain(d)
	var on := PASSIVE.duplicate()
	on["air_smash_chance"] = Vector2(1, 1)
	_tune(brain, on)
	var cpu := d.fighters[1]
	_run(d, 5)  # (its first neutral decision lets go of GUARD)
	brain._hold(B.GUARD, brain._clock + 1, 200)
	_run_until(d, func() -> bool: return cpu.current_state_name() == &"guard", 10)
	var lag := 40
	cpu._charge_lag = lag
	_launch(d.fighters[0], 9.0)
	var guarded := 0
	for i in lag - 2:
		d.step()
		guarded += 1 if cpu.current_state_name() == &"guard" else 0
	_check(guarded == lag - 2 and _count(&"teleport", 1) == 0,
		"in the charge lag: guard held, no air smash (%d/%d frames guarding)" % [guarded, lag - 2])
	var smashed := _run_until(d, func() -> bool: return _smashing(cpu), 30)
	_check(smashed, "lag over, target still up: the air smash")


## A projectile's hit doesn't open the in-attack air smash (the fighter only
## takes it after a melee hit): the combo roll skips it.
func _test_not_off_a_projectile() -> void:
	var d := _new_match([-1, _top()], 30, 5.0)
	var brain := _brain(d)
	var on := PASSIVE.duplicate()
	on["air_smash_chance"] = Vector2(1, 1)
	_tune(brain, on)
	var cpu := d.fighters[1]
	_run(d, 5)
	_launch(d.fighters[0], 9.0)
	d.step()
	var blast := cpu.def.move(cpu.def.ki_blast)
	_check(blast != null and blast.spawn_kind != &"" and cpu.can_air_smash() and not brain._juggle_smash(blast),
		"no combo air smash off a ki blast's hit")


## With the tuned chances: the weakest CPU never goes for it, the top one
## does more often than not.
func _test_levels() -> void:
	var trials := 8
	var smashes := [0, 0]
	for lvl_i in 2:
		var lvl := 0 if lvl_i == 0 else _top()
		for k in trials:
			var d := _new_match([-1, lvl], 40 + k, 5.0)
			var cpu := d.fighters[1]
			_run(d, 5)
			_launch(d.fighters[0], 8.0)
			if _run_until(d, func() -> bool: return _smashing(cpu), 60):
				smashes[lvl_i] += 1
	_check(smashes[0] == 0, "the weakest CPU never air smashes (%d/%d)" % [smashes[0], trials])
	_check(smashes[1] >= 2, "the top CPU air smashes a launched target (%d/%d)" % [smashes[1], trials])


## Every decision variable of the brain round-trips through save_state.
func _test_saved_state() -> void:
	var brain := CpuBrain.new(0)
	var missing: Array[String] = []
	for p in brain.get_property_list():
		var n := String(p["name"])
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and n.begins_with("_") and StringName(n) not in CpuBrain.SAVED:
			missing.append(n)
	_check(missing.is_empty(), "every CpuBrain decision variable is in SAVED (missing: %s)" % [missing])
