extends Node
## Story general kit test: Phantom "the shell game" (`dragon_phantom`,
## docs/story_generals_kits.md §4.5). Proves the Veil (cost, cooldown, the
## states it can't come out of), illusions (Unmasked teleports leave them, they
## copy, never hit, pop in one hit, feed ki, count for nothing), shadow first,
## the tail lashes, Blink strike, Mirror step, Cloak drag, Hall of mirrors,
## Will-o'-wisps, Vanishing act, shop exclusion, the CPU's verbs, a story
## stage with it and the save/load round trips.
##   godot --headless res://tests/phantom_kit_test.tscn

const B := InputFrame.Btn
const PHANTOM := &"dragon_phantom"

var _failures := 0
var _events: Array[Array] = []


func _ready() -> void:
	var tests: Array[Callable] = [
		_test_def_and_shop,
		_test_veil,
		_test_veil_limits,
		_test_veil_projectile,
		_test_tail_lashes,
		_test_blink_strike,
		_test_mirror_step,
		_test_cloak_drag,
		_test_unmasked_teleport,
		_test_illusion_copies_and_pops,
		_test_illusion_air_tech,
		_test_illusions_count_for_nothing,
		_test_hall_of_mirrors,
		_test_wisps,
		_test_vanishing_act,
		_test_shadow_first,
		_test_cpu,
		_test_visuals,
		_test_team_fights,
		_test_air_smash_anchor_down,
		_test_scaled_enemy_illusion,
		_test_against_warden,
		_test_round_trips,
	]
	for t in tests:
		t.call()
	print("PHANTOM KIT TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _match(c0: StringName = PHANTOM, c1: StringName = &"brawler", dist: float = 1.6,
		cpu0: int = -1, loadout0: Dictionary = {}, third := false) -> MatchDirector:
	for c in get_children():
		remove_child(c)
		c.free()
	_events.clear()
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.LOCAL_VERSUS)
	cfg.round_time_seconds = 0
	cfg.rng_seed = 42
	cfg.boss_stats = true
	for i in 3 if third else 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.character_id = c0 if i == 0 else c1
		if third:
			p.team = mini(i, 1)  # slot 0 against the rest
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
	d.entity_spawned.connect(func(e: SimEntity) -> void:
		if e is Fighter:
			_listen(e as Fighter))
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	var f0 := d.fighter_for_slot(0)
	var f1 := d.fighter_for_slot(1)
	f0.global_position = Vector3(0.0, 0.0, dist * 0.5)
	f1.global_position = Vector3(0.0, 0.0, -dist * 0.5)
	_listen(f0)
	_listen(f1)
	_run(d, 12)
	return d


func _listen(f: Fighter) -> void:
	f.event.connect(func(kind: StringName, data: Dictionary) -> void: _events.append([kind, data]))


func _count(kind: StringName, slot: int = -1) -> int:
	var n := 0
	for e in _events:
		if e[0] == kind and (slot < 0 or e[1].get("slot", -1) == slot):
			n += 1
	return n


static func _press(d: MatchDirector, slot: int, btn: int, v: Vector2 = Vector2.ZERO, held: int = 2) -> void:
	var s := d.sources[slot] as ScriptedInput
	var t := d.tick + 1
	s.stick_at_tick(t, t + held, v)
	s.press_at_tick(t, btn, held)


## Slot `slot` fires a super (stick `y`: 1 super1, 0 super2, -1 ultimate).
static func _special(d: MatchDirector, slot: int, y: float) -> void:
	var s := d.sources[slot] as ScriptedInput
	var t := d.tick + 1
	s.stick_at_tick(t, t + 6, Vector2(0, y))
	s.press_at_tick(t, B.CHARGE, 4)
	s.press_at_tick(t + 1, B.HEAVY, 2)


func _run(d: MatchDirector, frames: int) -> void:
	for i in frames:
		d.step()


static func _illusions(d: MatchDirector) -> Array[Fighter]:
	var out: Array[Fighter] = []
	for f in d.fighters:
		if f.is_illusion():
			out.append(f)
	return out


## The phantom past its mid-fight turn.
static func _unmask(f: Fighter) -> void:
	f.health = f.tuning.max_health * 0.5 - 1.0
	f.boss_phase = 1


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# 1. Def, skill, roles, shop teaches only Whip tail and Blink strike
func _test_def_and_shop() -> void:
	var def := CharacterRegistry.load_def(PHANTOM)
	_check(def.has_skill(&"veil"), "phantom has the veil skill")
	_check(def.heavy_high == &"dragon_phantom_whip_tail" and def.heavy_low == &"dragon_phantom_tail_snare"
			and def.dash_attack == &"dragon_phantom_blink_strike" and def.counter == &"dragon_phantom_mirror_step"
			and def.super1 == &"dragon_phantom_hall" and def.super2 == &"dragon_phantom_wisps"
			and def.ultimate == &"dragon_phantom_vanishing_act", "its signature moves fill their roles")
	_check(def.move(def.throw).hold_kind == &"cloak", "its throw is the Cloak drag")
	var bad := StoryBuild.empty()
	bad["loadout"] = {"heavy_low": "dragon_phantom/dragon_phantom_tail_snare"}
	_check(StoryBuild.from_dict(bad) == null, "a build with an exclusive Phantom move is rejected")
	var base := StoryBuild.all_role_moves()
	var added: Array[String] = []
	for r in StoryBuild.all_role_moves([PHANTOM]):
		if not base.has(r):
			added.append(r)
	added.sort()
	var want: Array[String] = ["dragon_phantom/dragon_phantom_blink_strike", "dragon_phantom/dragon_phantom_whip_tail"]
	_check(added == want, "beating the phantom teaches ONLY Blink strike & Whip tail (%s)" % str(added))
	var d := _match(&"brawler", &"brawler", 3.6, -1, {"heavy_high": want[1]})
	var dummy := d.fighter_for_slot(1)
	var hp0 := dummy.health
	_press(d, 0, B.HEAVY, Vector2(0, 1))
	_run(d, 24)
	_check(dummy.health < hp0 and _count(&"ki_blast", 0) == 0, "a Brawler taught Whip tail lashes a dummy 3.6 m off")
	var v := d.fighter_for_slot(0).get_node("Visual") as FighterVisual
	_check(v == null or not v.has_tail(), "(on a body with no tail)")


# 2. Veil: a clean hit finds nobody; ki and cooldown; it comes back by the attacker
func _test_veil() -> void:
	var d := _match()
	var p := d.fighter_for_slot(0)
	var a := d.fighter_for_slot(1)
	p.ki = 3.0 * p.tuning.ki_bar_size
	var hp0 := p.health
	var ki0 := p.ki
	_press(d, 1, B.LIGHT)
	var gone := false
	for i in 40:
		d.step()
		if p.is_vanished() and not gone:
			gone = true
			_check(ki0 - p.ki > Tuning.boss.veil_cost_bars * p.tuning.ki_bar_size - 3.0, "a veil costs a ki bar (%.0f -> %.0f)" % [ki0, p.ki])
			_check(p.get_hurtbox().is_empty() and p.is_invulnerable(), "gone: nothing to hit")
	_check(gone and _count(&"veil", 0) == 1 and p.health == hp0 and _count(&"hit", 0) == 0,
		"a jab about to land makes it vanish instead")
	_check(_count(&"reappear", 0) == 1 and _flat(p.global_position, a.global_position) < p.tuning.teleport_behind_distance + 1.0,
		"it reappears by the attacker (%.2f m)" % _flat(p.global_position, a.global_position))
	_check(p.veil_cooldown_left() > 0, "then can't veil for a while (%d frames)" % p.veil_cooldown_left())
	a.global_position = p.global_position + p._fwd() * 1.4
	_run(d, 10)
	_press(d, 1, B.LIGHT)
	_run(d, 20)
	_check(_count(&"veil", 0) == 1 and p.health < hp0, "on cooldown the next hit lands")


# 3. No veil: dry, charging, in its own attack, against a throw
func _test_veil_limits() -> void:
	var d := _match()
	var p := d.fighter_for_slot(0)
	p.ki = 0.9 * Tuning.boss.veil_cost_bars * p.tuning.ki_bar_size
	_press(d, 1, B.LIGHT)
	_run(d, 16)
	_check(_count(&"veil") == 0 and _count(&"hit", 0) >= 1, "short of ki, the hit lands")
	var d2 := _match()
	var p2 := d2.fighter_for_slot(0)
	p2.ki = 2.0 * p2.tuning.ki_bar_size
	(d2.sources[0] as ScriptedInput).press_at_tick(d2.tick + 1, B.CHARGE, 60)
	_run(d2, 20)
	_check(p2.current_state_name() == &"charge", "(charging ki)")
	_press(d2, 1, B.LIGHT)
	_run(d2, 16)
	_check(_count(&"veil") == 0 and _count(&"hit", 0) >= 1, "charging, the hit lands")
	var d3 := _match()
	var p3 := d3.fighter_for_slot(0)
	p3.ki = p3.ki_max()
	p3._start_move_id(&"dragon_phantom_vanishing_slash")
	p3._state_frame = 30  # its long recovery
	_press(d3, 1, B.LIGHT)
	_run(d3, 16)
	_check(_count(&"veil") == 0 and _count(&"hit", 0) >= 1, "in the recovery of its own attack, the hit lands")
	var d4 := _match(PHANTOM, &"brawler", 1.2)
	var p4 := d4.fighter_for_slot(0)
	p4.ki = p4.ki_max()
	_press(d4, 1, B.THROW)
	_run(d4, 12)
	_check(_count(&"veil") == 0 and _count(&"throw", 1) == 1, "a grab isn't veiled")


# 4. Veil works against a blast too, coming back around its caster
func _test_veil_projectile() -> void:
	var d := _match(PHANTOM, &"brawler", 7.0)
	var p := d.fighter_for_slot(0)
	var a := d.fighter_for_slot(1)
	p.ki = p.ki_max()
	a.ki = a.ki_max()
	_press(d, 1, B.BLAST)
	_run(d, 60)
	_check(_count(&"veil", 0) == 1 and _flat(p.global_position, a.global_position) < 3.0,
		"it veils out of a ki blast, to its caster (%.1f m)" % _flat(p.global_position, a.global_position))


# 5. Whip tail: 3.5 m, ducked; Tail snare: low, trips, jumped
func _test_tail_lashes() -> void:
	var d := _match(PHANTOM, &"brawler", 3.8)
	var t := d.fighter_for_slot(1)
	_press(d, 0, B.HEAVY, Vector2(0, 1))
	_run(d, 24)
	_check(_count(&"hit", 1) == 1 and _count(&"ki_blast") == 0, "Whip tail reaches 3.8 m, HEAVY isn't a ki blast there")
	var d2 := _match(PHANTOM, &"brawler", 3.6)
	var whip := d2.fighter_for_slot(0).def.move(&"dragon_phantom_whip_tail")
	_press(d2, 0, B.HEAVY, Vector2(0, 1))
	(d2.sources[1] as ScriptedInput).flick(d2.tick + whip.startup - 4, InputFrame.Dodge.FORWARD)
	_run(d2, 24)
	_check(_count(&"hit", 1) == 0, "a duck goes under it")
	var d3 := _match(PHANTOM, &"brawler", 3.6)
	t = d3.fighter_for_slot(1)
	_press(d3, 0, B.HEAVY, Vector2(0, -1))
	_run(d3, 28)
	_check(_count(&"knockdown", 1) == 1, "Tail snare trips at the same range")
	var d4 := _match(PHANTOM, &"brawler", 3.6)
	_press(d4, 0, B.HEAVY, Vector2(0, -1))
	_run(d4, 7)
	_press(d4, 1, B.JUMP)
	_run(d4, 22)
	_check(_count(&"hit", 1) == 0, "a jump clears it")
	var d5 := _match(PHANTOM, &"brawler", 7.0)
	d5.fighter_for_slot(0).ki = d5.fighter_for_slot(0).ki_max()
	_press(d5, 0, B.HEAVY, Vector2(0, 1))
	_run(d5, 20)
	_check(_count(&"ki_blast", 0) == 1, "out of its reach HEAVY is the usual ki blast")


# 6. Blink strike: gone, behind the target, a slash past the guard; swayed
func _test_blink_strike() -> void:
	var d := _match(PHANTOM, &"brawler", 4.0)
	var p := d.fighter_for_slot(0)
	var t := d.fighter_for_slot(1)
	(d.sources[1] as ScriptedInput).press_at_tick(d.tick + 1, B.GUARD, 60)
	_run(d, 4)
	var side0 := signf(p.global_position.z - t.global_position.z)
	p._start_move_id(p.def.dash_attack)
	var m := p.def.move(p.def.dash_attack)
	var gone := 0
	for i in m.lunge_start + m.lunge_frames + 1:
		d.step()
		if p.is_vanished():
			gone += 1
	_check(gone >= m.lunge_frames - 2 and not p.is_vanished(), "it is gone for %d frames, then back" % gone)
	_check(signf(p.global_position.z - t.global_position.z) == -side0, "on the far side of the target")
	_run(d, 14)
	_check(_count(&"hit", 1) == 1 and _count(&"knockdown", 1) == 1, "the slash from behind beats the guard")


# 7. Mirror step: the counter vanishes and strikes from behind
func _test_mirror_step() -> void:
	var d := _match(PHANTOM, &"brawler", 1.6)
	var p := d.fighter_for_slot(0)
	var t := d.fighter_for_slot(1)
	var side0 := signf(p.global_position.z - t.global_position.z)
	p._start_move_id(p.def.counter)
	_run(d, 10)
	_check(signf(p.global_position.z - t.global_position.z) == -side0, "Mirror step lands behind the target")
	_run(d, 12)
	_check(_count(&"hit", 1) == 1 and _count(&"knockdown", 1) == 1, "and strikes")


# 8. Cloak drag: breakable at the grab; else both gone, dropped from above elsewhere
func _test_cloak_drag() -> void:
	# The phantom in slot 1: its victim ticks first, as a player does against a general.
	var d := _match(&"brawler", PHANTOM, 1.2)
	var p := d.fighter_for_slot(1)
	var t := d.fighter_for_slot(0)
	var hp0 := t.health
	var from := t.global_position
	_press(d, 1, B.THROW)
	var together := true
	var both := 0
	var high := 0.0
	for i in 90:
		d.step()
		if p.is_vanished() != t.is_vanished() or (both > 0 and t.current_state_name() == &"thrown"
				and not p.is_vanished() and _flat(p.global_position, t.global_position) > 1.5):
			together = false
		if p.is_vanished() and t.is_vanished():
			both += 1
		if t.current_state_name() == &"thrown":
			high = maxf(high, t.global_position.y)
	_check(both >= Tuning.boss.cloak_hidden_frames - 2, "both are gone together (%d frames)" % both)
	_check(high > Tuning.boss.cloak_drop_height - 0.2, "you come out %.1f m up" % high)
	_check(together, "never one without the other, nor left behind at the old spot")
	_check(t.health < hp0 and _count(&"knockdown", 0) == 1, "and are dropped")
	_check(_flat(from, t.global_position) > 2.0, "somewhere else (%.1f m)" % _flat(from, t.global_position))
	_check(absf(t.global_position.y) < 0.6, "back on the floor (y %.2f)" % t.global_position.y)
	var d2 := _match(PHANTOM, &"brawler", 1.2)
	_press(d2, 0, B.THROW)
	for i in 20:
		if d2.fighter_for_slot(1).current_state_name() == &"thrown":
			break
		d2.step()
	_run(d2, 3)
	_press(d2, 1, B.GUARD)
	_run(d2, 20)
	_check(_count(&"throw_break", 1) == 1 and _count(&"cloak_drag") == 0, "GUARD in the break window still slips it")


# 9. Unmasked: two illusions per teleport, cheaper veil, slower to reappear
func _test_unmasked_teleport() -> void:
	var d0 := _match()
	var p0 := d0.fighter_for_slot(0)
	p0.ki = p0.ki_max()
	var slow0 := _veil_frames(d0, p0)
	_check(_illusions(d0).is_empty(), "masked, a veil leaves no illusions")
	var d := _match()
	var p := d.fighter_for_slot(0)
	_unmask(p)
	p.ki = Tuning.boss.unmasked_veil_cost_bars * p.tuning.ki_bar_size + 2.0
	var slow1 := _veil_frames(d, p)
	_check(p.is_unmasked() and slow1 == slow0 + Tuning.boss.unmasked_reappear_extra_frames,
		"Unmasked it veils on half a bar and takes longer to come back (%d -> %d frames)" % [slow0, slow1])
	var ils := _illusions(d)
	_check(ils.size() == Tuning.boss.unmasked_illusions, "leaving %d illusions" % ils.size())
	for f in ils:
		_check(MatchDirector.is_illusion_slot(f.slot) and f.team == p.team, "slot %d, on its team" % f.slot)
	_run(d, Tuning.boss.illusion_lifetime_frames + 5)
	_check(_illusions(d).is_empty() and _count(&"illusion_fade") == Tuning.boss.unmasked_illusions, "they fade in time")
	for i in 12:
		p._leave_illusions(d.fighter_for_slot(1), 0.0)
		d.step()
	_check(_illusions(d).size() == Tuning.boss.illusion_max, "never more than %d at once" % _illusions(d).size())


## Slot 1 jabs; frames the phantom's veil keeps it gone.
func _veil_frames(d: MatchDirector, p: Fighter) -> int:
	_press(d, 1, B.LIGHT)
	var n := 0
	for i in 60:
		d.step()
		if p.is_vanished():
			n += 1
	return n


# 10. An illusion mirrors, never hits, pops to a hit (the attacker gains nothing), feeds ki
func _test_illusion_copies_and_pops() -> void:
	var d := _match(PHANTOM, &"brawler", 9.0)
	var p := d.fighter_for_slot(0)
	var t := d.fighter_for_slot(1)
	var beside := t.global_position + Vector3(1.4, 0.0, 0.0)
	p._queue_illusion(beside, 0.0, false)
	_run(d, 2)
	var ill := _illusions(d)[0]
	_check(ill.health == p.health and ill.tint() == p.tint(), "it looks like the phantom")
	_run(d, 15)
	p._start_move_id(p.def.light_string[0])
	var copied := false
	var hp0 := t.health
	for i in 25:
		d.step()
		copied = copied or (ill.current_state_name() == &"attack" and ill.current_move() == p.current_move()
			and ill.state_frame() == p.state_frame())
	_check(copied and t.health == hp0 and _count(&"hit", 1) == 0, "it copies the jab and doesn't hit")
	t.target = ill
	t._target_locked = true
	_run(d, 25)
	_check(t.target == ill, "a lock-on can hold an illusion")
	p.ki = 100.0
	_press(d, 1, B.LIGHT)
	var gained := 0.0
	for i in 20:
		var k := p.ki
		d.step()
		if _count(&"illusion_pop") == 1:
			gained = p.ki - k
			break
	_check(_illusions(d).is_empty(), "one jab pops it")
	_check(gained >= Tuning.boss.illusion_pop_ki_bars * p.tuning.ki_bar_size - 0.01, "the phantom gets ki back (%.0f)" % gained)
	_check(t.combo_hits == 0, "and the attacker no combo")
	_check(t.target == p, "the lock goes back to the real one")
	# A ki blast is wasted on one too.
	p._queue_illusion(t.global_position + t._fwd() * 4.0, 0.0, false)
	_run(d, 30)
	t.target = _illusions(d)[0]
	t.ki = t.ki_max()
	_press(d, 1, B.BLAST)
	_run(d, 40)
	_check(_illusions(d).is_empty() and d.entities.is_empty() and _count(&"hit", 0) == 0, "a blast pops one and dies there")


# An illusion's air tech lands with the phantom's, known from its first tick
# (its flip is drawn to that: a mistimed one would give it away)
func _test_illusion_air_tech() -> void:
	var d := _match(PHANTOM, &"brawler", 9.0)
	var p := d.fighter_for_slot(0)
	p._queue_illusion(Vector3(3, 0, 3), 0.0, false)
	_run(d, 2)
	var ill := _illusions(d)[0]
	p._enter(Fighter.State.KNOCKDOWN)
	p._land_frame = -1
	p.global_position.y = 1.6
	p._dodge_buf_dir = InputFrame.Dodge.BACK
	p._dodge_buf_frames = 5
	p._try_dodge(Fighter.DodgeKind.AIR_TECH)
	var ends := {}
	var teched := 0
	for i in 60:
		d.step()
		if p.current_state_name() != &"dodge":
			break
		if ill.current_state_name() == &"dodge":
			teched += 1
			ends[ill.state_frame() + ill.frames_to_land() - p.state_frame() - p.frames_to_land()] = true
	_check(teched > 20 and ends.size() == 1 and absi(ends.keys()[0]) <= 1,
		"it times its air tech's landing as the phantom does (%d frames, off by %s)" % [teched, ends.keys()])


# 11. Round ends, waves and round starts ignore illusions
func _test_illusions_count_for_nothing() -> void:
	var d := _match(PHANTOM, &"brawler", 3.0)
	var p := d.fighter_for_slot(0)
	p._queue_illusion(Vector3(3, 0, 3), 0.0, false)
	p._queue_illusion(Vector3(-3, 0, 3), 0.0, false)
	_run(d, 3)
	_check(_illusions(d).size() == 2 and d.field_size() == 2, "two illusions, a field of two")
	p.health = 0.0
	p._enter_ko(Vector3.ZERO)
	_run(d, 3)
	_check(d.phase == MatchDirector.Phase.OUTRO and d.last_winner_team == 1 and _illusions(d).is_empty(),
		"the phantom down, its illusions go and the round ends")
	# Story stage: the general's illusions don't hold the wave.
	var players: Array[StringName] = [&"brawler"]
	var cfg := StoryRun.create(5, players).stage_config()
	while cfg.coop.waves.size() > 1:
		cfg.coop.waves.remove_at(0)
	cfg.coop.waves[0].boss = PHANTOM
	cfg.coop.waves[0].count = 1
	for c in get_children():
		remove_child(c)
		c.free()
	var sd := MatchDirector.new()
	sd.auto_step = false
	sd.source_factory = func(_p: PlayerSlotConfig) -> InputSource: return ScriptedInput.new()
	add_child(sd)
	sd.setup(cfg)
	var boss: Fighter = null
	for i in 3000:
		sd.step()
		sd.fighter_for_slot(0).health = sd.fighter_for_slot(0).tuning.max_health
		for f in sd.fighters:
			if f.team == CoopRun.ENEMY_TEAM and not f.boss and not f.is_illusion() and not f.is_ko():
				f.health = 0.0
				f._enter_ko(Vector3.ZERO)
			elif f.boss:
				boss = f
		if boss != null and not boss.is_entering():
			break
	if not _check(boss != null and boss.def.id == PHANTOM, "the Phantom comes in as a story general"):
		return
	_unmask(boss)
	boss._leave_illusions(sd.fighter_for_slot(0), 0.0)
	_run(sd, 2)
	_check(_illusions(sd).size() == 2 and sd.coop.enemies_left() == 1, "its illusions aren't enemies left")
	_check(_illusions(sd)[0].tint() == boss.tint() and not _illusions(sd)[0].boss, "in its colours, no boss themselves")
	boss.health = 0.0
	boss._enter_ko(Vector3.ZERO)
	_run(sd, 3)
	_check(_illusions(sd).is_empty() and sd.coop.enemies_left() == 0, "with it down the stage is won")


# 12. Hall of mirrors: four round you, all lunge, one hits; the real one hit ends it
func _test_hall_of_mirrors() -> void:
	var d := _match(PHANTOM, &"brawler", 5.0)
	var p := d.fighter_for_slot(0)
	var t := d.fighter_for_slot(1)
	p.ki = p.ki_max()
	_special(d, 0, 1.0)
	var most := 0
	var ring_ok := true
	for i in 60:
		d.step()
		var ils := _illusions(d)
		if ils.size() > most:
			most = ils.size()
			for f in ils + ([p] as Array[Fighter]):
				ring_ok = ring_ok and absf(_flat(f.global_position, t.global_position) - 3.5) < 0.6
	_check(most == 3 and ring_ok, "three illusions and the real one in a ring round you")
	_run(d, 60)
	_check(_count(&"hit", 1) == 1, "only one of the four lunges hits (%d)" % _count(&"hit", 1))
	_check(_illusions(d).is_empty(), "and the illusions go with the attack")
	var d2 := _match(PHANTOM, &"brawler", 5.0)
	var p2 := d2.fighter_for_slot(0)
	var t2 := d2.fighter_for_slot(1)
	p2.ki = p2.ki_max()
	_special(d2, 0, 1.0)
	for i in 80:
		d2.step()
		if _illusions(d2).size() == 3:
			break
	t2.target = p2
	t2.global_position = p2.global_position + p2._fwd() * 1.5
	t2._face_toward(p2, PI)
	_press(d2, 1, B.LIGHT)
	_run(d2, 16)
	_check(_count(&"hit", 0) >= 1 and _illusions(d2).is_empty() and _count(&"hit", 1) == 0,
		"hit the real one first and it all ends")


# 13. Will-o'-wisps: three slow flames bending in to the target
func _test_wisps() -> void:
	var d := _match(PHANTOM, &"brawler", 7.0)
	var p := d.fighter_for_slot(0)
	var t := d.fighter_for_slot(1)
	p.ki = p.ki_max()
	_special(d, 0, 0.0)
	_run(d, 45)
	_check(d.entities.size() == 3, "three wisps (%d)" % d.entities.size())
	_check(p.current_state_name() != &"attack", "it is free to move in while they fly")
	p.global_position = Vector3(0, 0, 14)
	var hits0 := _count(&"hit", 1)
	t.global_position += Vector3(2.0, 0, 0)
	_run(d, 200)
	_check(_count(&"hit", 1) > hits0, "they follow a target that moved (%d hits)" % (_count(&"hit", 1) - hits0))


# 14. Vanishing act: gone two seconds, a shadow first, one huge slash
func _test_vanishing_act() -> void:
	var d := _match(PHANTOM, &"brawler", 8.0)
	var p := d.fighter_for_slot(0)
	var t := d.fighter_for_slot(1)
	p.ki = p.ki_max()
	var hp0 := t.health
	_special(d, 0, -1.0)
	var gone := 0
	var warned := 0
	var spot := Vector3.ZERO
	for i in 260:
		d.step()
		if p.is_vanished() and d.world_freeze == 0:
			gone += 1
			if p.reappear_spot() != null:
				warned += 1
				spot = p.reappear_spot()
		elif gone > 0 and warned > 0:
			_check(_flat(p.global_position, spot) < 0.3, "it comes out where the shadow was")
			break
	_check(gone >= 115 and gone <= 125, "gone for two seconds (%d frames)" % gone)
	_check(warned >= 30 and warned < 50, "the shadow gives the last %d frames away" % warned)
	_run(d, 40)
	_check(_count(&"hit", 1) == 1 and hp0 - t.health > 50.0, "the slash lands on who stood there (%.0f)" % (hp0 - t.health))


# 15. Shadow first: a teleport shows its spot as well
func _test_shadow_first() -> void:
	var d := _match()
	var p := d.fighter_for_slot(0)
	p.ki = p.ki_max()
	_press(d, 1, B.LIGHT)
	var spot: Variant = null
	for i in 40:
		d.step()
		if p.is_vanished():
			spot = p.reappear_spot()
		elif spot != null:
			break
	_check(spot != null and _flat(spot, p.global_position) < 0.4, "a veil's shadow is where it reappears")
	_check(p.reappear_spot() == null and d.fighter_for_slot(1).reappear_spot() == null, "none while standing")


# 16. CPU: veils, lashes from range, blinks, recharges when dry
func _test_cpu() -> void:
	var d := _match(PHANTOM, &"brawler", 3.6, 7)
	var p := d.fighter_for_slot(0)
	p.ki = p.ki_max()
	var s1 := d.sources[1] as ScriptedInput
	var pokes := 0
	var last := &""
	for i in 2400:
		if i % 40 == 0:
			s1.press_at_tick(d.tick + 1, B.LIGHT, 2)
		d.step()
		var m := p.current_move()
		var id := m.id if m != null and p.current_state_name() == &"attack" else &""
		if id != last and id in [&"dragon_phantom_whip_tail", &"dragon_phantom_tail_snare", &"dragon_phantom_blink_strike"]:
			pokes += 1
		last = id
		d.fighter_for_slot(1).health = 600.0
	_check(_count(&"veil", 0) > 0, "the phantom CPU veils (%d)" % _count(&"veil", 0))
	_check(pokes > 0, "and uses its tail / blinks (%d)" % pokes)
	var d2 := _match(PHANTOM, &"brawler", 7.0, 7)
	var p2 := d2.fighter_for_slot(0)
	p2.ki = 10.0
	var charged := false
	for i in 400:
		d2.step()
		charged = charged or p2.current_state_name() == &"charge"
		if charged:
			break
	_check(charged, "dry, it charges ki")


# 17. Drawn: no shadow and no glint on an illusion, half a mask when Unmasked
func _test_visuals() -> void:
	var d := _match(PHANTOM, &"brawler", 4.0)
	var p := d.fighter_for_slot(0)
	p._queue_illusion(Vector3(2, 0, 2), 0.0, false)
	_run(d, 3)
	var ill := _illusions(d)[0]
	var pv := p.get_node("Visual") as FighterVisual
	var iv := ill.get_node("Visual") as FighterVisual
	pv._process(0.016)
	iv._process(0.016)
	_check(pv._shadow.visible and not iv._shadow.visible, "the illusion casts no shadow")
	_check(pv._mask_glint != null and iv._mask_glint == null, "only the real mask glints")
	var glow: Variant = (iv._mat as ShaderMaterial).get_shader_parameter(&"glow_energy")
	_check(ill.is_invulnerable() and float(glow) == 0.0, "a forming illusion doesn't glow (that would give it away)")
	_check(pv._plate_mask == 0, "the mask is whole")
	_unmask(p)
	d.step()
	pv._process(0.016)
	iv._process(0.016)
	_check(pv._plate_mask == FighterVisual.MASK_HALF and iv._plate_mask == FighterVisual.MASK_HALF,
		"Unmasked, half of it is gone (on the illusions too)")


# 18. A third fighter's hit on its throw, or on it held, isn't veiled; HUD lists skip illusions
func _test_team_fights() -> void:
	for held: bool in [false, true]:
		var d := _match(PHANTOM, &"brawler", 1.2, -1, {}, true)
		var p := d.fighter_for_slot(0)
		var c := d.fighter_for_slot(2)
		p.ki = p.ki_max()
		c.global_position = p.global_position + Vector3(1.3, 0.0, 0.0)
		c.target = p
		c._face_toward(p, PI)
		_press(d, 1 if held else 0, B.THROW)
		var want := &"thrown" if held else &"throw"
		for i in 20:
			if p.current_state_name() == want:
				break
			d.step()
		_check(p.current_state_name() == want, "(the phantom is in %s)" % want)
		c._start_move_id(c.def.light_string[0])
		_run(d, c.current_move().startup + 3)
		_check(_count(&"lock_broken") == 1 and _count(&"veil") == 0 and _count(&"hit", 0) == 1,
			"a third fighter's jab lands on it in %s, no veil" % want)
	var d2 := _match(PHANTOM, &"brawler", 4.0)
	var p2 := d2.fighter_for_slot(0)
	p2._queue_illusion(Vector3(2, 0, 2), 0.0, false)
	_run(d2, 2)
	var solo: Array[int] = [0]
	_check(_illusions(d2).size() == 1 and MatchHud.team_slots(d2, 0) == solo, "the winner banner doesn't name illusions")
	var h := CoopViewHud.new()
	h.director = d2
	h.fighter = p2
	_check(h.teammates().is_empty(), "nor are they drawn as partners")
	h.free()


# 19. Any fighter: an air smash whose target went down comes out behind it, not inside
func _test_air_smash_anchor_down() -> void:
	var d := _match(&"brawler", &"brawler", 4.0, -1, {}, true)  # a third keeps the round going
	var a := d.fighter_for_slot(0)
	var t := d.fighter_for_slot(1)
	a._tp_anchor_slot = 1
	a._enter_teleport(Fighter.TeleportKind.AIR_SMASH)
	_run(d, 2)
	t.health = 0.0
	t._enter_ko(Vector3.ZERO)
	for i in 40:
		d.step()
		if _count(&"reappear", 0) > 0:
			break
	_check(a.current_state_name() == &"idle"
			and absf(_flat(a.global_position, t.global_position) - a.tuning.teleport_behind_distance) < 0.15,
		"a failed air smash reappears behind the body (%.2f m)" % _flat(a.global_position, t.global_position))


# 20. A co-op enemy phantom with scaled health: its illusions show the same bar
func _test_scaled_enemy_illusion() -> void:
	for c in get_children():
		remove_child(c)
		c.free()
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.COOP)
	cfg.rng_seed = 3
	cfg.players.clear()
	var ps := PlayerSlotConfig.new()
	ps.character_id = &"brawler"
	cfg.players.append(ps)
	cfg.coop = CoopConfig.new()
	cfg.coop.enemy_count = 1
	cfg.coop.enemy_character = PHANTOM
	cfg.coop.enemy_health_percent = 50
	var d := MatchDirector.new()
	d.auto_step = false
	d.source_factory = func(_p: PlayerSlotConfig) -> InputSource: return ScriptedInput.new()
	add_child(d)
	d.setup(cfg)
	var foe: Fighter = null
	for i in 900:
		d.step()
		for f in d.fighters:
			if f.team == CoopRun.ENEMY_TEAM and f.def.id == PHANTOM and not f.is_entering():
				foe = f
		if foe != null:
			break
	if not _check(foe != null, "(a phantom comes in as a co-op enemy)"):
		return
	foe._queue_illusion(foe.global_position + Vector3(2, 0, 0), 0.0, false)
	_run(d, 2)
	var ils := _illusions(d)
	_check(ils.size() == 1 and is_equal_approx(ils[0].health_ratio(), foe.health_ratio()),
		"at 50% enemy health its illusion's bar matches its own")


# 21. Save/load round trips through every new state
# Against the Warden: no veil out of its ice, a chilled phantom's illusions
# look as cold as it does, and its wisps come home off the shield
func _test_against_warden() -> void:
	const WARDEN := &"dragon_warden"
	var d := _match(PHANTOM, WARDEN)
	var p := d.fighter_for_slot(0)
	p.ki = p.ki_max()
	p._freeze()
	_press(d, 1, B.LIGHT)
	_run(d, 16)
	_check(_count(&"veil") == 0 and _count(&"ice_shatter", 0) == 1, "frozen, it can't veil: the hit shatters the ice")
	var d2 := _match(PHANTOM, WARDEN)
	var p2 := d2.fighter_for_slot(0)
	_unmask(p2)
	p2._add_frost(50)
	p2._leave_illusions(d2.fighter_for_slot(1), 0.0)
	_run(d2, 3)
	var same := not _illusions(d2).is_empty()
	for f in _illusions(d2):
		same = same and f.frost() == p2.frost() and p2.frost() > 0
	_check(same, "its illusions are as frosted as it is")
	var d3 := _match(PHANTOM, WARDEN, 7.0)
	var p3 := d3.fighter_for_slot(0)
	p3.ki = p3.ki_max()
	(d3.sources[1] as ScriptedInput).press_at_tick(d3.tick + 1, B.GUARD, 300)
	_special(d3, 0, 0.0)
	for i in 200:
		d3.step()
		if _count(&"ki_reflect", 1) > 0:
			break
	var back: KiBlast = null
	for e in d3.entities:
		if e is KiBlast and (e as KiBlast).caster == d3.fighter_for_slot(1):
			back = e
	if _check(back != null and back._home_slot == 0, "a wisp off the shield homes on the phantom"):
		_round_trip(d3, 90, "with a wisp sent back")


func _test_round_trips() -> void:
	var d := _match()
	var p := d.fighter_for_slot(0)
	_unmask(p)
	p.ki = p.ki_max()
	_press(d, 1, B.LIGHT)
	_round_trip(d, 40, "across a veil leaving illusions")
	_round_trip(d, 60, "with illusions out")
	_check(_illusions(d).size() > 0, "(illusions alive)")
	var before := d.save_state().duplicate(true)
	_run(d, Tuning.boss.illusion_lifetime_frames + 10)
	_check(_illusions(d).is_empty(), "(illusions gone)")
	d.load_state(before)
	_check(_illusions(d).size() > 0, "a rollback brings popped illusions back")
	var d2 := _match(PHANTOM, &"brawler", 5.0)
	d2.fighter_for_slot(0).ki = 500.0
	_special(d2, 0, 1.0)
	_run(d2, 20)
	_round_trip(d2, 90, "through Hall of mirrors")
	var d3 := _match(PHANTOM, &"brawler", 7.0)
	d3.fighter_for_slot(0).ki = 500.0
	_special(d3, 0, 0.0)
	_run(d3, 60)
	_check(d3.entities.size() == 3, "(wisps in flight)")
	_round_trip(d3, 90, "with wisps homing")
	var d4 := _match(PHANTOM, &"brawler", 1.2)
	_press(d4, 0, B.THROW)
	for i in 60:
		d4.step()
		if d4.fighter_for_slot(0).is_vanished():
			break
	_check(d4.fighter_for_slot(0).is_vanished(), "(mid Cloak drag)")
	_round_trip(d4, 60, "mid Cloak drag")
	var d5 := _match(PHANTOM, &"brawler", 7.0)
	_unmask(d5.fighter_for_slot(0))
	d5.fighter_for_slot(0).ki = 500.0
	_special(d5, 0, -1.0)
	_run(d5, 120)
	_round_trip(d5, 120, "mid Vanishing act")
	var d6 := _match(PHANTOM, &"brawler", 3.0, 7)
	_unmask(d6.fighter_for_slot(0))
	_run(d6, 200)
	_round_trip(d6, 200, "in a CPU fight, Unmasked")


func _round_trip(d: MatchDirector, frames: int, label: String) -> void:
	var snap := d.save_state().duplicate(true)
	_run(d, frames)
	var a := StateHash.of(d)
	d.load_state(snap.duplicate(true))
	_run(d, frames)
	_check(a == StateHash.of(d), "save/load round trip %s gives the same hash" % label)
