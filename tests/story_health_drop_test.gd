extends Node
## Story mode build step 3, health drops and the stage clear window
## (docs/SPEC_story.md §5.3, §6.4): a stage drops exactly its
## health_drops minion orbs (the same minions for the same seed); an orb
## heals by health_drop_permille; a fighter at full health leaves it for a
## hurt teammate; the clear window holds the end, flies every pickup in
## (an orb nobody needs is lost) and the health carries into the next
## stage. Run as a scene:
##   godot --headless res://tests/story_health_drop_test.tscn

const Util := preload("res://tests/story_stage_util.gd")
const MAX_STEPS := 30000

var _failures := 0


func _ready() -> void:
	var tests: Array[Callable] = [
		_test_orb_count, _test_full_health_leaves_orb, _test_clear_window, _test_clear_window_lost_orb,
		_test_health_carries,
	]
	for t in tests:
		t.call()
	print("STORY HEALTH DROP TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _director(chars: Array[StringName] = [&"brawler"], run_seed := 21) -> MatchDirector:
	for c in get_children():
		c.queue_free()
	return Util.director(self, run_seed, chars)


func _orb(d: MatchDirector, at: Vector3) -> Pickup:
	var p := Pickup.new()
	d.spawn_entity(p)
	p.drop(Pickup.Kind.HEALTH, Tuning.story.health_drop_permille, at, Vector3.ZERO)
	return p


## KO every minion as it stands, recording which slots carried an orb and
## counting the orbs dropped, until the stage ends.
func _play_out(d: MatchDirector) -> Dictionary:
	var carriers: Array[int] = []
	var seen := {}
	var orbs := 0
	for i in MAX_STEPS:
		if d.phase == MatchDirector.Phase.MATCH_OVER:
			break
		Util.shield_team(d)
		for f in Util.enemies(d):
			if not f.is_ko() and not f.is_entering():
				if d.story.carries_orb(f.slot) and not f.slot in carriers and not f.boss:
					carriers.append(f.slot)
				f.health = 0.0
		d.step()
		for p in Util.pickups(d, Pickup.Kind.HEALTH):
			if not seen.has(p.sim_id):
				seen[p.sim_id] = true
				orbs += 1
	return {"carriers": carriers, "orbs": orbs}


func _test_orb_count() -> void:
	var a := _play_out(_director())
	var want := StoryTuning.pick(Tuning.story.stage_health_drops, 0)
	# + the general's two big orbs (mid-fight and beaten; one blow drops both).
	_check(int(a["orbs"]) == want + 2 and (a["carriers"] as Array).size() == want,
			"a stage drops exactly its health drops + the general's two (%d orbs, %d minion carriers, want %d)"
			% [a["orbs"], (a["carriers"] as Array).size(), want])
	var b := _play_out(_director())
	_check(a["carriers"] == b["carriers"], "the same seed picks the same minions")


func _test_full_health_leaves_orb() -> void:
	var chars: Array[StringName] = [&"brawler", &"bulk"]
	var d := _director(chars)
	for f in Util.enemies(d):
		d.remove_fighter(f)
	for i in 2:
		d.step()  # the emptied wave's breather heals now, not during the check
	var full := d.fighter_for_slot(0)
	var hurt := d.fighter_for_slot(1)
	full.global_position = Vector3(0.3, 0.0, 0.0)
	hurt.global_position = Vector3(-0.6, 0.0, 0.0)
	hurt.health = hurt.tuning.max_health * 0.5
	var p := _orb(d, Vector3(0.0, Tuning.story.pickup_rest_height, 0.0))
	d.step()
	var heal := Tuning.story.health_drop_permille / 1000.0
	_check(p.sim_dead and absf(hurt.health_ratio() - (0.5 + heal)) < 0.001 and is_equal_approx(full.health_ratio(), 1.0),
			"the full-health fighter leaves the orb; the hurt one is healed by health_drop_permille")


## Down to the general; returns it standing (null if it never came).
func _to_general(d: MatchDirector) -> Fighter:
	for i in MAX_STEPS:
		Util.shield_team(d)
		var boss: Fighter = null
		for f in Util.enemies(d):
			if d.coop.is_boss_slot(f.slot) and not f.is_ko():
				boss = f
			elif not f.is_ko() and not f.is_entering():
				f.health = 0.0
		if boss != null and not boss.is_entering() and Util.enemies(d).all(
				func(f: Fighter) -> bool: return f == boss or f.is_ko()):
			return boss
		d.step()
	return null


func _test_clear_window() -> void:
	var d := _director()
	var boss := _to_general(d)
	if not _check(boss != null, "the general comes out"):
		return
	var p0 := d.fighter_for_slot(0)
	p0.health = p0.tuning.max_health * 0.4
	var orb := _orb(d, boss.global_position + Vector3.UP)
	boss.health = 0.0
	d.step()
	var coins := Util.pickups(d, Pickup.Kind.GOLD)
	_check(d.coop.is_clearing() and d.phase == MatchDirector.Phase.FIGHT and not coins.is_empty(),
			"the general's fall opens the clear window, its coins out (%d)" % coins.size())
	_check(Util.pickups(d).all(func(p: Pickup) -> bool: return p.homing), "every pickup flies to the team")
	var frames := 1
	while d.phase != MatchDirector.Phase.MATCH_OVER and frames < Tuning.story.stage_clear_frames + 10:
		d.step()
		frames += 1
	_check(frames >= Tuning.story.stage_clear_frames, "the stage ends only once the window closed (%d frames)" % frames)
	_check(d.phase == MatchDirector.Phase.MATCH_OVER and d.last_winner_team == CoopRun.HUMAN_TEAM, "then it is cleared")
	_check(Util.pickups(d).is_empty() and orb.sim_dead, "nothing is left on the floor")
	_check(d.story.purse(0) + d.story.expired_gold() == d.story.dropped_gold(), "every coin of the window was collected")
	_check(p0.health_ratio() > 0.4 + Tuning.story.health_drop_permille / 1000.0 - 0.002,
			"the hurt player got the orb in the window")


func _test_clear_window_lost_orb() -> void:
	var d := _director()
	var boss := _to_general(d)
	if boss == null:
		_check(false, "the general comes out")
		return
	var p0 := d.fighter_for_slot(0)
	p0.health = p0.tuning.max_health
	var orb := _orb(d, boss.global_position + Vector3.UP)
	boss.health = 0.0
	d.step()
	var left := d.story.clear_frames_left()
	d.request_world_freeze(40)
	for i in 40:
		d.step()
	# The freeze's last step already runs unfrozen (as for the round timer).
	_check(d.coop.is_clearing() and d.story.clear_frames_left() >= left - 1,
			"a world freeze holds the clear window (%d -> %d)" % [left, d.story.clear_frames_left()])
	for i in Tuning.story.stage_clear_frames + 10:
		d.step()
	_check(d.phase == MatchDirector.Phase.MATCH_OVER and orb.sim_dead and is_equal_approx(p0.health_ratio(), 1.0),
			"an orb nobody needs is lost when the window closes")


func _test_health_carries() -> void:
	var chars: Array[StringName] = [&"brawler"]
	var r := StoryRun.create(21, chars)
	var d := _director()
	var boss := _to_general(d)
	if boss == null:
		_check(false, "the general comes out")
		return
	var p0 := d.fighter_for_slot(0)
	p0.health = p0.tuning.max_health * 0.3
	_orb(d, boss.global_position + Vector3.UP)
	boss.health = 0.0
	for i in Tuning.story.stage_clear_frames + 10:
		d.step()
	var res := StoryRun.result_from(d)
	var left := int(res["slots"][0]["health_permille"])
	_check(left >= 300 + Tuning.story.health_drop_permille - 2, "the window's orb is in the stage result (%d‰)" % left)
	r.apply_result(res)
	var cfg := r.stage_config()
	_check(int(cfg.story.builds[0]["health_permille"]) == mini(left + roundi(Tuning.story.stage_start_heal_ratio * 1000), 1000),
			"and carries into the next stage (+ the stage start top-up)")
