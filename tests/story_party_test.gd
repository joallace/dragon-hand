extends Node
## Story mode for a party on one machine (docs/SPEC_story.md §12): the
## lobby's Story tab (a new run, taking up the saved one, claiming its
## fighters, CPUs for who isn't there), the party's own save file, stages
## that grow with it (solo unchanged), the boss's health (rollback rebuild
## included), and the story screen's turns: who may act on the map, in the
## shop, at a give stop and on the powers, everyone confirming a fight, and
## the end of a party's run. Run as a scene:
##   godot --headless res://tests/story_party_test.tscn

const Lm = preload("res://core/match/lobby_model.gd")
const PAD := Bindings.Kind.PAD

var _failures := 0
## Each test sets it last: a script error stops a test without failing it.
var _finished := false


func _ready() -> void:
	var tmp := OS.get_cache_dir()
	StorySave.path = tmp.path_join("dragon_hand_party_solo_%d.dat" % OS.get_process_id())
	StorySave.party_path = tmp.path_join("dragon_hand_party_%d.dat" % OS.get_process_id())
	StoryUnlocks.path = tmp.path_join("dragon_hand_party_unlocks_%d.cfg" % OS.get_process_id())
	var tests: Array[Callable] = [
		_test_scaling, _test_stand_in, _test_colors, _test_boss_health, _test_saves, _test_new_party,
		_test_resume, _test_lobby_screen, _test_turns, _test_confirm, _test_give, _test_powers,
		_test_unplugged, _test_party_over,
	]
	for t in tests:
		_finished = false
		await t.call()
		_check(_finished, "%s ran to its end" % t.get_method())
	_clear()
	StoryUnlocks.clear()
	StorySave.path = StorySave.DEFAULT_PATH
	StorySave.party_path = StorySave.DEFAULT_PARTY_PATH
	StoryUnlocks.path = StoryUnlocks.DEFAULT_PATH
	print("STORY PARTY TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _clear() -> void:
	StorySave.clear()
	StorySave.clear(true)
	Game.story_run = null
	Game.story_devices = []


func _party(n: int, seed_value := 7) -> StoryRun:
	var chars: Array[StringName] = []
	for i in n:
		chars.append([&"brawler", &"titan", &"bulk", &"sprite"][i])
	return StoryRun.create(seed_value, chars, false, PackedInt32Array(range(n)))


# --- the stage ------------------------------------------------------------------

func _test_scaling() -> void:
	var t := Tuning.story
	var solo := _party(1).stage_config()
	_check(solo.coop.enemy_count == t.stage_enemies_per_wave[0] and solo.story.gold_budget == t.stage_gold[0]
			and solo.story.general_gold == t.general_gold[0] and solo.story.health_drops == t.stage_health_drops[0]
			and solo.story.boss_health_percent == 100, "a solo stage is the tuned one")
	var last := solo
	var grows := true
	for n in [2, 3, 4]:
		var c := _party(n).stage_config()
		grows = grows and c.coop.enemy_count > last.coop.enemy_count and c.story.gold_budget > last.story.gold_budget \
				and c.story.general_gold > last.story.general_gold and c.story.health_drops > last.story.health_drops \
				and c.story.boss_health_percent > last.story.boss_health_percent
		last = c
	_check(grows, "each player adds minions, gold, health orbs and boss health")
	_check(StoryTuning.party_scaled(3, 50, 2) == 5 and StoryTuning.party_scaled(3, 50, 1) == 3
			and StoryTuning.party_scaled(100, 60, 4) == 280, "party_scaled rounds in integers")
	var back := MatchConfig.from_dict(last.to_dict())
	_check(back != null and back.to_dict() == last.to_dict(), "the config round trips")
	var old := last.to_dict()
	(old["story"] as Dictionary).erase("boss_health_percent")
	_check(MatchConfig.from_dict(old).story.boss_health_percent == 100, "an older replay: normal boss health")
	var bad := last.to_dict()
	bad["mode"] = MatchConfig.Mode.STORY
	_check(MatchConfig.from_dict(bad) == null, "STORY is a lobby tab, not a match mode")
	_finished = true


func _test_stand_in() -> void:
	var r := _party(3)
	r.players[1]["gold"] = 40
	r.players[1]["build"]["max_health_steps"] = 2
	var c := r.stage_config([{"device_kind": PAD, "device_id": 3}, {"cpu": true}, {"device_kind": PAD, "device_id": 5}])
	var away := c.players[1]
	_check(away.input_kind == PlayerSlotConfig.InputKind.CPU and away.cpu_level == Tuning.story.ally_level[0]
			and int(c.story.build_for(1)["max_health_steps"]) == 2 and c.story.purse_slot(1) == 1,
			"an away player is a CPU with their build and purse")
	_check(c.local_view_slots() == ([0, 2] as Array[int]) and c.players[2].device_id == 5, "the others keep their view and pad")
	_check(c.coop.enemy_count == _party(3).stage_config().coop.enemy_count, "the stage stays the party's size")
	_finished = true


func _test_colors() -> void:
	var c := _party(2).stage_config()
	_check(c.color_of(1) == Tuning.colors.color(1), "a party wears the picked colours")
	var solo := StoryRun.create(7, [&"titan"] as Array[StringName])
	_check(solo.stage_config().color_of(0) == CharacterRegistry.load_def(&"titan").color
			and StoryRun.color_of(solo.players[0]) == solo.stage_config().color_of(0), "solo wears the character's own")
	var d := _party(2).to_dict()
	_check(StoryRun.from_dict(d).to_dict() == d, "the run round trips with its colours")
	d["players"][0]["color"] = 9999
	_check(int(StoryRun.from_dict(d).players[0]["color"]) < Tuning.colors.count(), "a colour out of range is clamped")
	d["players"][0].erase("color")
	_check(int(StoryRun.from_dict(d).players[0]["color"]) == -1, "a run saved without colours still loads")
	_finished = true


func _boss_of(d: MatchDirector) -> Fighter:
	for f in d.fighters:
		if f.boss:
			return f
	return null


func _test_boss_health() -> void:
	var healths: Array[float] = []
	for n in [1, 3]:
		var c := _party(n).stage_config()
		c.coop.waves = [c.coop.waves[-1]]
		c.coop.enemy_count = 1
		var d := MatchDirector.new()
		d.auto_step = false
		add_child(d)
		d.setup(c)
		for i in 3000:
			if _boss_of(d) != null:
				break
			for f in d.fighters:
				if f.team == CoopRun.ENEMY_TEAM and not f.is_entering():
					f.health = 0.0
			d.step()
		var boss := _boss_of(d)
		if not _check(boss != null, "the general comes in (%d players)" % n):
			return
		healths.append(boss.tuning.max_health)
		if n == 3:
			var s := d.save_state().duplicate(true)
			var before := StateHash.of(d)
			d.remove_fighter(boss)
			d.load_state(s)
			_check(_boss_of(d).tuning.max_health == healths[1] and StateHash.of(d) == before,
					"a rebuilt boss (rollback) keeps the party's health")
		d.queue_free()
	_check(is_equal_approx(healths[1], roundf(healths[0] * 2.2)) or absf(healths[1] - healths[0] * 2.2) < 1.0,
			"three players: a boss with 220%% health (%s -> %s)" % healths)
	_finished = true


# --- saves and the lobby ----------------------------------------------------------

func _test_saves() -> void:
	_clear()
	var solo := _party(1)
	var team := _party(2)
	StorySave.save(solo)
	StorySave.save(team)
	_check(StorySave.load_run()["run"].players.size() == 1 and StorySave.load_run(true)["run"].players.size() == 2,
			"a solo and a party run are saved side by side")
	team.abandon()
	StorySave.save(team)
	_check(StorySave.exists() and not StorySave.exists(true), "a party's end leaves the solo run alone")
	_finished = true


func _test_new_party() -> void:
	_clear()
	var m := Lm.new(MatchConfig.Mode.STORY)
	_check(m.is_story() and not m.is_coop() and not m.team_mode() and m.slots.size() == 4 and not m.story_resume
			and m.rule_rows().is_empty() and m.seat_targets().is_empty(), "the Story tab: four places, no rules, no CPUs")
	var a := m.join(PAD, 0)
	m.command(a, Lm.Cmd.CONFIRM)
	_check(not m.all_ready(), "one player alone doesn't start a party")
	var b := m.join(PAD, 1)
	m.command(b, Lm.Cmd.RIGHT)
	m.command(b, Lm.Cmd.CONFIRM)
	_check(m.all_ready() and not m.open_stage_pick(), "two ready ones do, without a stage picker")
	var r := m.party_run(5)
	_check(r.players.size() == 2 and StringName(r.players[1]["character"]) == m.roster()[1]
			and int(r.players[0]["color"]) != int(r.players[1]["color"]), "the run has their fighters and colours")
	_check(m.party_devices() == ([{"device_kind": PAD, "device_id": 0}, {"device_kind": PAD, "device_id": 1}] as Array[Dictionary]),
			"and the machine knows who plays whom")
	var guest := Lm.new(MatchConfig.Mode.ONLINE, true)
	_check(not guest.modes().has(MatchConfig.Mode.STORY) and not guest.apply_dict(m.to_dict()), "no Story tab online yet")
	_finished = true


func _test_resume() -> void:
	_clear()
	var saved := _party(3)
	saved.goto_stage(1)
	StorySave.save(saved)
	var m := Lm.new(MatchConfig.Mode.STORY)
	_check(m.story_resume and m.slots.size() == 3 and m.rule_rows() == ([Lm.Row.STORY_RUN] as Array[int]),
			"a saved party run is taken up: a place per player of it")
	var a := m.join(PAD, 4)
	_check(m.rows_for(a) == ([Lm.Row.CHARACTER] as Array[int]) and m.roster()[m.fighter_index(1)] == &"titan"
			and m.resolved_colors() == PackedInt32Array([0, 1, 2]), "fighters and colours are the run's")
	m.command(a, Lm.Cmd.RIGHT)
	_check(m.slots[0].state == Lm.SlotState.EMPTY and m.slots[1].device_id == 4, "right: the next free fighter")
	var b := m.join(PAD, 5)
	m.command(1, Lm.Cmd.LEFT)
	_check(b == 0 and m.slots[2].device_id == 4 and m.slots[0].device_id == 5, "a taken one is skipped")
	m.command(0, Lm.Cmd.CONFIRM)
	m.command(2, Lm.Cmd.CONFIRM)
	var devices := m.party_devices()
	_check(m.all_ready() and m.party_run(1).stage == 1 and devices.size() == 3 and devices[1] == {"cpu": true}
			and int(devices[2]["device_id"]) == 4, "a CPU plays who isn't there")
	_check(m.change_rule(Lm.Row.STORY_RUN, 1) and not m.story_resume and m.slots.size() == 4 and m.joined_humans() == 2,
			"or a new run, with everyone kept")
	m.join(PAD, 6)
	m.join(PAD, 7)
	_check(not m.change_rule(Lm.Row.STORY_RUN, 1) and m.joined_humans() == 4, "four players can't take up a run of three")
	var v := Lm.new(MatchConfig.Mode.LOCAL_VERSUS)
	for i in 4:
		v.join(PAD, i)
	v.set_mode(MatchConfig.Mode.STORY)
	_check(not v.story_resume and v.joined_humans() == 4, "switching to the tab never drops a player")
	# Quit mid-stage: lost, said once.
	saved.begin_stage()
	StorySave.save(saved)
	var lost := Lm.new(MatchConfig.Mode.STORY)
	_check(lost.story_saved == null and not lost.story_resume and lost.story_note != "" and StorySave.exists(true),
			"a run quit mid-stage is lost (looking at the tab deletes no file)")
	# A new run's players come back to the fighters they left with.
	_clear()
	Lm._story_memory = {}
	var n := Lm.new(MatchConfig.Mode.STORY)
	for i in 3:
		n.join(PAD, i)
	n.command(0, Lm.Cmd.BACK)
	n.command(2, Lm.Cmd.RIGHT)
	StorySave.save(n.party_run(3))
	n.remember()
	var again := Lm.new(MatchConfig.Mode.STORY)
	again.restore(true, PackedInt32Array([0, 1, 2]))
	_check(again.story_resume and again.joined_humans() == 2 and again.slots[0].device_id == 1
			and again.slots[1].device_id == 2, "a gap in the lobby's places doesn't shift who plays whom")
	# Two keyboard players: a hop never swaps their layouts.
	var second := Bindings.second_keyboard
	Bindings.second_keyboard = true
	_clear()
	StorySave.save(_party(4))
	var kb := Lm.new(MatchConfig.Mode.STORY)
	kb.join(Bindings.Kind.KEYBOARD, -1)
	kb.join(Bindings.Kind.KEYBOARD, -1)
	var layouts := kb._keyboard_layouts()
	kb.command(0, Lm.Cmd.RIGHT)
	_check(layouts.size() == 2 and kb._keyboard_layouts() == layouts and kb.slots[0].state != Lm.SlotState.EMPTY,
			"a hop that would swap the keyboards' layouts is refused")
	kb.command(1, Lm.Cmd.RIGHT)
	_check(kb._keyboard_layouts() == layouts and kb.slots[2].state != Lm.SlotState.EMPTY, "one that doesn't is fine")
	Bindings.second_keyboard = second
	_finished = true


func _test_lobby_screen() -> void:
	_clear()
	Lm._story_memory = {}
	Lobby.pending_mode = MatchConfig.Mode.STORY
	var j := (load(Game.SCENE_LOBBY) as PackedScene).instantiate() as Lobby
	j.auto_start = false
	j.auto_exit = false
	add_child(j)
	await get_tree().process_frame
	_check(j.is_story() and not j._room_button.visible, "the lobby opens on Story, without room buttons")
	j.open_options()
	_check(not j.options_open(), "no options without a saved run")
	j.join(PAD, 0)
	j.join(PAD, 1)
	j._command(0, Lm.Cmd.CONFIRM)
	j._command(1, Lm.Cmd.CONFIRM)
	j._process(UiTheme.tuning().join_start_delay + 1.0)
	_check(Game.story_run != null and Game.story_run.is_party() and Game.story_devices.size() == 2
			and StorySave.exists(true) and not StorySave.exists() and StoryScreen.pending_intro,
			"everyone ready: the party's run is made and saved")
	StoryScreen.pending_intro = false
	j.queue_free()
	# Back with a saved run: its fighters stand there, waiting for players.
	var k := (load(Game.SCENE_LOBBY) as PackedScene).instantiate() as Lobby
	k.auto_start = false
	k.auto_exit = false
	add_child(k)
	await get_tree().process_frame
	_check(k.model.story_resume and k.slots.size() == 2 and (k._ui[1]["character"] as Label).visible
			and k._rules_label.text.contains("stage 1"), "the saved run's fighters are on the cards")
	k.open_options()
	_check(k.options_open() and k._options_item == Lm.Row.STORY_RUN, "the options offer a new run")
	k.change_rule(Lm.Row.STORY_RUN, 1)
	_check(k.slots.size() == 4 and k._ui.size() == 4 and not k.model.story_resume, "New: four cards again")
	Lobby.pending_mode = MatchConfig.Mode.LOCAL_VERSUS
	k.queue_free()
	await get_tree().process_frame
	_finished = true


# --- the story screen ---------------------------------------------------------------

func _screen(run: StoryRun, devices: Array[Dictionary]) -> StoryScreen:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	Game.story_run = run
	Game.story_devices = devices
	var s := (load(Game.SCENE_STORY) as PackedScene).instantiate() as StoryScreen
	s.navigate = func(_p: String) -> void: pass
	s.pads_override = [0, 1, 2, 3]
	add_child(s)
	return s


func _pads(n: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in n:
		out.append({"device_kind": PAD, "device_id": i})
	return out


## Pad `device` presses `button` (through the viewport, like the real thing).
func _press(device: int, button: JoyButton) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = device
		e.button_index = button
		e.pressed = down
		get_viewport().push_input(e)


func _button(s: StoryScreen, n: String) -> Button:
	return s.find_child(n, true, false) as Button


func _test_turns() -> void:
	var run := _party(3)
	run.goto_stage(1)
	for p in run.players:
		p["gold"] = 1000
	# The first player is away: the second leads.
	var devices := _pads(3)
	devices[0] = {"cpu": true}
	var s := _screen(run, devices)
	await get_tree().process_frame
	_check(s.leader() == 1 and s.acting() == 1, "the first player here leads")
	_button(s, "ShopButton").grab_focus()
	_press(2, JOY_BUTTON_A)
	_check(s._shop == null, "another player's pad does nothing on the map")
	_press(1, JOY_BUTTON_A)
	_check(s._shop != null and s._shop.slot == 1 and s._shop._header.text.begins_with("P2"), "the leader opens the shop, first in")
	_press(2, JOY_BUTTON_B)
	_check(s._shop != null and s._shop.slot == 1, "nobody else closes it")
	_press(1, JOY_BUTTON_B)
	_check(s._shop != null and s._shop.slot == 2 and s.acting() == 2, "done: the next player shops")
	_press(1, JOY_BUTTON_B)
	_check(s._shop != null, "and now it is their turn alone")
	_press(2, JOY_BUTTON_B)
	_check(s._shop == null and s.acting() == 1 and _button(s, "ShopButton") != null, "after the last one, back to the map")
	_finished = true


func _test_confirm() -> void:
	var run := _party(3)
	var devices := _pads(3)
	devices[2] = {"cpu": true}
	var s := _screen(run, devices)
	await get_tree().process_frame
	var started: Array = []
	s.start_stage = func(d: Array) -> void: started.append(d)
	_button(s, "FightButton").grab_focus()
	_press(0, JOY_BUTTON_A)
	_check(s._readying and started.is_empty() and _button(s, "Ready1") != null and _button(s, "Ready2") == null,
			"Fight asks the players here")
	_press(1, JOY_BUTTON_B)
	_check(not s._readying and _button(s, "FightButton") != null, "anyone can call it off")
	_button(s, "FightButton").grab_focus()
	_press(0, JOY_BUTTON_A)
	_press(0, JOY_BUTTON_A)
	_check(started.is_empty(), "the leader confirms only for themselves")
	_press(1, JOY_BUTTON_A)
	_check(started.size() == 1 and started[0] == Game.story_devices and run.in_stage, "everyone ready: the stage starts")
	# Two players on one keyboard: a press each.
	var kb: Array[Dictionary] = [{"device_kind": Bindings.Kind.KEYBOARD, "device_id": -1},
			{"device_kind": Bindings.Kind.KEYBOARD, "device_id": -1}]
	var k := _screen(_party(2), kb)
	await get_tree().process_frame
	started.clear()
	k.start_stage = func(d: Array) -> void: started.append(d)
	k._on_fight()
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.physical_keycode = KEY_ENTER
	enter.pressed = true
	get_viewport().push_input(enter)
	_check(started.size() == 1, "a shared keyboard confirms one player a press")
	_finished = true


func _test_give() -> void:
	var run := _party(2)
	run.goto_stage(2)
	var m := run.map()
	for i in m.size():
		if m.node(i).kind == StoryMapNode.Kind.GIVE:
			run.node = i
			break
	run.players[0]["gold"] = 100
	run.players[1]["gold"] = 60
	var s := _screen(run, _pads(2))
	await get_tree().process_frame
	_button(s, "GiveButton").pressed.emit()
	_check(s._giving and _button(s, "GiveButton").text.begins_with("P1") and _button(s, "Go%d" % run.exits()[0]) == null, "a give stop goes round the party")
	_button(s, "GiveButton").pressed.emit()
	s._next_turn()
	_check(s.acting() == 1 and _button(s, "GiveButton").text.begins_with("P2"), "then the next player")
	_button(s, "GiveButton").pressed.emit()
	var step := Tuning.story.give_step
	_check(int(run.players[0]["gold"]) == 100 - step and int(run.players[1]["gold"]) == 60 - step
			and run.given_gold == 2 * step, "each gives their own gold")
	_press(1, JOY_BUTTON_B)
	_check(not s._giving, "back after the last one: the map")
	_finished = true


func _test_powers() -> void:
	var run := _party(3)
	run.goto_stage(1)
	for p in run.players:
		p["boon"] = &"dragon_zoner"
	var devices := _pads(3)
	devices[1] = {"cpu": true}
	var s := _screen(run, devices)
	await get_tree().process_frame
	_check(s._boon.slot == 0 and s.acting() == 0 and s._boon._title.text.begins_with("P1"), "each picks a power in turn")
	run.take_boon(0, run.boon_offers(0)[0])
	s._build()
	_check(s._boon.slot == 1 and s.acting() == 0, "the leader picks for a player who isn't here")
	run.take_boon(1, run.boon_offers(1)[0])
	s._build()
	_check(s._boon.slot == 2 and s.acting() == 2, "the last one for themselves")
	_finished = true


func _test_unplugged() -> void:
	var run := _party(2)
	run.goto_stage(1)
	var s := _screen(run, _pads(2))
	await get_tree().process_frame
	s.pads_override = [1]
	_button(s, "ShopButton").grab_focus()
	_press(1, JOY_BUTTON_A)
	_check(s._shop != null, "the leader's pad is gone: anyone can go on")
	s.pads_override = [1, 5]
	s._on_pad_changed(5, true)
	_check(int(Game.story_devices[0]["device_id"]) == 5 and s._is_connected(0), "a new pad takes the missing one's place")
	# The last one to confirm drops out: the fight goes on without them.
	var t := _screen(_party(2), _pads(2))
	await get_tree().process_frame
	var started: Array = []
	t.start_stage = func(d: Array) -> void: started.append(d)
	t._on_fight()
	_check(t._readying and _button(t, "AbandonButton").disabled and _button(t, "MainMenuButton").disabled,
			"no leaving in the middle of the ready check")
	t.pads_override = [0]
	t._on_pad_changed(1, false)
	_check(started.size() == 1, "an unplugged pad isn't waited for")
	_finished = true


func _test_party_over() -> void:
	_clear()
	StorySave.save(_party(1))
	var run := _party(2)
	StorySave.save(run)
	var s := _screen(run, _pads(2))
	await get_tree().process_frame
	s._on_abandon_resolved(true)
	_check(Game.story_run == null and not StorySave.exists(true) and StorySave.exists(), "abandoning ends the party's run only")
	_check(s._select == null and _button(s, "NewRun") != null and s.find_child("Notice", true, false) != null,
			"its end offers another run")
	_button(s, "NewRun").pressed.emit()
	_check(s.went_to == Game.SCENE_LOBBY and Lobby.pending_mode == MatchConfig.Mode.STORY and Lobby.pending_players,
			"in the lobby, with the same players")
	Lobby.pending_mode = MatchConfig.Mode.LOCAL_VERSUS
	Lobby.pending_players = false
	# Solo: the setup offers a party too.
	_clear()
	var solo := _screen(null, [])
	await get_tree().process_frame
	solo._select.party_button.pressed.emit()
	_check(solo.went_to == Game.SCENE_LOBBY, "Play Together goes to the lobby")
	Lobby.pending_mode = MatchConfig.Mode.LOCAL_VERSUS
	Lobby.pending_players = false
	_finished = true
