extends Node
## Story pickups under rollback (docs/SPEC_story.md §5.2, §15): save a stage
## mid-drop with live coins and orbs, run K ticks (pickups fall, slide,
## get collected and expire, new ones drop), load, run again: identical
## state and StateHash, with collected pickups rebuilt through the
## EntityFactory. The same inside the stage clear window, and a restart
## of the stage replays identically. Run as a scene:
##   godot --headless res://tests/pickup_rollback_test.tscn

const Util := preload("res://tests/story_stage_util.gd")
const K := 150

var _failures := 0


func _ready() -> void:
	_test_mid_drop()
	_test_clear_window()
	_test_restart()
	print("PICKUP ROLLBACK TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _director() -> MatchDirector:
	for c in get_children():
		c.queue_free()
	var chars: Array[StringName] = [&"brawler", &"bulk"]
	return Util.director(self, 77, chars, 0, func(cfg: MatchConfig) -> void:
		cfg.story.health_drops = 6)


## Chip and KO the first minions so coins and orbs are in the air and on
## the floor, a coin next to a player (collected within K).
func _make_drops(d: MatchDirector) -> void:
	for i in 40:
		var n := 0
		for f in Util.enemies(d):
			if not f.is_ko() and not f.is_entering():
				f.health = maxf(f.health - f.tuning.max_health * (0.6 if n == 0 else 0.3), 0.0)
				n += 1
		d.step()
	var p0 := d.fighter_for_slot(0)
	p0.health = p0.tuning.max_health * 0.5
	var near := Pickup.new()
	d.spawn_entity(near)
	near.drop(Pickup.Kind.GOLD, 3, p0.global_position + Vector3(1.2, 1.0, 0.0), Vector3.ZERO)


func _round_trip(d: MatchDirector, label: String) -> void:
	var snap := d.save_state()
	var ids_at_snap := {}
	for p in Util.pickups(d):
		ids_at_snap[p.sim_id] = true
	for i in K:
		d.step()
	var a := var_to_str(d.save_state())
	var hash_a := StateHash.of(d)
	var gone := 0
	var live := {}
	for p in Util.pickups(d):
		live[p.sim_id] = true
	for id: int in ids_at_snap:
		if not live.has(id):
			gone += 1
	d.load_state(snap)
	var back := 0
	for p in Util.pickups(d):
		if ids_at_snap.has(p.sim_id):
			back += 1
	_check(back == ids_at_snap.size(), "%s: load brings back every pickup of the snapshot (%d)" % [label, back])
	for i in K:
		d.step()
	_check(var_to_str(d.save_state()) == a and StateHash.of(d) == hash_a,
			"%s: re-simulated %d ticks identically (%d pickups collected / expired meanwhile)" % [label, K, gone])
	_check(gone > 0, "%s: some pickups were rebuilt by the factory" % label)


func _test_mid_drop() -> void:
	var d := _director()
	_make_drops(d)
	var coins := Util.pickups(d, Pickup.Kind.GOLD).size()
	var orbs := Util.pickups(d, Pickup.Kind.HEALTH).size()
	_check(coins > 0 and orbs > 0, "live coins (%d) and orbs (%d) at the snapshot" % [coins, orbs])
	_check(d.save_state().has("story"), "the snapshot holds the story stage state")
	_round_trip(d, "mid-drop")


func _test_clear_window() -> void:
	var d := _director()
	for i in 30000:
		Util.shield_team(d)
		for f in Util.enemies(d):
			if not f.is_ko() and not f.is_entering():
				f.health = 0.0
		d.step()
		if d.coop.is_clearing() or d.phase == MatchDirector.Phase.MATCH_OVER:
			break
	if not _check(d.coop.is_clearing(), "reached the clear window"):
		return
	var snap := d.save_state()
	for i in Tuning.story.stage_clear_frames + 10:
		d.step()
	var a := var_to_str(d.save_state())
	var purse := d.story.purse(0) + d.story.purse(1)
	d.load_state(snap)
	_check(d.coop.is_clearing() and d.phase == MatchDirector.Phase.FIGHT, "load reopens the clear window")
	for i in Tuning.story.stage_clear_frames + 10:
		d.step()
	_check(var_to_str(d.save_state()) == a and d.story.purse(0) + d.story.purse(1) == purse
			and d.phase == MatchDirector.Phase.MATCH_OVER, "the clear window re-simulates identically")


func _test_restart() -> void:
	var d := _director()
	_make_drops(d)
	for i in K:
		d.step()
	var a := var_to_str(d.save_state())
	d.restart()
	_check(Util.pickups(d).is_empty() and d.story.dropped_gold() == 0, "a restart clears the floor and the purses")
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	_make_drops(d)
	for i in K:
		d.step()
	_check(var_to_str(d.save_state()) == a, "the restarted stage replays identically")
