extends Node
## Story mode build step 4, builds in the sim (docs/SPEC_story.md §7.2-§7.4):
## max health / ki bars / armour steps change the fighter's numbers by the
## tuned amounts (also on a fighter rebuilt by load_state); the passives
## (Second wind once per stage and across save/load, Iron skin, Ki thief,
## Gold sense, Perfect payout out of the budget); a hired ally plays as a
## CPU on team 0, fills its hirer's purse and carries its health. Run as a
## scene:
##   godot --headless res://tests/story_build_test.tscn

const Util := preload("res://tests/story_stage_util.gd")
const MAX_STEPS := 30000

var _failures := 0


func _ready() -> void:
	var tests: Array[Callable] = [
		_test_numbers, _test_rebuilt, _test_second_wind, _test_iron_skin, _test_ki_thief,
		_test_gold_sense, _test_perfect_payout, _test_ally,
	]
	for t in tests:
		t.call()
	print("STORY BUILD TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


## Stage 0 with player slot 0 on `build` (merged into an empty one).
func _director(build: Dictionary = {}) -> MatchDirector:
	for c in get_children():
		remove_child(c)
		c.free()
	var b := StoryBuild.empty()
	b.merge(build, true)
	var chars: Array[StringName] = [&"brawler"]
	return Util.director(self, 33, chars, 0, func(cfg: MatchConfig) -> void:
		cfg.story.builds[0]["build"] = StoryBuild.normalized(b))


func _hitbox(attacker: Fighter, move: MoveData) -> Hitbox:
	var hb := Hitbox.new()
	hb.source = attacker
	hb.attacker = attacker
	hb.move = move
	hb.hit_id = 999
	hb.forward = Vector3.FORWARD
	hb.right = Vector3.RIGHT
	hb.origin = attacker.global_position
	hb.a = attacker.global_position
	hb.b = hb.a
	return hb


## A minion standing on the field (out of its entry).
func _minion(d: MatchDirector) -> Fighter:
	for i in 600:
		for f in Util.enemies(d):
			if not f.is_entering() and not f.is_ko() and not d.coop.is_boss_slot(f.slot):
				return f
		Util.shield_team(d)
		d.step()
	return null


## Health the player loses to one fresh hit of the minion's heavy.
func _damage_taken(d: MatchDirector) -> float:
	var p := d.fighter_for_slot(0)
	var m := _minion(d)
	p.health = p.tuning.max_health
	p._clear_combo_segment()
	p._combo_hits_taken = 0
	var before := p.health
	p.receive_hit(_hitbox(m, m.def.move(m.def.heavy)))
	return before - p.health


func _test_numbers() -> void:
	var st := Tuning.story
	var base := _director()
	var p0 := base.fighter_for_slot(0)
	var base_tuning := p0.tuning
	var base_health := p0.tuning.max_health
	var base_ki := p0.ki_max()
	var base_dmg := _damage_taken(base)
	var d := _director({"max_health_steps": 2, "ki_bar_steps": 1, "armor_steps": 2})
	var p := d.fighter_for_slot(0)
	_check(is_equal_approx(p.tuning.max_health, base_health * (1.0 + 2 * st.max_health_step / 100.0)),
			"max health steps: +%d%% each" % st.max_health_step)
	_check(is_equal_approx(p.ki_max(), base_ki + p.tuning.ki_bar_size), "a ki step adds one bar")
	var dmg := _damage_taken(d)
	_check(base_dmg > 0.0 and is_equal_approx(dmg, base_dmg * StoryBuild.armor_percent(2) / 100.0),
			"armour steps: -%d%% damage each" % st.armor_step)
	_check(StoryBuild.armor_percent(99) == st.armor_floor_percent, "armour stops at its floor")
	_check(base_tuning != p.tuning and Tuning.fighter.max_health == base_health,
			"a build changes a private tuning copy, never the shared one")
	_check(Util.enemies(d).all(func(e: Fighter) -> bool: return e.story_build.is_empty()),
			"enemies get no build")
	var capped := _director({"ki_bar_steps": 20})
	_check(capped.fighter_for_slot(0).tuning.ki_bars == maxi(st.max_ki_bars, Tuning.fighter.ki_bars),
			"ki bars stop at max_ki_bars")


func _test_rebuilt() -> void:
	var d := _director({"max_health_steps": 3, "armor_steps": 1, "passives": ["iron_skin"]})
	var f := d.fighter_for_slot(0)
	var snap := d.save_state()
	d.remove_fighter(f)
	d.load_state(snap)
	var g := d.fighter_for_slot(0)
	_check(g != f and is_equal_approx(g.tuning.max_health, f.tuning.max_health)
			and g.damage_taken_mult == f.damage_taken_mult and g.has_passive(&"iron_skin"),
			"a fighter rebuilt by load_state gets the same build")
	_check(StateHash.of(d) == StateHash.of_state(snap), "and the snapshot hashes the same")


func _test_second_wind() -> void:
	var d := _director({"passives": ["second_wind"]})
	var p := d.fighter_for_slot(0)
	var m := _minion(d)
	var heavy := m.def.move(m.def.heavy)
	var snap := d.save_state()
	p.health = 1.5
	p.receive_hit(_hitbox(m, heavy))
	_check(is_equal_approx(p.health, 1.0) and not p.is_ko() and not p.is_downed() and p.is_invulnerable(),
			"Second wind: a knockout blow leaves 1 HP and a moment of invulnerability")
	var after := d.save_state()
	p._invuln_frames = 0
	p.health = 1.5
	p.receive_hit(_hitbox(m, heavy))
	_check(p.health <= 0.0, "only once per stage")
	d.load_state(snap)
	p = d.fighter_for_slot(0)
	p.health = 1.5
	p.receive_hit(_hitbox(m, heavy))
	_check(is_equal_approx(p.health, 1.0), "loading a snapshot from before the use gives it back")
	d.load_state(after)
	p = d.fighter_for_slot(0)
	p._invuln_frames = 0
	p.health = 1.5
	p.receive_hit(_hitbox(m, heavy))
	_check(p.health <= 0.0, "loading one from after keeps it spent")
	var plain := _director()
	var q := plain.fighter_for_slot(0)
	var n := _minion(plain)
	q.health = 1.5
	q.receive_hit(_hitbox(n, n.def.move(n.def.heavy)))
	_check(q.health <= 0.0, "without the passive the blow knocks out")


## The first knockdown move of `def`'s roles (finisher, then the heavies).
func _knockdown_move(def: CharacterDef) -> MoveData:
	for id: StringName in [def.finisher, def.heavy_low, def.heavy_high, def.heavy, def.dash_attack]:
		var mv := def.move(id)
		if mv != null and mv.knockdown:
			return mv
	return null


func _test_iron_skin() -> void:
	for skin: bool in [false, true]:
		var d := _director({"passives": ["iron_skin"]} if skin else {})
		var p := d.fighter_for_slot(0)
		var m := _minion(d)
		var kd := _knockdown_move(m.def)
		if not _check(kd != null, "the minion has a knockdown move"):
			return
		p.health = p.tuning.max_health
		p.receive_hit(_hitbox(m, kd))
		var s := p.current_state_name()
		if skin:
			_check(s == &"hitstun", "Iron skin: a minion's knockdown is a flinch (got %s)" % s)
		else:
			_check(s == &"knockdown", "without it the same hit knocks down (got %s)" % s)


func _test_ki_thief() -> void:
	var gains: Array[float] = []
	for thief: bool in [false, true]:
		var d := _director({"passives": ["ki_thief"]} if thief else {})
		var p := d.fighter_for_slot(0)
		var m := _minion(d)
		p.ki = 0.0
		m.receive_hit(_hitbox(p, p.def.move(p.def.light_string[0])))
		gains.append(p.ki)
	_check(is_equal_approx(gains[1] - gains[0], StoryBuild.passive_amount(&"ki_thief")) and gains[1] > gains[0],
			"Ki thief: hits on minions refill %.0f extra ki" % StoryBuild.passive_amount(&"ki_thief"))


func _test_gold_sense() -> void:
	var r := Tuning.story.coin_magnet_radius
	for sense: bool in [false, true]:
		var d := _director({"passives": ["gold_sense"]} if sense else {})
		var p := d.fighter_for_slot(0)
		var coin := Pickup.new()
		d.spawn_entity(coin)
		coin.drop(Pickup.Kind.GOLD, 5, p.global_position + Vector3(r * 1.5, 0.0, 0.0), Vector3.ZERO)
		var taker := d.story.taker_for(coin, r, true)
		if sense:
			_check(taker == p, "Gold sense: the magnet reaches %.1fx as far" % StoryBuild.passive_amount(&"gold_sense"))
		else:
			_check(taker == null, "without it a coin at 1.5x the radius stays put")
		_check(d.story.taker_for(coin, Tuning.story.pickup_radius) == null, "collecting reach is unchanged")


func _test_perfect_payout() -> void:
	var d := _director({"passives": ["perfect_payout"]})
	var p := d.fighter_for_slot(0)
	var m := _minion(d)
	var carried := d.story.carried_gold()
	var dropped := d.story.dropped_gold()
	p._on_perfect_dodge(_hitbox(m, m.def.move(m.def.heavy)))
	var amount := roundi(StoryBuild.passive_amount(&"perfect_payout"))
	_check(d.story.dropped_gold() - dropped == amount and carried - d.story.carried_gold() == amount,
			"Perfect payout: a perfect dodge shakes %d gold loose from the attacker" % amount)
	# Play the stage out: the total dropped is still exactly the budget.
	for i in MAX_STEPS:
		if d.phase == MatchDirector.Phase.MATCH_OVER:
			break
		Util.shield_team(d)
		for f in Util.enemies(d):
			if not f.is_ko() and not f.is_entering():
				if i % 7 == 0:
					p._on_perfect_dodge(_hitbox(f, f.def.move(f.def.heavy)))
				f.health = maxf(f.health - f.tuning.max_health * 0.05, 0.0)
		d.step()
	_check(d.phase == MatchDirector.Phase.MATCH_OVER
			and d.story.dropped_gold() == d.config.story.gold_budget + d.config.story.general_gold,
			"payouts come out of the budget: the stage drops exactly it, no more")


func _test_ally() -> void:
	var chars: Array[StringName] = [&"brawler"]
	var r := StoryRun.create(5, chars)
	r.ally = {"character": &"titan", "owner": 0, "health_permille": 800, "revived": false}
	var cfg := r.stage_config()
	var ps := cfg.players[cfg.players.size() - 1]
	_check(cfg.players.size() == 2 and ps.slot == 1 and ps.input_kind == PlayerSlotConfig.InputKind.CPU
			and ps.character_id == &"titan" and ps.cpu_level == StoryTuning.pick(Tuning.story.ally_level, 0),
			"a hired ally is a CPU player on team 0 at the stage's ally level")
	_check(cfg.story.purse_slot(1) == 0 and cfg.story.build_for(1) == StoryBuild.empty(),
			"its pickups go to its hirer's purse; it has no build")
	var back := MatchConfig.from_dict(cfg.to_dict())
	_check(back != null and back.to_dict() == cfg.to_dict(), "the ally's stage config survives the wire form")
	for c in get_children():
		remove_child(c)
		c.free()
	var d := MatchDirector.new()
	d.auto_step = false
	d.source_factory = func(_p: PlayerSlotConfig) -> InputSource: return ScriptedInput.new()
	add_child(d)
	d.setup(cfg)
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	var a := d.fighter_for_slot(1)
	_check(a != null and a.team == CoopRun.HUMAN_TEAM and is_equal_approx(a.health_ratio(), 1.0),
			"the ally plays on the team (its start health with the top-up: full here)")
	var coin := Pickup.new()
	d.spawn_entity(coin)
	coin.drop(Pickup.Kind.GOLD, 7, a.global_position, Vector3.ZERO)
	d.story.collect(coin, a)
	_check(d.story.purse(0) == 7 and d.story.purse(1) == 0, "a coin the ally picks up fills its hirer's purse")
	var res := StoryRun.result_from(d)
	res["cleared"] = true
	res["slots"][1]["health_permille"] = 420
	r.apply_result(res)
	_check(not r.ally.is_empty() and int(r.ally["health_permille"]) == 420 and int(r.players[0]["gold"]) == 7,
			"the ally carries its health into the next stage; the gold is the hirer's")
	var res2 := res.duplicate(true)
	res2["stage"] = r.stage
	res2["slots"][1]["out"] = true
	r.apply_result(res2)
	_check(r.ally.is_empty(), "an ally that ends a stage down is gone")
