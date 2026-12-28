extends Node
## Story mode build step 5, the dragon generals (docs/SPEC_story.md §10.1,
## §10.2, §5.3): the six generals exist on the dragon-folk body with 5 bars
## and armoured heavies, stay out of the lobby roster but pass as a stage's
## boss; the run draws them; a spawned general is a boss (own colours,
## unscaled health, a flag a rollback rebuild sets again) that takes its
## attack token at once and holds only one; its CPU plays its profile; it
## drops a big health orb at general_health_drop_at and another when beaten
## (both on a one-blow KO), the HQ boss none; its role moves join the shop
## once beaten (StoryUnlocks). Run as a scene:
##   godot --headless res://tests/story_general_test.tscn

const Util := preload("res://tests/story_stage_util.gd")
const MAX_STEPS := 30000

var _failures := 0


func _ready() -> void:
	StoryUnlocks.path = OS.get_cache_dir().path_join("dragon_hand_general_unlocks_%d.cfg" % OS.get_process_id())
	StoryUnlocks.clear()
	var tests: Array[Callable] = [
		_test_defs, _test_draw_and_config, _test_boss_flag, _test_tokens, _test_cpu_profile,
		_test_mid_and_ko_orbs, _test_one_blow_orbs, _test_hq_boss_no_orbs, _test_shop_moves,
	]
	for t in tests:
		t.call()
	StoryUnlocks.clear()
	print("STORY GENERAL TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _director(stage := 0, run_seed := 21) -> MatchDirector:
	for c in get_children():
		c.queue_free()
	var chars: Array[StringName] = [&"brawler"]
	return Util.director(self, run_seed, chars, stage)


## Down to the stage's boss; returns it standing (null if it never came).
## `keep_minion`: one minion of the last wave is left standing too.
func _to_boss(d: MatchDirector, keep_minion := false) -> Fighter:
	for i in MAX_STEPS:
		Util.shield_team(d)
		var boss: Fighter = null
		var kept: Fighter = null
		for f in Util.enemies(d):
			if f.is_ko():
				continue
			if d.coop.is_boss_slot(f.slot):
				boss = f
			elif keep_minion and d.coop.is_last_wave() and kept == null and not f.is_entering():
				kept = f
			elif not f.is_entering():
				f.health = 0.0
		if boss != null and not boss.is_entering() and (kept != null or not keep_minion) and Util.enemies(d).all(
				func(f: Fighter) -> bool: return f == boss or f == kept or f.is_ko()):
			return boss
		d.step()
	return null


func _boss_orbs(d: MatchDirector, seen: Dictionary) -> int:
	var n := 0
	for p in Util.pickups(d, Pickup.Kind.HEALTH):
		if not seen.has(p.sim_id) and p.value == Tuning.story.boss_health_drop_permille:
			seen[p.sim_id] = true
			n += 1
	return n


func _test_defs() -> void:
	var ok := true
	for id in CharacterRegistry.GENERAL_IDS:
		var def := CharacterRegistry.load_def(id)
		var armoured := false
		for role: StringName in [&"heavy", &"heavy_high", &"heavy_low"]:
			var m := def.move(def.get(role) as StringName)
			armoured = armoured or (m != null and m.armor_hits >= 1)
		var good := def.id == id and def.health_bars == 5 and ResourceLoader.exists(def.model_path) \
				and def.model_path == "res://assets/models/fighter_%s.glb" % id and armoured \
				and not id in CharacterRegistry.ids()
		if not good:
			print("  general %s: bars %d model %s armoured %s" % [id, def.health_bars, def.model_path, armoured])
		ok = ok and good
	_check(ok, "six generals, each on its own dragon body: 5 bars, armoured heavies, not in the lobby roster")
	_check(CharacterRegistry.GENERAL_IDS.size() == 6 and Tuning.story.general_pool == CharacterRegistry.GENERAL_IDS,
			"the general pool is the six generals")
	var g := CharacterRegistry.GENERAL_IDS[0]
	_check(MatchConfig.dict_character({"c": String(g)}, "c") == null
			and MatchConfig.dict_character({"c": String(g)}, "c", true) == g,
			"a general passes only where a boss goes")


func _test_draw_and_config() -> void:
	var chars: Array[StringName] = [&"brawler"]
	var r := StoryRun.create(5, chars)
	_check(r.generals.size() == Tuning.story.generals_per_run
			and r.generals.all(func(g: StringName) -> bool: return CharacterRegistry.is_general(g)),
			"a run draws %d generals (%s)" % [Tuning.story.generals_per_run, r.generals])
	var cfg := r.stage_config()
	var back := MatchConfig.from_dict(cfg.to_dict())
	_check(back != null and back.story.general == r.generals[0]
			and back.coop.waves[back.coop.waves.size() - 1].boss == r.generals[0],
			"a stage config with its general survives the wire / replay round trip")
	var r2 := StoryRun.from_dict(r.to_dict())
	_check(r2 != null and r2.generals == r.generals, "the suspend file keeps the drawn generals")


func _test_boss_flag() -> void:
	var d := _director()
	var boss := _to_boss(d)
	if not _check(boss != null, "the general comes out"):
		return
	var minion_flag := Util.enemies(d).any(func(f: Fighter) -> bool: return f != boss and f.boss)
	_check(boss.boss and not minion_flag and not d.fighter_for_slot(0).boss, "only the general is a boss")
	_check(boss.body_color == boss.def.color and is_equal_approx(boss.health_scale, 1.0),
			"it wears its own colour, its health unscaled")
	var snap := d.save_state()
	var id := boss.sim_id
	d.remove_fighter(boss)
	d.load_state(snap)
	var rebuilt: Fighter = null
	for f in d.fighters:
		if f.sim_id == id:
			rebuilt = f
	_check(rebuilt != null and rebuilt != boss and rebuilt.boss and rebuilt.body_color == rebuilt.def.color,
			"a rollback rebuild is a boss again")


func _test_tokens() -> void:
	# At the ring's edge in the player's view: no token from outside it.
	var arenas := Tuning.story.ringside_arenas
	Tuning.story.ringside_arenas = []
	var d := _director()
	Tuning.story.ringside_arenas = arenas
	Tuning.story.general_entry_ratio = 0.5  # the default is a duel (story_ringside_test)
	var boss := _to_boss(d, true)
	Tuning.story.general_entry_ratio = 1.0
	if not _check(boss != null, "the general comes out with a minion"):
		return
	var minion: Fighter = null
	for f in Util.enemies(d):
		if f != boss and not f.is_ko():
			minion = f
	var p := d.fighter_for_slot(0)
	if not _check(minion != null, "a minion stands beside it"):
		return
	var enc := d.encounter
	for f: Fighter in [boss, minion]:
		f.target = p
		enc.release(f)
	enc.request_token(minion, p, EncounterDirector.Kind.MELEE)
	enc.sim_tick(d.tick)
	_check(enc.holds_token(minion, EncounterDirector.Kind.MELEE), "the minion gets the player's token")
	_check(enc.request_token(boss, p, EncounterDirector.Kind.MELEE), "the boss gets its token at once, past the cap")
	_check(enc.request_token(boss, p, EncounterDirector.Kind.RANGED)
			and not enc.holds_token(boss, EncounterDirector.Kind.MELEE)
			and enc.holders(p, EncounterDirector.Kind.RANGED).count(boss.slot) == 1,
			"it holds one token at a time")
	enc.release(minion)
	enc.request_token(minion, p, EncounterDirector.Kind.MELEE)
	enc.sim_tick(d.tick)
	if Tuning.coop.attackers_per_player == 1:
		_check(not enc.holds_token(minion, EncounterDirector.Kind.MELEE),
				"while the boss is on the player a minion waits (one attacker at a time)")


func _test_cpu_profile() -> void:
	var d := _director()
	var boss := _to_boss(d)
	if boss == null:
		_check(false, "the general comes out")
		return
	d.step()
	var src := d.sources[d.fighters.find(boss)] as CpuInput
	var prof := Tuning.cpu.for_character(boss.def.id)
	_check(src != null and src.brain.cfg == prof and prof != Tuning.cpu and Tuning.cpu.boss_profiles.has(boss.def.id),
			"the general's CPU plays its boss profile (%s)" % boss.def.id)
	var ok := true
	for id in CharacterRegistry.GENERAL_IDS:
		ok = ok and Tuning.cpu.boss_profiles.has(id) and Tuning.cpu.for_character(id) != Tuning.cpu
	_check(ok and Tuning.cpu.for_character(&"brawler") == Tuning.cpu, "every general has a profile, the roster none")
	var t := Tuning.cpu.for_character(&"dragon_grappler")
	_check(t.throw_chance == Tuning.cpu.boss_profiles[&"dragon_grappler"]["throw_chance"]
			and t.throw_chance != Tuning.cpu.throw_chance, "a profile's values are laid over the shared tuning")
	var own := src.brain.level
	_check(is_equal_approx(src.brain.skill, prof.level_skills[own]),
			"its brain plays at its own skill for level %d (%.2f)" % [own, src.brain.skill])
	for id in CharacterRegistry.GENERAL_IDS:
		var p := Tuning.cpu.for_character(id)
		var rising := p.level_skills.size() == p.level_count()
		for i in range(1, p.level_skills.size()):
			rising = rising and p.level_skill(i) > p.level_skill(i - 1)
		_check(rising, "%s: one skill per level, each above the last" % id)
	_check(is_equal_approx(Tuning.cpu.level_skill(7), 1.0) and is_equal_approx(Tuning.cpu.level_skill(0), 0.0),
			"the roster keeps the evenly spaced skills")


func _test_mid_and_ko_orbs() -> void:
	var d := _director()
	var boss := _to_boss(d)
	if boss == null:
		_check(false, "the general comes out")
		return
	var seen := {}
	_boss_orbs(d, seen)
	var at := Tuning.story.general_health_drop_at / 1000.0
	boss.health = boss.tuning.max_health * (at + 0.05)
	d.step()
	_check(_boss_orbs(d, seen) == 0 and d.story.carries_mid_orb(boss.slot), "no orb above general_health_drop_at")
	var snap := d.save_state()
	boss.health = boss.tuning.max_health * at
	d.step()
	_check(_boss_orbs(d, seen) == 1 and not d.story.carries_mid_orb(boss.slot), "a big orb at general_health_drop_at")
	boss.health = boss.tuning.max_health * 0.1
	d.step()
	_check(_boss_orbs(d, seen) == 0, "only one mid-fight orb")
	d.load_state(snap)
	_check(d.story.carries_mid_orb(boss.slot), "the mid-fight orb is in the snapshot")
	boss = d.fighters.filter(func(f: Fighter) -> bool: return f.boss)[0]
	boss.health = boss.tuning.max_health * at
	d.step()
	boss.health = 0.0
	d.step()
	var seen2 := {}
	_check(_boss_orbs(d, seen2) == 2, "after a rollback: the mid orb, then another when beaten")


func _test_one_blow_orbs() -> void:
	var d := _director()
	var boss := _to_boss(d)
	if boss == null:
		_check(false, "the general comes out")
		return
	var seen := {}
	_boss_orbs(d, seen)
	boss.health = 0.0
	d.step()
	_check(_boss_orbs(d, seen) == 2, "a general beaten in one blow still drops both orbs")


func _test_hq_boss_no_orbs() -> void:
	var d := _director(Tuning.story.stage_count() - 1)
	var boss := _to_boss(d)
	if boss == null:
		_check(false, "the HQ boss comes out")
		return
	var seen := {}
	boss.health = 0.0
	d.step()
	_check(boss.boss and not CharacterRegistry.is_general(boss.def.id) and _boss_orbs(d, seen) == 0,
			"the HQ boss (no general) drops no general orbs")


func _test_shop_moves() -> void:
	var g := &"dragon_grappler"
	var def := CharacterRegistry.load_def(g)
	var ref := StoryBuild.move_ref(g, def.heavy_low)
	var without := StoryBuild.all_role_moves()
	var with := StoryBuild.all_role_moves([g])
	_check(not without.any(func(r: String) -> bool: return r.begins_with("dragon_")) and with.has(ref)
			and with.size() > without.size() and with.slice(0, without.size()) == without,
			"a general's role moves join the candidates only once beaten")
	_check(StoryBuild.resolve_move(ref) == def.move(def.heavy_low) and StoryBuild.role_of(ref) == &"heavy_low",
			"a general's move ref resolves")
	var b := StoryBuild.empty()
	b["loadout"] = {"heavy_low": ref}
	_check(StoryBuild.from_dict(b) != null, "a build with a general's move survives the save")
	var lo := StoryBuild.loadout_def(CharacterRegistry.load_def(&"brawler"), {"heavy_low": ref})
	_check(lo.heavy_low == def.heavy_low and lo.move(def.heavy_low) != null, "and the Brawler can use it")
	_check(StoryUnlocks.generals().is_empty() and StoryUnlocks.beat_general(g) and StoryUnlocks.generals() == [g]
			and not StoryUnlocks.beat_general(&"brawler"), "beaten generals are kept on this machine (generals only)")
	var chars: Array[StringName] = [&"brawler"]
	var r := StoryRun.create(3, chars)
	var all := CharacterRegistry.GENERAL_IDS.duplicate()
	var offered := r.shop_moves(0, [], all)
	_check(offered.size() == Tuning.story.shop_move_offers and r.shop_moves(0, [ref], all).has(ref),
			"the shop draws from them")
