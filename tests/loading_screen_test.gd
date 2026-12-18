extends Node
## Headless test for the loading curtain (scenes/menus/loading_curtain.gd)
## that Game.start_match raises between the menus and a match:
## - it covers and disables the old scene at once, plans one row per step
##   (each fighter, co-op horde, stage, effects, build, warm-up);
## - the match scene is built under it with its director held (no ticks)
##   until `revealed`, progress only grows and ends at 1, every fighter name
##   lights up, then the director runs and the curtain frees itself;
## - a scene change while it loads (Game.goto) cancels it: no match starts;
## - a second start_match (restart) replaces it; co-op loads the horde.
##   godot --headless res://tests/loading_screen_test.tscn
## The test node hands the current-scene slot to a dummy so the curtain's
## scene change doesn't free it.

const MAX_FRAMES := 900

var _ok := true


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _input(_event: InputEvent) -> void:
	get_viewport().set_input_as_handled()  # real pads plugged into the machine


func _ready() -> void:
	await _become_spectator()
	_test_plans()
	await _test_cancel()
	await _test_cancel_late()
	await _test_versus()
	await _test_restart_coop()
	print("PASS loading_screen_test" if _ok else "FAIL loading_screen_test")
	get_tree().quit(0 if _ok else 1)


func _check(cond: bool, what: String) -> void:
	if not cond:
		_ok = false
		printerr("FAIL: ", what)


func _become_spectator() -> void:
	var dummy := Control.new()
	dummy.name = "Dummy"
	get_tree().root.add_child.call_deferred(dummy)
	await get_tree().process_frame
	get_tree().current_scene = dummy


static func _versus() -> MatchConfig:
	var cfg := MatchConfig.from_defaults()
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.device_kind = Bindings.Kind.KEYBOARD
		p.character_id = [&"brawler", &"titan"][i]
		cfg.players.append(p)
	cfg.arena_id = &"beach_bar"
	return cfg


static func _coop() -> MatchConfig:
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.COOP)
	cfg.coop = CoopConfig.new()
	cfg.players.clear()
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.device_kind = Bindings.Kind.KEYBOARD
		p.character_id = &"sprite"
		if i == 1:
			p.input_kind = PlayerSlotConfig.InputKind.CPU
		cfg.players.append(p)
	return cfg


func _curtain() -> LoadingCurtain:
	return Game.curtain as LoadingCurtain


func _curtains_alive() -> int:
	var n := 0
	for c in Game.get_children():
		if c is LoadingCurtain and not c.is_queued_for_deletion():
			n += 1
	return n


func _test_plans() -> void:
	var S := LoadingCurtain.Step
	_check(LoadingCurtain.fighter_ids(_coop()) == ([&"sprite"] as Array[StringName]), "fighters are unique")
	var coop := _coop()
	coop.coop.enemy_character = &""
	_check(LoadingCurtain.horde_ids(coop) == CharacterRegistry.ids(), "a random enemy pick loads the whole roster")
	coop.coop.enemy_character = &"bulk"
	_check(LoadingCurtain.horde_ids(coop) == ([&"bulk"] as Array[StringName]), "a fixed enemy loads only it")
	_check(LoadingCurtain.horde_ids(_versus()).is_empty(), "no horde outside co-op")
	var story_chars: Array[StringName] = [&"brawler"]
	var run := StoryRun.create(5, story_chars)
	_check(LoadingCurtain.horde_ids(run.stage_config()).has(run.generals[0]),
			"a story stage loads its general before the fight (it enters mid-fight)")
	var tips := LoadingCurtain._tip_rows(_versus())
	var coop_tips := LoadingCurtain._tip_rows(_coop())
	_check(not tips.is_empty() and coop_tips.size() > tips.size(), "co-op tips only in co-op")
	# Plan without running: a curtain outside the tree.
	var c := LoadingCurtain.new(_versus(), Game.SCENE_MATCH)
	c._build_ui()
	_check(c.steps() == ([S.FIGHTER, S.FIGHTER, S.STAGE, S.EFFECTS, S.BUILD, S.WARMUP] as Array[LoadingCurtain.Step]),
			"versus plan: %s" % [c.steps()])
	_check(is_zero_approx(c.progress()), "nothing loaded yet")
	c.free()
	var cc := LoadingCurtain.new(_coop(), Game.SCENE_MATCH)
	cc._build_ui()
	_check(cc.steps() == ([S.FIGHTER, S.HORDE, S.STAGE, S.EFFECTS, S.BUILD, S.WARMUP] as Array[LoadingCurtain.Step]),
			"co-op plan: %s" % [cc.steps()])
	cc.free()


func _test_cancel() -> void:
	var old := get_tree().current_scene
	Game.start_match(_versus())
	_check(Game.is_loading() and _curtain() != null, "start_match raises the curtain")
	await get_tree().process_frame
	_check(old.process_mode == Node.PROCESS_MODE_DISABLED, "the old scene is disabled under the curtain")
	Game.goto(Game.SCENE_MAIN_MENU)
	_check(not Game.is_loading() and Game.curtain == null, "goto drops the curtain")
	await _until_no_curtain()
	_check(_curtains_alive() == 0, "a cancelled curtain frees itself")
	_check(not get_tree().current_scene is MatchScene, "a cancelled load never starts the match")


## Cancelled once the match is built (warm-up, e.g. an online abort): the
## curtain goes, the match is replaced, nothing errors.
func _test_cancel_late() -> void:
	Game.start_match(_versus())
	var c := _curtain()
	for i in MAX_FRAMES:
		await get_tree().process_frame
		if get_tree().current_scene is MatchScene:
			break
	_check(get_tree().current_scene is MatchScene and Game.is_loading(), "match built, curtain still up")
	Game.goto(Game.SCENE_MAIN_MENU)
	_check(c.cancelled and not Game.is_loading(), "goto cancels during warm-up")
	await _until_no_curtain()
	for i in 5:
		await get_tree().process_frame
	_check(_curtains_alive() == 0, "late-cancelled curtain frees itself")
	_check(not get_tree().current_scene is MatchScene, "the cancelled match is replaced")


func _test_versus() -> void:
	var cfg := _versus()
	Game.start_match(cfg)
	var c := _curtain()
	var last := -1.0
	var grew := true
	var held := true
	var saw_match := false
	for i in MAX_FRAMES:
		await get_tree().process_frame
		if not is_instance_valid(c) or c.is_revealed:
			break
		var p := c.progress()
		grew = grew and p >= last
		last = p
		var m := get_tree().current_scene as MatchScene
		if m != null:
			saw_match = true
			held = held and not m.director.auto_step and m.director.tick == 0
	_check(saw_match, "the match is built under the curtain")
	_check(held, "the director is held while the curtain is up")
	_check(grew, "progress never goes back")
	_check(is_instance_valid(c) and c.is_revealed, "the curtain lifts")
	if not is_instance_valid(c):
		return
	_check(is_equal_approx(c.progress(), 1.0), "progress ends full")
	for id: StringName in c._names:
		for e: Control in c._names[id]:
			_check(is_equal_approx(e.modulate.a, 1.0), "%s lit" % id)
	_check(not Game.is_loading(), "revealed = not loading")
	var m := get_tree().current_scene as MatchScene
	_check(m != null and m.director.auto_step, "the director runs once revealed")
	await _until_no_curtain()
	for i in 10:
		await get_tree().physics_frame
	_check(m != null and m.director.tick > 0, "the match ticks after the reveal")
	_check(_curtains_alive() == 0 and Game.curtain == null, "the curtain frees itself after its exit")


func _test_restart_coop() -> void:
	Game.start_match(_coop())
	var first := _curtain()
	await get_tree().process_frame
	Game.restart_match()  # e.g. Retry pressed twice: the newer one wins
	var c := _curtain()
	_check(c != first and first.cancelled, "a second start replaces the curtain")
	_check(c.steps().has(LoadingCurtain.Step.HORDE), "co-op loads the horde")
	for i in MAX_FRAMES:
		await get_tree().process_frame
		if not is_instance_valid(c) or c.is_revealed:
			break
	_check(is_instance_valid(c) and c.is_revealed, "co-op curtain lifts")
	var m := get_tree().current_scene as MatchScene
	_check(m != null and m.config.mode == MatchConfig.Mode.COOP, "the co-op match is current")
	await _until_no_curtain()
	_check(_curtains_alive() == 0, "one curtain at a time, all freed")


## Exit tweens run on real time; headless frames can be much shorter.
func _until_no_curtain() -> void:
	for i in MAX_FRAMES:
		if _curtains_alive() == 0:
			return
		await get_tree().process_frame
