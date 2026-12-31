extends Node
## Air smash hijack (BT3's teleport counter duel): the victim of an air smash
## presses GUARD once the attacker is over them, vanishes onto the attacker's
## back and smashes them instead; the attacker may hijack it back
## (Fighter._try_hijack_air_smash).
##   godot --headless res://tests/air_smash_hijack_test.tscn

const B := InputFrame.Btn
const BACK := Vector2(0, -1)
const FORWARD := Vector2(0, 1)

var _failures := 0
var _events: Array = []  # [slot, kind, data]


func _ready() -> void:
	Tuning.fighter.ki_regen_per_frame = 0.0  # exact ki accounting
	for t: Callable in [_test_hijack, _test_hijack_from_jump, _test_other_slot, _test_hijack_back, _test_window,
			_test_early_press_escapes, _test_mash, _test_guard_before_launch, _test_first_frame, _test_crowd, _test_gilded, _test_not_enough_ki, _test_no_smash_no_hijack, _test_save_load,
			_test_roster, _test_cpu]:
		t.call()
	print("AIR SMASH HIJACK TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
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
	for i in chars.size():
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		p.character_id = chars[i]
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	d.setup(cfg)
	for i in chars.size():
		d.sources[i] = ScriptedInput.new()
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	for i in chars.size():
		var pos := Vector3(maxi(i - 1, 0) * 3.0, 0, distance * 0.5 if i == 0 else -distance * 0.5)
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


## Launch the other fighter with `i`'s upper hook (stick forward + HEAVY).
func _launch(d: MatchDirector, i: int = 0) -> bool:
	_src(d, i).press(0, B.HEAVY).stick(0, 1, FORWARD)
	var p2 := d.fighters[1 - i]
	return _run_until(d, func() -> bool: return p2.current_state_name() == &"knockdown" \
		and p2.global_position.y > 0.4, 60)  # Bulk shrugs off most of the launch


## `i` holds back + HEAVY's smash on the launched other fighter; true once `i`
## is over them, `frame` frames into the smash.
func _smash_on(d: MatchDirector, frame: int = 0, i: int = 0) -> bool:
	if not _launch(d, i):
		return false
	_back_heavy(d, i)
	return _run_until(d, func() -> bool: return _smashing(d.fighters[i]) \
		and d.fighters[i].state_frame() >= frame, 60)


func _smashing(f: Fighter) -> bool:
	return f.current_state_name() == &"attack" and f.current_move().id == f.def.air_smash


func _guard(d: MatchDirector, i: int) -> void:
	_src(d, i).press(_now(d, i), B.GUARD)


func _hijacks(slot: int) -> int:
	return _events.filter(func(e: Array) -> bool:
		return e[0] == slot and e[1] == &"teleport" and e[2].get("hijack", false)).size()


## The victim of the hijack takes the smash: hit by it, driven down, bounces.
func _check_smashed(d: MatchDirector, by: int, label: String) -> void:
	var v := d.fighters[1 - by]
	var hits := _event_count(&"hit", 1 - by)
	var mine := _event_count(&"hit", by)
	var hit := _run_until(d, func() -> bool: return _event_count(&"hit", 1 - by) > hits, 60)
	_check(hit and v.current_state_name() == &"knockdown" and v._vel.y < 0.0, "%s: the smasher gets smashed (%s)"
		% [label, v.current_state_name()])
	_check(d.fighters[by].combo_hits == 1, "%s: it opens a new combo (%d)" % [label, d.fighters[by].combo_hits])
	_check(_run_until(d, func() -> bool: return _event_count(&"ground_bounce", 1 - by) > 0, 90),
		"%s: and ground-bounces" % label)
	_check(_event_count(&"hit", by) == mine, "%s: the hijacker takes no hit" % label)
	_check(_run_until(d, func() -> bool: return d.fighters[by].current_state_name() in [&"idle", &"walk"] \
		and v.current_state_name() in [&"idle", &"walk"], 300), "%s: both recover" % label)


# --- tests --------------------------------------------------------------------

func _test_hijack() -> void:
	var d := _new_match()
	var p1 := d.fighters[0]
	var p2 := d.fighters[1]
	if not _check(_smash_on(d, 3), "setup: p1 is over the launched p2"):
		return
	_check(p1.combo_hits > 0, "setup: p1 is in a combo")
	var ki := p2.ki
	var ki1 := p1.ki
	var y := p2.global_position.y
	_guard(d, 1)
	d.step()
	_check(p2.current_state_name() == &"teleport" and _hijacks(1) == 1, "GUARD under the smash vanishes (%s)"
		% p2.current_state_name())
	_check(is_equal_approx(ki - p2.ki, p2.tuning.air_smash_hijack_cost_bars * p2.tuning.ki_bar_size),
		"it costs %.1f bars (%.1f -> %.1f)" % [p2.tuning.air_smash_hijack_cost_bars, ki, p2.ki])
	_check(p1.current_state_name() == &"hitstun" and p1.combo_hits == 0 and p1.ki == ki1,
		"p1's smash is off, and its combo over (%s)" % p1.current_state_name())
	_check(_run_until(d, func() -> bool: return _smashing(p2), 20), "p2 reappears into its air smash")
	_check(absf(p1.global_position.y - y) < 0.05, "p1 dropped to where p2 was and hangs there (%.2f, %.2f)"
		% [p1.global_position.y, y])
	var rel := p2.global_position - p1.global_position
	_check(rel.y >= p1.tuning.body_height and Vector2(rel.x, rel.z).length() <= p2.tuning.air_smash_back + 0.01,
		"over p1's back (%.2f m up)" % rel.y)
	_check_smashed(d, 1, "hijack")


## A jumper that wasn't hit can hijack too.
func _test_hijack_from_jump() -> void:
	var d := _new_match(5.0)
	var p1 := d.fighters[0]
	var p2 := d.fighters[1]
	_src(d, 1).press(0, B.JUMP)
	_run_until(d, func() -> bool: return p2.global_position.y > 0.6, 30)
	_back_heavy(d)
	_run_until(d, func() -> bool: return _smashing(p1), 30)
	if not _check(p2.current_state_name() == &"jump", "setup: p1 is over the jumping p2"):
		return
	_guard(d, 1)
	d.step()
	_check(_hijacks(1) == 1, "a jumper hijacks the smash")
	_check_smashed(d, 1, "jumper")


## Tick order (slot 0 before slot 1) doesn't matter.
func _test_other_slot() -> void:
	var d := _new_match()
	if not _check(_smash_on(d, 3, 1), "setup: p2 is over the launched p1"):
		return
	_guard(d, 0)
	d.step()
	_check(_hijacks(0) == 1, "slot 0 hijacks slot 1's smash")
	_check_smashed(d, 0, "slot 0")


## The duel: each hijack can be hijacked back, a bar each, until someone
## misses or runs dry.
func _test_hijack_back() -> void:
	var d := _new_match()
	if not _check(_smash_on(d, 3), "setup: p1 is over the launched p2"):
		return
	var top := 0.0
	var first := d.fighters[0].global_position.y
	for n in 4:
		var by := 1 - n % 2
		var ki := d.fighters[by].ki
		_guard(d, by)
		d.step()
		_check(d.fighters[by].current_state_name() == &"teleport" and d.fighters[by].ki < ki,
			"exchange %d: p%d hijacks" % [n + 1, by + 1])
		if not _check(_run_until(d, func() -> bool: return _smashing(d.fighters[by]) \
				and d.fighters[by].state_frame() >= 3, 40), "exchange %d: and is over the other" % (n + 1)):
			return
		top = maxf(top, d.fighters[by].global_position.y)
	_check(top < first + 0.1, "the duel doesn't climb (%.2f m, first smash at %.2f)" % [top, first])
	_check_smashed(d, 0, "duel")


## Any frame of the wind-up works, up to the last before the hit.
func _test_window() -> void:
	var startup := 0
	for at in 32:
		var d := _new_match()
		if not _smash_on(d, at):
			break
		var p1 := d.fighters[0]
		startup = p1.current_move().startup
		if at >= startup - 1:
			break
		_guard(d, 1)
		d.step()
		if not _check(_hijacks(1) == 1, "GUARD on frame %d of %d hijacks" % [at, startup]):
			break
	_check(startup > 0, "the window was swept")


## Before the attacker shows up GUARD is still the vanish escape (2 bars).
func _test_early_press_escapes() -> void:
	var d := _new_match()
	var p1 := d.fighters[0]
	var p2 := d.fighters[1]
	_launch(d)
	_back_heavy(d)
	_run_until(d, func() -> bool: return p1.current_state_name() == &"teleport", 5)
	_guard(d, 1)
	d.step()
	_check(_hijacks(1) == 0 and _event_count(&"vanish", 1) == 1 and p2.in_vanish_battle(),
		"GUARD while the attacker is gone is the vanish escape")


## A press soon after another one is a mash: no hijack (and, short of the
## escape's price, the smash lands).
func _test_mash() -> void:
	var d := _new_match()
	var p1 := d.fighters[0]
	var p2 := d.fighters[1]
	_launch(d)
	p2.ki = p2.tuning.ki_bar_size * 1.5
	_back_heavy(d)
	_run_until(d, func() -> bool: return p1.current_state_name() == &"teleport", 5)
	for i in 6:
		_guard(d, 1)
		d.step()
		d.step()
		d.step()
	_check(_hijacks(1) == 0, "mashing GUARD never hijacks")
	_check(_run_until(d, func() -> bool: return _event_count(&"hit", 1) >= 2, 40), "the smash lands on a masher")


## A guard tried just before being launched doesn't lock the hijack out.
func _test_guard_before_launch() -> void:
	var d := _new_match()
	_guard(d, 1)
	if not _check(_smash_on(d, 5), "setup: p1 is over the launched p2"):
		return
	_check(d.fighters[1].frames_since_guard_press() < d.fighters[1].tuning.guard_vanish_rearm_frames,
		"setup: GUARD was pressed %d frames ago" % d.fighters[1].frames_since_guard_press())
	_guard(d, 1)
	d.step()
	_check(_hijacks(1) == 1, "and the hijack still works")


## The press counts from the frame after they reappear, for either slot: on
## the reappearing tick itself GUARD is still the escape.
func _test_first_frame() -> void:
	for by in 2:
		for late: bool in [false, true]:
			var d := _new_match()
			var a := d.fighters[by]
			_launch(d, by)
			_back_heavy(d, by)
			_run_until(d, func() -> bool: return a.current_state_name() == &"teleport" \
				and a.state_frame() == a.tuning.teleport_frames - 1, 20)
			if late:
				d.step()
			_guard(d, 1 - by)
			d.step()
			d.step()
			_check(_hijacks(1 - by) == int(late) and _event_count(&"vanish", 1 - by) == int(not late),
				"slot %d, GUARD %s: %s" % [1 - by, "right after they reappear" if late else "as they reappear",
				"hijack" if late else "escape"])


## Two smashers at once: the one overhead is hijacked, whatever the order.
## And a jumper's old attacker keeps the combo it has on someone else.
func _test_crowd() -> void:
	for first in 2:
		var d := _new_match(5.0, [&"brawler", &"brawler", &"brawler"])
		var v := d.fighters[2]
		v.team = 1
		var over := d.fighters[first]
		var gone := d.fighters[1 - first]
		for f: Fighter in [over, gone]:
			f.team = 0
		v._enter(Fighter.State.JUMP)
		v.global_position.y = 1.0
		v._last_attacker_slot = gone.slot
		gone._set_combo(3)
		for f: Fighter in [over, gone]:
			f._tp_anchor_slot = v.slot
			f._enter_teleport(Fighter.TeleportKind.AIR_SMASH)
		over._start_move_id(over.def.air_smash)
		d.step()
		_guard(d, 2)
		d.step()
		var e := _events.filter(func(x: Array) -> bool: return x[1] == &"teleport" and x[2].get("hijack", false))
		_check(e.size() == 1 and e[0][2]["target_slot"] == over.slot, "of two smashers, slot %d overhead is hijacked" % first)
		_check(gone.combo_hits == 3, "a jumper's hijack leaves another enemy's combo alone")


## The gilded boss never reels: his smash is off, ours lands on him as he drops.
func _test_gilded() -> void:
	var d := _new_match(5.0, [&"dragon_emperor_gold", &"brawler"])
	var boss := d.fighters[0]
	var p2 := d.fighters[1]
	if not _check(boss.is_gilded(), "setup: the boss is gilded"):
		return
	_src(d, 1).press(0, B.JUMP)
	_run_until(d, func() -> bool: return p2.global_position.y > 0.6, 30)
	_back_heavy(d)
	_run_until(d, func() -> bool: return _smashing(boss) and boss.state_frame() >= 3, 40)
	_guard(d, 1)
	d.step()
	_check(_hijacks(1) == 1, "the gilded boss's smash is hijacked")
	var reeled := false
	for i in 60:
		reeled = reeled or boss.current_state_name() in [&"hitstun", &"knockdown"]
		d.step()
	_check(not reeled and _event_count(&"hit", 0) == 1 and _event_count(&"hit", 1) == 0,
		"he is hit but never reels")


func _test_not_enough_ki() -> void:
	var d := _new_match()
	var p2 := d.fighters[1]
	if not _check(_smash_on(d, 3), "setup: p1 is over the launched p2"):
		return
	p2.ki = p2.tuning.ki_bar_size * p2.tuning.air_smash_hijack_cost_bars - 1.0
	_guard(d, 1)
	d.step()
	_check(_hijacks(1) == 0 and _event_count(&"not_enough_ki", 1) == 1, "short of ki: a nag, no hijack")
	_check(_run_until(d, func() -> bool: return _event_count(&"hit", 1) >= 2, 40), "and the smash lands")


## GUARD in a plain juggle or jump does what it always did.
func _test_no_smash_no_hijack() -> void:
	var d := _new_match(5.0)
	var p2 := d.fighters[1]
	_src(d, 1).press(0, B.JUMP)
	_run_until(d, func() -> bool: return p2.global_position.y > 0.6, 30)
	_guard(d, 1)
	for i in 5:
		d.step()
	_check(_event_count(&"teleport") == 0 and p2.current_state_name() == &"jump", "no smash, nothing to hijack")


## Save right before the press and mid-hijack: the replay ends the same.
func _test_save_load() -> void:
	for mid: bool in [false, true]:
		var d := _new_match()
		if not _check(_smash_on(d, 3), "setup: p1 is over the launched p2"):
			return
		_guard(d, 1)
		if mid:
			for i in 4:
				d.step()
		var snap := d.save_state()
		var prev := [_src(d, 0).snapshot(), _src(d, 1).snapshot()]
		for i in 90:
			d.step()
		var first := var_to_str(d.save_state())
		_check(_hijacks(1) == 1, "setup: hijacked")
		d.load_state(snap)
		_src(d, 0).restore(prev[0])
		_src(d, 1).restore(prev[1])
		for i in 90:
			d.step()
		_check(first == var_to_str(d.save_state()), "save/load %s a hijack re-simulates the same"
			% ("mid" if mid else "before"))


## Every pairing: the hijacker's smash connects (body heights and reach differ).
func _test_roster() -> void:
	for a in CharacterRegistry.ids():
		for b in CharacterRegistry.ids():
			var d := _new_match(1.4, [a, b] as Array[StringName])
			var ok := _smash_on(d, 3)
			_guard(d, 1)
			ok = ok and _run_until(d, func() -> bool: return _event_count(&"hit", 0) >= 1, 60)
			_check(ok and _hijacks(1) == 1, "%s hijacks %s's air smash" % [b, a])


## The CPU hijacks at the top level when it rolls it, never with the chance off
## (its vanish escape, always on here, doesn't turn into one either).
func _test_cpu() -> void:
	for k in 9:
		var on := k == 0
		var d := _new_match()
		var cpu := CpuInput.new(Tuning.cpu.level_count() - 1)
		d.sources[1] = cpu
		cpu.attach(d, 1)
		d.step()
		var c := cpu.brain.cfg.duplicate() as CpuTuning
		c.air_smash_hijack_chance = Vector2.ONE if on else Vector2(-1, -1)
		c.vanish_escape_chance = Vector2.ONE
		if not on:
			c.reaction_frames = Vector2.ONE * (k + 4)  # around the teleport's 8 frames
			c.reaction_jitter_frames = Vector2.ZERO
		c.air_tech_chance = Vector2(-1, -1)
		cpu.brain.cfg = c
		var p2 := d.fighters[1]
		cpu.brain._clear_plan()
		p2._since_guard_press = Fighter.NEVER
		p2._enter(Fighter.State.KNOCKDOWN)
		p2._land_frame = -1
		p2._vel = Vector3(0, 8, 0)
		p2.global_position.y = 0.01
		for i in 8:
			d.step()
		_back_heavy(d)
		_run_until(d, func() -> bool: return _hijacks(1) > 0 or _event_count(&"hit", 1) > 0, 60)
		_check(_hijacks(1) == (1 if on else 0), "top CPU %s" % ("hijacks" if on else "with the chance off doesn't"))
