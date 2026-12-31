extends Node
## Story general kit test: Grappler "the clinch" (`dragon_grappler`,
## docs/story_generals_kits.md §4.1, §5, §6). Proves every exclusive skill rule,
## signature move, special, the Heel turn, the Belt lasso, shop
## exclusion, CPU personality verbs, and rollback/save-load determinism.
##   godot --headless res://tests/grappler_kit_test.tscn

const B := InputFrame.Btn
const D := InputFrame.Dodge

var _failures := 0


func _ready() -> void:
	var tests: Array[Callable] = [
		_test_def_and_shop,
		_test_grab_heights_and_breaks,
		_test_grab_armor_and_unthrowable,
		_test_bull_catch_and_spear,
		_test_reversal_hold_mash_and_coop_rescue,
		_test_specials_carry_swing_title_match,
		_test_heel_turn_chains,
		_test_belt_lasso,
		_test_cpu_personality,
		_test_rollback_and_save_load,
	]
	for t in tests:
		t.call()
	print("GRAPPLER KIT TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _match(c0: StringName = &"dragon_grappler", c1: StringName = &"brawler", dist: float = 2.0,
		cpu0: int = -1, loadout0: Dictionary = {}, boss_stats: bool = true) -> MatchDirector:
	for c in get_children():
		remove_child(c)
		c.free()
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.LOCAL_VERSUS)
	cfg.round_time_seconds = 0
	cfg.rng_seed = 42
	cfg.boss_stats = boss_stats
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
	for i in 12:
		d.step()
	return d


func _team_match(specs: Array[Dictionary]) -> MatchDirector:
	for c in get_children():
		remove_child(c)
		c.free()
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.LOCAL_VERSUS)
	cfg.round_time_seconds = 0
	cfg.rng_seed = 77
	cfg.boss_stats = true
	for i in specs.size():
		var sp: Dictionary = specs[i]
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.team = int(sp.get("team", i))
		p.character_id = sp.get("char", &"brawler")
		if sp.has("cpu"):
			p.input_kind = PlayerSlotConfig.InputKind.CPU
			p.cpu_level = int(sp["cpu"])
		cfg.players.append(p)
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
	for i in specs.size():
		var f := d.fighter_for_slot(i)
		f.global_position = specs[i].get("pos", Vector3(0, 0, float(i) * 2.0))
		if bool(specs[i].get("boss", false)):
			f.boss = true
	for i in 10:
		d.step()
	return d


static func _press_with_stick(s: ScriptedInput, tick: int, btn: int, v: Vector2, held: int = 2) -> void:
	s.stick_at_tick(tick, tick + held, v)
	s.press_at_tick(tick, btn, held)


# 1. Def, skills, shop exclusion & ONLY taught moves (Leg pick, Spear)
func _test_def_and_shop() -> void:
	var def := CharacterRegistry.load_def(&"dragon_grappler")
	_check(def.has_skill(&"iron_grip"), "grappler has exclusive skill iron_grip")
	_check(def.throw == &"dragon_grappler_clinch"
			and def.heavy_low == &"dragon_grappler_leg_pick"
			and def.heavy_high == &"dragon_grappler_bull_catch"
			and def.dash_attack == &"dragon_grappler_spear"
			and def.counter == &"dragon_grappler_reversal"
			and def.super1 == &"dragon_grappler_mountain_carry"
			and def.super2 == &"dragon_grappler_giant_swing"
			and def.ultimate == &"dragon_grappler_title_match",
			"grappler role slots wired to its signature moves and specials")
	for ex_role_ref: Array in [
		["throw", "dragon_grappler/dragon_grappler_clinch"],
		["heavy_high", "dragon_grappler/dragon_grappler_bull_catch"],
		["counter", "dragon_grappler/dragon_grappler_reversal"],
		["ultimate", "dragon_grappler/dragon_grappler_title_match"],
	]:
		var bad := StoryBuild.empty()
		bad["loadout"] = {ex_role_ref[0]: ex_role_ref[1]}
		_check(StoryBuild.from_dict(bad) == null, "StoryBuild rejects exclusive %s" % ex_role_ref[1])
	var base := StoryBuild.all_role_moves()
	var with_g := StoryBuild.all_role_moves([&"dragon_grappler"])
	var added: Array[String] = []
	for r in with_g:
		if not base.has(r):
			added.append(r)
	added.sort()
	var want: Array[String] = [
		"dragon_grappler/dragon_grappler_leg_pick",
		"dragon_grappler/dragon_grappler_spear",
	]
	_check(added == want, "beating grappler teaches ONLY Leg pick & Spear (%s)" % str(added))

	# Brawler equips and connects Leg pick.
	var d_lp := _match(&"brawler", &"brawler", 1.3, -1, {"heavy_low": want[0]})
	var dummy := d_lp.fighter_for_slot(1)
	var hp0 := dummy.health
	_press_with_stick(d_lp.sources[0] as ScriptedInput, d_lp.tick + 1, B.HEAVY, Vector2(0.0, -1.0))
	for i in 45:
		d_lp.step()
	_check(dummy.health < hp0, "brawler with taught Leg pick grabs and slams dummy")

	# Brawler equips and connects Spear.
	var d_sp := _match(&"brawler", &"brawler", 4.0, -1, {"dash_attack": want[1]})
	var dummy2 := d_sp.fighter_for_slot(1)
	var hp2 := dummy2.health
	var s0 := d_sp.sources[0] as ScriptedInput
	var t0 := d_sp.tick + 1
	s0.press_at_tick(t0, B.DASH, 1)
	s0.press_at_tick(t0 + d_sp.fighter_for_slot(0).tuning.dash_startup_frames + 1, B.LIGHT, 2)
	for i in 55:
		d_sp.step()
	_check(dummy2.health < hp2, "brawler with taught Spear lunges and hits dummy")


# 2. Grab heights: High Clinch whiffs on duck; Low Leg pick beats duck, misses backflip/sway; both breakable
func _test_grab_heights_and_breaks() -> void:
	# High Clinch goes through guard.
	var d_g := _match(&"dragon_grappler", &"brawler", 1.35)
	var f1 := d_g.fighter_for_slot(1)
	var hp_g0 := f1.health
	var s0 := d_g.sources[0] as ScriptedInput
	var s1 := d_g.sources[1] as ScriptedInput
	var t := d_g.tick + 1
	s1.press_at_tick(t, B.GUARD, 45)
	s0.press_at_tick(t + 12, B.THROW, 2)
	for i in 50:
		d_g.step()
	_check(f1.health < hp_g0, "high Clinch goes through held guard")

	# High Clinch whiffs over a ducking opponent (past perfect-dodge window too).
	var d_dk := _match(&"dragon_grappler", &"brawler", 1.35)
	var f0_dk := d_dk.fighter_for_slot(0)
	var f1_dk := d_dk.fighter_for_slot(1)
	var hp_dk0 := f1_dk.health
	var t_dk := d_dk.tick + 1
	(d_dk.sources[1] as ScriptedInput).flick(t_dk, D.FORWARD)
	(d_dk.sources[0] as ScriptedInput).press_at_tick(t_dk + 1, B.THROW, 2)
	var grabbed_dk := false
	for i in 45:
		d_dk.step()
		if f1_dk.current_state_name() == &"thrown":
			grabbed_dk = true
	_check(not grabbed_dk and f1_dk.health == hp_dk0, "high Clinch whiffs over ducking opponent")
	_check(f0_dk.def.move(f0_dk.def.throw).recovery >= 30,
			"whiffed Clinch has long recovery (%d)" % f0_dk.def.move(f0_dk.def.throw).recovery)

	# Low Leg pick CANNOT be ducked (catches duckers cleanly!).
	var d_lp := _match(&"dragon_grappler", &"brawler", 1.45)
	var f1_lp := d_lp.fighter_for_slot(1)
	var hp_lp0 := f1_lp.health
	var t_lp := d_lp.tick + 1
	_press_with_stick(d_lp.sources[0] as ScriptedInput, t_lp, B.HEAVY, Vector2(0.0, -1.0))
	# Duck right into Leg pick's active window (even inside duck's invuln/perfect frames!).
	(d_lp.sources[1] as ScriptedInput).flick(t_lp + 8, D.FORWARD)
	var caught_ducker := false
	for i in 55:
		d_lp.step()
		if f1_lp.current_state_name() == &"thrown":
			caught_ducker = true
	_check(caught_ducker and f1_lp.health < hp_lp0, "low Leg pick catches a ducking opponent")

	# Low Leg pick misses a backflip.
	var d_bf := _match(&"dragon_grappler", &"brawler", 1.45)
	var f1_bf := d_bf.fighter_for_slot(1)
	var t_bf := d_bf.tick + 1
	_press_with_stick(d_bf.sources[0] as ScriptedInput, t_bf, B.HEAVY, Vector2(0.0, -1.0))
	(d_bf.sources[1] as ScriptedInput).flick(t_bf + 6, D.BACK)
	var caught_bf := false
	for i in 50:
		d_bf.step()
		if f1_bf.current_state_name() == &"thrown":
			caught_bf = true
	_check(not caught_bf, "low Leg pick misses a backflip")

	# Low Leg pick misses a side sway.
	var d_sw := _match(&"dragon_grappler", &"brawler", 1.45)
	var f1_sw := d_sw.fighter_for_slot(1)
	var t_sw := d_sw.tick + 1
	_press_with_stick(d_sw.sources[0] as ScriptedInput, t_sw, B.HEAVY, Vector2(0.0, -1.0))
	(d_sw.sources[1] as ScriptedInput).flick(t_sw + 6, D.RIGHT)
	var caught_sw := false
	for i in 50:
		d_sw.step()
		if f1_sw.current_state_name() == &"thrown":
			caught_sw = true
	_check(not caught_sw, "low Leg pick misses a side sway")

	# Low Leg pick is breakable with a timed GUARD press.
	var d_br := _match(&"dragon_grappler", &"brawler", 1.45)
	var f1_br := d_br.fighter_for_slot(1)
	var hp_br0 := f1_br.health
	var broke := {"yes": false}
	f1_br.event.connect(func(k: StringName, _data: Dictionary) -> void:
		if k == &"throw_break":
			broke["yes"] = true
	)
	var t_br := d_br.tick + 1
	_press_with_stick(d_br.sources[0] as ScriptedInput, t_br, B.HEAVY, Vector2(0.0, -1.0))
	for i in 45:
		if f1_br.current_state_name() == &"thrown" and f1_br.state_frame() == 3:
			(d_br.sources[1] as ScriptedInput).press_at_tick(d_br.tick + 1, B.GUARD, 1)
		d_br.step()
	_check(broke["yes"] and f1_br.health == hp_br0, "low Leg pick breaks cleanly on timed GUARD press")


# 3. Grab armour (absorbs light jab in startup) & unthrowable (reverses opponent throw into Clinch)
func _test_grab_armor_and_unthrowable() -> void:
	# Grab armour absorbs light jab in Clinch startup and completes grab.
	var d := _match(&"dragon_grappler", &"brawler", 1.25)
	var g := d.fighter_for_slot(0)
	var p := d.fighter_for_slot(1)
	var t := d.tick + 1
	(d.sources[1] as ScriptedInput).press_at_tick(t, B.LIGHT, 2)
	(d.sources[0] as ScriptedInput).press_at_tick(t + 1, B.THROW, 2)
	var grabbed := false
	for i in 40:
		d.step()
		if p.current_state_name() == &"thrown":
			grabbed = true
	_check(grabbed and g.health < g.tuning.max_health,
			"Clinch grab armour absorbs light jab in startup and still grabs")

	# Opponent trying to throw Grappler is reversed into Grappler's Clinch.
	var d_rev := _match(&"dragon_grappler", &"brawler", 1.25)
	var g_rev := d_rev.fighter_for_slot(0)
	var p_rev := d_rev.fighter_for_slot(1)
	var hp_p0 := p_rev.health
	var rev_flag := {"reversed": false}
	g_rev.event.connect(func(k: StringName, _data: Dictionary) -> void:
		if k == &"throw_reversed":
			rev_flag["reversed"] = true
	)
	(d_rev.sources[1] as ScriptedInput).press_at_tick(d_rev.tick + 1, B.THROW, 2)
	var p_thrown := false
	for i in 45:
		d_rev.step()
		if p_rev.current_state_name() == &"thrown" and g_rev.current_state_name() == &"throw":
			p_thrown = true
	_check(rev_flag["reversed"] and p_thrown and p_rev.health < hp_p0,
			"iron_grip reverses opponent's throw straight into Grappler's Clinch")

	# Mirror match: Grappler throwing Grappler clashes cleanly into throw break recoil.
	var d_mir := _match(&"dragon_grappler", &"dragon_grappler", 1.35)
	var g0_m := d_mir.fighter_for_slot(0)
	var g1_m := d_mir.fighter_for_slot(1)
	var clash := {"broken": false}
	g0_m.event.connect(func(k: StringName, _data: Dictionary) -> void:
		if k == &"throw_break":
			clash["broken"] = true
	)
	(d_mir.sources[1] as ScriptedInput).press_at_tick(d_mir.tick + 1, B.THROW, 2)
	for i in 30:
		d_mir.step()
	_check(clash["broken"] and g0_m.health == g0_m.tuning.max_health and g1_m.health == g1_m.tuning.max_health,
			"Grappler mirror match throw clashes cleanly into break recoil")


# 4. Bull catch (anti-air grab -> powerbomb) & Spear (armoured dash tackle, swayable)
func _test_bull_catch_and_spear() -> void:
	# Bull catch whiffs on grounded opponent.
	var d_gr := _match(&"dragon_grappler", &"brawler", 1.35)
	var p_gr := d_gr.fighter_for_slot(1)
	var hp_gr0 := p_gr.health
	_press_with_stick(d_gr.sources[0] as ScriptedInput, d_gr.tick + 1, B.HEAVY, Vector2(0.0, 1.0))
	for i in 45:
		d_gr.step()
	_check(p_gr.health == hp_gr0, "Bull catch whiffs on grounded opponent")

	# Bull catch catches a jumping opponent into a powerbomb with ground bounce.
	var d_air := _match(&"dragon_grappler", &"brawler", 1.35)
	var g_air := d_air.fighter_for_slot(0)
	var p_air := d_air.fighter_for_slot(1)
	var hp_air0 := p_air.health
	var bounce := {"yes": false}
	p_air.event.connect(func(k: StringName, _data: Dictionary) -> void:
		if k == &"ground_bounce":
			bounce["yes"] = true
	)
	var t_a := d_air.tick + 1
	(d_air.sources[1] as ScriptedInput).press_at_tick(t_a, B.JUMP, 2)
	_press_with_stick(d_air.sources[0] as ScriptedInput, t_a + 4, B.HEAVY, Vector2(0.0, 1.0))
	var caught_air := false
	for i in 90:
		d_air.step()
		if g_air.hold_kind() == &"powerbomb":
			caught_air = true
	_check(caught_air and p_air.health < hp_air0 and bounce["yes"],
			"Bull catch snatches jumping opponent into powerbomb with ground bounce")

	# Spear slides past a side sway.
	var d_sp := _match(&"dragon_grappler", &"brawler", 4.5)
	var p_sp := d_sp.fighter_for_slot(1)
	var hp_sp0 := p_sp.health
	var t_sp := d_sp.tick + 1
	(d_sp.sources[0] as ScriptedInput).press_at_tick(t_sp, B.DASH, 1)
	(d_sp.sources[0] as ScriptedInput).press_at_tick(t_sp + d_sp.fighter_for_slot(0).tuning.dash_startup_frames + 1, B.LIGHT, 2)
	(d_sp.sources[1] as ScriptedInput).flick(t_sp + 14, D.RIGHT)
	for i in 65:
		d_sp.step()
	_check(p_sp.health == hp_sp0, "Spear slides past a sideways sway")


# 5. Reversal (counter -> arm-lock hold), victim mashing shortens hold, co-op teammate breaks lock
func _test_reversal_hold_mash_and_coop_rescue() -> void:
	# Unmashed Reversal arm-lock hold vs Mashed arm-lock hold.
	var run_reversal := func(mash: bool) -> Dictionary:
		var d := _match(&"dragon_grappler", &"brawler", 1.2)
		var g := d.fighter_for_slot(0)
		var p := d.fighter_for_slot(1)
		var hp0 := p.health
		var ticks := {"hold_ticks": 0, "hold_frames": 0}
		g.event.connect(func(k: StringName, _data: Dictionary) -> void:
			if k == &"hold_tick":
				ticks["hold_ticks"] = int(ticks["hold_ticks"]) + 1
		)
		var t := d.tick + 1
		var s0 := d.sources[0] as ScriptedInput
		var s1 := d.sources[1] as ScriptedInput
		s0.press_at_tick(t, B.GUARD, 12)
		s1.press_at_tick(t + 1, B.LIGHT, 2)
		# Enter counter stance right as jab's active frame lands (t + 1 + 7 = t + 8).
		s0.stick_at_tick(t + 7, t + 9, Vector2(0.0, 1.0))
		s0.press_at_tick(t + 7, B.LIGHT, 2)
		for i in 120:
			if g.is_holding():
				ticks["hold_frames"] = int(ticks["hold_frames"]) + 1
				if mash and i % 3 == 0:
					s1.press_at_tick(d.tick + 1, B.LIGHT, 1)
			d.step()
		ticks["dmg"] = hp0 - p.health
		return ticks

	var unmashed: Dictionary = run_reversal.call(false)
	var mashed: Dictionary = run_reversal.call(true)
	_check(int(unmashed["hold_frames"]) >= 50 and int(unmashed["hold_ticks"]) >= 4,
			"Reversal catches strike into arm-lock hold with periodic damage (%d frames, %d ticks)"
			% [unmashed["hold_frames"], unmashed["hold_ticks"]])
	_check(int(mashed["hold_frames"]) < int(unmashed["hold_frames"]) and float(mashed["dmg"]) < float(unmashed["dmg"]),
			"victim mashing shortens arm-lock hold (%d < %d frames, %.0f < %.0f dmg)"
			% [mashed["hold_frames"], unmashed["hold_frames"], mashed["dmg"], unmashed["dmg"]])

	# Co-op teammate hitting Grappler breaks the arm-lock hold (`lock_broken`).
	var d_coop := _team_match([
		{"char": &"dragon_grappler", "team": 1, "pos": Vector3(0.0, 0.0, 0.0)},
		{"char": &"brawler", "team": 0, "pos": Vector3(0.0, 0.0, -1.2)},
		{"char": &"brawler", "team": 0, "pos": Vector3(1.1, 0.0, 0.0)},
	])
	var g := d_coop.fighter_for_slot(0)
	var p1 := d_coop.fighter_for_slot(1)
	var freed := {"lock_broken": false}
	g.event.connect(func(k: StringName, _data: Dictionary) -> void:
		if k == &"lock_broken":
			freed["lock_broken"] = true
	)
	var tc := d_coop.tick + 1
	var sg := d_coop.sources[0] as ScriptedInput
	var sp1 := d_coop.sources[1] as ScriptedInput
	var sp2 := d_coop.sources[2] as ScriptedInput
	sg.press_at_tick(tc, B.GUARD, 12)
	sp1.press_at_tick(tc + 1, B.LIGHT, 2)
	sg.stick_at_tick(tc + 7, tc + 9, Vector2(0.0, 1.0))
	sg.press_at_tick(tc + 7, B.LIGHT, 2)
	var rescued := false
	for i in 70:
		if g.is_holding() and not rescued:
			rescued = true
			sp2.press_at_tick(d_coop.tick + 1, B.LIGHT, 2)
		d_coop.step()
	_check(freed["lock_broken"] and p1.current_state_name() != &"thrown",
			"co-op teammate hitting holding Grappler triggers lock_broken and frees victim")


# 6. Specials: Mountain carry, Giant swing (sweeps teammates & minions), Title match (Z-counter + 3-stage mash escape)
func _test_specials_carry_swing_title_match() -> void:
	# Mountain carry (super1): armour 2 absorbs 2 light hits, carries victim, slams down.
	var d_mc := _match(&"dragon_grappler", &"brawler", 3.5)
	var g_mc := d_mc.fighter_for_slot(0)
	var p_mc := d_mc.fighter_for_slot(1)
	g_mc.ki = g_mc.ki_max()
	var hp_mc0 := p_mc.health
	var z_start := p_mc.global_position.z
	var t_mc := d_mc.tick + 1
	_press_with_stick(d_mc.sources[0] as ScriptedInput, t_mc, B.SPECIAL, Vector2(0.0, 1.0))
	var carried := false
	var carry_z := z_start
	for i in 120:
		d_mc.step()
		if g_mc.hold_kind() == &"carry":
			carried = true
			carry_z = p_mc.global_position.z
	_check(carried and absf(carry_z - z_start) > 1.5 and p_mc.health < hp_mc0,
			"Mountain carry catches, carries victim (%.2f m) and slams down" % absf(carry_z - z_start))

	# Giant swing (super2): spins victim, radially sweeps nearby teammate AND nearby minion!
	var d_gs := _team_match([
		{"char": &"dragon_grappler", "team": 1, "pos": Vector3(0.0, 0.0, 0.0), "boss": true},
		{"char": &"brawler", "team": 0, "pos": Vector3(0.0, 0.0, -1.3)},
		{"char": &"brawler", "team": 0, "pos": Vector3(1.8, 0.0, 0.0)},   # opposing teammate nearby
		{"char": &"brawler", "team": 1, "pos": Vector3(-1.8, 0.0, 0.0)},  # friendly minion nearby
	])
	var g_gs := d_gs.fighter_for_slot(0)
	var victim_gs := d_gs.fighter_for_slot(1)
	var mate_gs := d_gs.fighter_for_slot(2)
	var minion_gs := d_gs.fighter_for_slot(3)
	g_gs.ki = g_gs.ki_max()
	var hp_v0 := victim_gs.health
	var hp_m0 := mate_gs.health
	var hp_min0 := minion_gs.health
	(d_gs.sources[0] as ScriptedInput).press_at_tick(d_gs.tick + 1, B.SPECIAL, 2)
	var swung := false
	for i in 130:
		d_gs.step()
		if g_gs.hold_kind() == &"swing":
			swung = true
	_check(swung and victim_gs.health < hp_v0 and mate_gs.health < hp_m0 and minion_gs.health < hp_min0,
			"Giant swing spins victim and radially sweeps nearby teammate & minion")

	# Title match (ultimate): Z-counterable with timed GUARD vanish!
	var d_tmz := _match(&"dragon_grappler", &"brawler", 2.0)
	var g_tmz := d_tmz.fighter_for_slot(0)
	var p_tmz := d_tmz.fighter_for_slot(1)
	g_tmz.ki = g_tmz.ki_max()
	p_tmz.ki = p_tmz.ki_max()
	var vanished := {"yes": false}
	p_tmz.event.connect(func(k: StringName, _data: Dictionary) -> void:
		if k == &"vanish":
			vanished["yes"] = true
	)
	_press_with_stick(d_tmz.sources[0] as ScriptedInput, d_tmz.tick + 1, B.SPECIAL, Vector2(0.0, -1.0))
	var pressed_z := false
	for i in 120:
		if g_tmz.current_move() != null and g_tmz.current_move().id == &"dragon_grappler_title_match" \
				and g_tmz.state_frame() == g_tmz.current_move().startup - 2 and not pressed_z:
			pressed_z = true
			(d_tmz.sources[1] as ScriptedInput).press_at_tick(d_tmz.tick + 1, B.GUARD, 4)
		d_tmz.step()
	_check(vanished["yes"] and p_tmz.health == p_tmz.tuning.max_health,
			"Title match unblockable command grab is Z-counterable (vanish)")

	# Title match: unmashed takes all 3 stages (Suplex, Slam, Piledriver); mashing breaks out early!
	var run_tm := func(mash: bool) -> Dictionary:
		var d := _match(&"dragon_grappler", &"brawler", 2.0)
		var g := d.fighter_for_slot(0)
		var p := d.fighter_for_slot(1)
		g.ki = g.ki_max()
		var hp0 := p.health
		var info := {"slams": 0, "broke": false, "max_stage": -1}
		g.event.connect(func(k: StringName, _data: Dictionary) -> void:
			if k == &"hold_slam":
				info["slams"] = int(info["slams"]) + 1
		)
		p.event.connect(func(k: StringName, _data: Dictionary) -> void:
			if k == &"throw_break":
				info["broke"] = true
		)
		_press_with_stick(d.sources[0] as ScriptedInput, d.tick + 1, B.SPECIAL, Vector2(0.0, -1.0))
		var s1 := d.sources[1] as ScriptedInput
		for i in 240:
			if g.hold_kind() == &"title_match":
				info["max_stage"] = maxi(int(info["max_stage"]), g.hold_stage())
				if mash and i % 3 == 0:
					s1.press_at_tick(d.tick + 1, B.LIGHT, 1)
			d.step()
		info["dmg"] = hp0 - p.health
		return info

	var tm_full: Dictionary = run_tm.call(false)
	var tm_esc: Dictionary = run_tm.call(true)
	_check(int(tm_full["max_stage"]) == 2 and int(tm_full["slams"]) == 2 and float(tm_full["dmg"]) > 100.0,
			"Title match runs all 3 stages (suplex, slam, piledriver; %.0f dmg)" % tm_full["dmg"])
	_check(tm_esc["broke"] and int(tm_esc["max_stage"]) < 2 and float(tm_esc["dmg"]) < float(tm_full["dmg"]),
			"mashing in Title match breaks out early (stage %d, %.0f < %.0f dmg)"
			% [tm_esc["max_stage"], tm_esc["dmg"], tm_full["dmg"]])

	# Title match stage 2 (piledriver): mashing ONLY in stage 2 still escapes the piledriver!
	var d_tm2 := _match(&"dragon_grappler", &"brawler", 2.0)
	var g_tm2 := d_tm2.fighter_for_slot(0)
	var p_tm2 := d_tm2.fighter_for_slot(1)
	g_tm2.ki = g_tm2.ki_max()
	var hp_tm2_0 := p_tm2.health
	var broke_s2 := {"yes": false}
	p_tm2.event.connect(func(k: StringName, _data: Dictionary) -> void:
		if k == &"throw_break":
			broke_s2["yes"] = true
	)
	_press_with_stick(d_tm2.sources[0] as ScriptedInput, d_tm2.tick + 1, B.SPECIAL, Vector2(0.0, -1.0))
	for i in 240:
		if g_tm2.hold_kind() == &"title_match" and g_tm2.hold_stage() == 2 and i % 3 == 0:
			(d_tm2.sources[1] as ScriptedInput).press_at_tick(d_tm2.tick + 1, B.LIGHT, 1)
		d_tm2.step()
	_check(broke_s2["yes"] and (hp_tm2_0 - p_tm2.health) < float(tm_full["dmg"]),
			"mashing in Title match stage 2 breaks out before piledriver (%.0f < %.0f dmg)"
			% [hp_tm2_0 - p_tm2.health, tm_full["dmg"]])

	# Victim crossing 50% HP mid-Title-match enters PHASE_TURN cleanly without crashing.
	var d_ph := _match(&"dragon_grappler", &"dragon_zoner", 2.0)
	var g_ph := d_ph.fighter_for_slot(0)
	var z_ph := d_ph.fighter_for_slot(1)
	g_ph.ki = g_ph.ki_max()
	z_ph.health = z_ph.tuning.max_health * 0.51
	_press_with_stick(d_ph.sources[0] as ScriptedInput, d_ph.tick + 1, B.SPECIAL, Vector2(0.0, -1.0))
	var z_phased := false
	for i in 200:
		if g_ph.hold_kind() == &"title_match" and i % 3 == 0:
			(d_ph.sources[1] as ScriptedInput).press_at_tick(d_ph.tick + 1, B.LIGHT, 1)
		d_ph.step()
		if z_ph.current_state_name() == &"phase_turn":
			z_phased = true
	_check(z_phased and not g_ph.is_holding(),
			"victim entering PHASE_TURN mid-hold releases Grappler cleanly without crash")


# 7. The turn (Heel turn): PHASE_TURN, grab armour 2, chained throws + 2nd break window
func _test_heel_turn_chains() -> void:
	# Trigger Heel turn at 50% HP.
	var d := _match(&"dragon_grappler", &"brawler", 1.35)
	var g := d.fighter_for_slot(0)
	var p := d.fighter_for_slot(1)
	g.health = g.tuning.max_health * 0.45
	d.step()
	_check(g.boss_phase == 1 and g.current_state_name() == &"phase_turn" and g.is_invulnerable(),
			"Grappler enters Heel turn PHASE_TURN at 50% HP and is unhittable")
	for i in Tuning.boss.boss_phase_transition_frames + 2:
		d.step()
	_check(g.current_state_name() == &"idle", "PHASE_TURN exits cleanly into idle")

	# Grab armour 2 in Heel turn: survives 2 light hits during grab startup!
	var t_a2 := d.tick + 1
	(d.sources[0] as ScriptedInput).press_at_tick(t_a2, B.THROW, 2)
	d.step()
	_check(g.current_move() != null and g.armor_left() == 2,
			"Heel turn raises grab armour to 2 hits (%d)" % g.armor_left())
	for i in 45:
		d.step()

	# Heel turn chained throw: not breaking eats second slam; breaking 2nd window escapes!
	var run_chain := func(break_second: bool) -> Dictionary:
		var dc := _match(&"dragon_grappler", &"brawler", 1.35)
		var gc := dc.fighter_for_slot(0)
		var pc := dc.fighter_for_slot(1)
		gc.boss_phase = 1
		var hp0 := pc.health
		var info := {"chained": false, "broke": false}
		gc.event.connect(func(k: StringName, _data: Dictionary) -> void:
			if k == &"throw_chain":
				info["chained"] = true
		)
		pc.event.connect(func(k: StringName, _data: Dictionary) -> void:
			if k == &"throw_break":
				info["broke"] = true
		)
		(dc.sources[0] as ScriptedInput).press_at_tick(dc.tick + 1, B.THROW, 2)
		var sent_break := false
		for i in 75:
			if break_second and info["chained"] and not sent_break and pc.current_state_name() == &"thrown" \
					and pc.state_frame() >= 2:
				sent_break = true
				(dc.sources[1] as ScriptedInput).press_at_tick(dc.tick + 1, B.GUARD, 1)
			dc.step()
		info["dmg"] = hp0 - pc.health
		return info

	var ch_full: Dictionary = run_chain.call(false)
	var ch_brk: Dictionary = run_chain.call(true)
	_check(ch_full["chained"] and not ch_full["broke"] and float(ch_full["dmg"]) > 50.0,
			"Heel turn chains Clinch into second throw (%.0f total dmg)" % ch_full["dmg"])
	_check(ch_brk["chained"] and ch_brk["broke"] and float(ch_brk["dmg"]) < float(ch_full["dmg"]),
			"breaking the second Heel turn window escapes second throw (%.0f < %.0f dmg)"
			% [ch_brk["dmg"], ch_full["dmg"]])


## One Belt lasso at `dist`; `act` (d, ticks since the press) plays the victim.
## Returns {caught, broke, dmg, gap (m, at the release), free: [grappler, victim]
## ticks they were free at, y (victim's highest)}.
func _lasso(dist: float, act: Callable = Callable(), phase: int = 1) -> Dictionary:
	var d := _match(&"dragon_grappler", &"brawler", dist)
	var g := d.fighter_for_slot(0)
	var p := d.fighter_for_slot(1)
	g.boss_phase = phase
	var info := {"caught": false, "broke": false, "blast": false, "gap": -1.0, "free": [-1, -1], "y": 0.0}
	g.event.connect(func(k: StringName, _data: Dictionary) -> void:
		if k == &"throw":
			info["caught"] = true
		elif k == &"ki_blast":
			info["blast"] = true
	)
	p.event.connect(func(k: StringName, _data: Dictionary) -> void:
		if k == &"throw_break":
			info["broke"] = true
	)
	var hp0 := p.health
	(d.sources[0] as ScriptedInput).press_at_tick(d.tick + 1, B.BLAST, 2)
	for i in 90:
		if act.is_valid():
			act.call(d, i)
		d.step()
		info["y"] = maxf(info["y"], p.global_position.y)
		if not info["caught"]:
			continue
		if info["gap"] < 0.0 and p.current_state_name() == &"recoil":
			info["gap"] = Vector2(g.global_position.x - p.global_position.x, g.global_position.z - p.global_position.z).length()
		for k in 2:
			if info["gap"] >= 0.0 and info["free"][k] < 0 and [g, p][k].current_state_name() == &"idle":
				info["free"][k] = i
	info["dmg"] = hp0 - p.health
	return info


# 7b. Belt lasso: Heel turn's BLAST, a high grab at mid range that reels you in
func _test_belt_lasso() -> void:
	var move := CharacterRegistry.load_def(&"dragon_grappler").move(Fighter.LASSO_MOVE)
	if not _check(move != null and move.exclusive, "the Belt lasso exists and stays out of the shop"):
		return
	var plain := _lasso(4.8)
	_check(plain["caught"] and plain["dmg"] > 5.0 and plain["dmg"] < 20.0,
			"it catches you at 4.8 m for little damage (%.1f)" % plain["dmg"])
	_check(plain["gap"] > 0.5 and plain["gap"] < 1.6 and plain["y"] < 0.01,
			"and reels you to arm's length on your feet (%.2f m)" % plain["gap"])
	_check(plain["free"][0] > 0 and plain["free"][0] == plain["free"][1],
			"both can act again on the same tick (%s)" % [plain["free"]])
	# The same with the Grappler ticking second (a story general does).
	var d2 := _match(&"brawler", &"dragon_grappler", 4.0)
	var g2 := d2.fighter_for_slot(1)
	var p2 := d2.fighter_for_slot(0)
	g2.boss_phase = 1
	(d2.sources[1] as ScriptedInput).press_at_tick(d2.tick + 1, B.BLAST, 2)
	var free2 := [-1, -1]
	var let_go := false
	for i in 90:
		d2.step()
		let_go = let_go or p2.current_state_name() == &"recoil"
		for k in 2:
			if let_go and free2[k] < 0 and [g2, p2][k].current_state_name() == &"idle":
				free2[k] = i
	_check(free2[0] > 0 and free2[0] == free2[1], "whoever ticks first (%s)" % [free2])
	# Two on its line: the near one is caught, whatever their slots.
	var d3 := _team_match([
		{"char": &"brawler", "team": 0, "pos": Vector3(0.0, 0.0, -2.3)},
		{"char": &"brawler", "team": 0, "pos": Vector3(0.0, 0.0, 0.0)},
		{"char": &"dragon_grappler", "team": 1, "pos": Vector3(0.0, 0.0, 2.3), "boss": true},
	])
	var g3 := d3.fighter_for_slot(2)
	g3.boss_phase = 1
	(d3.sources[2] as ScriptedInput).press_at_tick(d3.tick + 1, B.BLAST, 2)
	var caught := -1
	for i in 40:
		d3.step()
		if caught < 0:
			caught = g3.grabbed_victim_slot()
	_check(caught == 1, "with two in line it catches the near one (slot %d)" % caught)
	var near := _lasso(3.0)
	_check(near["caught"], "it catches at 3 m too")
	var far := _lasso(6.5)
	_check(not far["caught"] and far["blast"], "past its reach BLAST is still the ki blast")
	var before := _lasso(4.0, Callable(), 0)
	_check(not before["caught"] and before["blast"], "and before the Heel turn too")

	# Answers: duck, sway, break. A guard doesn't stop it.
	var duck := _lasso(4.0, func(d: MatchDirector, i: int) -> void:
		if i == move.startup - 4:
			(d.sources[1] as ScriptedInput).flick(d.tick + 1, D.FORWARD))
	_check(not duck["caught"] and duck["dmg"] == 0.0, "a duck goes under it")
	for side: int in [D.LEFT, D.RIGHT]:
		var sway := _lasso(4.0, func(d: MatchDirector, i: int) -> void:
			if i == move.startup - 4:
				(d.sources[1] as ScriptedInput).flick(d.tick + 1, side))
		_check(not sway["caught"], "a sway to the %s leaves its line" % ("left" if side == D.LEFT else "right"))
	var guard := _lasso(4.0, func(d: MatchDirector, i: int) -> void:
		if i == 0:
			(d.sources[1] as ScriptedInput).press_at_tick(d.tick + 1, B.GUARD, 60))
	_check(guard["caught"] and not guard["broke"], "a held guard doesn't stop it")
	var broke := _lasso(4.0, func(d: MatchDirector, _i: int) -> void:
		var p := d.fighter_for_slot(1)
		if p.current_state_name() == &"thrown" and p.state_frame() == 3:
			(d.sources[1] as ScriptedInput).press_at_tick(d.tick + 1, B.GUARD, 1))
	_check(broke["caught"] and broke["broke"] and broke["dmg"] == 0.0, "a timed guard press breaks it, no damage")

	# Mid-reel: save, play on, load, play again: the same match.
	var d := _match(&"dragon_grappler", &"brawler", 4.5)
	var g := d.fighter_for_slot(0)
	g.boss_phase = 1
	(d.sources[0] as ScriptedInput).press_at_tick(d.tick + 1, B.BLAST, 2)
	for i in 80:
		d.step()
		if g.is_holding() and g.lasso_reel_ratio() > 0.3:
			break
	_check(g.is_holding() and g.hold_kind() == &"lasso", "snapshot taken mid-reel")
	var snap := d.save_state()
	for i in 40:
		d.step()
	var hash_a := StateHash.of(d)
	d.load_state(snap)
	_check(g.lasso_reel_ratio() > 0.3, "the reel comes back with the snapshot")
	for i in 40:
		d.step()
	_check(StateHash.of(d) == hash_a, "Belt lasso rollback re-sim gives the same state")

	# The last health goes on the belt: a clean KO.
	var dk := _match(&"dragon_grappler", &"brawler", 4.0)
	var gk := dk.fighter_for_slot(0)
	var pk := dk.fighter_for_slot(1)
	gk.boss_phase = 1
	pk.health = 1.0
	(dk.sources[0] as ScriptedInput).press_at_tick(dk.tick + 1, B.BLAST, 2)
	var ko := false
	for i in 80:
		dk.step()
		ko = ko or pk.is_ko()
	_check(ko and not gk.is_holding(), "a KO on the belt lets go of it")


# 8. CPU personality verbs: walk-down, duck-punish Leg pick, anti-air Bull catch, showman taunt, Belt lasso
func _test_cpu_personality() -> void:
	# Answers repeated ducks with Leg pick.
	var d_dk := _match(&"dragon_grappler", &"brawler", 1.5, 4)
	var g := d_dk.fighter_for_slot(0)
	var s1 := d_dk.sources[1] as ScriptedInput
	var saw_leg_pick := false
	for i in 220:
		if i % 22 == 1:
			s1.flick(d_dk.tick + 1, D.FORWARD)
		d_dk.step()
		if g.current_move() != null and g.current_move().id == &"dragon_grappler_leg_pick":
			saw_leg_pick = true
			break
	_check(saw_leg_pick, "CPU Grappler answers repeated ducks with Leg pick")

	# Anti-airs a jumper with Bull catch.
	var d_aa := _match(&"dragon_grappler", &"brawler", 1.8, 4)
	var g_aa := d_aa.fighter_for_slot(0)
	var s1_aa := d_aa.sources[1] as ScriptedInput
	var saw_bull := false
	for i in 1200:  # (one in ~10 jumps; it often opens with a throw)
		d_aa.fighter_for_slot(1).health = d_aa.fighter_for_slot(1).tuning.max_health
		if i % 35 == 5:
			s1_aa.press_at_tick(d_aa.tick + 1, B.JUMP, 2)
		d_aa.step()
		if g_aa.current_move() != null and g_aa.current_move().id == &"dragon_grappler_bull_catch":
			saw_bull = true
			break
	_check(saw_bull, "CPU Grappler anti-airs jumper with Bull catch")

	# Showman taunt after landing a big throw.
	var d_tn := _match(&"dragon_grappler", &"brawler", 2.0, 4)
	var g_tn := d_tn.fighter_for_slot(0)
	var cpu_in := d_tn.sources[0] as CpuInput
	g_tn.event.emit(&"big_throw_landed", {"slot": 0, "target_slot": 1, "position": g_tn.global_position})
	var taunted := false
	for i in 90:  # past the throw it may be in
		d_tn.step()
		if g_tn.current_state_name() == &"taunt":
			taunted = true
			break
	_check(cpu_in != null and taunted, "CPU Grappler taunts after landing a big throw")

	# In Heel turn it lassos someone who keeps away, but not again right after.
	var d_ls := _match(&"dragon_grappler", &"brawler", 4.6, 4)
	var g_ls := d_ls.fighter_for_slot(0)
	var p_ls := d_ls.fighter_for_slot(1)
	g_ls.boss_phase = 1
	var thrown_at: Array[int] = []
	var last_serial := -1
	for i in 1500:
		p_ls.health = p_ls.tuning.max_health
		if g_ls.current_state_name() in [&"idle", &"walk"] and p_ls.current_state_name() == &"idle":
			# Someone who keeps away: always 4.6 m off, in front of it.
			p_ls.global_position = Vector3(0.0, 0.0, -2.3)
			g_ls.global_position = Vector3(0.0, 0.0, 2.3)
		d_ls.step()
		var m_ls := g_ls.current_move()
		if m_ls != null and m_ls.id == Fighter.LASSO_MOVE and g_ls.current_move_serial() != last_serial:
			last_serial = g_ls.current_move_serial()
			thrown_at.append(i)
	var spaced := true
	for i in range(1, thrown_at.size()):
		spaced = spaced and thrown_at[i] - thrown_at[i - 1] >= Tuning.cpu.lasso_cooldown_frames
	_check(thrown_at.size() >= 2 and spaced,
			"CPU Grappler lassos a target that keeps away, with a rest between (ticks %s)" % [thrown_at])


# 9. Rollback & save/load determinism across holds, Heel turn chains, and Balanced playable mode
func _test_rollback_and_save_load() -> void:
	# Mid-hold Giant swing rollback determinism.
	var d := _match(&"dragon_grappler", &"brawler", 1.35)
	var g := d.fighter_for_slot(0)
	g.ki = g.ki_max()
	(d.sources[0] as ScriptedInput).press_at_tick(d.tick + 1, B.SPECIAL, 2)
	for i in 30:
		d.step()
	_check(g.is_holding() and g.hold_kind() == &"swing", "snapshot taken mid-Giant-swing hold")
	var snap := d.save_state()
	for i in 65:
		d.step()
	var hash_a := StateHash.of(d)
	d.load_state(snap)
	for i in 65:
		d.step()
	var hash_b := StateHash.of(d)
	_check(hash_a == hash_b, "mid-hold Giant swing is bit-identical across rollback/load_state")

	# Mid-Heel-turn-chain rollback determinism (Balanced playable Grappler!).
	var db := _match(&"dragon_grappler", &"brawler", 1.35, -1, {}, false)
	var gb := db.fighter_for_slot(0)
	gb.boss_phase = 1
	(db.sources[0] as ScriptedInput).press_at_tick(db.tick + 1, B.THROW, 2)
	for i in 20:
		db.step()
	var snap_b := db.save_state()
	for i in 45:
		db.step()
	var hash_ba := StateHash.of(db)
	db.load_state(snap_b)
	for i in 45:
		db.step()
	var hash_bb := StateHash.of(db)
	_check(gb.balanced_general and hash_ba == hash_bb,
			"Balanced playable Grappler Heel turn chain is bit-identical across rollback")
