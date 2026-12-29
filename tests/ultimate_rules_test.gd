extends Node
## Rules every ultimate shares: nothing but a dodge stops it (no guard pose, no
## counter stance, no Aegis shield), and its user tanks weak ki blasts while
## throwing it; strikes and charged blasts still knock them out of it.
## Run as a scene:
##   godot --headless res://tests/ultimate_rules_test.tscn

const B := InputFrame.Btn

var _failures := 0
var _events: Array = []


func _ready() -> void:
	var tests: Array[Callable] = [
		_test_data, _test_beam_through_guard, _test_strikes_through_guard, _test_through_counter,
		_test_through_shield, _test_dodge_beats_it, _test_tanks_weak_blasts, _test_strong_hits_interrupt,
		_test_only_ultimates_tank, _test_plates_first, _test_hold_keeps_its_grip, _test_cpu_dodges,
	]
	for t in tests:
		t.call()
	print("ULTIMATE RULES TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


# --- harness ------------------------------------------------------------------

func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _match(ids: Array[StringName], dist: float) -> MatchDirector:
	for c in get_children():
		remove_child(c)
		c.free()
	_events.clear()
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.LOCAL_VERSUS)
	cfg.round_time_seconds = 0
	cfg.rng_seed = 42
	for i in ids.size():
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.character_id = ids[i]
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	d.source_factory = func(_p: PlayerSlotConfig) -> InputSource: return ScriptedInput.new()
	add_child(d)
	d.setup(cfg)
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	d.fighters[0].global_position = Vector3(0, 0, dist * 0.5)
	d.fighters[1].global_position = Vector3(0, 0, -dist * 0.5)
	if ids.size() > 2:
		d.fighters[2].global_position = Vector3(5, 0, dist * 0.5)
	for f in d.fighters:
		f.event.connect(func(kind: StringName, data: Dictionary) -> void: _events.append([kind, data]))
		f.ki = f.ki_max()
	_run(d, 15)
	return d


func _run(d: MatchDirector, n: int) -> void:
	for i in n:
		d.step()


func _count(kind: StringName) -> int:
	return _events.filter(func(e: Array) -> bool: return e[0] == kind).size()


func _hits(slot: int, blocked: bool) -> int:
	return _events.filter(func(e: Array) -> bool:
		return e[0] == &"hit" and e[1]["slot"] == slot and e[1]["blocked"] == blocked).size()


func _guard(d: MatchDirector, slot: int, frames: int, stick_y: float = 0.0) -> void:
	var s := d.sources[slot] as ScriptedInput
	s.press_at_tick(d.tick + 1, B.GUARD, frames)
	s.stick_at_tick(d.tick + 1, d.tick + frames, Vector2(0, stick_y))
	_run(d, 10)
	if d.fighters[slot].state != Fighter.State.GUARD:
		_check(false, "slot %d has its guard up" % slot)


## `shot` from `by`, let go 1.5 m from `at`, level with its chest.
func _blast(d: MatchDirector, by: Fighter, at: Fighter, shot: MoveData) -> KiBlast:
	var blast := KiBlast.new()
	d.spawn_entity(blast)
	var to := at.global_position + Vector3.UP
	var dir := by.global_position - at.global_position
	dir.y = 0.0
	blast.launch(by, shot, to + dir.normalized() * 1.5, to)
	return blast


func _shot(id: StringName) -> MoveData:
	return CharacterRegistry.load_def(&"brawler").move(id).spawn_move


# --- tests ----------------------------------------------------------------------

func _test_data() -> void:
	var ids: Array[StringName] = []
	ids.append_array(CharacterRegistry.ids())
	ids.append_array(CharacterRegistry.GENERAL_IDS)
	for id in ids:
		var def := CharacterRegistry.load_def(id)
		var chain: Array[StringName] = []
		var todo: Array[StringName] = [def.ultimate]
		var bad: Array[String] = []
		while not todo.is_empty():
			var m := def.move(todo.pop_back())
			if m == null or m.id in chain:
				continue
			chain.append(m.id)
			if not m.is_ultimate:
				bad.append("%s isn't is_ultimate" % m.id)
			if m.active > 0 and not m.is_unblockable:
				bad.append("%s can be blocked" % m.id)
			var shot := m.spawn_move
			if shot != null and not shot.is_unblockable:
				bad.append("%s can be blocked" % shot.id)
			if shot != null and shot.burst_ring_scale > 0.0 and not shot.spawn_move.is_unblockable:
				bad.append("%s can be blocked" % shot.spawn_move.id)
			todo.append_array([m.auto_next_on_hit, m.chain_next, m.stance_move])
		_check(bad.is_empty() and not chain.is_empty(), "%s: every part of its ultimate %s %s" % [id, chain, bad])
		for role: StringName in [def.super1, def.super2, def.heavy, def.ki_blast]:
			var m := def.move(role)
			if m != null and (m.is_ultimate or (m.spawn_move != null and m.spawn_move.is_unblockable)):
				_check(false, "%s: %s isn't an ultimate" % [id, role])


func _test_beam_through_guard() -> void:
	for y: float in [0.0, 1.0, -1.0]:
		var d := _match([&"brawler", &"brawler"], 6.0)
		_guard(d, 1, 200, y)
		d.fighters[0]._start_move_id(d.fighters[0].def.ultimate)
		_run(d, 100)
		_check(_hits(1, false) > 0 and _hits(1, true) == 0,
			"guard (stick %.0f) doesn't hold the big beam (%d clean, %d blocked)" % [y, _hits(1, false), _hits(1, true)])


func _test_strikes_through_guard() -> void:
	for c: Array in [[&"bulk", 1.8], [&"dragon_clawer", 2.0], [&"titan", 6.0], [&"dragon_zoner", 5.0],
			[&"dragon_bulwark", 5.0]]:
		var d := _match([c[0], &"brawler"], c[1])
		_guard(d, 1, 200)
		d.fighters[0]._start_move_id(d.fighters[0].def.ultimate)
		_run(d, 120)
		_check(_hits(1, false) > 0 and _hits(1, true) == 0,
			"%s's ultimate goes through a guard (%d clean, %d blocked)" % [c[0], _hits(1, false), _hits(1, true)])


## The stance taken at every frame around the first hit: its short window meets
## the hit at some of them.
func _test_through_counter() -> void:
	for ult in [true, false]:
		var caught := 0
		var landed := 0
		for lead in range(0, 6):
			var d := _match([&"bulk", &"brawler"], 1.3)
			var p := d.fighters[0]
			var id: StringName = p.def.ultimate if ult else &"bulk_jab1"
			p._start_move_id(id)
			_run(d, p.def.move(id).startup - lead)
			if _hits(1, false) > 0:
				continue  # already hit
			d.fighters[1]._enter(Fighter.State.COUNTER)
			_run(d, 7)
			caught += _count(&"counter_guard")
			landed += mini(_hits(1, false), 1)
		if ult:
			_check(caught == 0 and landed >= 4, "a counter stance never catches an ultimate (%d landed)" % landed)
		else:
			_check(caught > 0, "(it does catch a jab: %d of 6)" % caught)


func _test_through_shield() -> void:
	var d := _match([&"titan", &"dragon_warden"], 6.0)
	_guard(d, 1, 200)
	d.fighters[0]._start_move_id(d.fighters[0].def.ultimate)
	_run(d, 120)
	_check(_count(&"ki_reflect") == 0 and _hits(1, false) > 0 and _hits(1, true) == 0,
		"the Warden's shield neither holds nor reflects Eclipse")


func _test_dodge_beats_it() -> void:
	var d := _match([&"dragon_clawer", &"brawler"], 2.0)
	var c := d.fighters[0]
	c._start_move_id(c.def.ultimate)
	_run(d, 13)
	var s := d.sources[1] as ScriptedInput
	s.flick(d.tick + 1 - s.start_tick, InputFrame.Dodge.BACK)
	_run(d, 25)
	_check(_hits(1, false) == 0 and _hits(1, true) == 0, "a backflip still gets out of Flay")


func _test_tanks_weak_blasts() -> void:
	var d := _match([&"brawler", &"brawler"], 9.0)
	var p := d.fighters[0]
	var shot := _shot(&"brawler_ki_blast")
	var hp := p.health
	p._start_move_id(p.def.ultimate)
	var serial := p.current_move_serial()
	for i in 3:
		_blast(d, d.fighters[1], p, shot)
		_run(d, 8)
	var want := shot.damage * p.tuning.armor_damage_ratio * 3.0
	_check(_hits(0, true) == 3 and _hits(0, false) == 0 and p.current_move_serial() == serial,
		"three weak blasts don't stop the ultimate (%d tanked)" % _hits(0, true))
	_check(is_equal_approx(hp - p.health, want), "they still cost reduced damage (%.2f, want %.2f)" % [hp - p.health, want])
	_run(d, 90)
	_check(_hits(1, false) > 0, "and the beam reaches its target")
	d = _match([&"brawler", &"brawler"], 9.0)  # before the beam is out: it swallows blasts
	p = d.fighters[0]
	p._start_move_id(p.def.ultimate)
	p.health = 1.0
	_blast(d, d.fighters[1], p, shot)
	_run(d, 10)
	_check(_hits(0, true) == 1 and p.health > 0.0, "a tanked blast can't KO")


func _test_strong_hits_interrupt() -> void:
	var d := _match([&"brawler", &"brawler"], 9.0)
	var p := d.fighters[0]
	p._start_move_id(p.def.ultimate)
	_blast(d, d.fighters[1], p, _shot(&"brawler_ki_blast_charged"))
	_run(d, 12)
	_check(_hits(0, false) == 1 and p.current_state_name() != &"attack", "a charged blast knocks them out of it")
	d = _match([&"brawler", &"brawler"], 1.4)
	p = d.fighters[0]
	p._start_move_id(p.def.ultimate)
	d.fighters[1]._start_move_id(&"brawler_jab1")
	_run(d, 14)
	_check(_hits(0, false) == 1 and p.current_state_name() != &"attack", "so does a plain jab")


func _test_only_ultimates_tank() -> void:
	var d := _match([&"brawler", &"brawler"], 9.0)
	var p := d.fighters[0]
	p._start_move_id(p.def.super2)
	_blast(d, d.fighters[1], p, _shot(&"brawler_ki_blast"))
	_run(d, 10)
	_check(_hits(0, false) == 1 and p.current_state_name() != &"attack", "a weak blast still stops a mere super")


## The blast that breaks a plate would land in full: not mid-ultimate.
func _test_plates_first() -> void:
	var d := _match([&"dragon_bulwark", &"brawler"], 9.0)
	var b := d.fighters[0]
	var shot := _shot(&"brawler_ki_blast")
	var piece := Fighter.plate_piece_for(shot.height)
	b._plates[piece] = Tuning.boss.plate_wear_ki
	b._start_move_id(b.def.ultimate)
	_blast(d, d.fighters[1], b, shot)
	_run(d, 10)
	_check(b.plate_points(piece) == 0 and _count(&"plate_broken") == 1, "the blast wears the plate off")
	_check(_hits(0, false) == 0 and b.current_move() != null and b.current_move().is_ultimate,
		"but doesn't stop Fortress fall")


## Title match: a third fighter's weak blast doesn't free the victim, a charged
## one does.
func _test_hold_keeps_its_grip() -> void:
	for strong in [false, true]:
		var d := _match([&"dragon_grappler", &"brawler", &"brawler"], 2.0)
		var g := d.fighters[0]
		g.target = d.fighters[1]
		g._start_move_id(g.def.ultimate)
		for i in 90:
			if g.current_state_name() == &"throw":
				break
			d.step()
		if not _check(g.current_state_name() == &"throw", "Title match catches"):
			continue
		_run(d, 5)
		_blast(d, d.fighters[2], g, _shot(&"brawler_ki_blast_charged" if strong else &"brawler_ki_blast"))
		_run(d, 8)
		if strong:
			_check(_count(&"lock_broken") == 1, "a charged blast from a third fighter breaks the hold")
		else:
			_check(_count(&"lock_broken") == 0 and g.current_state_name() == &"throw" and _hits(0, true) == 1,
				"a weak one doesn't")


## The CPU never plans a guard against an ultimate, weak or strong, idle or
## charging: it dodges, or is caught out.
func _test_cpu_dodges() -> void:
	for c: Array in [[&"titan", 6.0, false], [&"titan", 6.0, true], [&"bulk", 1.8, false],
			[&"brawler", 6.0, false], [&"dragon_zoner", 5.0, false]]:
		var guards := 0
		var dodges := 0
		var d := _match([c[0], &"brawler"], c[1])
		var a := d.fighters[0]
		if c[2]:
			d.fighters[1]._enter(Fighter.State.CHARGE)
			(d.sources[1] as ScriptedInput).press_at_tick(d.tick + 1, B.CHARGE, 30)
		a._start_move_id(a.def.ultimate)
		_run(d, 4)
		if c[2]:
			_check(d.fighters[1].state == Fighter.State.CHARGE, "(it is charging ki)")
		for level in [1, 9]:
			for run in 30:
				var brain := CpuBrain.new(level)
				brain.me = d.fighters[1]
				brain.opp = a
				brain.rng.seed = run
				match a.current_move().spawn_kind:
					&"ki_blast":
						brain._defend_blast(a.current_move(), a)
					&"beam":
						brain._defend_beam(a.current_move(), a)
					_:
						brain._defend_melee(a.current_move(), a)
				if brain._holding(B.GUARD):
					guards += 1
				elif brain._dodge_at >= brain._clock:
					dodges += 1
		_check(guards == 0 and dodges > 0, "the CPU dodges %s's ultimate%s (%d dodges, %d guards)"
			% [c[0], " out of a charge" if c[2] else "", dodges, guards])
