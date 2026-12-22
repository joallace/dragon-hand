extends Node
## Story general kit test: Warden "the wall" (`dragon_warden`,
## docs/story_generals_kits.md §4.4). Proves Aegis (shield guard from every
## height and its open flanks, ki reflect, cracks and the break, wide counter),
## the signature moves (bash out of guard stun, Shield charge), Shield throw
## (two hits, caught, dropped and picked up), Absorbing ward, Judgement, the
## Unbound turn, frost (build-up, guard, thaw, freeze, mash, no loops), shop
## exclusion, the CPU's verbs and the save/load round trips.
##   godot --headless res://tests/warden_kit_test.tscn

const B := InputFrame.Btn
const WARDEN := &"dragon_warden"

var _failures := 0
var _events: Array[Array] = []


func _ready() -> void:
	var tests: Array[Callable] = [
		_test_def_and_shop,
		_test_shield_guard,
		_test_shield_flank_and_throw,
		_test_guard_walk,
		_test_reflect,
		_test_cracks,
		_test_shield_break_turn,
		_test_bash_out_of_guard_stun,
		_test_shield_charge,
		_test_wide_counter,
		_test_shield_throw,
		_test_shield_drop_and_pickup,
		_test_absorbing_ward,
		_test_judgement,
		_test_unbound,
		_test_frost,
		_test_frozen,
		_test_round_reset,
		_test_edges,
		_test_cpu,
		_test_save_load,
	]
	for t in tests:
		t.call()
	print("WARDEN KIT TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _match(c0: StringName = WARDEN, c1: StringName = &"brawler", dist: float = 1.6,
		cpu0: int = -1, loadout0: Dictionary = {}) -> MatchDirector:
	for c in get_children():
		remove_child(c)
		c.free()
	_events.clear()
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.LOCAL_VERSUS)
	cfg.round_time_seconds = 0
	cfg.rng_seed = 42
	cfg.boss_stats = true
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.character_id = c0 if i == 0 else c1
		if i == 0 and cpu0 >= 0:
			p.input_kind = PlayerSlotConfig.InputKind.CPU
			p.cpu_level = cpu0
		cfg.players.append(p)
	if not loadout0.is_empty():
		cfg.story = StoryStageConfig.new()
		var b := StoryBuild.empty()
		b["loadout"] = loadout0
		cfg.story.builds.append({"slot": 0, "health_permille": 1000,
			"build": StoryBuild.normalized(b), "purse_slot": 0})
	var d := MatchDirector.new()
	d.auto_step = false
	d.source_factory = func(p: PlayerSlotConfig) -> InputSource:
		if p.input_kind == PlayerSlotConfig.InputKind.CPU:
			return CpuInput.new(p.cpu_level)
		return ScriptedInput.new()
	add_child(d)
	d.setup(cfg)
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	var f0 := d.fighter_for_slot(0)
	var f1 := d.fighter_for_slot(1)
	f0.global_position = Vector3(0.0, 0.0, dist * 0.5)
	f1.global_position = Vector3(0.0, 0.0, -dist * 0.5)
	for f in [f0, f1]:
		var fs: Fighter = f
		fs.event.connect(func(kind: StringName, data: Dictionary) -> void: _events.append([kind, data]))
	_run(d, 12)
	return d


func _count(kind: StringName, slot: int = -1) -> int:
	var n := 0
	for e in _events:
		if e[0] == kind and (slot < 0 or e[1].get("slot", -1) == slot):
			n += 1
	return n


## Clean hits slot `slot` took.
func _hits(slot: int) -> int:
	var n := 0
	for e in _events:
		if e[0] == &"hit" and e[1].get("slot", -1) == slot and not e[1].get("blocked", false):
			n += 1
	return n


func _press(d: MatchDirector, slot: int, btn: int, v: Vector2 = Vector2.ZERO, held: int = 2, delay: int = 0) -> void:
	var s := d.sources[slot] as ScriptedInput
	var t := d.tick + 1 + delay
	if v != Vector2.ZERO:
		s.stick_at_tick(t, t + held, v)
	s.press_at_tick(t, btn, held)


func _run(d: MatchDirector, frames: int) -> void:
	for i in frames:
		d.step()


## Steps until `cond` holds, `limit` ticks at most.
func _until(d: MatchDirector, limit: int, cond: Callable) -> bool:
	for i in limit:
		if cond.call():
			return true
		d.step()
	return cond.call()


func _guard(d: MatchDirector, slot: int, frames: int) -> void:
	(d.sources[slot] as ScriptedInput).press_at_tick(d.tick + 1, B.GUARD, frames)


## Slot `slot` fires a super (stick `y`: 1 super1, 0 super2, -1 ultimate).
func _special(d: MatchDirector, slot: int, y: float) -> void:
	var f := d.fighter_for_slot(slot)
	f.ki = f.ki_max()
	var s := d.sources[slot] as ScriptedInput
	var t := d.tick + 1
	s.stick_at_tick(t, t + 6, Vector2(0, y))
	s.press_at_tick(t, B.CHARGE, 4)
	s.press_at_tick(t + 1, B.HEAVY, 2)


func _shields(d: MatchDirector) -> Array[WardenShield]:
	var out: Array[WardenShield] = []
	for e in d.entities:
		if e is WardenShield and not e.sim_dead:
			out.append(e as WardenShield)
	return out


## A synthetic strike on `victim` from its front (or `from`).
func _strike(victim: Fighter, attacker: Fighter, props: Dictionary, charge := 0.0, from := Vector3.INF) -> void:
	var m := MoveData.new()
	m.damage = 10.0
	m.hitstun = 20
	m.guard_stun = 10
	for k: String in props:
		m.set(k, props[k])
	var hb := Hitbox.new()
	hb.source = attacker
	hb.attacker = attacker
	hb.move = m
	hb.hit_id = 1
	hb.is_melee = true
	hb.opens_string = false
	hb.charge = charge
	hb.z_counterable = m.z_counterable
	hb.breaks_wrong_guard = charge > 0.0 and charge >= attacker.tuning.charge_break_ratio
	hb.origin = attacker.global_position if from == Vector3.INF else from
	var way := victim.global_position - hb.origin
	way.y = 0.0
	hb.forward = way.normalized()
	hb.right = Vector3(-hb.forward.z, 0.0, hb.forward.x)
	victim.receive_hit(hb)


func _test_def_and_shop() -> void:
	var def := CharacterRegistry.load_def(WARDEN)
	_check(def.has_skill(&"aegis") and def.has_skill(&"frost"), "warden has the aegis and frost skills")
	_check(def.heavy == &"dragon_warden_shield_bash" and def.heavy_high == &"dragon_warden_rim_strike"
			and def.heavy_low == &"dragon_warden_shield_skid" and def.dash_attack == &"dragon_warden_shield_charge"
			and def.counter == &"dragon_warden_turn_the_tide" and def.super1 == &"dragon_warden_shield_throw"
			and def.super2 == &"dragon_warden_absorbing_ward" and def.ultimate == &"dragon_warden_judgement",
			"the signature moves fill their roles")
	_check(def.move(def.heavy_high).guard_result(MoveData.Height.LOW) == MoveData.GuardResult.UNBLOCKABLE,
			"Rim strike goes through a low guard")
	var base := StoryBuild.all_role_moves()
	var added: Array[String] = []
	for r in StoryBuild.all_role_moves([WARDEN]):
		if not base.has(r):
			added.append(r)
	added.sort()
	var want: Array[String] = ["dragon_warden/dragon_warden_shield_charge", "dragon_warden/dragon_warden_turn_the_tide"]
	_check(added == want, "beating it teaches ONLY Shield charge and Turn the tide (%s)" % str(added))
	# Taught to a Brawler: the counter still runs into its palm, the charge has no shield.
	var d := _match(&"brawler", &"brawler", 1.6, -1, {"counter": want[1], "dash_attack": want[0]})
	var f := d.fighter_for_slot(0)
	_guard(d, 0, 60)
	_run(d, 10)
	_press(d, 1, B.LIGHT)
	var jab := d.fighter_for_slot(1).def.move(d.fighter_for_slot(1).def.light_string[0])
	_press(d, 0, B.LIGHT, Vector2(0, 1), 1, jab.startup)
	_until(d, 60, func() -> bool: return _hits(1) >= 2)
	_check(_count(&"counter_guard", 0) == 1 and _hits(1) >= 2,
			"a Brawler's Turn the tide catches a jab and lands both hits (%d)" % _hits(1))
	_check(not f.shield_up() and f.shield_place() == Fighter.Shield.NONE, "but it carries no shield")


func _test_shield_guard() -> void:
	for height in [MoveData.Height.MID, MoveData.Height.HIGH, MoveData.Height.LOW]:
		var d := _match()
		var w := d.fighter_for_slot(0)
		var b := d.fighter_for_slot(1)
		_guard(d, 0, 60)
		_run(d, 8)
		var hp := w.health
		var ki := w.ki
		var unbl: Array[int] = [MoveData.GuardResult.KI_GUARD, MoveData.GuardResult.UNBLOCKABLE, MoveData.GuardResult.UNBLOCKABLE]
		_strike(w, b, {"height": height, "guard_results": unbl, "guard_ki_cost": 50.0, "is_heavy": true})
		_check(w.state == Fighter.State.GUARD_STUN and w.ki >= ki and hp - w.health < 10.0
				and b.state == Fighter.State.RECOIL,
				"height %d: shield holds it in a mid pose, free of ki, attacker pushed off" % height)
		_check(b.frost() == Tuning.boss.frost_on_shield, "striking the shield chills (%d)" % b.frost())
	var d := _match()
	_guard(d, 0, 90)
	_run(d, 8)
	_press(d, 1, B.LIGHT)
	_run(d, 30)
	_check(_count(&"push_off", 0) == 1 and _hits(0) == 0, "a real jab is pushed off the shield")


func _test_shield_flank_and_throw() -> void:
	var d := _match()
	var w := d.fighter_for_slot(0)
	var b := d.fighter_for_slot(1)
	_guard(d, 0, 60)
	_run(d, 8)
	# 70 degrees round: a normal guard (80) would hold, the shield doesn't.
	var side := w.global_position + DetMath.rotate_y(-w.global_basis.z, DetMath.deg_to_rad(70.0)) * 1.5
	_strike(w, b, {}, 0.0, side)
	_check(w.state == Fighter.State.HITSTUN, "a hit past the shield's edge lands clean")
	d = _match(WARDEN, &"brawler", 1.2)
	_guard(d, 0, 60)
	_run(d, 8)
	_press(d, 1, B.THROW)
	_check(_until(d, 30, func() -> bool: return d.fighter_for_slot(0).state == Fighter.State.THROWN),
			"a throw goes through the shield")


func _test_guard_walk() -> void:
	var d := _match(WARDEN, &"brawler", 6.0)
	var w := d.fighter_for_slot(0)
	var from := w.global_position
	var s := d.sources[0] as ScriptedInput
	s.press_at_tick(d.tick + 1, B.GUARD, 60)
	s.stick_at_tick(d.tick + 1, d.tick + 61, Vector2(0, 1))
	_run(d, 50)
	var went := from.z - w.global_position.z
	_check(w.state == Fighter.State.GUARD and went > 1.0, "it walks forward behind the shield (%.2f m)" % went)
	d.fighter_for_slot(1).global_position = w.global_position + Vector3(3.0, 0.0, 0.0)
	var facing := -w.global_basis.z
	_run(d, 5)
	var turned := rad_to_deg(facing.angle_to(-w.global_basis.z))
	_check(turned > 1.0 and turned < w.tuning.turn_speed_deg / 60.0 * 5.0, "but turns slowly to a flanker (%.1f deg)" % turned)


func _test_reflect() -> void:
	var d := _match(WARDEN, &"brawler", 7.0)
	var w := d.fighter_for_slot(0)
	var b := d.fighter_for_slot(1)
	_guard(d, 0, 120)
	_run(d, 8)
	_press(d, 1, B.BLAST)
	_until(d, 60, func() -> bool: return _count(&"ki_reflect") > 0)
	var blast: KiBlast = null
	for e in d.entities:
		if e is KiBlast and not e.sim_dead:
			blast = e
	if not _check(_count(&"ki_reflect") == 1 and blast != null and blast.caster == w,
			"a ki blast on the shield is the warden's now"):
		return
	_check(blast.velocity().z < 0.0 and w.health == w.tuning.max_health, "flying back, no chip taken")
	# The reflected owner round-trips onto the same node and onto a rebuilt one.
	var snap := d.save_state()
	var h := StateHash.of_state(snap)
	_run(d, 50)
	_check(_hits(1) == 1 and b.health < b.tuning.max_health, "and hits whoever fired it")
	d.load_state(snap)
	_check(StateHash.of_state(d.save_state()) == h, "a reflected blast round-trips")
	var again: KiBlast = null
	for e in d.entities:
		if e is KiBlast:
			again = e
	_check(again != null and again.caster == w, "still the warden's after a rebuild")
	# A state from before the reflection onto the reflected node.
	d = _match(WARDEN, &"brawler", 7.0)
	_guard(d, 0, 120)
	_run(d, 8)
	_press(d, 1, B.BLAST)
	_until(d, 60, func() -> bool: return d.entities.size() > 0)
	var before := d.save_state()
	_until(d, 60, func() -> bool: return _count(&"ki_reflect") > 0)
	d.load_state(before)
	_check((d.entities[0] as KiBlast).caster == d.fighter_for_slot(1), "rolled back before the shield: the Brawler's again")
	_until(d, 60, func() -> bool: return _count(&"ki_reflect") > 1)
	_check(_count(&"ki_reflect") == 2, "and the replayed ticks reflect it again")


func _test_cracks() -> void:
	var d := _match()
	var w := d.fighter_for_slot(0)
	var b := d.fighter_for_slot(1)
	_guard(d, 0, 400)
	_run(d, 8)
	_strike(w, b, {"is_heavy": true})
	_check(w.shield_cracks() == 0, "an ordinary heavy doesn't crack it")
	_strike(w, b, {"is_heavy": true, "height": MoveData.Height.LOW}, 0.3)
	_check(w.shield_cracks() == 1 and w.state == Fighter.State.GUARD_STUN and _count(&"guard_break") == 0,
			"a wrong-height charge strike cracks the shield, not the guard")
	_strike(w, b, {"is_heavy": true}, 1.0)
	_check(w.shield_cracks() == 1, "not twice in a row (one super = one crack)")
	_run(d, Tuning.boss.shield_crack_cooldown_frames + 20)
	_strike(w, b, {"is_heavy": true}, 1.0)
	_check(w.shield_cracks() == 2, "a full-charge smash cracks it at the right height too")
	_run(d, Tuning.boss.shield_crack_cooldown_frames + 20)
	_strike(w, b, {"grants_hit_ki": false})
	_check(w.shield_cracks() == 3 and _count(&"shield_broken") == 1, "a super's the third: it breaks")


func _test_shield_break_turn() -> void:
	var d := _match()
	var w := d.fighter_for_slot(0)
	w._shield_cracks = Tuning.boss.shield_cracks_to_break - 1
	_guard(d, 0, 30)
	_run(d, 8)
	_strike(w, d.fighter_for_slot(1), {}, 1.0)
	_check(w.boss_phase == 1 and w.is_unbound() and w.health_ratio() > 0.9,
			"a broken shield brings the turn on at %d%% health" % roundi(w.health_ratio() * 100.0))
	var props := _shields(d)
	_check(w.shield_place() == Fighter.Shield.PLANTED and props.size() == 1
			and props[0].mode == WardenShield.Mode.PLANTED, "the shield stands in the floor")
	_run(d, 400)
	_check(_shields(d).size() == 1, "and stays there")


func _test_bash_out_of_guard_stun() -> void:
	var d := _match()
	var w := d.fighter_for_slot(0)
	_guard(d, 0, 60)
	_run(d, 8)
	_press(d, 1, B.LIGHT)
	_until(d, 30, func() -> bool: return w.state == Fighter.State.GUARD_STUN)
	_press(d, 0, B.HEAVY)
	_check(_until(d, 20, func() -> bool: return w.current_move() != null and w.current_move().guard_cancel),
			"HEAVY in guard stun comes out as the Shield bash")
	_run(d, 25)
	_check(_hits(1) >= 1, "and catches the pushed-off attacker")


func _test_shield_charge() -> void:
	var d := _match()
	var w := d.fighter_for_slot(0)
	var b := d.fighter_for_slot(1)
	w._start_move_id(&"dragon_warden_shield_charge")
	_run(d, 3)
	_strike(w, b, {"is_heavy": true})
	_check(w.state == Fighter.State.ATTACK and _hits(0) == 0, "a strike at its front doesn't stop the charge")
	_strike(w, b, {}, 0.0, w.global_position + w.global_basis.z * 1.5)
	_check(w.state == Fighter.State.HITSTUN, "one in its back does")
	d = _match(WARDEN, &"brawler", 4.0)
	w = d.fighter_for_slot(0)
	w._start_move_id(&"dragon_warden_shield_charge")
	_run(d, 40)
	_check(_hits(1) == 1 and d.fighter_for_slot(1).state == Fighter.State.KNOCKDOWN, "from 4 m it runs you down")


func _test_wide_counter() -> void:
	# The second hit of a string, caught.
	var d := _match()
	var w := d.fighter_for_slot(0)
	w._enter(Fighter.State.COUNTER)
	_strike(w, d.fighter_for_slot(1), {})  # opens_string stays false
	_check(_count(&"counter_guard", 0) == 1 and w.current_move() != null
			and w.current_move().id == &"dragon_warden_turn_the_tide", "it catches a hit that opens no string")
	_run(d, 60)
	_check(_hits(1) == 2, "bash into palm (%d hits)" % _hits(1))
	d = _match(&"brawler", &"brawler")
	var f := d.fighter_for_slot(0)
	f._enter(Fighter.State.COUNTER)
	_strike(f, d.fighter_for_slot(1), {})
	_check(_count(&"counter_guard", 0) == 0, "a Brawler's stance still needs the opener")


func _test_shield_throw() -> void:
	var d := _match(WARDEN, &"brawler", 5.0)
	var w := d.fighter_for_slot(0)
	_special(d, 0, 1.0)
	_until(d, 60, func() -> bool: return w.shield_place() == Fighter.Shield.OUT)
	_check(w.shield_place() == Fighter.Shield.OUT and _shields(d).size() == 1, "Shield throw: the shield is in the air")
	var ki := w.ki
	_check(not w.can_use_shield_move(w.def.move(w.def.super1)), "no second throw without it")
	_until(d, 200, func() -> bool: return w.shield_place() == Fighter.Shield.HELD)
	_check(w.shield_place() == Fighter.Shield.HELD and _shields(d).is_empty() and _count(&"shield_caught", 0) == 1,
			"it comes back to the arm")
	_check(_hits(1) == 2, "after hitting once out and once back (%d)" % _hits(1))
	_check(w.ki >= ki, "at one cost")
	# While it flies, only the usual guard by pose.
	d = _match(WARDEN, &"brawler", 5.0)
	w = d.fighter_for_slot(0)
	w._shield = Fighter.Shield.OUT
	_guard(d, 0, 30)
	_run(d, 6)
	var unbl: Array[int] = [MoveData.GuardResult.UNBLOCKABLE, MoveData.GuardResult.UNBLOCKABLE, MoveData.GuardResult.PLAIN]
	_strike(w, d.fighter_for_slot(1), {"guard_results": unbl, "height": MoveData.Height.LOW})
	_check(w.state == Fighter.State.HITSTUN, "no shield guard while it is out")


func _test_shield_drop_and_pickup() -> void:
	var d := _match(WARDEN, &"brawler", 6.0)
	var w := d.fighter_for_slot(0)
	var b := d.fighter_for_slot(1)
	_special(d, 0, 1.0)
	_until(d, 60, func() -> bool: return w.shield_place() == Fighter.Shield.OUT)
	_run(d, 20)
	_strike(w, b, {"hitstun": 10})
	_check(w.shield_place() == Fighter.Shield.DROPPED and _count(&"shield_dropped", 0) == 1,
			"hit while it flies: the shield falls")
	b.global_position = Vector3(8.0, 0.0, 0.0)
	_run(d, 120)
	var lying := _shields(d)
	if not _check(lying.size() == 1 and lying[0].mode == WardenShield.Mode.DROPPED
			and is_zero_approx(lying[0].global_position.y), "and lies on the floor"):
		return
	w.global_position = lying[0].global_position + Vector3(0.3, 0.0, 0.0)
	_run(d, 3)
	_check(w.shield_place() == Fighter.Shield.HELD and _shields(d).is_empty(), "until it walks over it")


func _test_absorbing_ward() -> void:
	var d := _match(WARDEN, &"brawler", 7.0)
	var w := d.fighter_for_slot(0)
	_special(d, 0, 0.0)
	_run(d, 14)
	for i in 2:
		_press(d, 1, B.BLAST)
		_run(d, 28)
	_check(w.ward_stored() == 2 and _count(&"ward_absorb", 0) == 2, "the ward stores two blasts (%d)" % w.ward_stored())
	var at := d.fighter_for_slot(1).health
	_run(d, 90)
	var two := at - d.fighter_for_slot(1).health
	_check(_count(&"ward_release", 0) == 1 and two > 0.0, "and lets them go as a beam (%.1f damage)" % two)
	# One stored: weaker. None: a wave.
	var dealt: Array[float] = []
	for stored in [1, 4, 0]:
		d = _match(WARDEN, &"brawler", 5.0)
		w = d.fighter_for_slot(0)
		w._start_move_id(&"dragon_warden_absorbing_ward")
		_run(d, 60)
		w._ward_stored = stored
		_run(d, 90)
		dealt.append(d.fighter_for_slot(1).tuning.max_health - d.fighter_for_slot(1).health)
	_check(dealt[1] > dealt[0] * 1.5 and dealt[0] > dealt[2] and dealt[2] > 0.0,
			"4 stored > 1 stored > a weak wave (%.1f, %.1f, %.1f)" % [dealt[1], dealt[0], dealt[2]])
	# Its back is open.
	d = _match()
	w = d.fighter_for_slot(0)
	w._start_move_id(&"dragon_warden_absorbing_ward")
	_run(d, 20)
	_strike(w, d.fighter_for_slot(1), {}, 0.0, w.global_position + w.global_basis.z * 1.5)
	_check(w.state == Fighter.State.HITSTUN, "a hit in its back ends the ward")


func _test_judgement() -> void:
	var d := _match()
	var w := d.fighter_for_slot(0)
	var b := d.fighter_for_slot(1)
	_special(d, 0, -1.0)
	_until(d, 60, func() -> bool: return w.in_counter_stance())
	_check(w.in_counter_stance(), "Judgement takes its stance")
	var hp := w.health
	_press(d, 1, B.LIGHT)
	_run(d, 150)
	_check(_count(&"judgement", 0) == 1 and is_equal_approx(w.health, hp), "a jab sets it off and doesn't hurt it")
	_check(_hits(1) == 3, "bash, toss, drop all land (%d)" % _hits(1))
	# A grab beats it.
	d = _match(WARDEN, &"brawler", 1.2)
	w = d.fighter_for_slot(0)
	w._start_move_id(&"dragon_warden_judgement")
	_run(d, 20)
	_press(d, 1, B.THROW)
	_check(_until(d, 30, func() -> bool: return w.state == Fighter.State.THROWN), "a grab beats it")
	# Ki from afar sets it off too.
	d = _match(WARDEN, &"brawler", 5.0)
	w = d.fighter_for_slot(0)
	w._start_move_id(&"dragon_warden_judgement")
	_run(d, 20)
	_press(d, 1, B.BLAST)
	_run(d, 70)
	_check(_count(&"judgement", 0) == 1 and _hits(0) == 0 and _hits(1) >= 1, "ki does too, and the answer reaches 5 m")
	# Untouched: the ring, then open.
	d = _match(WARDEN, &"brawler", 6.0)
	w = d.fighter_for_slot(0)
	w._start_move_id(&"dragon_warden_judgement")
	_run(d, w.current_move().startup + 5)
	_check(_count(&"stomp", 0) == 1 and not w.in_counter_stance(), "left alone, it ends in a frost ring")
	_strike(w, d.fighter_for_slot(1), {})
	_check(w.state == Fighter.State.HITSTUN, "and is open after it")


func _test_unbound() -> void:
	var d := _match()
	var w := d.fighter_for_slot(0)
	w.health = w.tuning.max_health * 0.45
	_run(d, 2)
	_check(w.is_unbound() and w.shield_place() == Fighter.Shield.PLANTED, "at half health it turns Unbound")
	_run(d, Tuning.boss.boss_phase_transition_frames + 10)
	_check(w.counter_window() == w.tuning.counter_guard_window_frames + Tuning.boss.unbound_counter_window_bonus,
			"wider counter window")
	_check(not w.shield_up(), "no shield guard")
	w._start_move_id(w.def.light_string[0])
	var frames := 0
	while w.state == Fighter.State.ATTACK and frames < 100:
		d.step()
		frames += 1
	_check(frames < w.def.move(w.def.light_string[0]).total(), "faster palms (%d frames of %d)" % [frames,
			w.def.move(w.def.light_string[0]).total()])
	d.fighter_for_slot(1).global_position = w.global_position - w.global_basis.z * 5.0
	_special(d, 0, 1.0)
	_until(d, 60, func() -> bool: return _shields(d).size() == 2)
	var ice := _shields(d).filter(func(s: WardenShield) -> bool: return s.ice)
	_check(ice.size() == 1 and w.shield_place() == Fighter.Shield.PLANTED, "Shield throw makes a disc of ice")
	_run(d, 200)
	_check(_shields(d).size() == 1, "which is gone once home")


func _test_frost() -> void:
	var d := _match()
	var w := d.fighter_for_slot(0)
	var b := d.fighter_for_slot(1)
	_press(d, 0, B.LIGHT)
	_until(d, 30, func() -> bool: return _hits(1) > 0)
	_check(b.frost() == w.def.move(w.def.light_string[0]).frost_on_hit, "a palm chills (%d)" % b.frost())
	_check(b.walk_speed() < b.tuning.walk_speed, "and slows the walk")
	b._frost = 60
	b._frost_wait = 0
	_run(d, 60)
	var slow := 60 - b.frost()
	_check(slow == 60 / Tuning.boss.frost_thaw_per_frames, "it thaws by itself (%d in a second)" % slow)
	d = _match(WARDEN, &"brawler", 8.0)
	b = d.fighter_for_slot(1)
	b.ki = 0.0
	b._frost = 90
	_press(d, 1, B.CHARGE, Vector2.ZERO, 70)
	_run(d, 65)
	_check(90 - b.frost() > slow * 3, "charging ki melts it much faster (%d)" % (90 - b.frost()))
	# Guarded frost never freezes.
	d = _match()
	w = d.fighter_for_slot(0)
	b = d.fighter_for_slot(1)
	_guard(d, 1, 60)
	_run(d, 8)
	b._frost = Tuning.boss.frost_max - 2
	_strike(b, w, {"frost_on_hit": 50})
	_run(d, 20)
	_check(b.frost() == Tuning.boss.frost_max - 1 and not b.is_frozen(), "guarding stops one point short")


func _test_frozen() -> void:
	var held: Array[int] = []
	for mash in [false, true]:
		var d := _match()
		var w := d.fighter_for_slot(0)
		var b := d.fighter_for_slot(1)
		b._frost = Tuning.boss.frost_max - 1
		_strike(b, w, {"frost_on_hit": 10, "hitstun": 30})
		_until(d, 20, func() -> bool: return b.is_frozen())
		if not _check(b.is_frozen() and _count(&"frozen", 1) == 1, "a full gauge freezes on the next flinch"):
			return
		var n := 0
		while b.is_frozen() and n < 300:
			if mash and n % 6 == 0:
				_press(d, 1, B.LIGHT)
			d.step()
			n += 1
		held.append(n)
		_check(_count(&"thaw", 1) == 1 and b.is_frost_immune(), "then lets go, and no frost sticks for a while")
		_strike(b, w, {"frost_on_hit": 100})
		_run(d, 3)
		_check(b.frost() == 0 and not b.is_frozen(), "so it can't loop")
	_check(held[1] < held[0], "mashing breaks out sooner (%d < %d frames)" % [held[1], held[0]])
	var d := _match()
	var b := d.fighter_for_slot(1)
	b._freeze()
	_strike(b, d.fighter_for_slot(0), {})
	_check(_count(&"ice_shatter", 1) == 1 and b.state == Fighter.State.HITSTUN, "a hit shatters the ice")
	b._freeze()
	b.health = 1.0
	_strike(b, d.fighter_for_slot(0), {})
	_check(b.is_ko(), "and can KO")


func _test_round_reset() -> void:
	var d := _match()
	var w := d.fighter_for_slot(0)
	w._shield_cracks = 2
	w._shield = Fighter.Shield.PLANTED
	w._frost = 50
	w._frost_immune = 100
	w.reset_for_round(w.global_transform)
	_check(w.shield_up() and w.shield_cracks() == 0 and w.frost() == 0 and not w.is_frost_immune(),
			"a new round: a whole shield, no frost")


## Ki touching with two hitboxes at once, like a bent beam's segments.
class TwoPartKi extends KiBlast:
	func get_active_hitboxes() -> Array[Hitbox]:
		var out := super.get_active_hitboxes()
		out.append_array(super.get_active_hitboxes())
		return out


func _two_part_ki(d: MatchDirector) -> KiBlast:
	var b := d.fighter_for_slot(1)
	var ki := TwoPartKi.new()
	d.spawn_entity(ki)
	var from := b.global_position + Vector3.UP * 1.2
	ki.launch(b, b.def.move(b.def.ki_blast).spawn_move, from, from + Vector3(0, 0, 1))
	return ki


func _test_edges() -> void:
	# One piece of ki counts once, however many segments touch.
	var d := _match(WARDEN, &"brawler", 4.0)
	var w := d.fighter_for_slot(0)
	w._start_move_id(&"dragon_warden_absorbing_ward")
	_run(d, 12)
	_two_part_ki(d)
	_run(d, 25)
	_check(w.ward_stored() == Tuning.boss.ward_blast_value and _count(&"ward_absorb") == 1,
			"ki touching in two places is stored once (%d)" % w.ward_stored())
	d = _match(WARDEN, &"brawler", 4.0)
	w = d.fighter_for_slot(0)
	_guard(d, 0, 90)
	_run(d, 8)
	_two_part_ki(d)
	_run(d, 50)
	_check(_count(&"ki_reflect") == 1 and _hits(1) >= 1, "and sent back once")
	# No guard-vanish from inside a shielded move.
	d = _match()
	w = d.fighter_for_slot(0)
	w.ki = w.ki_max()
	w._start_move_id(&"dragon_warden_absorbing_ward")
	_run(d, 15)
	w._guard_press_armed = true
	w._since_guard_press = 0
	_strike(w, d.fighter_for_slot(1), {"is_heavy": true, "z_counterable": true})
	_check(w.state == Fighter.State.ATTACK and _count(&"shield_block", 0) == 1, "no guard-vanish out of the ward")
	# Grabbed: the shield isn't caught.
	d = _match(WARDEN, &"brawler", 6.0)
	w = d.fighter_for_slot(0)
	w._shield = Fighter.Shield.OUT
	w._enter(Fighter.State.THROWN)
	_check(not w.catch_shield(), "a grabbed warden doesn't catch its shield")
	# Revived: warm.
	var b := d.fighter_for_slot(1)
	b._frost = Tuning.boss.frost_max
	b._finish_revive(0, 0.5)
	_check(b.frost() == 0, "a revived fighter is warm")


func _test_cpu() -> void:
	var cfg := Tuning.cpu.for_character(WARDEN)
	_check(cfg.shield_advance_chance.y > 0.0 and cfg.guard_bash_chance.y > 0.0 and cfg.ward_shot_chance.y > 0.0
			and cfg.fetch_shield_chance.y > 0.0 and Tuning.cpu.shield_advance_chance.y == 0.0,
			"its CPU profile plays the shield; the roster's doesn't")
	var d := _match(WARDEN, &"brawler", 6.0, 8)
	var w := d.fighter_for_slot(0)
	var walked := 0
	for i in 1200:
		if d.phase != MatchDirector.Phase.FIGHT:
			break
		var from := w.global_position
		d.step()
		if w.state == Fighter.State.GUARD and w.global_position.distance_to(from) > 0.02:
			walked += 1
	_check(walked > 20, "it walks in behind the shield (%d frames)" % walked)
	d = _match(WARDEN, &"brawler", 7.0, 8)
	w = d.fighter_for_slot(0)
	for i in 1500:
		if d.phase != MatchDirector.Phase.FIGHT:
			break
		w.ki = w.ki_max()
		d.fighter_for_slot(1).ki = 100.0
		if i % 70 == 0:
			_press(d, 1, B.BLAST)
		d.step()
	_check(_count(&"ki_reflect", 0) + _count(&"ward_absorb", 0) > 0, "it turns ki spam back (%d reflected, %d stored)" % [
			_count(&"ki_reflect", 0), _count(&"ward_absorb", 0)])
	d = _match(WARDEN, &"brawler", 8.0, 8)
	w = d.fighter_for_slot(0)
	w._throw_shield(w.def.move(w.def.super1))
	_run(d, 25)
	w.drop_shield()
	_check(_until(d, 900, func() -> bool: return w.shield_place() == Fighter.Shield.HELD), "it goes and gets its shield")


## Save, run on, load, run again: same states every tick.
func _round_trip(d: MatchDirector, frames: int, label: String) -> void:
	var snap := d.save_state()
	_check(StateHash.of_state(d.save_state()) == StateHash.of_state(snap), "%s: saving is stable" % label)
	var first: Array[int] = []
	for i in frames:
		d.step()
		first.append(StateHash.of_state(d.save_state()))
	d.load_state(snap)
	var same := StateHash.of_state(d.save_state()) == StateHash.of_state(snap)
	for i in frames:
		d.step()
		same = same and StateHash.of_state(d.save_state()) == first[i]
	_check(same, "%s: %d replayed ticks match" % [label, frames])


func _test_save_load() -> void:
	var d := _match(WARDEN, &"brawler", 6.0)
	var w := d.fighter_for_slot(0)
	var b := d.fighter_for_slot(1)
	_special(d, 0, 1.0)
	_until(d, 60, func() -> bool: return w.shield_place() == Fighter.Shield.OUT)
	_run(d, 10)
	_round_trip(d, 120, "shield in flight")
	d = _match(WARDEN, &"brawler", 6.0)
	w = d.fighter_for_slot(0)
	w._throw_shield(w.def.move(w.def.super1))
	_run(d, 20)
	w.drop_shield()
	_round_trip(d, 40, "shield falling")
	d = _match(WARDEN, &"brawler", 5.0)
	w = d.fighter_for_slot(0)
	w._start_move_id(&"dragon_warden_absorbing_ward")
	_run(d, 60)
	w._ward_stored = 3
	_round_trip(d, 20, "ward holding ki")
	_run(d, 1)
	_round_trip(d, 40, "ward beam")
	d = _match()
	w = d.fighter_for_slot(0)
	b = d.fighter_for_slot(1)
	w._shield_cracks = 2
	w._shield_crack_wait = 30
	b._frost = 70
	_round_trip(d, 60, "cracks and frost")
	b._freeze()
	_round_trip(d, 120, "frozen")
	w._shield_cracks = 3
	w._check_boss_phase()
	_round_trip(d, 120, "unbound, shield planted")
