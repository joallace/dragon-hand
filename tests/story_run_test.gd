extends Node
## Story mode build step 2 (docs/SPEC_story.md §2-§4, §6, §11): StoryRun
## (general draw, stage configs, results, plain-data round trip), the
## general's slot in the last wave (CoopRun boss: entry, full health, the
## clear waits for it, save/load), carried health at the stage start,
## StorySave (suspend file, mid-stage quit = lost, other version), Game's
## fold of a stage result and the story screen. Run as a scene:
##   godot --headless res://tests/story_run_test.tscn

var _failures := 0
var _save_path := ""


func _ready() -> void:
	_save_path = OS.get_cache_dir().path_join("dragon_hand_story_test_%d.dat" % OS.get_process_id())
	StorySave.path = _save_path
	# Half a wave down, to see it beside minions (the default, all of them:
	# story_ringside_test).
	Tuning.story.general_entry_ratio = 0.5
	var tests: Array[Callable] = [
		_test_draw, _test_round_trip, _test_from_dict_rejects, _test_stage_config,
		_test_apply_result, _test_boss_entry, _test_boss_save_load, _test_start_health,
		_test_result_from, _test_save_file, _test_game_fold, _test_screen, _test_pause_menu,
	]
	for t in tests:
		await t.call()
	StorySave.clear()
	StorySave.path = StorySave.DEFAULT_PATH
	Game.story_run = null
	print("STORY RUN TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _run_for(seed_value: int) -> StoryRun:
	var chars: Array[StringName] = [&"brawler"]
	return StoryRun.create(seed_value, chars)


# --- run data ------------------------------------------------------------------

func _test_draw() -> void:
	var pool := Tuning.story.general_pool
	var a := StoryRun.draw_generals(42, pool, 4)
	var b := StoryRun.draw_generals(42, pool, 4)
	_check(a == b, "same seed draws the same generals")
	var unique := {}
	for g in a:
		unique[g] = true
	_check(a.size() == 4 and unique.size() == mini(4, pool.size()), "no general twice while the pool lasts")
	var differs := false
	for s in range(1, 20):
		if StoryRun.draw_generals(s, pool, 4) != a:
			differs = true
	_check(differs, "other seeds give other draws")
	var small: Array[StringName] = [&"titan", &"bulk"]
	var wrapped := StoryRun.draw_generals(7, small, 3)
	_check(wrapped.size() == 3 and wrapped[0] != wrapped[1], "a small pool refills only once used up")
	var r := _run_for(5)
	_check(r.stage_count() == Tuning.story.generals_per_run + 1 and r.is_hq(r.stage_count() - 1),
			"a run is the generals' stages plus the HQ")
	_check(r.boss_for(r.stage_count() - 1) == Tuning.story.final_boss, "the HQ's boss is the clan leader")


func _test_round_trip() -> void:
	var r := _run_for(99)
	r.goto_stage(2)
	r.players[0]["health_permille"] = 640
	r.in_stage = true
	var back := StoryRun.from_dict(r.to_dict())
	_check(back != null and back.to_dict() == r.to_dict(), "to_dict / from_dict round trip")
	var bytes := var_to_bytes(r.to_dict())
	_check(StoryRun.from_dict(bytes_to_var(bytes)) != null, "survives var_to_bytes (the file form)")


func _test_from_dict_rejects() -> void:
	var good := _run_for(3).to_dict()
	var cases := {
		"another format": func(d: Dictionary) -> void: d["format"] = 99,
		"an unknown general": func(d: Dictionary) -> void: d["generals"] = ["nobody"],
		"an unknown character": func(d: Dictionary) -> void: d["players"][0]["character"] = "nobody",
		"no players": func(d: Dictionary) -> void: d["players"] = [],
		"a bad result": func(d: Dictionary) -> void: d["result"] = "won?",
		"a stage past the end": func(d: Dictionary) -> void: d["stage"] = 99,
		"a duplicate slot": func(d: Dictionary) -> void: d["players"].append(d["players"][0].duplicate()),
		"a string seed": func(d: Dictionary) -> void: d["seed"] = "1",
		"a player without a slot": func(d: Dictionary) -> void: d["players"][0].erase("slot"),
		"a running run past its last stage": func(d: Dictionary) -> void: d["stage"] = d["generals"].size() + 1,
		"a non-bool revived": func(d: Dictionary) -> void: d["players"][0]["revived"] = 1,
	}
	for label: String in cases:
		var d: Dictionary = good.duplicate(true)
		(cases[label] as Callable).call(d)
		_check(StoryRun.from_dict(d) == null, "from_dict rejects %s" % label)
	_check(StoryRun.from_dict("x") == null, "from_dict rejects a non-dictionary")
	var bs := StoryStageConfig.new().to_dict()
	bs["builds"] = [{"health_permille": 500}]
	_check(StoryStageConfig.from_dict(bs) == null, "StoryStageConfig rejects a build without a slot")
	bs["builds"] = [{"slot": 0, "health_permille": 500}, {"slot": 0, "health_permille": 600}]
	_check(StoryStageConfig.from_dict(bs) == null, "StoryStageConfig rejects a duplicate slot")


func _test_stage_config() -> void:
	var r := _run_for(11)
	r.players[0]["health_permille"] = 500
	var c := r.stage_config([{"device_kind": Bindings.Kind.PAD, "device_id": 2}])
	var t := Tuning.story
	_check(c.mode == MatchConfig.Mode.COOP and c.coop.structure == CoopConfig.Structure.WAVES,
			"a stage is a co-op Waves match")
	_check(c.coop.waves.size() == StoryTuning.pick(t.stage_waves, 0), "stage 0 has its tuned wave count")
	var last := c.coop.waves[c.coop.waves.size() - 1]
	_check(last.boss == r.generals[0] and last.boss_level == StoryTuning.pick(t.general_level, 0),
			"the last wave holds the stage's general at its level")
	var others_plain := true
	for i in c.coop.waves.size() - 1:
		others_plain = others_plain and c.coop.waves[i].boss == &""
	_check(others_plain, "earlier waves have no boss")
	_check(c.arena_id == r.map().node(r.map().first_path_fight(0, 0)).arena_id and c.story.stage_index == 0 and c.story.general == r.generals[0],
			"arena, stage index and general")
	var expect := 500 + roundi(t.stage_start_heal_ratio * 1000)
	_check(c.story.builds.size() == 1 and int(c.story.builds[0]["health_permille"]) == mini(expect, 1000),
			"start health = carried + the stage-start top-up")
	_check(c.players[0].device_kind == Bindings.Kind.PAD and c.players[0].device_id == 2,
			"the player plays on the given device")
	var back := MatchConfig.from_dict(c.to_dict())
	_check(back != null and back.to_dict() == c.to_dict(), "the stage config survives the wire / replay form")
	r.goto_stage(r.stage_count() - 1)
	var hq := r.stage_config()
	_check(hq.story.general == t.final_boss and hq.arena_id == r.map().node(r.stage_node(r.stage)).arena_id and hq.arena_id == ArenaCatalog.DRAGON_HQ, "the HQ stage")
	_check(r.stage_seed(0) != r.stage_seed(1), "each stage has its own seed")
	var bad := c.to_dict()
	bad["mode"] = MatchConfig.Mode.LOCAL_VERSUS
	_check(MatchConfig.from_dict(bad) == null, "a story block outside co-op is rejected")
	# Story mode uses character default colours, not custom slot colours (minions stay enemy_color).
	var bulk_run := StoryRun.create(19, [&"bulk"] as Array[StringName])
	bulk_run.ally = {"character": &"sprite", "owner": 0, "health_permille": StoryRun.FULL_PERMILLE, "revived": false}
	var bc := bulk_run.stage_config()
	bc.players[0].color_index = 4
	_check(bc.color_of(0) == CharacterRegistry.load_def(&"bulk").color
			and bc.color_of(0) != Tuning.colors.color(0)
			and bc.color_of(1) == CharacterRegistry.load_def(&"sprite").color
			and bc.color_of(2) == Tuning.colors.enemy_color,
			"story stage uses character default colours for player and ally, enemy colour for minions")


func _test_apply_result() -> void:
	var r := _run_for(12)
	r.begin_stage()
	r.apply_result({"stage": 1, "cleared": true, "slots": {}})
	_check(r.stage == 0 and r.in_stage, "a result for another stage is ignored")
	r.apply_result({"stage": 0, "cleared": true, "slots": {0: {"health_permille": 420, "out": false}}})
	_check(r.stage == 1 and not r.in_stage and int(r.players[0]["health_permille"]) == 420,
			"a clear advances and carries the health")
	_check(not bool(r.players[0]["revived"]) and StoryRun.start_health(r.players[0]) \
			== mini(420 + roundi(Tuning.story.stage_start_heal_ratio * 1000), 1000), "standing: carried + top-up")
	r.apply_result({"stage": 1, "cleared": true,
			"slots": {0: {"health_permille": 0, "out": true, "revive_permille": 150}}})
	_check(int(r.players[0]["health_permille"]) == 150 and bool(r.players[0]["revived"]),
			"ending a stage down comes back at the fighter's own revive health")
	_check(StoryRun.start_health(r.players[0]) == 150, "and starts the next stage there, without the top-up")
	_check(StoryRun.from_dict(r.to_dict()).to_dict() == r.to_dict(), "the revived flag round-trips")
	r.apply_result({"stage": 2, "cleared": false, "slots": {}})
	_check(r.result == StoryRun.LOST, "a wipe loses the run")
	var w := _run_for(13)
	for i in w.stage_count():
		w.apply_result({"stage": i, "cleared": true, "slots": {}})
	_check(w.result == StoryRun.CLEARED, "beating the HQ clears the run")


# --- the stage match -------------------------------------------------------------

## A director on stage `stage` of a run, the player CPU-driven (weakest) and
## its last wave alone with `minions` minions.
func _stage_director(minions: int, health_permille := 1000, last_wave_only := true) -> MatchDirector:
	for c in get_children():
		c.queue_free()
	var r := _run_for(21)
	r.players[0]["health_permille"] = health_permille
	var cfg := r.stage_config()
	cfg.players[0].input_kind = PlayerSlotConfig.InputKind.CPU
	cfg.players[0].cpu_level = 0
	cfg.coop.enemy_count = minions
	cfg.coop.enemy_level = 0
	if last_wave_only:
		cfg.coop.waves = [cfg.coop.waves[cfg.coop.waves.size() - 1]]
	cfg.story.health_drops = 0  # orbs would heal the player (story_gold_test covers drops)
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	d.setup(cfg)
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	return d


## Step through the stage clear window (story_gold_test covers it) until
## the run ends.
func _step_to_end(d: MatchDirector) -> void:
	for i in Tuning.story.stage_clear_frames + 30:
		if d.coop.is_ended():
			return
		d.step()


func _enemies(d: MatchDirector) -> Array[Fighter]:
	var out: Array[Fighter] = []
	for f in d.fighters:
		if f.team == CoopRun.ENEMY_TEAM:
			out.append(f)
	return out


func _boss(d: MatchDirector) -> Fighter:
	for f in _enemies(d):
		if d.coop.is_boss_slot(f.slot):
			return f
	return null


func _test_boss_entry() -> void:
	var d := _stage_director(4)
	_check(d.coop.boss_pending() and _boss(d) == null, "the general waits at the wave start")
	_check(d.coop.enemies_left() == 5, "the waiting general counts in enemies left")
	var minions := _enemies(d)
	minions[0].health = 0.0
	for i in 5:
		d.step()
	_check(_boss(d) == null, "one of four down: not yet")
	minions[1].health = 0.0
	for i in 5:
		d.step()
	var boss := _boss(d)
	_check(boss != null and not d.coop.boss_pending(), "half the wave down: the general enters")
	if boss == null:
		return
	_check(boss.def.id == d.config.coop.waves[0].boss, "the general is the wave's boss character")
	var scaled := minions[2].tuning.max_health < minions[2].def.build_tuning(Tuning.fighter).max_health
	_check(scaled and is_equal_approx(boss.tuning.max_health, boss.def.build_tuning(Tuning.fighter).max_health),
			"minions are scaled, the general has full health")
	for m in minions:
		m.health = 0.0
	for i in 5:
		d.step()
	_check(d.phase == MatchDirector.Phase.FIGHT and not d.coop.is_ended(), "the stage isn't clear while the general stands")
	boss.health = 0.0
	_step_to_end(d)
	_check(d.coop.is_ended() and d.last_winner_team == CoopRun.HUMAN_TEAM, "beating the general clears the stage")


func _test_boss_save_load() -> void:
	var d := _stage_director(4)
	var minions := _enemies(d)
	minions[0].health = 0.0
	d.step()
	var snap := d.save_state()
	minions[1].health = 0.0
	for i in 60:
		d.step()
	var a := var_to_str(d.save_state())
	var had_boss := _boss(d) != null
	d.load_state(snap)
	_check(d.coop.boss_pending(), "load restores the waiting general")
	_enemies(d)[1].health = 0.0
	for i in 60:
		d.step()
	_check(had_boss and var_to_str(d.save_state()) == a, "save/load around the general's entry re-sims identically")
	var snap2 := d.save_state()
	for i in 30:
		d.step()
	var b := var_to_str(d.save_state())
	d.load_state(snap2)
	var boss := _boss(d)
	_check(boss != null and is_equal_approx(boss.tuning.max_health, boss.def.build_tuning(Tuning.fighter).max_health),
			"a rebuilt general keeps full health")
	for i in 30:
		d.step()
	_check(var_to_str(d.save_state()) == b, "save/load with the general on the field re-sims identically")


func _test_start_health() -> void:
	var d := _stage_director(2, 400)
	var p := d.fighter_for_slot(0)
	var expect := minf(0.4 + Tuning.story.stage_start_heal_ratio, 1.0)
	_check(p != null and absf(p.health_ratio() - expect) < 0.002, "the player starts with the carried health + top-up")
	var full := _stage_director(2, 1000)
	_check(is_equal_approx(full.fighter_for_slot(0).health_ratio(), 1.0), "full carried health starts full")
	_check(is_equal_approx(_enemies(d)[0].health, _enemies(d)[0].tuning.max_health), "enemies start full")


func _test_result_from() -> void:
	var d := _stage_director(2, 1000)
	var p := d.fighter_for_slot(0)
	p.health = p.tuning.max_health * 0.5
	for f in _enemies(d):
		f.health = 0.0
	for i in Tuning.story.general_entry_delay_frames + 10:
		d.step()
	var b := _boss(d)
	if b != null:
		b.health = 0.0
	_step_to_end(d)
	var res := StoryRun.result_from(d)
	_check(bool(res["cleared"]) and int(res["stage"]) == 0, "result: cleared, stage 0")
	var s: Dictionary = res["slots"].get(0, {})
	# The general's health orbs (step 5) heal the player in the clear window.
	_check(not s.is_empty() and int(s["health_permille"]) >= 495
			and absi(int(s["health_permille"]) - roundi(p.health_ratio() * 1000)) <= 1 and not bool(s["out"]),
			"result: the player's health left (%s‰)" % s.get("health_permille"))


# --- saves and flow ----------------------------------------------------------------

func _test_save_file() -> void:
	StorySave.clear()
	_check(StorySave.load_run()["status"] == StorySave.Status.NONE, "no file: NONE")
	var r := _run_for(31)
	r.goto_stage(1)
	_check(StorySave.save(r) and StorySave.exists(), "a running run is written")
	var loaded := StorySave.load_run()
	_check(loaded["status"] == StorySave.Status.OK and (loaded["run"] as StoryRun).to_dict() == r.to_dict(),
			"and loads back as it was")
	r.begin_stage()
	StorySave.save(r)
	var mid := StorySave.load_run()
	_check(mid["status"] == StorySave.Status.OK and (mid["run"] as StoryRun).result == StoryRun.LOST,
			"a run saved mid-stage loads lost (no save inside a stage)")
	var f := FileAccess.open(_save_path, FileAccess.WRITE)
	f.store_buffer(var_to_bytes({"content_hash": "another build", "run": r.to_dict()}))
	f.close()
	_check(StorySave.load_run()["status"] == StorySave.Status.OTHER_VERSION, "another build's file: OTHER_VERSION")
	r.result = StoryRun.CLEARED
	StorySave.save(r)
	_check(not StorySave.exists(), "an ended run deletes the file")


func _test_game_fold() -> void:
	var prev_cfg := Game.current_config
	var r := _run_for(41)
	Game.story_run = r
	Game.current_config = r.stage_config()
	r.begin_stage()
	Game.fold_story_result({"story": {"stage": 0, "cleared": true, "slots": {0: {"health_permille": 300, "out": false}}}})
	_check(r.stage == 1 and int(r.players[0]["health_permille"]) == 300, "Game folds a stage result into the run")
	var loaded := StorySave.load_run()
	_check(loaded["status"] == StorySave.Status.OK and (loaded["run"] as StoryRun).stage == 1,
			"and saves it (not in a stage any more)")
	Game.current_config = MatchConfig.from_defaults()
	Game.fold_story_result({"story": {"stage": 1, "cleared": true, "slots": {}}})
	_check(r.stage == 1, "a non-story match leaves the run alone")
	Game.current_config = prev_cfg
	Game.story_run = null
	StorySave.clear()


func _spawn_screen() -> StoryScreen:
	for c in get_children():
		c.queue_free()
	var s := (load(Game.SCENE_STORY) as PackedScene).instantiate() as StoryScreen
	s.navigate = func(_p: String) -> void: pass
	add_child(s)
	return s


func _test_screen() -> void:
	StorySave.clear()
	Game.story_run = null
	var s := _spawn_screen()
	_check(s.find_child("Fighter", true, false) != null, "no run: the fighter picker")
	await _test_fighter_select(s)
	var run := Game.story_run
	_check(run != null and StringName(run.players[0]["character"]) == MenuHelpers.character_ids()[1] \
			and StorySave.exists(), "Start Run makes and saves a run with the picked fighter")
	_check(run != null and not run.boss_stats, "a run starts with balanced stats (no Boss stats option)")
	_check(s.find_child("MapPanel", true, false) != null and s.find_child("Map", true, false) is StoryMapView,
			"a run: the world map and its panel")
	var started: Array = []
	s.start_stage = func(devices: Array) -> void: started.append(devices)
	s._on_fight()
	_check(started.size() == 1 and run.in_stage, "Fight starts the stage, marked in progress")
	# Quit mid-stage, back to the screen: the run is lost.
	var s2 := _spawn_screen()
	_check(Game.story_run == null and not StorySave.exists() and s2.find_child("Notice", true, false) != null,
			"a run left mid-stage is lost, with a notice")
	# A saved run comes back from the file.
	var r := _run_for(51)
	r.goto_stage(2)
	StorySave.save(r)
	Game.story_run = null
	var s3 := _spawn_screen()
	_check(Game.story_run != null and Game.story_run.stage == 2 and s3.find_child("MapPanel", true, false) != null,
			"a saved run resumes from the suspend file")
	s3._on_abandon_resolved(true)
	_check(Game.story_run == null and not StorySave.exists(), "Abandon Run ends it and deletes the file")


static func _action(n: StringName) -> InputEventAction:
	var e := InputEventAction.new()
	e.action = n
	e.pressed = true
	return e


## The new-run fighter select: the preview, card and strip follow the pick,
## left / right on the strip step it, Difficulty is a plain button (no Boss
## stats row), accept on the strip starts the run with fighter 1.
func _test_fighter_select(s: StoryScreen) -> void:
	var sel := s._select
	var ids := MenuHelpers.character_ids()
	if not _check(sel != null and ids.size() >= 2, "no run: the StoryFighterSelect"):
		return
	_check(s.find_child("BossStats", true, false) == null, "no Boss stats row")
	var diff := s.find_child("Difficulty", true, false) as OptionSelector
	_check(diff != null and diff.options == UiTheme.tuning().story_difficulties \
			and diff.index == UiTheme.tuning().story_difficulty_default, "a Difficulty button (default pick)")
	if diff != null:
		var u := UiTheme.tuning()
		var room := diff.size.x - 2.0 * (2.0 * u.step_arrow_inset + u.button_point + u.step_arrow_size.x)
		var df := diff.get_theme_font(&"font")
		var dfs := diff.get_theme_font_size(&"font_size")
		var dw := df.get_string_size(diff.text, HORIZONTAL_ALIGNMENT_LEFT, -1, dfs).x
		_check(dw <= room + 1.0,
				"Difficulty text fits between its arrows (w=%.1f room=%.1f size=%.1f fs=%d)" % [
				dw, room, diff.size.x, dfs])
	_check(sel.pick == 0 and sel.lineup().visual_of(0) != null \
			and sel.lineup().visual_of(0).preview_def.id == ids[0], "the big preview shows the first fighter")
	sel._on_roster_input(_action(&"ui_right"))
	var name_l := s.find_child("FighterName", true, false) as Label
	_check(sel.pick == 1 and sel.lineup().visual_of(0).preview_def.id == ids[1] \
			and name_l.text == MenuHelpers.character_name(ids[1]).to_upper(),
			"right on the strip picks the next fighter: preview and card follow")
	sel._on_roster_input(_action(&"ui_left"))
	sel._on_roster_input(_action(&"ui_left"))
	_check(sel.pick == ids.size() - 1, "left wraps to the last fighter")
	await _test_preview_fits(sel, ids)
	sel.set_pick(1)
	diff.cycle(1)
	# A rebuild (rotation) keeps both picks.
	s._build()
	_check(s._select.pick == 1 and s._select.difficulty_index() == diff.index,
			"a rebuild keeps the fighter and difficulty picks")
	s._select._on_roster_input(_action(&"ui_accept"))


## Every fighter's whole body is in the big preview with one fixed framing
## normalized to the tallest fighter (no zooming out per pick), using each
## character's default colour, and long names fit without clipping.
func _test_preview_fits(sel: StoryFighterSelect, ids: Array[StringName]) -> void:
	var roster_scale := StoryFighterSelect.fit_scale_for_roster(ids)
	_check(StoryFighterSelect.fit_scale_for(&"brawler") == 1.0 and StoryFighterSelect.fit_scale_for(&"bulk") == 1.0
			and StoryFighterSelect.fit_scale_for(&"titan") > 1.0 and roster_scale >= StoryFighterSelect.fit_scale_for(&"titan"),
			"roster framing scales to the tallest fighter")
	var cam := _lineup_camera(sel.lineup())
	var cam_size := cam.size if cam != null else 0.0
	var cam_y := cam.position.y if cam != null else 0.0
	var same_camera := true
	var default_colors := true
	var names_fit := true
	var cut: Array[String] = []
	var top_screen_y := {}
	var name_l := sel.find_child("FighterName", true, false) as Label
	for i in ids.size():
		sel.set_pick(i)
		await get_tree().process_frame
		var v := sel.lineup().visual_of(0)
		cam = _lineup_camera(sel.lineup())
		if v == null or cam == null:
			cut.append("%s (nothing drawn)" % ids[i])
			continue
		if not is_equal_approx(sel.lineup().fit_scale, roster_scale) \
				or not is_equal_approx(cam.size, cam_size) or not is_equal_approx(cam.position.y, cam_y):
			same_camera = false
		var def := CharacterRegistry.load_def(ids[i])
		if def != null and not v.preview_tint.is_equal_approx(def.color):
			default_colors = false
		if name_l != null:
			var nfs := name_l.get_theme_font_size(&"font_size")
			var nf := name_l.get_theme_font(&"font")
			var room := sel._info_inner_width()
			if room > 0.0 and nf.get_string_size(name_l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs).x > room + 1.0:
				names_fit = false
		var top := -INF
		var at := Vector3.ZERO
		for g: Node in v.find_children("*", "GeometryInstance3D", true, false):
			var gi := g as GeometryInstance3D
			if not gi.is_visible_in_tree():
				continue
			var box := gi.global_transform * gi.get_aabb()
			if box.end.y > top:
				top = box.end.y
				at = Vector3(v.global_position.x, top, v.global_position.z)
		var sy := cam.unproject_position(at).y if top != -INF else -1.0
		top_screen_y[ids[i]] = sy
		if top == -INF or sy < 0.0:
			cut.append(String(ids[i]))
	# Portrait strip card labels also fit their card width.
	var card_w := UiTheme.tuning().story_select_portrait_size.x
	for card in sel._cards:
		var cl: Label = card["label"]
		var cfs := cl.get_theme_font_size(&"font_size")
		var cf := cl.get_theme_font(&"font")
		if cf.get_string_size(cl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, cfs).x > card_w + 1.0:
			names_fit = false
	_check(same_camera, "preview camera stays fixed across every fighter (no zooming out per pick)")
	_check(cut.is_empty(), "every fighter fits the preview, head included (cut: %s)" % ", ".join(cut))
	_check(top_screen_y.has(&"titan") and top_screen_y.has(&"brawler") and top_screen_y.has(&"sprite")
			and float(top_screen_y[&"titan"]) < float(top_screen_y[&"brawler"])
			and float(top_screen_y[&"brawler"]) < float(top_screen_y[&"sprite"]),
			"normalized heights: taller fighters reach higher in the preview than shorter ones")
	_check(default_colors, "story fighter select shows every character in its default colour")
	_check(names_fit, "all character names fit the info card and portrait strip without clipping")
	sel.set_pick(ids.size() - 1)


func _lineup_camera(l: LobbyLineup) -> Camera3D:
	for c in l.find_children("*", "Camera3D", true, false):
		return c as Camera3D
	return null


## A story stage's pause menu: no restart, no Change Setup; Abandon Run asks
## first, then loses the run and leaves.
func _test_pause_menu() -> void:
	var r := _run_for(61)
	Game.story_run = r
	var cfg := r.stage_config()
	cfg.players[0].input_kind = PlayerSlotConfig.InputKind.CPU
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	var pm := PauseMenu.new()
	add_child(pm)
	pm.setup(d)
	d.setup(cfg)
	var names: Array[String] = []
	var abandon: Button
	for b in pm._buttons:
		names.append(String(b.name))
		if b.text == "Abandon Run":
			abandon = b
	_check(not names.has("ChangeSetup") and not names.has("RestartRun") and abandon != null,
			"story pause menu: no restart, no Change Setup, Abandon Run (%s)" % str(names))
	var went: Array[String] = []
	pm.navigate = func(path: String) -> void: went.append(path)
	abandon.pressed.emit()
	var prompt := pm.find_children("*", "ConfirmPrompt", true, false)
	_check(prompt.size() == 1 and went.is_empty() and not r.is_over(), "Abandon Run asks first")
	if prompt.size() == 1:
		(prompt[0] as ConfirmPrompt).resolved.emit(true)
	_check(r.result == StoryRun.LOST and went == [Game.SCENE_MAIN_MENU] and not StorySave.exists(),
			"confirmed: the run is lost and we leave")
	for n: Node in [pm, d]:
		remove_child(n)
		n.free()
	Game.story_run = null
