extends Node
## Headless test for the offline in-place restart through the real flow
## (Game, MatchScene, results screen, pause menu; docs/web_performance.md
## rematch item A):
## - the match ends to the results screen with the match parked out of the
##   tree, not freed; Rematch puts that same scene back (same stage node, no
##   curtain, no scene load) and restarts it at its first round's intro;
## - the pause menu's Restart restarts in place: menu closed, unpaused;
## - a replay recorded after a restart verifies (ReplayPlayer);
## - a restart drops the old match's pending results;
## - co-op Retry: run stats zeroed, the horde back;
## - leaving the results screen any other way frees the parked match.
##   godot --headless res://tests/rematch_flow_test.tscn
## The test node hands the current-scene slot to a dummy so scene changes
## don't free it.

const MAX_FRAMES := 900
const PLAY_FRAMES := 120

var _ok := true


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _input(_event: InputEvent) -> void:
	get_viewport().set_input_as_handled()  # real pads plugged into the machine


func _ready() -> void:
	await _become_spectator()
	var m := await _start(_versus())
	if m != null:
		await _test_rematch(m)
		await _test_pause_restart()
		await _test_replay_after_restart()
		await _test_stale_results()
		await _test_leave_frees_parked()
	var c := await _start(_coop())
	if c != null:
		await _test_coop_retry(c)
	print("PASS rematch_flow_test" if _ok else "FAIL rematch_flow_test")
	get_tree().quit(0 if _ok else 1)


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["PASS" if cond else "FAIL", what])
	if not cond:
		_ok = false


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
		p.device_id = -1
		if i == 1:
			p.input_kind = PlayerSlotConfig.InputKind.CPU
			p.cpu_level = 5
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
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		p.cpu_level = 7
		cfg.players.append(p)
	return cfg


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Game.start_match through the curtain; the revealed MatchScene or null.
func _start(cfg: MatchConfig) -> MatchScene:
	Game.start_match(cfg)
	for i in MAX_FRAMES:
		await get_tree().process_frame
		if not Game.is_loading() and get_tree().current_scene is MatchScene:
			break
	var m := get_tree().current_scene as MatchScene
	_check(m != null and not Game.is_loading(), "%s match loads" % ("co-op" if cfg.mode == MatchConfig.Mode.COOP else "versus"))
	await _physics(PLAY_FRAMES)
	return m


## Game.finish_match as MatchScene._finish calls it; the results screen.
func _to_results(m: MatchScene) -> ResultsScreen:
	var extra: Dictionary = m.run_stats.result() if m.run_stats != null else {}
	Game.finish_match(0, m.director.wins, extra)
	for i in 30:
		await get_tree().process_frame
		if get_tree().current_scene is ResultsScreen:
			break
	return get_tree().current_scene as ResultsScreen


func _current() -> MatchScene:
	return get_tree().current_scene as MatchScene


func _test_rematch(m: MatchScene) -> void:
	var arena := m.arena
	var fighters := m.director.fighters.duplicate()
	var old_recorder := m.recorder
	_check(m.director.tick > 0, "the match ticks before it ends (tick %d)" % m.director.tick)
	var r := await _to_results(m)
	_check(r != null, "finish_match shows the results screen")
	_check(Game.parked_match == m and is_instance_valid(m) and not m.is_inside_tree(),
			"the match is parked out of the tree, not freed")
	var ticks := m.director.tick
	await _physics(10)
	_check(m.director.tick == ticks, "a parked match doesn't tick")
	r._on_rematch()
	_check(not Game.is_loading() and Game.curtain == null, "Rematch raises no curtain")
	await _frames(2)
	_check(_current() == m and m.is_inside_tree(), "Rematch puts the same match scene back")
	_check(Game.parked_match == null, "nothing parked after Rematch")
	_check(not is_instance_valid(r) or r.is_queued_for_deletion() or not r.is_inside_tree(), "the results screen goes")
	_check(m.arena == arena and is_instance_valid(arena) and arena.is_inside_tree(), "the stage is kept, not rebuilt")
	_check(m.director.fighters == fighters, "the fighters are kept")
	_check(m.director.round_number == 1 and m.director.tick < 10 and m.director.phase == MatchDirector.Phase.INTRO,
			"the match is back at the first round's intro (tick %d)" % m.director.tick)
	_check(m.recorder != old_recorder and (not is_instance_valid(old_recorder) or old_recorder.is_queued_for_deletion()),
			"a new replay recorder")
	_check(m.recorder.replay.content_hash == ContentHash.compute(),
			"the restarted replay carries this session's content hash")
	_check(m.director.wins.count(0) == m.director.wins.size(), "no wins carried over")
	await _physics(30)
	_check(m.director.tick > 20, "the restarted match runs (tick %d)" % m.director.tick)
	_check(not get_tree().paused, "the tree isn't paused")


func _test_pause_restart() -> void:
	var m := _current()
	if m == null:
		_check(false, "a match to pause")
		return
	await _physics(PLAY_FRAMES)
	m.pause_menu.open(0)
	_check(get_tree().paused and m.director.paused, "the pause menu pauses")
	m.pause_menu._restart()
	_check(not Game.is_loading(), "Restart raises no curtain")
	await _frames(2)
	_check(_current() == m, "Restart keeps the same scene")
	_check(not m.pause_menu.is_open and not m.pause_menu.visible, "the pause menu closes")
	_check(not get_tree().paused and not m.director.paused, "unpaused after Restart")
	_check(m.director.tick < 10 and m.director.phase == MatchDirector.Phase.INTRO, "back at the intro (tick %d)" % m.director.tick)
	var t := m.director.tick
	await _physics(10)
	_check(m.director.tick > t, "the restarted match runs")


func _test_replay_after_restart() -> void:
	var m := _current()
	if m == null:
		_check(false, "a match to record")
		return
	await _physics(PLAY_FRAMES * 2)
	var replay := m.recorder.finish()
	_check(not replay.hashes.is_empty(), "the replay after a restart has checkpoints (%d)" % replay.hashes.size())
	var holder := Node.new()
	add_child(holder)
	var res := ReplayPlayer.verify(replay, holder)
	holder.queue_free()
	_check(res["ok"] and res["checked"] > 0,
			"the replay recorded after a restart verifies (%d checked, first mismatch %d)" % [res["checked"], res["first_mismatch"]])


func _test_stale_results() -> void:
	var m := _current()
	if m == null:
		_check(false, "a match to end")
		return
	m._on_match_ended(0)  # schedules the results after match_end_delay
	_check(m.is_ending(), "the match is ending")
	m.pause_menu.open(0)
	m.pause_menu._restart()
	await _frames(2)
	_check(not m.is_ending(), "a restart clears the ending")
	await get_tree().create_timer(Tuning.hud.match_end_delay + 0.3).timeout
	_check(_current() == m and not get_tree().current_scene is ResultsScreen,
			"the old match's scheduled results don't show after a restart")


func _test_leave_frees_parked() -> void:
	var m := _current()
	if m == null:
		_check(false, "a match to leave")
		return
	var r := await _to_results(m)
	_check(r != null and Game.parked_match == m, "parked again")
	r._on_main_menu()
	await _frames(3)
	_check(Game.parked_match == null and not is_instance_valid(m), "Main Menu frees the parked match")


func _test_coop_retry(m: MatchScene) -> void:
	await _physics(PLAY_FRAMES * 3)
	var stats := m.run_stats
	stats.players[0][RunStats.DAMAGE] = 123.0  # a counter the run moved
	var r := await _to_results(m)
	_check(r != null and Game.parked_match == m, "co-op: parked behind the results")
	r._on_rematch()
	await _frames(2)
	_check(_current() == m, "co-op Retry restarts in place")
	_check(m.run_stats == stats and is_zero_approx(float(stats.players[0][RunStats.DAMAGE])) and not stats.ended,
			"co-op: run stats start over")
	_check(m.director.coop.enemies_left() == m.config.coop.enemy_count,
			"co-op: the horde is back (%d left)" % m.director.coop.enemies_left())
	_check(m.hud.announcer.modulate.a < 1.0 or m.hud.announcer.text != Tuning.hud.text_run_failed,
			"co-op: no run result left on screen")
	await _physics(30)
	_check(m.director.tick > 20, "co-op: the restarted run runs")
	Game.goto(Game.SCENE_MAIN_MENU)
	await _frames(3)
