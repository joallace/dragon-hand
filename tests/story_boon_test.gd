extends Node
## A beaten general's powers (docs/SPEC_story.md §7.5): beating one owes
## every player a pick, saved with the run until it is made; what is on offer
## (its taught moves, never one already used, filled up from the other
## generals for a player of that very general); taking one puts it in its
## role; the shop never sells a general's move; every taught move's demo
## (BoonDemo) performs and touches the sparring partner on every character;
## the choice on the story screen. Run as a scene:
##   godot --headless res://tests/story_boon_test.tscn

## Frames a demo gets for a loop.
const DEMO_FRAMES := 300

var _failures := 0


func _ready() -> void:
	var tmp := OS.get_cache_dir()
	StorySave.path = tmp.path_join("dragon_hand_boon_test_%d.dat" % OS.get_process_id())
	StoryUnlocks.path = tmp.path_join("dragon_hand_boon_unlocks_%d.cfg" % OS.get_process_id())
	_test_taught()
	_test_owed()
	_test_take()
	_test_mirror()
	_test_round_trip()
	_test_shop()
	_test_demos()
	await _test_screen()
	StorySave.clear()
	StoryUnlocks.clear()
	StorySave.path = StorySave.DEFAULT_PATH
	StoryUnlocks.path = StoryUnlocks.DEFAULT_PATH
	Game.story_run = null
	print("STORY BOON TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _run(character := &"brawler") -> StoryRun:
	return StoryRun.create(77, [character] as Array[StringName])


func _result(r: StoryRun, cleared := true) -> Dictionary:
	return {"stage": r.stage, "cleared": cleared, "slots": {0: {"health_permille": 500, "out": false, "gold": 10}}}


func _test_taught() -> void:
	var all_ok := true
	for g in CharacterRegistry.GENERAL_IDS:
		var taught := StoryBuild.taught_moves(g)
		var ok := taught.size() >= Tuning.story.boon_min_choices
		for ref in taught:
			ok = ok and ref.begins_with(String(g) + "/") and StoryBoonPanel.INPUTS.has(StoryBuild.role_of(ref))
		if not ok:
			print("  %s: %s" % [g, taught])
		all_ok = all_ok and ok
	_check(all_ok, "every general teaches enough moves, each with its input to show")
	_check(StoryBuild.taught_moves(&"brawler").is_empty(), "a roster fighter teaches none")


func _test_owed() -> void:
	var r := _run()
	_check(r.boon_slot() == -1 and r.boon_offers(0).is_empty(), "a new run owes no power")
	r.begin_stage()
	var g := r.boss_for(0)
	r.apply_result(_result(r))
	_check(r.boon_slot() == 0 and r.boon_offers(0) == StoryBuild.taught_moves(g),
			"beating a general offers what it teaches")
	var lost := _run()
	lost.continues = 1
	lost.apply_result(_result(lost, false))
	_check(lost.boon_slot() == -1, "a lost stage offers nothing")
	var last := _run()
	last.goto_stage(last.stage_count() - 1)
	last.apply_result(_result(last))
	_check(last.result == StoryRun.CLEARED and last.boon_slot() == -1, "nor does the end of the run")


func _test_take() -> void:
	var r := _run()
	r.apply_result(_result(r))
	var offers := r.boon_offers(0)
	_check(not r.take_boon(0, "titan/titan_skyline") and r.boon_slot() == 0, "only a power on offer can be taken")
	_check(r.take_boon(0, offers[1]), "take one")
	var role := String(StoryBuild.role_of(offers[1]))
	_check(r.players[0]["build"]["loadout"] == {role: offers[1]}, "it goes into its role, the other doesn't")
	_check(r.boon_slot() == -1 and not r.take_boon(0, offers[0]), "one power per general")
	r.players[0]["boon"] = StringName(offers[1].get_slice("/", 0))
	_check(not r.boon_offers(0).has(offers[1]) and r.boon_offers(0).size() == Tuning.story.boon_min_choices,
			"a power already used isn't offered again: another fills in")
	r.players[0]["boon"] = &""
	r.goto_stage(1)
	_check(r.stage_config().story.build_for(0)["loadout"] == {role: offers[1]}, "the next stage is played with it")
	var team := StoryRun.create(3, [&"brawler", &"titan"] as Array[StringName])
	team.apply_result(_result(team))
	team.take_boon(0, team.boon_offers(0)[0])
	_check(team.boon_slot() == 1, "each player picks their own")


func _test_mirror() -> void:
	var g := _run().boss_for(0)
	var r := _run(g)
	r.apply_result(_result(r))
	var offers := r.boon_offers(0)
	_check(offers.size() == Tuning.story.boon_min_choices
			and not offers.any(func(o: String) -> bool: return o.begins_with(String(g))),
			"playing that very general: other generals' powers instead")
	var again := _run(g)
	again.apply_result(_result(again))
	_check(again.boon_offers(0) == offers, "the same ones for the same seed")


func _test_round_trip() -> void:
	var r := _run()
	r.apply_result(_result(r))
	var back := StoryRun.from_dict(bytes_to_var(var_to_bytes(r.to_dict())))
	_check(back != null and back.to_dict() == r.to_dict() and back.boon_offers(0) == r.boon_offers(0),
			"a power still to pick survives the save")
	var old := r.to_dict()
	old["players"][0].erase("boon")
	_check(StoryRun.from_dict(old) != null and StoryRun.from_dict(old).boon_slot() == -1,
			"a run saved before powers still loads")
	for bad: Variant in ["brawler", "nobody", 3]:
		var d := r.to_dict()
		d["players"][0]["boon"] = bad
		_check(StoryRun.from_dict(d) == null, "from_dict rejects the power of %s" % bad)


func _test_shop() -> void:
	StoryUnlocks.clear()
	for g in CharacterRegistry.GENERAL_IDS:
		StoryUnlocks.beat_general(g)
	var old := StoryBuild.taught_moves(&"dragon_grappler")[0]
	var clean := true
	for s in 40:
		var r := StoryRun.create(s, [&"brawler"] as Array[StringName])
		r.goto_stage(1)
		for ref in r.shop_moves(0, [old]):
			clean = clean and not CharacterRegistry.is_general(StringName(ref.get_slice("/", 0)))
	_check(clean, "the shop never sells a general's move, beaten or unlocked before")


func _test_demos() -> void:
	var bad: PackedStringArray = []
	var cases := 0
	for c in CharacterRegistry.ids():
		for g in CharacterRegistry.GENERAL_IDS:
			for ref in StoryBuild.taught_moves(g):
				var d := BoonDemo.create(c, ref)
				add_child(d)
				d.set_physics_process(false)
				var frames: Array[int] = [0, 0]
				for i in DEMO_FRAMES * 2:
					frames[d.loops] += 1
					d.step()
					if d.loops > 1:
						break
				cases += 1
				if d.loops != 2 or frames[0] != frames[1] or not d.performed or not d.connected:
					bad.append("%s on %s (loops %d %s, performed %s, connected %s)" % [ref, c, d.loops, frames, d.performed, d.connected])
				remove_child(d)
				d.free()
	_check(bad.is_empty(), "%d demos perform, connect and loop alike" % cases)
	for b in bad:
		print("  ", b)


func _spawn_screen() -> StoryScreen:
	var s := (load(Game.SCENE_STORY) as PackedScene).instantiate() as StoryScreen
	s.navigate = func(_p: String) -> void: pass
	add_child(s)
	return s


func _press(action: StringName) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	get_viewport().push_input(e)


func _test_screen() -> void:
	var r := _run()
	r.apply_result(_result(r))
	Game.story_run = r
	var s := _spawn_screen()
	var panel := s.find_child("Boon", true, false) as StoryBoonPanel
	if not _check(panel != null and s.find_child("MapPanel", true, false) == null, "the choice comes before the map"):
		return
	_check(panel.cards.size() == r.boon_offers(0).size() and panel.cards[0].has_focus(), "a card per power, the first in focus")
	panel.pick(0)
	_check(panel.picked < 0, "a press while the cards come in picks nothing")
	_press(&"ui_cancel")
	_check(s.went_to == Game.SCENE_MAIN_MENU and r.boon_slot() == 0, "back leaves for the main menu, the choice kept")
	panel._clock = panel.in_seconds()
	var ref := panel.offers[1]
	panel.cards[1].pressed.emit()
	_check(Music.hushed, "the music makes room for the choir")
	_check(panel.picked == 1 and r.boon_slot() == -1
			and (r.players[0]["build"]["loadout"] as Dictionary).values() == [ref], "pressing a card takes its power")
	_check(Sfx.has(StoryBoonPanel.SOUND) and Sfx.bus_for(StoryBoonPanel.SOUND) == Tuning.sfx.ui_bus,
			"the choir is there, on the UI bus")
	var saved := StorySave.load_run()
	_check(saved["status"] == StorySave.Status.OK and (saved["run"] as StoryRun).boon_slot() == -1, "and it is saved at once")
	panel.cards[0].pressed.emit()
	_check((r.players[0]["build"]["loadout"] as Dictionary).size() == 1, "a second press takes no second one")
	_press(&"ui_accept")
	_check(not panel._closing, "the celebration can't be skipped by the same press")
	panel._clock = UiTheme.tuning().boon_skip_seconds
	panel._row.queue_sort()
	await get_tree().process_frame
	await get_tree().process_frame  # the sort is deferred
	var mid := panel.cards[1].get_global_transform() * (panel.cards[1].size * 0.5)
	_check(mid.distance_to(panel.get_global_rect().get_center()) < 1.0, "a resize keeps the card taken in the middle")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	get_viewport().push_input(click)
	_check(panel._closing, "a click later on skips it")
	await get_tree().create_timer(UiTheme.tuning().boon_pick_seconds * 0.6).timeout
	_check(panel.cards[0].modulate.a < 0.05 and panel.cards[1].modulate.a == 1.0, "only the card taken stays")
	await panel.closed
	await get_tree().process_frame
	_check(s.find_child("Boon", true, false) == null and s.find_child("MapPanel", true, false) != null, "then the map")
	_check(not Music.hushed, "and the music is back up")
	s.queue_free()
