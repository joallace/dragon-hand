extends Node
## Story fighters waiting outside the ring and the general's entrance
## (docs/SPEC_story.md §6.1): the roster matches who really enters (and who
## would without a ringside), each fighter lands in front of its seat, the
## general comes in alone after every minion is down, team 0 has no control
## and nothing hurts or runs out meanwhile, a rollback in the middle replays
## the same; the match scene draws exactly who is still waiting, the leap
## starts at the seat and ends on the sim's spot, the boss has the fixed bar
## and no pip. Run as a scene:
##   godot --headless res://tests/story_ringside_test.tscn

const Util := preload("res://tests/story_stage_util.gd")
const MAX_STEPS := 6000

var _failures := 0


func _ready() -> void:
	var tests: Array[Callable] = [
		_test_config, _test_roster, _test_seats, _test_general_last, _test_entrance_rules, _test_entrance_shield, _test_short_entry,
		_test_rollback, _test_leap_path, _test_view_blocking, _test_scene,
	]
	for t in tests:
		await t.call()
	print("STORY RINGSIDE TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


static func _set_ringside(cfg: MatchConfig, on: bool) -> void:
	cfg.story.ringside = on


func _director(ringside := true, stage := 0, run_seed := 21) -> MatchDirector:
	for c in get_children():
		c.queue_free()
	var chars: Array[StringName] = [&"brawler"]
	return Util.director(self, run_seed, chars, stage, _set_ringside.bind(ringside))


## Step, downing every minion that is in, until `until` says stop.
func _play(d: MatchDirector, until: Callable) -> bool:
	for i in MAX_STEPS:
		if until.call():
			return true
		Util.shield_team(d)
		for f in Util.enemies(d):
			if not f.boss and not f.is_entering() and not f.is_ko():
				f.health = 0.0
		d.step()
	return false


func _boss(d: MatchDirector) -> Fighter:
	for f in d.fighters:
		if f.boss:
			return f
	return null


func _test_config() -> void:
	var chars: Array[StringName] = [&"brawler"]
	var cfg := StoryRun.create(3, chars).stage_config()
	_check(cfg.story.ringside == (cfg.arena_id in Tuning.story.ringside_arenas), "a stage is ringside by its arena")
	cfg.story.ringside = true
	var d := cfg.to_dict()
	_check(MatchConfig.from_dict(d).story.ringside, "ringside survives the wire")
	(d["story"] as Dictionary).erase("ringside")
	_check(not MatchConfig.from_dict(d).story.ringside, "an older replay has none")
	(d["story"] as Dictionary)["ringside"] = 3
	_check(MatchConfig.from_dict(d) == null, "a wrong type is rejected")


## Slot -> character of every enemy that comes in.
func _entrants(d: MatchDirector) -> Dictionary:
	var out := {}
	_play(d, func() -> bool:
		for f in Util.enemies(d):
			out[f.slot] = f.def.id
		return _boss(d) != null)
	return out


func _test_roster() -> void:
	var with := _entrants(_director())
	var without := _entrants(_director(false))
	_check(with == without and with.size() > 1, "the same enemies come in the same order with a ringside (%s)" % [with])
	var d := _director()
	var ok := true
	for slot: int in with:
		var seat := d.coop.seat_of_slot(slot)
		if seat >= 0:
			ok = ok and d.coop.roster_character(seat) == with[slot]
	_check(ok and d.coop.roster_boss() in with.values(), "the roster names them from the start")


func _test_seats() -> void:
	var d := _director()
	var coop := d.coop
	var clear := deg_to_rad(Tuning.story.general_seat_clear_degrees)
	var boss_at := coop.seat_direction(CoopRun.BOSS_SEAT)
	var apart := INF
	var ok := true
	for i in coop.planned_minions():
		var a := coop.seat_direction(i)
		ok = ok and a.angle_to(boss_at) > clear
		for k in i:
			apart = minf(apart, a.angle_to(coop.seat_direction(k)))
	_check(ok, "nobody sits by the general")
	_check(apart > deg_to_rad(10.0), "seats are apart (%.1f deg)" % rad_to_deg(apart))
	d = _director()
	ok = true
	var seen := 0
	for f in Util.enemies(d):
		var seat := d.coop.seat_of_slot(f.slot)
		# Entered during the intro, not moved by the fight yet.
		var flat := Vector3(f.global_position.x, 0.0, f.global_position.z)
		ok = ok and seat >= 0 and flat.normalized().dot(d.coop.seat_direction(seat)) > 0.9
		seen += 1
	_check(ok and seen > 0, "the first wave lands in front of its seats")


func _test_general_last() -> void:
	var d := _director()
	var early := false
	var waiting_ok := true
	var came := _play(d, func() -> bool:
		var b := _boss(d)
		waiting_ok = waiting_ok and d.coop.boss_waiting() == (b == null)
		if b != null:
			for f in Util.enemies(d):
				early = early or (f != b and not f.is_ko())
		return b != null)
	_check(came and not early and d.coop.is_last_wave() and d.coop.enemies_left() == 1,
			"the general comes in last, once every minion is down")
	_check(waiting_ok, "it waits until it enters")
	var none := true
	for i in d.coop.planned_minions():
		none = none and not d.coop.minion_waiting(i)
	_check(none, "no minion is left waiting")
	_check(_boss(d).health_ratio() == 1.0, "at full health")


func _test_entrance_rules() -> void:
	var d := _director()
	_play(d, func() -> bool: return _boss(d) != null)
	var player := d.fighters[0]
	_check(d.coop.in_entrance() and not player.is_control_enabled(), "team 0 has no control during the entrance")
	var p := Pickup.new()
	d.spawn_entity(p)
	p.drop(Pickup.Kind.GOLD, 1, Vector3(8.0, 0.5, 0.0), Vector3.ZERO)
	var age := p.age
	var n := 1
	while d.coop.in_entrance() and n < MAX_STEPS:
		d.step()
		n += 1
	_check(absi(n - Tuning.story.general_entrance_frames) <= 2, "it lasts general_entrance_frames (%d)" % n)
	_check(p.age - age <= 1, "a coin doesn't run out meanwhile")
	_check(player.is_control_enabled() and not _boss(d).is_entering(), "then the fight is on")
	_boss(d).health = 0.0
	for i in MAX_STEPS:
		if d.phase == MatchDirector.Phase.MATCH_OVER:
			break
		d.step()
	_check(d.phase == MatchDirector.Phase.MATCH_OVER, "beating it clears the stage")


## A player's Warden shield off its arm isn't a shot: the entrance leaves it.
func _test_entrance_shield() -> void:
	for dropped: bool in [false, true]:
		for c in get_children():
			c.queue_free()
		var chars: Array[StringName] = [&"dragon_warden"]
		var d := Util.director(self, 21, chars, 0, _set_ringside.bind(true))
		_play(d, func() -> bool: return (d.coop.is_last_wave() and d.coop._queue == 0
				and d.coop._alive(CoopRun.ENEMY_TEAM) == 0))
		for i in Tuning.story.general_entry_delay_frames - 10:
			d.step()
		var w := d.fighters[0]
		w._throw_shield(w.def.move(w.def.super1))
		if dropped:
			w.drop_shield()
		_check(w._shield_bodies().size() == 1 and _boss(d) == null, "the shield is off the arm as the general comes")
		_play(d, func() -> bool: return _boss(d) != null and not d.coop.in_entrance())
		_check(w.shield_place() == Fighter.Shield.HELD or w._shield_bodies().size() == 1,
				"a %s shield can still come back after the entrance" % ["dropped" if dropped else "flying"])


## Beside a minion it gets the short way in; that minion falling meanwhile
## doesn't turn the rest of it into an entrance.
func _test_short_entry() -> void:
	Tuning.story.general_entry_ratio = 0.5
	var d := _director()
	for i in MAX_STEPS:
		if _boss(d) != null:
			break
		Util.shield_team(d)
		var kept := false
		for f in Util.enemies(d):
			if f.is_ko() or f.is_entering() or f.boss:
				continue
			if d.coop.is_last_wave() and not kept:
				kept = true
			else:
				f.health = 0.0
		d.step()
	Tuning.story.general_entry_ratio = 1.0
	for f in Util.enemies(d):
		if not f.boss:
			f.health = 0.0
	for i in 5:
		d.step()
	_check(_boss(d).is_entering() and d.coop.enemies_left() == 1 and not d.coop.in_entrance()
			and d.fighters[0].is_control_enabled(), "a short way in never becomes an entrance")


func _test_rollback() -> void:
	var d := _director()
	_play(d, func() -> bool: return _boss(d) != null)
	for from_entry: bool in [true, false]:
		if not from_entry:
			for i in 60:
				d.step()
		var snap := d.save_state().duplicate(true)
		for i in 240:
			d.step()
		var first := StateHash.of(d)
		d.load_state(snap)
		for i in 240:
			d.step()
		var second := StateHash.of(d)
		_check(first == second, "a rollback %s the entrance replays the same" % ["to the start of" if from_entry else "into"])
		d.load_state(snap)
	# Before the general exists: the load drops it and it waits again.
	d = _director()
	var before := d.save_state().duplicate(true)
	_play(d, func() -> bool: return _boss(d) != null)
	d.load_state(before)
	_check(d.coop.boss_waiting() and d.coop.minion_waiting(d.coop.planned_minions() - 1),
			"rolled back before it, everyone waits again")


func _test_leap_path() -> void:
	var from := Vector3(0, 0, 10)
	var to := Vector3(0, 0, 8)
	for general: bool in [false, true]:
		var mid := (EntryLeap.takeoff(general) + EntryLeap.touchdown(general)) * 0.5
		_check(EntryLeap.position_at(from, to, 0.0, general).is_equal_approx(from)
				and EntryLeap.position_at(from, to, 1.0, general).is_equal_approx(to)
				and EntryLeap.position_at(from, to, mid, general).y > 1.0, "the leap goes seat -> ring over the rope")


func _test_view_blocking() -> void:
	var cam := Vector3(0, 2, 26)
	var framed := Vector3(0, 0, 20)
	_check(StorySpectators.blocks(cam, framed, Vector3(0.3, 0, 23), 1.0), "a body on the line of sight blocks it")
	_check(not StorySpectators.blocks(cam, framed, Vector3(4, 0, 23), 1.0), "one beside it doesn't")
	_check(not StorySpectators.blocks(cam, framed, Vector3(0, 0, -23), 1.0), "nor one behind the fight")


func _test_scene() -> void:
	for c in get_children():
		c.queue_free()
	await get_tree().process_frame
	var chars: Array[StringName] = [&"brawler"]
	var cfg := StoryRun.create(21, chars).stage_config()
	cfg.arena_id = ArenaCatalog.BEACH_BAR
	cfg.story.ringside = true
	Game.current_config = cfg
	var scene: MatchScene = load("res://scenes/match/match.tscn").instantiate()
	add_child(scene)
	var d := scene.director
	d.auto_step = false
	var sp := scene.spectators
	var wave := d.coop._enemies_for_wave(0)
	_check(sp.seat_count() == d.coop.planned_minions() + 1, "a body for every minion and the general")
	var waiting := func() -> int:
		var n := 0
		for i in d.coop.planned_minions():
			n += int(sp.is_waiting(i))
		return n + int(sp.is_waiting(CoopRun.BOSS_SEAT))
	_check(waiting.call() == d.coop.planned_minions() + 1 - wave, "the first wave has left its seats")
	sp._update(0.0)
	_check(sp.shown_count() <= waiting.call() and sp.shown_count() > 0, "only those waiting are drawn (%d)" % sp.shown_count())
	var f := Util.enemies(d)[0]
	var v := SmoothedVisual.of(f) as FighterVisual
	var seat := sp.spot(d.coop.seat_of_slot(f.slot))
	_check(v.transform_at(0.0).origin.distance_to(seat) < 0.05, "an entering fighter is drawn at its seat first")
	var landed := [0]
	v.entry_landed.connect(func() -> void: landed[0] += 1)
	while f.is_entering():
		d.step()
		v._process(1.0 / 60.0)
	v.record()
	v.record()
	v._process(1.0 / 60.0)
	_check(v.render_transform().origin.distance_to(f.global_position) < 0.05 and landed[0] == 1,
			"it lands once, where the sim has it")
	_play(d, func() -> bool: return _boss(d) != null)
	var boss := _boss(d)
	for i in 20:
		d.step()
	scene.hud._sync_boss()
	_check(not scene.hud.boss_bar.visible and scene.hud.entrance_bands[0].visible, "the entrance opens with the bands, no bar yet")
	while d.coop.in_entrance():
		d.step()
	scene.hud._sync_boss()
	_check(scene.hud.boss_bar.visible and scene.hud.boss_bar.health.ratio == 1.0
			and not scene.hud.entrance_bands[0].visible, "then the fixed bar is up and full, the bands gone")
	var ch: CoopViewHud = scene.coop_huds[0]
	_check(ch.has_fixed_bar(boss), "no pip over the general's head")
	boss.health = boss.tuning.max_health * 0.5
	scene.hud._sync_boss()
	_check(is_equal_approx(scene.hud.boss_bar.health.ratio, 0.5), "the bar follows its health")
	scene.restart()
	scene.hud._sync_boss()
	sp._update(0.0)
	_check(waiting.call() == d.coop.planned_minions() + 1 - wave and not scene.hud.boss_bar.visible,
			"a restart in place seats everyone again")
	Game.current_config = null
	scene.queue_free()
	await get_tree().process_frame
