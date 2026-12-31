extends Node
## Ki blast economy and the timed guard's ki deflect:
## - firing ki blasts pauses passive regen, landing one pays no ki: a volley
##   costs its full price on every roster character;
## - GUARD pressed cleanly just before a plain blast lands bats it away (no
##   damage, a little ki), one at a time through a stream; held, mashed, early
##   or from behind it is an ordinary guard / hit; charged blasts go through it;
## - a batted blast is harmless, short-lived and leaves no fire;
## - save / load across a deflect re-simulates identically.
##   godot --headless res://tests/ki_deflect_test.tscn

const B := InputFrame.Btn
const DIST := 8.0

var _failures := 0
var _events: Array[Dictionary] = [{}, {}]


func _ready() -> void:
	var tests: Array[Callable] = [
		_test_volley_costs_full_price, _test_window, _test_held_and_mashed, _test_stream,
		_test_twin_darts, _test_charged_not_deflected, _test_from_behind, _test_batted_is_harmless,
		_test_swat_still_guards_and_cancels, _test_save_load, _test_animation,
		_test_cpu_deflects,
	]
	for t in tests:
		t.call()
	print("KI DEFLECT TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


# --- harness ------------------------------------------------------------------

func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _new_match(p1: StringName = &"brawler", distance: float = DIST) -> MatchDirector:
	for c in get_children():
		c.queue_free()
	_events = [{}, {}]
	var cfg := MatchConfig.from_defaults()
	cfg.round_time_seconds = 0
	cfg.rng_seed = 7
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
		d.fighters[i].event.connect(func(kind: StringName, _data: Dictionary) -> void:
			_events[i][kind] = int(_events[i].get(kind, 0)) + 1)
		(d.sources[i] as ScriptedInput).start_tick = d.tick + 1
	return d


func _src(d: MatchDirector, slot: int) -> ScriptedInput:
	return d.sources[slot] as ScriptedInput


func _count(kind: StringName, slot: int) -> int:
	return int(_events[slot].get(kind, 0))


func _run(d: MatchDirector, n: int) -> void:
	for i in n:
		d.step()


func _blast(d: MatchDirector, f: Fighter, at: Fighter, id: StringName = &"") -> KiBlast:
	var shot := f.def.move(id if id != &"" else f.def.ki_blast).spawn_move
	var blast := KiBlast.new()
	d.spawn_entity(blast)
	var up := Vector3.UP * shot.hitbox_offset.y
	blast.launch(f, shot, f.global_position + up - f.global_basis.z, at.global_position + up)
	return blast


## Ticks from now until a blast launched now meets P2 (measured, nobody guarding).
func _arrival(id: StringName = &"") -> int:
	var d := _new_match()
	_blast(d, d.fighters[0], d.fighters[1], id)
	for i in 120:
		d.step()
		if _count(&"hit", 1) > 0:
			return i
	return -1


# --- tests --------------------------------------------------------------------

func _test_volley_costs_full_price() -> void:
	for id in CharacterRegistry.ids():
		for lands: bool in [true, false]:
			var d := _new_match(id, 6.0)
			var f := d.fighters[0]
			var cost := f.tuning.ki_blast_cost
			f.ki = 10.0 * cost
			for i in 1000:
				_src(d, 0).press(i, B.BLAST) if i % 2 == 0 else null
			var fired := 0
			for i in 900:
				if not lands:
					d.fighters[1].global_position = Vector3(0, 0, 60)
				d.fighters[1].health = d.fighters[1].tuning.max_health
				d.step()
				fired = _count(&"ki_blast", 0)
				if _count(&"not_enough_ki", 0) > 0:
					break
			_check(fired == 10 and (not lands or _count(&"hit", 1) > 0),
				"%s: ki for 10 blasts fires 10 in a row (%s: %d)" % [id, "landing" if lands else "missing", fired])
	var d := _new_match()
	var f := d.fighters[0]
	f.ki = 50.0
	_run(d, 60)
	_check(is_equal_approx(f.ki, 50.0 + 60.0 * f.tuning.ki_regen_per_frame), "out of a volley regen runs (%.1f)" % f.ki)


func _test_window() -> void:
	var land := _arrival()
	if not _check(land > Tuning.fighter.guard_deflect_window_frames + 4, "a blast lands after %d ticks" % land):
		return
	var w := Tuning.fighter.guard_deflect_window_frames
	var caught := 0
	for lead in range(0, w + 4):
		var d := _new_match()
		var p2 := d.fighters[1]
		p2.ki = 50.0
		_src(d, 1).press(land - lead, B.GUARD, lead + 30)
		_blast(d, d.fighters[0], p2)
		_run(d, land + 1)
		if _count(&"ki_deflect", 1) == 1:
			caught += 1
			_check(lead < w and is_equal_approx(p2.health, p2.tuning.max_health) and _count(&"hit", 1) == 0
				and p2.current_state_name() == &"deflect", "pressed %d frames before: batted away" % lead)
		else:
			_check(lead >= w and _count(&"hit", 1) == 1, "pressed %d frames before: blocked" % lead)
	_check(caught == w, "the window is %d frames (caught %d)" % [w, caught])


func _test_held_and_mashed() -> void:
	var land := _arrival()
	var d := _new_match()
	for i in range(0, land + 1, 4):
		_src(d, 1).press(i, B.GUARD, 2)
	_src(d, 1).press(land - 1, B.GUARD, 10)
	_blast(d, d.fighters[0], d.fighters[1])
	_run(d, land + 2)
	_check(_count(&"ki_deflect", 1) == 0, "mashing GUARD never deflects")


## Blasts at the Brawler's own cadence: every one can be answered.
func _test_stream() -> void:
	var land := _arrival()
	var d := _new_match()
	var p2 := d.fighters[1]
	p2.ki = 0.0
	var cadence := 24
	for n in 4:
		_src(d, 1).press(land + n * cadence - 4, B.GUARD, 6)
	var arms: Array[StringName] = []
	for i in land + 4 * cadence:
		if i % cadence == 0 and i < 4 * cadence:
			_blast(d, d.fighters[0], p2)
		var before := _count(&"ki_deflect", 1)
		d.step()
		if _count(&"ki_deflect", 1) > before:
			arms.append(p2.current_pose())
	_check(arms.size() == 4 and _count(&"hit", 1) == 0, "a stream of 4 is batted away one by one (%d)" % arms.size())
	_check(arms.size() == 4 and arms[0] != arms[1] and arms[1] != arms[2], "the arms alternate (%s)" % [arms])


## Sprite throws two at once: one press answers both, paid once.
func _test_twin_darts() -> void:
	var d := _new_match(&"sprite", 5.0)
	var p2 := d.fighters[1]
	p2.ki = p2.tuning.ki_regen_cap_bars * p2.tuning.ki_bar_size  # no regen in the way
	var ki := p2.ki
	_src(d, 0).press(0, B.BLAST)
	for i in 90:
		var near := false
		for e in d.entities:
			near = near or (e is KiBlast and e.global_position.distance_to(p2.global_position + Vector3.UP) < 2.0)
		if near and p2.current_state_name() == &"idle" and _count(&"ki_deflect", 1) == 0:
			_src(d, 1).press_at_tick(d.tick + 1, B.GUARD, 25)
		d.step()
	_check(_count(&"ki_deflect", 1) == 2 and _count(&"hit", 1) == 0, "one swat takes both darts (%d)" % _count(&"ki_deflect", 1))
	_check(is_equal_approx(p2.ki, ki + p2.tuning.ki_gain_on_deflect), "and pays once (+%.1f)" % (p2.ki - ki))


func _test_charged_not_deflected() -> void:
	var land := _arrival(&"brawler_ki_blast_charged")
	var d := _new_match()
	_src(d, 1).press(land - 4, B.GUARD, 30)
	_blast(d, d.fighters[0], d.fighters[1], &"brawler_ki_blast_charged")
	_run(d, land + 2)
	_check(_count(&"ki_deflect", 1) == 0 and _count(&"hit", 1) == 1, "a charged blast isn't deflected")
	for c: Array in [[&"sprite", &"sprite_firefly"], [&"dragon_phantom", &"dragon_phantom_wisp"]]:
		var shot := load("res://data/moves/%s.tres" % c[1]) as MoveData
		_check(not shot.is_deflectable(), "a super's shot isn't either (%s)" % c[1])
	for id in CharacterRegistry.ids():
		var def := CharacterRegistry.load_def(id)
		_check(def.move(def.ki_blast).spawn_move.is_deflectable(), "%s's plain blast is" % id)


func _test_from_behind() -> void:
	var land := _arrival()
	var d := _new_match()
	var p1 := d.fighters[0]
	var p2 := d.fighters[1]
	p2.target = null
	p2.reset_for_round(Transform3D(Basis.looking_at(Vector3(0, 0, -1)), p2.global_position))
	_src(d, 1).press(land - 1, B.GUARD, 10)
	_blast(d, p1, p2)
	_run(d, land - 1)
	p2.reset_for_round(Transform3D(Basis.looking_at(Vector3(0, 0, -1)), p2.global_position))
	_run(d, 3)
	_check(_count(&"ki_deflect", 1) == 0, "nothing from behind is deflected")


func _test_batted_is_harmless() -> void:
	var land := _arrival()
	var d := _new_match()
	var p1 := d.fighters[0]
	_src(d, 1).press(land - 4, B.GUARD, 6)
	var blast := _blast(d, p1, d.fighters[1])
	_run(d, land + 1)
	if not _check(blast.is_spent() and not blast.sim_dead and blast.get_active_hitboxes().is_empty(),
			"the batted blast flies off without a hitbox"):
		return
	var x0 := blast.global_position.x
	var y0 := blast.global_position.y
	_run(d, 12)
	_check(absf(blast.global_position.x - x0) > 1.0 and blast.global_position.y > y0 + 0.5, "off to the side and up")
	_run(d, Tuning.fighter.guard_deflect_flight_frames)
	_check(blast.sim_dead and _count(&"hit", 0) == 0, "gone soon after, nobody hit")
	# The Zoner's Ember leaves fire where it ends once stoked: not when batted away.
	d = _new_match()
	var z := CharacterRegistry.load_def(&"dragon_zoner")
	var ember := KiBlast.new()
	d.spawn_entity(ember)
	ember.launch(d.fighters[0], z.move(z.ki_blast).spawn_move, Vector3(0, 1.3, 0), Vector3(0, 1.3, -4))
	ember.deflect(Vector3(20, 10, 0), 5)
	_run(d, 8)
	_check(ember.sim_dead and d.entities.filter(func(e: SimEntity) -> bool: return e is Hazard).is_empty(),
		"a batted Ember leaves no fire")


func _deflect_now(d: MatchDirector, land: int, held: int) -> void:
	_src(d, 1).press(land - 4, B.GUARD, held)
	_blast(d, d.fighters[0], d.fighters[1])
	_run(d, land + 1)


func _test_swat_still_guards_and_cancels() -> void:
	var land := _arrival()
	var d := _new_match()
	var p2 := d.fighters[1]
	_deflect_now(d, land, 60)
	_blast(d, d.fighters[0], p2, &"brawler_ki_blast_charged").global_position = p2.global_position + Vector3(0, 1.3, 1.6)
	_run(d, 12)
	_check(_count(&"guard_break", 1) == 0 and p2.current_state_name() in [&"guard_stun", &"guard_break", &"guard"]
		and _count(&"knockdown", 1) == 0, "still guarding through the swat")
	d = _new_match()
	p2 = d.fighters[1]
	_deflect_now(d, land, 5)
	var hold := Tuning.fighter.guard_deflect_hitstop + Tuning.fighter.guard_deflect_cancel_frame
	_src(d, 1).press_at_tick(d.tick + hold - 2, B.LIGHT)
	_run(d, hold + 2)
	_check(p2.current_state_name() == &"attack", "an attack cuts the swat short (%s)" % p2.current_state_name())
	d = _new_match()
	p2 = d.fighters[1]
	_deflect_now(d, land, 60)
	_run(d, Tuning.fighter.guard_deflect_hitstop + Tuning.fighter.guard_deflect_frames + 2)
	_check(p2.current_state_name() == &"guard", "held, it ends in the guard (%s)" % p2.current_state_name())


## The top CPU told to always go for it, given control as the shot starts: its
## press is timed on when the shot touches it, slow and fast blasts alike.
func _test_cpu_deflects() -> void:
	const TRIES := 12
	for id: StringName in [&"brawler", &"bulk"]:
		var batted := 0
		var hurt := 0
		for n in TRIES:
			var d := _new_match(id, 6.0)
			var cpu := CpuInput.new(Tuning.cpu.level_count() - 1)
			cpu.attach(d, 1)
			cpu.brain.rng.seed = n
			cpu.brain.think()  # the first one loads its character's cfg
			var c := cpu.brain.cfg.duplicate() as CpuTuning
			for knob: StringName in [&"aggression", &"punish_chance", &"charge_chance", &"blast_chance",
					&"special_chance", &"dodge_preference", &"approach_strafe"]:
				if c.get(knob) is Vector2:
					c.set(knob, Vector2.ZERO)
			c.think_interval = Vector2(100000, 100000)
			c.dash_distance = 100.0  # it walks in: a dash can't guard
			c.projectile_defend_chance = Vector2.ONE
			c.guard_deflect_chance = Vector2.ONE
			cpu.brain.cfg = c
			var p2 := d.fighters[1]
			_src(d, 0).press(0, B.BLAST)
			d.step()
			d.sources[1] = cpu
			_run(d, 60)
			batted += _count(&"ki_deflect", 1)
			hurt += 1 if p2.health < p2.tuning.max_health - 3.0 else 0  # (more than chip)
		_check(batted >= TRIES * 3 / 4 and hurt == 0,
			"%s's blasts: the CPU bats them away (%d of %d, hit by %d)" % [id, batted, TRIES, hurt])


func _test_save_load() -> void:
	var land := _arrival()
	for at: int in [land - 2, land + 2, land + 8]:
		var d := _new_match()
		_src(d, 1).press(land - 4, B.GUARD, 12)
		_src(d, 0).press(0, B.BLAST)
		_blast(d, d.fighters[0], d.fighters[1])
		_run(d, at)
		var snap := d.save_state()
		_run(d, 50)
		var first := var_to_bytes(d.save_state()).hex_encode().md5_text()
		d.load_state(snap)
		_run(d, 50)
		_check(_count(&"ki_deflect", 1) >= 1 and first == var_to_bytes(d.save_state()).hex_encode().md5_text(),
			"save/load at tick %d re-simulates the deflect identically" % at)


func _test_animation() -> void:
	for side: StringName in [&"deflect_l", &"deflect_r"]:
		_check(StateTracks.key_for(&"deflect", side) == side and StateTracks.TRACKS.has(side)
			and StateTracks.frames_of(side, Tuning.fighter) == Tuning.fighter.guard_deflect_frames,
			"%s: a track as long as the state" % side)
