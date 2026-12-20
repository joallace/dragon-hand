extends Node
## Playable dragon generals test: unlockable roster toggle, Boss vs Balanced
## stats scaling, usable skills via human InputFrame, mirror-match hazards,
## lobby/online/story defaults and wire round-trips, HUD heat gauge, and
## rollback/save-load determinism.
##   godot --headless res://tests/playable_generals_test.tscn

const B := InputFrame.Btn
const D := InputFrame.Dodge

var _failures := 0


func _ready() -> void:
	var tests: Array[Callable] = [
		_test_playable_and_unlock_toggle,
		_test_boss_vs_balanced_stats,
		_test_wave_boss_stays_boss_when_balanced,
		_test_playable_skills_mirror_and_hud,
		_test_lobby_online_and_story_defaults,
		_test_rollback_and_save_load,
	]
	for t in tests:
		t.call()
	print("PLAYABLE GENERALS TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _match(c0: StringName, c1: StringName, boss_stats: bool, dist: float = 3.0) -> MatchDirector:
	for c in get_children():
		remove_child(c)
		c.free()
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.LOCAL_VERSUS)
	cfg.round_time_seconds = 0
	cfg.rng_seed = 77
	cfg.boss_stats = boss_stats
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.character_id = c0 if i == 0 else c1
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	d.source_factory = func(_p: PlayerSlotConfig) -> InputSource: return ScriptedInput.new()
	add_child(d)
	d.setup(cfg)
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	d.fighter_for_slot(0).global_position = Vector3(0.0, 0.0, dist * 0.5)
	d.fighter_for_slot(1).global_position = Vector3(0.0, 0.0, -dist * 0.5)
	for i in 12:
		d.step()
	return d


# 1. Roster availability & single-flag beat-to-unlock path
func _test_playable_and_unlock_toggle() -> void:
	var orig_always := Tuning.story.generals_always_playable
	var orig_path := StoryUnlocks.path
	var tmp := "user://test_playable_generals_unlocks_%d.cfg" % (Time.get_ticks_usec() & 0xFFFF)
	StoryUnlocks.path = tmp
	StoryUnlocks.clear()

	Tuning.story.generals_always_playable = true
	var all_playable := CharacterRegistry.playable_ids()
	_check(all_playable.size() == CharacterRegistry.IDS.size() + CharacterRegistry.GENERAL_IDS.size(),
			"always-playable default exposes base 4 + all 6 generals (%d)" % all_playable.size())
	_check(MenuHelpers.character_ids() == all_playable, "MenuHelpers.character_ids() follows playable_ids()")
	var portraits_ok := true
	for g in CharacterRegistry.GENERAL_IDS:
		portraits_ok = portraits_ok and CharacterRegistry.portrait(g) != null
	_check(portraits_ok, "every general has a lobby portrait")

	# Flip to beat-to-unlock mode: zero hassle, uses existing StoryUnlocks.generals().
	Tuning.story.generals_always_playable = false
	_check(CharacterRegistry.playable_ids() == CharacterRegistry.ids(),
			"with generals_always_playable=false and no beats, only base 4 are playable")
	StoryUnlocks.beat_general(&"dragon_bulwark")
	StoryUnlocks.beat_general(&"dragon_zoner")
	var unlocked := CharacterRegistry.playable_ids()
	var expected := CharacterRegistry.ids()
	expected.append(&"dragon_zoner")
	expected.append(&"dragon_bulwark")
	_check(unlocked == expected, "beaten generals unlock in GENERAL_IDS order (%s)" % [unlocked])
	_check(CharacterRegistry.is_playable(&"dragon_zoner") and not CharacterRegistry.is_playable(&"dragon_warden"),
			"is_playable tracks unlocked generals")

	StoryUnlocks.clear()
	StoryUnlocks.path = orig_path
	Tuning.story.generals_always_playable = orig_always


# 2. Boss vs Balanced stats (HP, HUD bars, damage, armor, knockback, CharacterSheet)
func _test_boss_vs_balanced_stats() -> void:
	var bt := Tuning.boss
	var d_boss := _match(&"dragon_zoner", &"dragon_bulwark", true, 1.4)
	var z_boss := d_boss.fighter_for_slot(0)
	var b_boss := d_boss.fighter_for_slot(1)
	_check(not z_boss.balanced_general and not b_boss.balanced_general,
			"Boss mode leaves balanced_general off")
	_check(is_equal_approx(z_boss.tuning.max_health, 1300.0) and is_equal_approx(b_boss.tuning.max_health, 1700.0),
			"Boss mode keeps full boss HP (%.0f / %.0f)" % [z_boss.tuning.max_health, b_boss.tuning.max_health])
	_check(HudHealthBar.bars_of(z_boss) == 5 and HudHealthBar.bars_of(b_boss) == 5,
			"Boss mode keeps 5 HUD health bars")
	var s0_boss := d_boss.sources[0] as ScriptedInput
	s0_boss.press_at_tick(d_boss.tick + 1, B.LIGHT, 2)
	var hp_before_boss := b_boss.health
	for i in 25:
		d_boss.step()
	var boss_jab_dmg := hp_before_boss - b_boss.health

	var d_bal := _match(&"dragon_zoner", &"dragon_bulwark", false, 1.4)
	var z_bal := d_bal.fighter_for_slot(0)
	var b_bal := d_bal.fighter_for_slot(1)
	_check(z_bal.balanced_general and b_bal.balanced_general,
			"Balanced mode marks playable generals balanced_general")
	var exp_z_hp := roundf(1300.0 * bt.balanced_health_scale)
	var exp_b_hp := roundf(1700.0 * bt.balanced_health_scale)
	_check(is_equal_approx(z_bal.tuning.max_health, exp_z_hp) and is_equal_approx(b_bal.tuning.max_health, exp_b_hp),
			"Balanced mode scales general HP (%.0f / %.0f)" % [z_bal.tuning.max_health, b_bal.tuning.max_health])
	_check(HudHealthBar.bars_of(z_bal) == HudHealthBar.bar_count(exp_z_hp) and HudHealthBar.bars_of(z_bal) < 5
			and HudHealthBar.bars_of(b_bal) == HudHealthBar.bar_count(exp_b_hp),
			"Balanced mode derives HUD bars from balanced HP (%d / %d)" % [HudHealthBar.bars_of(z_bal), HudHealthBar.bars_of(b_bal)])
	_check(is_equal_approx(z_bal.tuning.knockback_taken_mult, minf(0.8 + bt.balanced_knockback_bonus, 1.0))
			and is_equal_approx(b_bal.tuning.knockback_taken_mult, minf(0.55 + bt.balanced_knockback_bonus, 1.0)),
			"Balanced mode adjusts knockback resistance toward main roster")
	var s0_bal := d_bal.sources[0] as ScriptedInput
	s0_bal.press_at_tick(d_bal.tick + 1, B.LIGHT, 2)
	var hp_before_bal := b_bal.health
	for i in 25:
		d_bal.step()
	var bal_jab_dmg := hp_before_bal - b_bal.health
	_check(boss_jab_dmg > 0.0 and is_equal_approx(bal_jab_dmg, boss_jab_dmg * bt.balanced_damage_scale),
			"Balanced mode scales outgoing damage (%.2f vs %.2f)" % [bal_jab_dmg, boss_jab_dmg])

	# Heavy armor reduction: Zoner heavy (1 -> 0) gets interrupted; Bulwark heavy (2 -> 1) absorbs 1 jab.
	var d_arm := _match(&"dragon_zoner", &"brawler", false, 1.4)
	var z_a := d_arm.fighter_for_slot(0)
	var s0_a := d_arm.sources[0] as ScriptedInput
	var s1_a := d_arm.sources[1] as ScriptedInput
	s0_a.press_at_tick(d_arm.tick + 1, B.HEAVY, 2)  # Flame burst (startup 13, armor_hits 1 -> 0)
	s1_a.press_at_tick(d_arm.tick + 2, B.LIGHT, 2)  # Brawler jab1 (startup 5) hits during startup
	var interrupted := false
	for i in 15:
		d_arm.step()
		if z_a.current_state_name() == &"hitstun":
			interrupted = true
			break
	_check(interrupted, "Balanced Zoner loses 1-hit heavy armor and flinches to a jab")

	var d_arm_b := _match(&"dragon_bulwark", &"brawler", false, 1.4)
	var bk_a := d_arm_b.fighter_for_slot(0)
	var s0_ab := d_arm_b.sources[0] as ScriptedInput
	var s1_ab := d_arm_b.sources[1] as ScriptedInput
	s0_ab.press_at_tick(d_arm_b.tick + 1, B.HEAVY, 2)  # Bulwark heavy (armor_hits 2 -> 1)
	s1_ab.press_at_tick(d_arm_b.tick + 2, B.LIGHT, 2)
	var absorbed := false
	for i in 12:
		d_arm_b.step()
		if bk_a.current_state_name() == &"attack" and bk_a.health < bk_a.tuning.max_health:
			absorbed = true
			break
	_check(absorbed, "Balanced Bulwark keeps 1 hit of heavy armor (2 -> 1, like Bulk)")

	# Universal charged smashes keep full 4-hit armor in Balanced mode.
	var smash := bk_a.def.move(&"dragon_bulwark_smash_up")
	_check(smash != null and smash.armor_hits > bt.balanced_armor_apply_max,
			"Bulwark smash has universal smash armor (%d)" % (smash.armor_hits if smash != null else -1))
	bk_a._start_move(smash)
	_check(bk_a._armor_left == smash.armor_hits,
			"Balanced general's charged smash keeps full universal armor (%d)" % bk_a._armor_left)

	# Borrowed Story Shop moves (e.g. Bulk's 1-hit armored upper hook) keep their own armor in Balanced mode.
	var bulk_heavy := CharacterRegistry.load_def(&"bulk").move(&"bulk_upper_hook")
	_check(bulk_heavy != null and bulk_heavy.armor_hits == 1, "Bulk upper hook has 1-hit armor")
	if bulk_heavy != null:
		bk_a._start_move(bulk_heavy)
		_check(bk_a._armor_left == bulk_heavy.armor_hits,
				"Balanced general using borrowed Bulk heavy keeps its 1-hit armor (%d)" % bk_a._armor_left)

	# CharacterSheet pips: base 4 unchanged; generals differ between Boss and Balanced.
	CharacterSheet.clear_cache()
	var base_same := true
	for id in CharacterRegistry.ids():
		base_same = base_same and CharacterSheet.pips(id, false) == CharacterSheet.pips(id, true)
	_check(base_same, "CharacterSheet keeps base roster pips identical in Boss and Balanced modes")
	_check(CharacterSheet.pips(&"dragon_zoner", false)[CharacterSheet.Stat.TOUGHNESS]
			< CharacterSheet.pips(&"dragon_zoner", true)[CharacterSheet.Stat.TOUGHNESS],
			"CharacterSheet shows lower toughness pips for Balanced Zoner than Boss Zoner")


# 3. Actual story/co-op wave boss always keeps full boss stats even when cfg.boss_stats = false
func _test_wave_boss_stays_boss_when_balanced() -> void:
	for c in get_children():
		remove_child(c)
		c.free()
	var run := StoryRun.create(11, [&"dragon_zoner"] as Array[StringName])
	run.generals[0] = &"dragon_bulwark"
	var cfg := run.stage_config()
	_check(not cfg.boss_stats, "StoryRun.stage_config defaults to Balanced (boss_stats=false)")
	cfg.coop.waves.resize(1)
	cfg.coop.waves[0].count = 1
	cfg.coop.waves[0].boss = &"dragon_bulwark"
	var d := MatchDirector.new()
	d.auto_step = false
	d.source_factory = func(_p: PlayerSlotConfig) -> InputSource: return ScriptedInput.new()
	add_child(d)
	d.setup(cfg)
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	var p1 := d.fighter_for_slot(0)
	_check(p1.balanced_general and HudHealthBar.bars_of(p1) < 5,
			"playable general in Story mode uses Balanced stats")
	# KO the single minion so the wave boss enters.
	for f in d.fighters:
		if f.team == CoopRun.ENEMY_TEAM:
			f.health = 0.0
			f.state = Fighter.State.KO
	var wave_boss: Fighter = null
	for i in 120:
		d.step()
		for f in d.fighters:
			if f.boss:
				wave_boss = f
				break
		if wave_boss != null:
			break
	_check(wave_boss != null and not wave_boss.balanced_general
			and is_equal_approx(wave_boss.tuning.max_health, 1700.0) and HudHealthBar.bars_of(wave_boss) == 5,
			"actual Story wave boss stays at full Boss stats and 5 bars even when boss_stats=false")


# 4. Playable skills via human InputFrame, mirror-match per-caster fire cap, and HUD heat bar
func _test_playable_skills_mirror_and_hud() -> void:
	var d := _match(&"dragon_zoner", &"dragon_zoner", false, 5.5)
	var f0 := d.fighter_for_slot(0)
	var f1 := d.fighter_for_slot(1)
	var s0 := d.sources[0] as ScriptedInput
	var s1 := d.sources[1] as ScriptedInput

	# Attach MatchHud to verify display name and Furnace heat bar.
	var hub := MatchEventHub.new()
	add_child(hub)
	hub.bind_director(d)
	var hud := MatchHud.new()
	add_child(hud)
	hud.setup(d, hub)
	hud._on_fighters_spawned(d.fighters)
	var nl: Label = hud.panels[0]["name"]
	_check(nl.text.contains("FLAME GENERAL"), "MatchHud displays general's display name (%s)" % nl.text)
	_check(hud.panels[0].has("heat") and hud.panels[0]["heat"] is HudHeatBar,
			"MatchHud creates a HudHeatBar for Furnace fighters")

	# Retreating breath from human backflip + SPECIAL input in Balanced mode.
	f0.ki = f0.ki_max()
	var t := d.tick + 1
	s0.flick(t, D.BACK)
	s0.press_at_tick(t + Tuning.boss.retreat_breath_from_frame, B.SPECIAL)
	var breathed := false
	for i in 45:
		d.step()
		if f0.current_move() != null and f0.current_move().id == f0.def.super2 and f0.heat() > 0:
			breathed = true
			break
	_check(breathed and f0.heat() > 0, "Balanced playable Zoner executes Retreating breath and builds heat (%d)" % f0.heat())

	# Sync HUD heat bar and check ratio matches fighter heat.
	hud._sync_state()
	var heat_bar: HudHeatBar = hud.panels[0]["heat"]
	_check(is_equal_approx(heat_bar.ratio, f0.heat_ratio()) and heat_bar.ratio > 0.0,
			"HudHeatBar reflects playable Zoner's heat ratio (%.2f)" % heat_bar.ratio)

	# 50% HP triggers Stoked phase turn even in Balanced mode.
	f0.health = f0.tuning.max_health * 0.45
	d.step()
	_check(f0.boss_phase == 1 and f0.current_state_name() == &"phase_turn",
			"Balanced playable Zoner enters Stoked turn at 50% HP")
	for i in Tuning.boss.boss_phase_transition_frames + 2:
		d.step()
	hud._sync_state()
	_check(heat_bar.stoked, "HudHeatBar reflects Stoked phase")

	# Mirror match: P1 and P2 each get their own fire_patch_max_alive quota.
	var patch_move := f0.def.move(&"dragon_zoner_ground_breath").spawn_move
	var cap := Tuning.boss.fire_patch_max_alive
	for i in cap + 2:
		Hazard.spawn_fire_patch(d, f0, patch_move, Vector3(float(i) * 0.2, 0.0, 1.0))
		Hazard.spawn_fire_patch(d, f1, patch_move, Vector3(float(i) * 0.2, 0.0, -1.0))
	var c0 := 0
	var c1 := 0
	for e in d.entities:
		if e is Hazard and not e.sim_dead and (e as Hazard).shape == Hazard.Shape.PATCH:
			if (e as Hazard).caster == f0:
				c0 += 1
			elif (e as Hazard).caster == f1:
				c1 += 1
	_check(c0 == cap and c1 == cap,
			"mirror match caps fire patches per caster (%d / %d, cap %d)" % [c0, c1, cap])

	# Clean up extra nodes before next test.
	hud.queue_free()
	hub.queue_free()


# 5. Lobby, Online, MatchConfig, and StoryRun defaults & round-trips
func _test_lobby_online_and_story_defaults() -> void:
	# Offline Versus: defaults to Boss (true), toggleable to Balanced (false).
	var lv := LobbyModel.new(MatchConfig.Mode.LOCAL_VERSUS, false)
	_check(lv.boss_stats and LobbyModel.Row.BOSS_STATS in lv.rule_rows(),
			"offline versus defaults to Boss stats and lists BOSS_STATS rule")
	lv.join(Bindings.Kind.PAD, 0)
	lv.join(Bindings.Kind.PAD, 1)
	var z_idx := lv.roster().find(&"dragon_zoner")
	lv.slots[0].char_index = z_idx
	_check(z_idx >= 0 and lv.build_config(1).boss_stats and lv.build_config(1).players[0].character_id == &"dragon_zoner",
			"offline versus builds Boss config with picked general")
	_check(lv.change_rule(LobbyModel.Row.BOSS_STATS, 1) and not lv.boss_stats and not lv.build_config(1).boss_stats,
			"toggling BOSS_STATS switches offline versus to Balanced")

	# Offline Co-op: defaults to Boss (true), has BOSS_STATS rule.
	var lc := LobbyModel.new(MatchConfig.Mode.COOP, false)
	_check(lc.boss_stats and LobbyModel.Row.BOSS_STATS in lc.rule_rows(),
			"offline co-op defaults to Boss stats and lists BOSS_STATS rule")
	lc.join(Bindings.Kind.PAD, 0)
	lc.slots[0].char_index = z_idx
	_check(lc.build_config(2).boss_stats, "offline co-op builds Boss config by default")

	# Online Versus & Co-op: default to Balanced (false), even when carrying rules from local Boss lobby!
	var ov := LobbyModel.new(MatchConfig.Mode.ONLINE, true)
	_check(not ov.boss_stats and LobbyModel.Row.BOSS_STATS in ov.rule_rows(),
			"online versus defaults to Balanced stats")
	lv.boss_stats = true
	ov.carry_rules_from(lv)
	_check(not ov.boss_stats, "carry_rules_from keeps online room Balanced by default")
	var oc := LobbyModel.new(MatchConfig.Mode.COOP, true)
	_check(not oc.boss_stats, "online co-op defaults to Balanced stats")

	# Online wire sync: host's boss_stats and roster survive to_dict/apply_dict even if guest has fewer local unlocks.
	ov.join(Bindings.Kind.PAD, 0, Transport.HOST_PEER, "Host")
	ov.slots[0].char_index = z_idx
	ov.change_rule(LobbyModel.Row.BOSS_STATS, 1)  # host toggles to Boss
	var host_roster_size := ov.roster().size()
	var wire := ov.to_dict()
	var orig_always := Tuning.story.generals_always_playable
	Tuning.story.generals_always_playable = false
	var guest := LobbyModel.new(MatchConfig.Mode.ONLINE, true)
	_check(guest.apply_dict(wire) and guest.boss_stats
			and guest.roster().size() == host_roster_size
			and guest.roster()[guest.slots[0].char_index] == &"dragon_zoner",
			"online guest mirrors host boss_stats and roster cleanly regardless of local unlocks")
	Tuning.story.generals_always_playable = orig_always

	# Untrusted wire validation: oversized roster array or huge string entries are ignored safely.
	var bad_wire := ov.to_dict()
	var big_roster: Array = []
	for i in CharacterRegistry.all_ids().size() + 5:
		big_roster.append("brawler")
	bad_wire["roster"] = big_roster
	var guarded := LobbyModel.new(MatchConfig.Mode.ONLINE, true)
	_check(guarded.apply_dict(bad_wire) and guarded._roster.is_empty(),
			"apply_dict ignores oversized untrusted roster arrays")

	# MatchConfig + PlayerSlotConfig round-trip with general + boss_stats.
	var cfg := ov.build_config(99)
	var back := MatchConfig.from_dict(cfg.to_dict())
	_check(back != null and back.boss_stats == cfg.boss_stats
			and back.players[0].character_id == &"dragon_zoner",
			"MatchConfig/PlayerSlotConfig round-trip preserves general and boss_stats")

	# StoryRun: general playable, balanced by default, boss toggleable, round-trips.
	var sr := StoryRun.create(7, [&"dragon_zoner"] as Array[StringName])
	_check(not sr.boss_stats and not sr.stage_config().boss_stats,
			"StoryRun defaults to Balanced stats for playable generals")
	var sr_back := StoryRun.from_dict(sr.to_dict())
	_check(sr_back != null and not sr_back.boss_stats
			and StringName(sr_back.players[0]["character"]) == &"dragon_zoner",
			"StoryRun round-trips playable general and Balanced default")
	var sr_boss := StoryRun.create(7, [&"dragon_bulwark"] as Array[StringName], true)
	var sr_boss_back := StoryRun.from_dict(sr_boss.to_dict())
	_check(sr_boss_back != null and sr_boss_back.boss_stats and sr_boss_back.stage_config().boss_stats,
			"StoryRun round-trips Boss stats override when chosen")


# 6. Rollback / save-load determinism with Balanced playable generals
func _test_rollback_and_save_load() -> void:
	var d := _match(&"dragon_zoner", &"dragon_bulwark", false, 4.5)
	var f0 := d.fighter_for_slot(0)
	var s0 := d.sources[0] as ScriptedInput
	var s1 := d.sources[1] as ScriptedInput
	f0.ki = f0.ki_max()
	var t0 := d.tick + 1
	s0.stick_at_tick(t0, t0 + 3, Vector2(0.0, -1.0))
	s0.press_at_tick(t0, B.HEAVY, 2)  # Ground breath (fire patches)
	s1.press_at_tick(t0 + 6, B.HEAVY, 2)  # Bulwark heavy
	for i in 22:
		d.step()
	var snap := d.save_state()
	for i in 40:
		d.step()
	var hash_a := StateHash.of(d)
	# Force the full rebuild path (EntityFactory.create -> _apply_mode_flags -> _ready).
	d.remove_fighter(f0)
	d.load_state(snap)
	var f0_after := d.fighter_for_slot(0)
	_check(f0_after != f0 and f0_after.balanced_general
			and is_equal_approx(f0_after.damage_dealt_mult, Tuning.boss.balanced_damage_scale)
			and f0_after.armor_reduction == Tuning.boss.balanced_armor_reduction,
			"balanced general flags reapply across full fighter rebuild in load_state")
	for i in 40:
		d.step()
	var hash_b := StateHash.of(d)
	_check(hash_a == hash_b, "Balanced playable generals are bit-identical across rollback/load_state")
