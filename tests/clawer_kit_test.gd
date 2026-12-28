extends Node
## Story general kit test: Clawer "the raider" (`dragon_clawer`,
## docs/story_generals_kits.md §4.3, §5, §6). Proves the Rend skill (guard
## shred, frenzy: gain, cooling, reset by a perfect dodge or a knockdown,
## faster startups, string gates; thin skin), the signature moves and
## specials (Twitch feint, Pounce into the maul, Tail reaper, Cross-up,
## Crosswind, Flay's frenzy gate and ki tear), the Feral turn, shop
## exclusion, the CPU's verbs and the save/load round trip.
##   godot --headless res://tests/clawer_kit_test.tscn

const B := InputFrame.Btn

var _failures := 0
var _events: Array[Array] = []


func _ready() -> void:
	var tests: Array[Callable] = [
		_test_def_and_shop,
		_test_guard_shred,
		_test_frenzy_gain_and_cooling,
		_test_frenzy_knockdown_reset,
		_test_frenzy_speeds_startups,
		_test_frenzy_gates_string,
		_test_perfect_dodge_reset,
		_test_twitch_feint,
		_test_pounce_and_maul,
		_test_cross_up,
		_test_crosswind,
		_test_flay,
		_test_feral_turn,
		_test_cpu_personality,
		_test_rollback_and_save_load,
	]
	for t in tests:
		t.call()
	print("CLAWER KIT TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _match(c0: StringName = &"dragon_clawer", c1: StringName = &"brawler", dist: float = 1.6,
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
	for i in 12:
		d.step()
	return d


func _count(kind: StringName, slot: int = -1) -> int:
	var n := 0
	for e in _events:
		if e[0] == kind and (slot < 0 or e[1].get("slot", -1) == slot):
			n += 1
	return n


static func _press(s: ScriptedInput, tick: int, btn: int, v: Vector2 = Vector2.ZERO, held: int = 2) -> void:
	s.stick_at_tick(tick, tick + held, v)
	s.press_at_tick(tick, btn, held)


func _run(d: MatchDirector, frames: int) -> void:
	for i in frames:
		d.step()


## Slot `slot` holds GUARD for `frames` ticks from the next one.
static func _guard(d: MatchDirector, slot: int, frames: int) -> void:
	(d.sources[slot] as ScriptedInput).press_at_tick(d.tick + 1, B.GUARD, frames)


## Slot `slot` fires a super (CHARGE held, HEAVY, stick `y`: 1 super1, 0 super2, -1 ultimate).
static func _special(d: MatchDirector, slot: int, y: float) -> void:
	var s := d.sources[slot] as ScriptedInput
	var t := d.tick + 1
	s.stick_at_tick(t, t + 6, Vector2(0, y))
	s.press_at_tick(t, B.CHARGE, 4)
	s.press_at_tick(t + 1, B.HEAVY, 2)


## Ids of the moves `f` plays over the next `frames` ticks, in order.
func _moves_seen(d: MatchDirector, f: Fighter, frames: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for i in frames:
		d.step()
		var m := f.current_move()
		if f.current_state_name() == &"attack" and m != null and (out.is_empty() or out[-1] != m.id):
			out.append(m.id)
	return out


# 1. Def, skill, roles, the rakes' data, shop teaches only Tail reaper and Pounce
func _test_def_and_shop() -> void:
	var def := CharacterRegistry.load_def(&"dragon_clawer")
	_check(def.has_skill(&"rend"), "clawer has the rend skill")
	_check(def.heavy_high == &"dragon_clawer_pounce" and def.heavy_low == &"dragon_clawer_tail_reaper"
			and def.dash_attack == &"dragon_clawer_cross_up" and def.super1 == &"dragon_clawer_raptor_rake"
			and def.super2 == &"dragon_clawer_crosswind" and def.ultimate == &"dragon_clawer_flay",
			"clawer's signature moves fill their roles")
	var jab2 := def.move(&"dragon_clawer_jab2")
	var hook := def.move(&"dragon_clawer_hook")
	_check(hook.startup >= jab2.startup + 6, "the third rake comes late (startup %d vs %d)" % [hook.startup, jab2.startup])
	_check(&"dragon_clawer_twitch" in def.move(&"dragon_clawer_jab1").cancel_into
			and def.move(&"dragon_clawer_twitch").feint_sway, "the rakes cancel into the Twitch feint")
	var stats: Dictionary = def.stat_overrides
	_check(is_equal_approx(float(stats.get("knockback_taken_mult", 0.0)), 1.0),
		"thin skin: full knockback (the only general without a discount)")
	var bad := StoryBuild.empty()
	bad["loadout"] = {"dash_attack": "dragon_clawer/dragon_clawer_cross_up"}
	_check(StoryBuild.from_dict(bad) == null, "a build with an exclusive Clawer move is rejected")
	var base := StoryBuild.all_role_moves()
	var added: Array[String] = []
	for r in StoryBuild.all_role_moves([&"dragon_clawer"]):
		if not base.has(r):
			added.append(r)
	added.sort()
	var want: Array[String] = ["dragon_clawer/dragon_clawer_pounce", "dragon_clawer/dragon_clawer_tail_reaper"]
	_check(added == want, "beating the clawer teaches ONLY Pounce & Tail reaper (%s)" % str(added))
	var d := _match(&"brawler", &"brawler", 1.6, -1, {"heavy_low": want[1]})
	var dummy := d.fighter_for_slot(1)
	var hp0 := dummy.health
	_press(d.sources[0] as ScriptedInput, d.tick + 1, B.HEAVY, Vector2(0, -1))
	_run(d, 45)
	_check(dummy.health < hp0 and dummy.current_state_name() in [&"knockdown", &"wakeup"],
		"a Brawler with the taught Tail reaper sweeps a dummy down (%s)" % dummy.current_state_name())


# 2. Guard shred: a guarded rake is a steep ki guard; at 0 ki the guard crashes
func _test_guard_shred() -> void:
	var d := _match()
	var p := d.fighter_for_slot(1)
	var c := d.fighter_for_slot(0)
	p.ki = 100.0
	_guard(d, 1, 60)
	_run(d, 4)
	_press(d.sources[0] as ScriptedInput, d.tick + 1, B.LIGHT)
	var before := p.ki
	var drained := 0.0
	for i in 20:
		before = p.ki
		d.step()
		if _count(&"hit", 1) == 1:
			drained = before - p.ki
			break
	var jab := c.def.move(&"dragon_clawer_jab1")
	_check(absf(drained - jab.guard_ki_cost) < 1.0, "a guarded rake drains %.1f ki (cost %.1f)" % [drained, jab.guard_ki_cost])
	var brawler_jab := CharacterRegistry.load_def(&"brawler").move(&"brawler_jab1")
	_check(brawler_jab.guard_results[0] == MoveData.GuardResult.PLAIN, "(a Brawler jab is a plain guard)")
	_run(d, 50)
	var d2 := _match()
	var p2 := d2.fighter_for_slot(1)
	p2.ki = 5.0
	_guard(d2, 1, 60)
	_run(d2, 4)
	_press(d2.sources[0] as ScriptedInput, d2.tick + 1, B.LIGHT)
	_run(d2, 20)
	_check(_count(&"guard_break", 1) == 1, "at no ki left a guarded rake crashes the guard")


# 3. Frenzy: +1 per clean hit; cools after a delay without one
func _test_frenzy_gain_and_cooling() -> void:
	var d := _match()
	var c := d.fighter_for_slot(0)
	_check(c.frenzy() == 0 and c.frenzy_max() == Tuning.boss.frenzy_max, "frenzy starts empty (cap %d)" % c.frenzy_max())
	var s := d.sources[0] as ScriptedInput
	for k in 3:
		_press(s, d.tick + 1 + k * 12, B.LIGHT)
	_run(d, 40)
	_check(c.frenzy() >= 2 and _count(&"frenzy_up", 0) == c.frenzy(),
		"landed rakes raise frenzy (%d after the string)" % c.frenzy())
	var f0 := c.frenzy()
	_run(d, Tuning.boss.frenzy_cool_delay_frames - 10)
	_check(c.frenzy() == f0, "it holds through the cooling delay")
	_run(d, 10 + Tuning.boss.frenzy_cool_per_frames + 2)
	_check(c.frenzy() == f0 - 1, "then cools a point at a time (%d -> %d)" % [f0, c.frenzy()])
	_run(d, Tuning.boss.frenzy_cool_per_frames * Tuning.boss.frenzy_max + 10)
	_check(c.frenzy() == 0, "down to nothing")
	var b := d.fighter_for_slot(1)
	_check(b.frenzy() == 0 and b.frenzy_max() == 0, "a fighter without rend has no frenzy")


# 4. A knockdown puts frenzy out
func _test_frenzy_knockdown_reset() -> void:
	var d := _match()
	var c := d.fighter_for_slot(0)
	c._frenzy = 5
	_press(d.sources[1] as ScriptedInput, d.tick + 1, B.HEAVY, Vector2(0, -1))
	_run(d, 30)
	_check(c.frenzy() == 0 and _count(&"frenzy_reset", 0) == 1, "knocked down (sweep), its frenzy resets")


# 5. Frenzy speeds startups (not active frames)
func _test_frenzy_speeds_startups() -> void:
	var d := _match(&"dragon_clawer", &"brawler", 9.0)
	var c := d.fighter_for_slot(0)
	var slow := _startup_frames(d, c, &"dragon_clawer_tail_reaper")
	c._frenzy = Tuning.boss.frenzy_max
	var fast := _startup_frames(d, c, &"dragon_clawer_tail_reaper")
	var m := c.def.move(&"dragon_clawer_tail_reaper")
	_check(slow == m.startup and fast < slow and fast >= roundi(m.startup * 0.6),
		"at full frenzy the Tail reaper's startup shrinks (%d -> %d frames)" % [slow, fast])


## Ticks from starting `id` until its first active frame.
func _startup_frames(d: MatchDirector, f: Fighter, id: StringName) -> int:
	f._start_move_id(id)
	var n := 0
	while f.attack_phase() == 0 and n < 200:
		d.step()
		n += 1
	_run(d, 80)
	f._frenzy = 0
	return n


# 6. The rake string's tail is frenzy-gated
func _test_frenzy_gates_string() -> void:
	var d := _match()
	var c := d.fighter_for_slot(0)
	var hook := c.def.move(&"dragon_clawer_hook")
	var kick := c.def.move(&"dragon_clawer_kick")
	c._frenzy = kick.min_frenzy - 1
	_check(c._pick_cancel(hook, B.LIGHT) == &"", "below %d frenzy the third rake ends the string" % kick.min_frenzy)
	c._frenzy = kick.min_frenzy
	_check(c._pick_cancel(hook, B.LIGHT) == kick.id, "with it, the fourth rake follows")
	var ender := c.def.move(&"dragon_clawer_ender")
	c._frenzy = ender.min_frenzy - 1
	_check(c._pick_cancel(kick, B.LIGHT) == &"", "the fifth needs %d" % ender.min_frenzy)
	c._frenzy = ender.min_frenzy
	_check(c._pick_cancel(kick, B.LIGHT) == ender.id, "and comes with it")


# 7. A perfect dodge on its strike resets frenzy and leaves it reeling
func _test_perfect_dodge_reset() -> void:
	var d := _match()
	var c := d.fighter_for_slot(0)
	c._frenzy = 4
	_press(d.sources[0] as ScriptedInput, d.tick + 1, B.LIGHT)
	var jab := c.def.move(&"dragon_clawer_jab1")
	(d.sources[1] as ScriptedInput).flick(d.tick + jab.startup - 1, InputFrame.Dodge.BACK)
	var reeled := 0
	for i in 80:
		d.step()
		if c.current_state_name() == &"guard_break":
			reeled += 1
	_check(_count(&"perfect_dodge", 1) == 1, "the Brawler perfect-dodges the rake")
	_check(c.frenzy() == 0 and _count(&"frenzy_reset", 0) == 1, "its frenzy resets")
	_check(reeled >= Tuning.boss.rend_perfect_dodge_stagger_frames - 4,
		"and it reels open (%d frames)" % reeled)


# 8. Twitch: BLAST mid-string feints into a sway, no hit
func _test_twitch_feint() -> void:
	var d := _match()
	var c := d.fighter_for_slot(0)
	var p := d.fighter_for_slot(1)
	_guard(d, 1, 80)
	_run(d, 4)
	var s := d.sources[0] as ScriptedInput
	_press(s, d.tick + 1, B.LIGHT)
	_press(s, d.tick + 9, B.BLAST)
	var swayed := false
	for i in 40:
		d.step()
		swayed = swayed or (c.current_state_name() == &"dodge"
			and c.dodge_direction() in [InputFrame.Dodge.LEFT, InputFrame.Dodge.RIGHT])
	_check(_count(&"feint", 0) == 1 and swayed, "the rake feints (Twitch) into a side sway")
	_check(_count(&"hit", 1) == 1 and _count(&"ki_blast", 0) == 0,
		"only the first rake touched the guard; no ki blast came out")
	_check(p.current_state_name() in [&"guard", &"guard_stun", &"idle"], "the guard was never hit by the feint")


# 9. Pounce: from mid range it leaps onto your spot, then mauls on a hit
func _test_pounce_and_maul() -> void:
	var d := _match(&"dragon_clawer", &"brawler", 5.0)
	var c := d.fighter_for_slot(0)
	var p := d.fighter_for_slot(1)
	var hp0 := p.health
	_press(d.sources[0] as ScriptedInput, d.tick + 1, B.HEAVY, Vector2(0, 1))
	var max_y := 0.0
	var seen: Array[StringName] = []
	for i in 80:
		d.step()
		max_y = maxf(max_y, c.global_position.y)
		var m := c.current_move()
		if m != null and c.current_state_name() == &"attack" and (seen.is_empty() or seen[-1] != m.id):
			seen.append(m.id)
	_check(not seen.is_empty() and seen[0] == &"dragon_clawer_pounce" and _count(&"ki_blast", 0) == 0,
		"HEAVY + forward at 5 m is the Pounce, not a ki blast (%s)" % str(seen))
	_check(max_y > 0.8, "it leaps (%.2f m up)" % max_y)
	_check(&"dragon_clawer_maul_3" in seen, "a landed pounce goes into the maul (%s)" % str(seen))
	_check(p.health < hp0 and _count(&"knockdown", 1) >= 1, "and the maul knocks the target down")


# 10. Cross-up: runs through you, turns, slashes your back past your guard
func _test_cross_up() -> void:
	var d := _match(&"dragon_clawer", &"brawler", 3.0)
	var c := d.fighter_for_slot(0)
	var p := d.fighter_for_slot(1)
	var m := c.def.move(c.def.dash_attack)
	_guard(d, 1, 80)
	_run(d, 3)
	var side0 := signf(c.global_position.z - p.global_position.z)
	c._start_move_id(c.def.dash_attack)
	var passed := false
	for i in m.lunge_start + 2:
		d.step()
		passed = passed or c.is_dashing_through()
	_run(d, m.lunge_frames)
	var side1 := signf(c.global_position.z - p.global_position.z)
	_check(passed and side1 == -side0, "it runs through the target to the far side")
	var to := p.global_position - c.global_position
	to.y = 0.0
	_check(c._fwd().dot(to.normalized()) > 0.9, "and turns to face it")
	_run(d, 20)
	_check(_count(&"hit", 1) >= 1 and _count(&"knockdown", 1) == 1,
		"the slash from behind goes past the guard and knocks it down")


# 11. Crosswind: three passes in a row, through the target each time
func _test_crosswind() -> void:
	var d := _match(&"dragon_clawer", &"brawler", 5.0)
	var c := d.fighter_for_slot(0)
	var p := d.fighter_for_slot(1)
	c.ki = c.ki_max()
	_special(d, 0, 0.0)
	var seen := _moves_seen(d, c, 140)
	_check(seen.slice(0, 3) == [&"dragon_clawer_crosswind", &"dragon_clawer_crosswind_2", &"dragon_clawer_crosswind_3"],
		"Crosswind chains its three passes (%s)" % str(seen))
	_check(_count(&"dash_through", 0) == 3, "each one runs through (%d)" % _count(&"dash_through", 0))
	_check(_count(&"hit", 1) >= 2 and p.current_state_name() in [&"knockdown", &"wakeup", &"idle"],
		"the passes hit (%d) and the last knocks down" % _count(&"hit", 1))
	# A dodge flicked mid-Crosswind doesn't cut the passes short.
	var d2 := _match(&"dragon_clawer", &"brawler", 5.0)
	var c2 := d2.fighter_for_slot(0)
	c2.ki = c2.ki_max()
	_special(d2, 0, 0.0)
	var s := d2.sources[0] as ScriptedInput
	for k in 12:
		s.flick(d2.tick + 20 + k * 3, InputFrame.Dodge.BACK)
	var seen2 := _moves_seen(d2, c2, 140)
	_check(&"dragon_clawer_crosswind_3" in seen2, "buffered dodges don't cancel Crosswind's passes (%s)" % str(seen2))
	# The Cross-up on a target by the rim still runs past it.
	var d3 := _match(&"dragon_clawer", &"brawler", 3.0)
	var c3 := d3.fighter_for_slot(0)
	var p3 := d3.fighter_for_slot(1)
	var rim := d3.arena_radius - p3.tuning.body_radius
	p3.global_position = Vector3(0.0, 0.0, -rim)
	c3.global_position = Vector3(0.0, 0.0, -rim + 3.0)
	_run(d3, 2)
	c3._start_move_id(c3.def.dash_attack)
	var m3 := c3.def.move(c3.def.dash_attack)
	_run(d3, m3.lunge_start + m3.lunge_frames + 1)
	var off := c3.global_position - p3.global_position
	off.y = 0.0
	_check(off.length() > c3.tuning.body_radius and off.dot(Vector3(0, 0, 1)) < 0.5,
		"a Cross-up on a target at the rim ends beside / past it (%.2f m off, %.2f along)"
		% [off.length(), off.dot(Vector3(0, 0, 1))])


# 12. Flay: needs half frenzy; tears ki and fills frenzy on a hit
func _test_flay() -> void:
	var d := _match(&"dragon_clawer", &"brawler", 1.8)
	var c := d.fighter_for_slot(0)
	var p := d.fighter_for_slot(1)
	var flay := c.def.move(c.def.ultimate)
	c.ki = c.ki_max()
	c._frenzy = flay.min_frenzy - 1
	_special(d, 0, -1.0)
	_run(d, 8)
	_check(c.ki == c.ki_max() and _count(&"ultimate_start", 0) == 0,
		"below %d frenzy Flay doesn't come out (no ki spent)" % flay.min_frenzy)
	_run(d, 20)
	c._frenzy = flay.min_frenzy
	c._frenzy_idle = 0
	p.ki = 300.0
	_special(d, 0, -1.0)
	_run(d, 90)
	_check(_count(&"ultimate_start", 0) == 1, "with it, Flay starts")
	var hits := _count(&"ki_torn", 0)
	_check(hits >= 2, "its slashes tear ki on hit (%d)" % hits)
	var torn := hits * flay.ki_drain_bars_on_hit * p.tuning.ki_bar_size
	_check(p.ki <= 300.0 - torn + p.tuning.ki_bar_size * 0.5, "the target lost about %.0f ki (%.0f left)" % [torn, p.ki])
	_check(c.frenzy() == Tuning.boss.frenzy_max, "and its frenzy fills (%d)" % c.frenzy())


# 13. Feral: frenzy stops cooling; a whiffed pounce recovers twice as long
func _test_feral_turn() -> void:
	var d0 := _match(&"dragon_clawer", &"brawler", 14.0)
	var whiff0 := _attack_frames(d0, d0.fighter_for_slot(0), &"dragon_clawer_pounce")
	var d := _match()
	var c := d.fighter_for_slot(0)
	c.health = c.tuning.max_health * 0.5 + 1.0
	_press(d.sources[1] as ScriptedInput, d.tick + 1, B.LIGHT)
	_run(d, 20)
	_check(c.boss_phase == 1 and c.is_feral(), "the mid-fight turn makes it Feral")
	_run(d, Tuning.boss.boss_phase_transition_frames + 10)
	c._frenzy = 4
	_run(d, Tuning.boss.frenzy_cool_delay_frames + Tuning.boss.frenzy_cool_per_frames * 6)
	_check(c.frenzy() == 4, "Feral: frenzy no longer cools (%d)" % c.frenzy())
	c._frenzy = 0
	d.fighter_for_slot(1).global_position = c.global_position + Vector3(0.0, 0.0, -14.0)
	_run(d, 2)
	var whiff1 := _attack_frames(d, c, &"dragon_clawer_pounce")
	var m := c.def.move(&"dragon_clawer_pounce")
	var extra := roundi(m.recovery * (Tuning.boss.feral_whiff_recovery_mult - 1.0))
	_check(whiff1 == whiff0 + extra, "a whiffed pounce recovers %d frames longer (%d -> %d)" % [extra, whiff0, whiff1])


## Frames `f` spends in move `id`, started at once.
func _attack_frames(d: MatchDirector, f: Fighter, id: StringName) -> int:
	f._start_move_id(id)
	var n := 0
	while f.current_state_name() == &"attack" and n < 400:
		d.step()
		n += 1
	_run(d, 10)
	return n


# 14. CPU: feints a guarding target, dodges rather than guards
func _test_cpu_personality() -> void:
	var d := _match(&"dragon_clawer", &"brawler", 1.6, 7)
	var c := d.fighter_for_slot(0)
	c._frenzy = 0
	# A reactor: guards whenever it sees the clawer attacking.
	var s0 := d.sources[1] as ScriptedInput
	for i in 3600:
		if c.current_state_name() == &"attack":
			s0.press_at_tick(d.tick + 1, B.GUARD, 12)
		d.step()
		d.fighter_for_slot(1).health = 600.0  # a minute of it, no KO
	_check(_count(&"feint", 0) > 0, "against a defender reacting to its strikes the clawer CPU feints (%d)"
		% _count(&"feint", 0))
	var d2 := _match(&"dragon_clawer", &"brawler", 1.8, 7)
	var c2 := d2.fighter_for_slot(0)
	var s1 := d2.sources[1] as ScriptedInput
	var dodges := 0
	var guards := 0
	var last := &""
	for i in 900:
		if i % 16 == 0:
			s1.press_at_tick(d2.tick + 1, B.LIGHT, 2)
		d2.step()
		var st := c2.current_state_name()
		if st != last:
			if st == &"dodge":
				dodges += 1
			elif st == &"guard":
				guards += 1
		last = st
		if c2.is_feral():
			break
	_check(dodges > 0 and guards == 0, "against strikes it dodges and never guards (%d dodges, %d guards)"
		% [dodges, guards])
	var d3 := _match(&"dragon_clawer", &"brawler", 5.0, 7)
	var c3 := d3.fighter_for_slot(0)
	var pounced := false
	for i in 900:
		d3.step()
		var m := c3.current_move()
		pounced = pounced or (m != null and m.id == &"dragon_clawer_pounce")
		if pounced:
			break
	_check(pounced, "from mid range it pounces")


# 15. Save/load round trips: frenzy cooling, mid dash-through, mid-pounce, Feral whiff
func _test_rollback_and_save_load() -> void:
	var d := _match()
	var c := d.fighter_for_slot(0)
	c._frenzy = 5
	c._frenzy_idle = Tuning.boss.frenzy_cool_delay_frames - 5
	_round_trip(d, 60, "with frenzy cooling")
	var snap := d.save_state()
	var fr := c.frenzy()
	d.load_state(snap.duplicate(true))
	_check(d.fighter_for_slot(0).frenzy() == fr, "frenzy survives save/load")
	var d2 := _match(&"dragon_clawer", &"brawler", 3.0)
	var c2 := d2.fighter_for_slot(0)
	c2._start_move_id(c2.def.dash_attack)
	_run(d2, 6)
	_check(c2.is_dashing_through(), "mid dash-through at the snapshot")
	_round_trip(d2, 40, "mid Cross-up")
	var d3 := _match(&"dragon_clawer", &"brawler", 5.0)
	var c3 := d3.fighter_for_slot(0)
	c3._start_move_id(c3.def.heavy_high)
	_run(d3, 16)
	_check(c3.global_position.y > 0.3, "mid-pounce at the snapshot")
	_round_trip(d3, 60, "mid-Pounce")
	var d4 := _match(&"dragon_clawer", &"brawler", 14.0)
	var c4 := d4.fighter_for_slot(0)
	c4.boss_phase = 1
	c4._start_move_id(c4.def.heavy_high)
	_run(d4, 34)
	_check(c4._recovery_extra > 0, "a Feral whiff's extra recovery at the snapshot")
	_round_trip(d4, 50, "through a Feral whiff")
	var d5 := _match(&"dragon_clawer", &"brawler", 5.0)
	var c5 := d5.fighter_for_slot(0)
	c5._start_move_id(c5.def.super2)
	_run(d5, 30)
	_round_trip(d5, 60, "mid-Crosswind")


func _round_trip(d: MatchDirector, frames: int, label: String) -> void:
	var snap := d.save_state().duplicate(true)
	_run(d, frames)
	var a := StateHash.of(d)
	d.load_state(snap.duplicate(true))
	_run(d, frames)
	_check(a == StateHash.of(d), "save/load round trip %s gives the same hash" % label)
