extends Node
## Story mode build step 3, gold (docs/SPEC_story.md §5.1, §5.2, §5.4): a
## stage's carriers drop exactly the budget + the general's bonus, in whole
## coins, whoever hits and however (KOs or chip damage); expired coins lose
## their gold; pickups go to the nearest fighter, ties to the lowest slot;
## the coin magnet; purses fold into the run. Run as a scene:
##   godot --headless res://tests/story_gold_test.tscn

const Util := preload("res://tests/story_stage_util.gd")
const MAX_STEPS := 30000

var _failures := 0


func _ready() -> void:
	var tests: Array[Callable] = [
		_test_budget_by_ko, _test_budget_by_chip, _test_expiry, _test_tie_lowest_slot,
		_test_magnet, _test_grab_delay, _test_fold, _test_hud,
	]
	for t in tests:
		t.call()
	print("STORY GOLD TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _director(chars: Array[StringName] = [&"brawler"], stage := 0) -> MatchDirector:
	for c in get_children():
		c.queue_free()
	return Util.director(self, 21, chars, stage)


func _expected_gold(d: MatchDirector) -> int:
	_check(d.config.story.general_gold == StoryTuning.pick(Tuning.story.general_gold, d.config.story.stage_index),
			"the stage config carries the general's gold from tuning")
	return d.config.story.gold_budget + d.config.story.general_gold


## Play the stage to its end, beating every standing enemy with `hit`
## (enemy, step) and summing every coin dropped. Returns {"coins": [values],
## "partial": a coin dropped by a carrier still standing}.
func _play_out(d: MatchDirector, hit: Callable) -> Dictionary:
	var seen := {}
	var coins: Array[int] = []
	var partial := false
	for i in MAX_STEPS:
		if d.phase == MatchDirector.Phase.MATCH_OVER:
			break
		Util.shield_team(d)
		for f in Util.enemies(d):
			if not f.is_ko() and not f.is_entering():
				hit.call(f, i)
		d.step()
		for p in Util.pickups(d, Pickup.Kind.GOLD):
			if not seen.has(p.sim_id):
				seen[p.sim_id] = true
				coins.append(p.value)
				if not partial:
					for f in Util.enemies(d):
						if not f.is_ko() and f.health < f.tuning.max_health \
								and f.global_position.distance_to(p.global_position) < 3.0:
							partial = true
	# Coins collected on the tick they dropped never show in pickups(): count
	# them through the stage's own total.
	return {"coins": coins, "partial": partial}


func _test_budget_by_ko() -> void:
	var d := _director()
	var res := _play_out(d, func(f: Fighter, _i: int) -> void: f.health = 0.0)
	var expected := _expected_gold(d)
	_check(d.phase == MatchDirector.Phase.MATCH_OVER and d.last_winner_team == CoopRun.HUMAN_TEAM,
			"KO everything: the stage is cleared")
	_check(d.story.dropped_gold() == expected and expected > 0,
			"KOs drop exactly the budget + the general's bonus (%d of %d)" % [d.story.dropped_gold(), expected])
	var sum := 0
	for v: int in res["coins"]:
		sum += v
	_check(sum <= expected and (res["coins"] as Array).all(func(v: int) -> bool: return v > 0),
			"every coin is a whole, positive amount (%d seen)" % sum)
	_check(d.story.purse(0) + d.story.expired_gold() == expected,
			"picked up + expired = everything dropped (%d + %d)" % [d.story.purse(0), d.story.expired_gold()])
	_check(d.story.carried_gold() == 0 and Util.pickups(d).is_empty(), "nothing left carried or on the floor")


func _test_budget_by_chip() -> void:
	var d := _director()
	var res := _play_out(d, func(f: Fighter, i: int) -> void:
		if i % 12 == 0:
			f.health = maxf(f.health - f.tuning.max_health * 0.23, 0.0))
	var expected := _expected_gold(d)
	_check(d.story.dropped_gold() == expected,
			"chip damage drops the same total (%d of %d)" % [d.story.dropped_gold(), expected])
	_check(bool(res["partial"]), "a hurt carrier drops coins before its KO")
	_check(d.story.purse(0) + d.story.expired_gold() == expected, "chip: picked up + expired = dropped")


## A coin at `at`; `landed`: already past its grab delay (takeable now).
func _lone_coin(d: MatchDirector, value: int, at: Vector3, landed := true) -> Pickup:
	var p := Pickup.new()
	d.spawn_entity(p)
	p.drop(Pickup.Kind.GOLD, value, at, Vector3.ZERO)
	if landed:
		p.age = Tuning.story.coin_grab_delay_frames
	return p


## A dropped coin falls for coin_grab_delay_frames out of reach (no pickup,
## no magnet) even right on a fighter, then floats in and is collected.
func _test_grab_delay() -> void:
	var d := _director()
	_freeze_enemies(d)
	var f := d.fighter_for_slot(0)
	var t := Tuning.story
	_check(t.coin_grab_delay_frames > 0, "coins have a grab delay")
	var on := _lone_coin(d, 6, f.global_position + Vector3.UP * t.pickup_rest_height, false)
	var gap := (t.pickup_radius + t.coin_magnet_radius) * 0.5
	var near_at := f.global_position + Vector3(gap, t.pickup_rest_height, 0.0)
	var near := _lone_coin(d, 2, near_at, false)
	for i in t.coin_grab_delay_frames - 1:
		d.step()
	_check(not on.sim_dead and d.story.purse(0) == 0, "a coin on the fighter isn't taken during the delay")
	_check(not on.can_grab() and near.global_position.distance_to(near_at) < 0.001,
			"no magnet pull during the delay")
	d.step()
	_check(on.sim_dead and d.story.purse(0) == 6, "taken once the delay is over")
	d.step()
	_check(not near.sim_dead and near.global_position.distance_to(near_at) > 0.01,
			"then a nearby coin floats toward the fighter")
	for i in 60:
		d.step()
	_check(d.story.purse(0) == 8, "and is collected")
	# A real drop: the hit that releases gold never takes it at once, and the
	# carrier says so (gold_dropped, the coin_drop sound) once per release.
	var d2 := _director()
	var drops: Array[Dictionary] = []
	var carrier: Fighter = null
	for e in Util.enemies(d2):
		if not e.is_entering():
			carrier = e
			break
	carrier.event.connect(func(kind: StringName, data: Dictionary) -> void:
		if kind == &"gold_dropped":
			drops.append(data))
	var hero := d2.fighter_for_slot(0)
	hero.global_position = carrier.global_position + Vector3(0.3, 0.0, 0.0)
	carrier.health = carrier.tuning.max_health * 0.5
	d2.step()
	var coins := Util.pickups(d2, Pickup.Kind.GOLD)
	_check(drops.size() == 1 and int(drops[0].get("value", 0)) > 0, "a release emits one gold_dropped (%d)" % drops.size())
	_check(not coins.is_empty() and d2.story.purse(0) == 0, "its coins are in the air, not in the purse")
	var air := 0
	for i in t.coin_grab_delay_frames - 1:
		hero.global_position = carrier.global_position + Vector3(0.3, 0.0, 0.0)
		d2.step()
		if coins.any(func(p: Pickup) -> bool: return p.global_position.y > t.pickup_rest_height + 0.01):
			air += 1
	_check(d2.story.purse(0) == 0, "nobody takes them while they fall")
	_check(air >= t.coin_grab_delay_frames * 3 / 4, "they stay airborne most of the delay (%d frames)" % air)
	_check(ResourceLoader.exists("res://assets/sfx/coin_drop.wav"), "the coin_drop sound is rendered")


## A point on the floor far from every fighter.
func _far_point(d: MatchDirector) -> Vector3:
	var best := Vector3.ZERO
	var best_d := -1.0
	for k in 16:
		var a := TAU * k / 16.0
		var q := Vector3(sin(a), 0.0, cos(a)) * (d.arena_radius * 0.6)
		var near := INF
		for f in d.fighters:
			near = minf(near, Vector2(f.global_position.x - q.x, f.global_position.z - q.z).length())
		if near > best_d:
			best_d = near
			best = q
	return best + Vector3.UP * Tuning.story.pickup_rest_height


func _freeze_enemies(d: MatchDirector) -> void:
	for f in Util.enemies(d):
		d.remove_fighter(f)


func _test_expiry() -> void:
	var d := _director()
	_freeze_enemies(d)
	var p := _lone_coin(d, 9, _far_point(d), false)
	for i in Tuning.story.coin_lifetime_frames - 1:
		d.step()
	_check(not p.sim_dead and d.story.expired_gold() == 0, "a coin lasts its lifetime")
	for i in 3:
		d.step()
	_check(d.story.expired_gold() == 9 and d.story.purse(0) == 0, "an expired coin's gold is lost")


func _test_tie_lowest_slot() -> void:
	var chars: Array[StringName] = [&"brawler", &"bulk"]
	var d := _director(chars)
	_freeze_enemies(d)
	var a := d.fighter_for_slot(0)
	var b := d.fighter_for_slot(1)
	a.global_position = Vector3(0.5, 0.0, 0.0)
	b.global_position = Vector3(-0.5, 0.0, 0.0)
	_lone_coin(d, 7, Vector3(0.0, Tuning.story.pickup_rest_height, 0.0))
	d.step()
	_check(d.story.purse(0) == 7 and d.story.purse(1) == 0, "equal distance: the lowest slot takes the coin")
	b.global_position = Vector3(-0.3, 0.0, 0.0)
	a.global_position = Vector3(0.6, 0.0, 0.0)
	_lone_coin(d, 4, Vector3(0.0, Tuning.story.pickup_rest_height, 0.0))
	d.step()
	_check(d.story.purse(1) == 4 and d.story.purse(0) == 7, "otherwise the nearest takes it")


func _test_magnet() -> void:
	var d := _director()
	_freeze_enemies(d)
	var f := d.fighter_for_slot(0)
	var t := Tuning.story
	var gap := (t.pickup_radius + t.coin_magnet_radius) * 0.5
	var at := f.global_position + Vector3(gap, t.pickup_rest_height, 0.0)
	var p := _lone_coin(d, 3, at)
	d.step()
	_check(not p.sim_dead and p.global_position.distance_to(at) > 0.01, "inside the magnet radius a coin slides in")
	for i in 60:
		d.step()
	_check(d.story.purse(0) == 3, "the magnetised coin is collected")
	var far := _lone_coin(d, 5, _far_point(d))
	var start := far.global_position
	for i in 10:
		d.step()
	_check(far.global_position.distance_to(start) < 0.001, "outside it the coin stays put")


func _test_hud() -> void:
	for c in get_children():
		c.queue_free()
	var hud := MatchHud.new()
	var chars: Array[StringName] = [&"brawler"]
	var d := Util.director(self, 21, chars, 0, Callable(), hud)
	var t := Tuning.hud
	var gold: Label = hud.panels[0].get("gold") if hud.panels.has(0) else null
	_check(gold != null and gold.text == "0" and gold.has_node("Coin"), "the HUD shows the player's gold (0 at the start)")
	var enemy_panel := false
	for slot: int in hud.panels:
		if slot != 0 and hud.panels[slot].has("gold"):
			enemy_panel = true
	_check(not enemy_panel, "only team 0 gets a gold counter")
	_freeze_enemies(d)
	var f := d.fighter_for_slot(0)
	_lone_coin(d, 7, f.global_position + Vector3.UP * Tuning.story.pickup_rest_height)
	d.step()
	hud._process(0.0)
	_check(gold != null and gold.text == "7", "the counter follows the purse (7)")
	for i in 2:
		d.step()  # the emptied wave's breather heals now
	f.health = f.tuning.max_health * 0.5
	var orb := Pickup.new()
	d.spawn_entity(orb)
	orb.drop(Pickup.Kind.HEALTH, 150, f.global_position + Vector3.UP * Tuning.story.pickup_rest_height, Vector3.ZERO)
	d.step()
	var callout: Label = hud.panels[0]["callout"]
	_check(callout.text == t.text_heal % 15, "a health orb calls out its heal (%s)" % callout.text)
	var plain := MatchHud.new()
	add_child(plain)
	var vd := MatchDirector.new()
	vd.auto_step = false
	add_child(vd)
	plain.setup(vd, null)
	vd.setup(MatchConfig.from_defaults(MatchConfig.Mode.COOP))
	_check(plain.panels.values().all(func(p: Dictionary) -> bool: return not p.has("gold")),
			"no gold counter outside story mode")


func _test_fold() -> void:
	var chars: Array[StringName] = [&"brawler"]
	var r := StoryRun.create(21, chars)
	var d := _director()
	_play_out(d, func(f: Fighter, _i: int) -> void: f.health = 0.0)
	var res := StoryRun.result_from(d)
	var gold := int(res["slots"][0]["gold"])
	_check(gold == d.story.purse(0) and gold > 0, "the stage result carries the purse (%d)" % gold)
	r.players[0]["gold"] = 12
	r.apply_result(res)
	_check(int(r.players[0]["gold"]) == 12 + gold, "the run adds the stage's gold")
	var back := StoryRun.from_dict(r.to_dict())
	_check(back != null and int(back.players[0]["gold"]) == 12 + gold, "the gold survives the suspend round trip")
	var cfg := r.stage_config()
	_check(cfg.story.gold_budget == StoryTuning.pick(Tuning.story.stage_gold, 1)
			and cfg.story.health_drops == StoryTuning.pick(Tuning.story.stage_health_drops, 1),
			"the next stage's config takes its budget and health drops from tuning")
	var lost := StoryRun.create(21, chars)
	var wiped := res.duplicate(true)
	wiped["cleared"] = false
	lost.apply_result(wiped)
	_check(int(lost.players[0]["gold"]) == 0 and lost.result == StoryRun.LOST, "a wipe folds no gold (the run is lost)")
