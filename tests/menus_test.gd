extends Node
## Headless menu test. Run as a scene (needs autoloads):
##   godot --headless res://tests/menus_test.tscn
## Leaves user://controls.cfg exactly as it found it.

var _fails := 0
var _cfg_existed := false
var _cfg_bytes := PackedByteArray()


func _ready() -> void:
	# Never the player's saved run (the lobby's Story tab reads it).
	StorySave.party_path = OS.get_cache_dir().path_join("dragon_hand_menus_test_%d.dat" % OS.get_process_id())
	_backup_cfg()
	await _test_pad_ui_actions()
	await _test_main_menu()
	Bindings.set_second_keyboard(false)  # the default, whatever controls.cfg says
	await _test_join_screen()
	await _test_second_keyboard()
	await _test_join_screen_cpu()
	await _test_join_screen_coop()
	await _test_character_picker()
	await _test_controls_screen()
	await _test_controls_overlay()
	await _test_results_screen()
	await _test_results_screen_coop()
	_test_restart_match()
	_restore_cfg()
	print("MENUS %s (%d failures)" % ["OK" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func check(cond: bool, what: String) -> void:
	print("%s: %s" % ["PASS" if cond else "FAIL", what])
	if not cond:
		_fails += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func seconds(t: float) -> void:
	await get_tree().create_timer(t, true).timeout


func spawn(path: String) -> Node:
	var n := (load(path) as PackedScene).instantiate()
	add_child(n)
	return n


func pad(device: int, button: int, pressed := true) -> void:
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = button
	e.pressed = pressed
	e.pressure = 1.0 if pressed else 0.0
	Input.parse_input_event(e)
	await frames(2)


func pad_tap(device: int, button: int) -> void:
	await pad(device, button, true)
	await pad(device, button, false)


func key(code: int, pressed := true) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)
	await frames(2)


func key_tap(code: int) -> void:
	await key(code, true)
	await key(code, false)


## A left click / tap, for a control's gui_input.
func _click() -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	return e


# --- Tests -----------------------------------------------------------------------

func _test_pad_ui_actions() -> void:
	var b := MenuHelpers.button("Probe")
	var pressed := [false]
	b.pressed.connect(func() -> void: pressed[0] = true)
	add_child(b)
	b.grab_focus()
	await frames(2)
	await pad_tap(1, JOY_BUTTON_A)
	check(pressed[0], "gamepad A presses the focused button (ui_accept)")
	var cancel := InputEventJoypadButton.new()
	cancel.device = 1
	cancel.button_index = JOY_BUTTON_B
	cancel.pressed = true
	check(cancel.is_action_pressed("ui_cancel"), "gamepad B maps to ui_cancel")
	b.queue_free()
	await frames(2)


func _test_main_menu() -> void:
	# Main-menu coverage moved to tests/online_menus_test.gd.
	pass


func _test_join_screen() -> void:
	Lobby.pending_mode = MatchConfig.Mode.LOCAL_VERSUS
	var j := spawn(Game.SCENE_LOBBY) as Lobby
	j.auto_start = false
	var requested: Array = []
	j.match_requested.connect(func(c: MatchConfig) -> void: requested.append(c))
	await frames(3)

	await pad_tap(0, JOY_BUTTON_START)
	check(j.slots[0].state == Lobby.SlotState.JOINED and j.slots[0].device_id == 0, "pad 0 joins slot P1")
	await pad_tap(0, JOY_BUTTON_START)  # same device: would READY, must not claim slot 2
	check(j.slots[1].state == Lobby.SlotState.EMPTY, "pad 0 cannot claim a second slot")
	check(j.slots[0].state == Lobby.SlotState.READY, "pad 0 START again readies")
	await pad_tap(0, JOY_BUTTON_B)
	check(j.slots[0].state == Lobby.SlotState.JOINED, "pad 0 B un-readies")

	await pad_tap(1, JOY_BUTTON_START)
	check(j.slots[1].state == Lobby.SlotState.JOINED and j.slots[1].device_id == 1
			and j.slots[1].device_kind == Bindings.Kind.PAD, "pad 1 joins slot P2")
	check(j.slots[0].device_id != j.slots[1].device_id, "slots have distinct devices")

	# Pad 1 leaves, keyboard takes slot 2 with layout B.
	await pad_tap(1, JOY_BUTTON_B)
	check(j.slots[1].state == Lobby.SlotState.EMPTY, "pad 1 B leaves")
	await key_tap(KEY_ENTER)
	check(j.slots[1].state == Lobby.SlotState.JOINED and j.slots[1].device_kind == Bindings.Kind.KEYBOARD,
			"Enter joins keyboard into P2")

	# P1's cursor stays in their own card: fighter, colour, team, and around.
	await pad_tap(0, JOY_BUTTON_DPAD_DOWN)
	check(j.slots[0].cursor == Lobby.Row.COLOR, "down from fighter reaches the Colour row")
	await pad_tap(0, JOY_BUTTON_DPAD_RIGHT)
	check(j.slots[0].color_index == 1 and (j._ui[0]["swatch"] as Label).text.contains(Tuning.colors.color_name(1))
			and j._ui[0]["color"] == Tuning.colors.color(1), "right picks the next colour, the card shows it")
	await pad_tap(0, JOY_BUTTON_DPAD_DOWN)
	check(j.slots[0].cursor == Lobby.Row.TEAM and j.row_has_cursor(0, "team")
			and Lobby.row_arrows(j._ui[0], "team")[0].modulate.a == 1.0, "then the Team row (its arrows lit)")
	await pad_tap(0, JOY_BUTTON_DPAD_DOWN)
	check(j.slots[0].cursor == Lobby.Row.CHARACTER, "and back to the fighter: no rules in a player's card")

	# Seats: X hops to the next card; A on an empty one seats a CPU.
	await pad_tap(0, JOY_BUTTON_X)
	check(j.focus_of(0) == 2 and (j._ui[2]["seat"] as Label).text.contains("Open"),
			"X moves P1's cursor to the first free seat (P2 is the keyboard player)")
	await pad_tap(0, JOY_BUTTON_A)
	check(j.slots[2].type == Lobby.SlotType.CPU and j.focus_of(0) == 2 and (j._ui[2]["header"] as Label).text == "CPU",
			"A seats a CPU there")
	var cpu_level := j.model.level_of(j.slots[2].cpu_level)
	var cpu_char := j.slots[0].char_index
	await pad_tap(0, JOY_BUTTON_DPAD_DOWN)
	await pad_tap(0, JOY_BUTTON_DPAD_RIGHT)
	await pad_tap(0, JOY_BUTTON_DPAD_DOWN)
	await pad_tap(0, JOY_BUTTON_DPAD_LEFT)
	check(j.slots[2].char_index != cpu_char or MenuHelpers.character_ids().size() < 2, "down, right: the CPU's fighter")
	check(j.model.level_of(j.slots[2].cpu_level) == maxi(cpu_level - 1, 0) and j.slots[0].char_index == cpu_char
			and (j._ui[2]["level"] as Label).text.contains(Tuning.cpu.level_name(j.model.level_of(j.slots[2].cpu_level))),
			"down, left: the CPU's level (P1's own fighter untouched)")
	await pad_tap(0, JOY_BUTTON_X)
	check(j.focus_of(0) == 3, "X again: the next seat")
	await pad_tap(0, JOY_BUTTON_X)
	check(j.focus_of(0) == -1, "X after the last seat: back to P1's own card")
	await pad_tap(0, JOY_BUTTON_X)
	await pad_tap(0, JOY_BUTTON_DPAD_LEFT)
	check(j.slots[2].type == Lobby.SlotType.HUMAN and j.slots[2].state == Lobby.SlotState.EMPTY,
			"left on the CPU's seat switch takes it out again")
	await pad_tap(0, JOY_BUTTON_B)
	check(j.focus_of(0) == -1 and j.slots[0].state == Lobby.SlotState.JOINED, "B: back to the own card (not leaving)")
	(j._ui[3]["panel"] as Control).gui_input.emit(_click())
	check(j.slots[3].type == Lobby.SlotType.CPU, "a tap on an empty card seats a CPU")
	(j._ui[3]["panel"] as Control).gui_input.emit(_click())
	check(j.slots[3].type == Lobby.SlotType.HUMAN, "and another takes it out")

	# Options: Y opens the rules; any device steers them.
	await pad_tap(0, JOY_BUTTON_A)
	check(j.slots[0].state == Lobby.SlotState.READY, "P1 ready")
	await pad_tap(3, JOY_BUTTON_Y)
	check(j.options_open() and j._options.visible and j.slots[0].state == Lobby.SlotState.JOINED
			and j._options_item == Lobby.Row.ROUNDS, "Y (any pad, joined or not) opens the options; nobody stays ready")
	await pad_tap(0, JOY_BUTTON_DPAD_RIGHT)
	check(j.model.rounds_to_win == mini(Tuning.match_rules.rounds_to_win + 1, 5)
			and (j._row_labels[Lobby.Row.ROUNDS] as Label).text.contains(str(j.model.rounds_to_win)),
			"rounds to win changed on the options screen")
	await pad_tap(0, JOY_BUTTON_A)
	check(j.slots[0].state == Lobby.SlotState.JOINED, "A in the options doesn't ready anyone")
	j.model.rounds_to_win = mini(Tuning.match_rules.rounds_to_win + 1, 5)
	await pad_tap(0, JOY_BUTTON_DPAD_DOWN)
	check(j._options_item == Lobby.Row.CPU_LEVEL_ALL
			and (j._row_labels[Lobby.Row.CPU_LEVEL_ALL] as Label).text.contains(Tuning.cpu.level_name(j.model.cpu_level_all)),
			"down: the CPU level row (every CPU)")
	await pad_tap(0, JOY_BUTTON_DPAD_DOWN)
	check(j._options_item == Lobby.Row.TIMER, "down: the Timer row")
	var opts := Tuning.match_rules.round_time_options
	var inf_idx := opts.find(0)
	var guard := 0
	while j.model.time_index != inf_idx and guard < 10:
		await key_tap(KEY_RIGHT)
		guard += 1
	check(j.model.time_index == inf_idx, "timer can be set to infinite (keyboard arrows work too)")
	await pad_tap(0, JOY_BUTTON_DPAD_DOWN)
	check(j._options_item == Lobby.Row.BOSS_STATS
			and (j._row_labels[Lobby.Row.BOSS_STATS] as Label).text.contains("Boss"),
			"down: the Boss stats row (offline default: Boss)")
	await pad_tap(0, JOY_BUTTON_DPAD_RIGHT)
	check(not j.model.boss_stats and (j._row_labels[Lobby.Row.BOSS_STATS] as Label).text.contains("Balanced"),
			"right toggles Boss stats to Balanced")
	await pad_tap(0, JOY_BUTTON_DPAD_RIGHT)
	check(j.model.boss_stats, "and back to Boss")
	await pad_tap(0, JOY_BUTTON_DPAD_UP)
	await pad_tap(0, JOY_BUTTON_DPAD_UP)
	await pad_tap(0, JOY_BUTTON_DPAD_UP)
	await pad_tap(0, JOY_BUTTON_DPAD_UP)
	check(j._options_item == Lobby.ACT_DONE, "up from the first row wraps to Done")
	await pad_tap(1, JOY_BUTTON_START)
	check(not j.options_open() and j.slots[2].state == Lobby.SlotState.EMPTY, "A on Done closes the options (no join meanwhile)")
	await key_tap(KEY_TAB)
	check(j.options_open(), "TAB opens them too")
	await pad_tap(0, JOY_BUTTON_B)
	check(not j.options_open() and j.slots[0].state == Lobby.SlotState.JOINED, "B closes them without leaving")

	# Ready both: pad A and keyboard P2 LIGHT key (the only keyboard player:
	# layout A, J, while the second keyboard player is off).
	await pad_tap(0, JOY_BUTTON_A)
	check(j.binding_slot(1) == 0, "a lone keyboard player in P2 uses layout A")
	var p2_light: Dictionary = Bindings.get_binding(0, Bindings.Kind.KEYBOARD, "LIGHT")
	await key_tap(p2_light["i"])
	check(j.all_ready(), "both players ready")
	await seconds(UiTheme.tuning().join_start_delay + 0.3)
	check(requested.is_empty() and j.picking_stage() and j._stage_picker.visible,
			"after the countdown: the stage picker, no match yet")
	await pad_tap(0, JOY_BUTTON_DPAD_RIGHT)
	await pad_tap(0, JOY_BUTTON_A)
	check(requested.size() == 1, "match requested once the stage is picked")
	if requested.size() == 1:
		var cfg: MatchConfig = requested[0]
		check(cfg.mode == MatchConfig.Mode.LOCAL_VERSUS and cfg.players.size() == 2, "config mode/players")
		check(cfg.players[0].device_kind == Bindings.Kind.PAD and cfg.players[0].device_id == 0, "P1 config = pad 0")
		check(cfg.players[1].device_kind == Bindings.Kind.KEYBOARD and cfg.players[1].slot == 1, "P2 config = keyboard slot 1")
		check(cfg.binding_profile(1) == 0, "the match reads layout A for the lone keyboard P2")
		check(cfg.round_time_seconds == 0 and cfg.is_infinite_time(), "config infinite timer")
		check(cfg.arena_id == ArenaCatalog.IDS[1], "config on the picked stage")
	j.queue_free()
	await frames(2)


## A card's character picker: a portrait frame per character, the pick
## framed in the card's colour and lit, the others dimmed; left / right
## moves the frame; an empty card shows none.
func _test_character_picker() -> void:
	LobbyModel._memory = {}
	Lobby.pending_mode = MatchConfig.Mode.LOCAL_VERSUS
	var j := spawn(Game.SCENE_LOBBY) as Lobby
	j.auto_start = false
	await frames(3)
	var ids := MenuHelpers.character_ids()
	for id in ids:
		check(CharacterRegistry.portrait(id) != null, "%s has a lobby portrait" % id)
	var picker: CharacterStrip = j._ui[0]["picker"]
	check(not picker.visible, "empty card: no picker")
	await pad_tap(0, JOY_BUTTON_START)
	var dim := UiTheme.tuning().lobby_portrait_dim_alpha
	var picked := func(i: int) -> bool:
		for k in ids.size():
			var on := is_equal_approx(picker.frame(k).modulate.a, 1.0)
			if on != (k == i) or (not on and not is_equal_approx(picker.frame(k).modulate.a, dim)):
				return false
		var sb := picker.frame(i).get_theme_stylebox("panel") as StyleBoxFlat
		return sb.border_color == j._ui[0]["color"]
	check(picker.visible and picker.frame(ids.size() - 1) != null and picker.frame(ids.size()) == null,
			"joined: one frame per character")
	var at := j.slots[0].char_index
	check(picked.call(at), "the pick is lit and framed in the card's colour, the rest dimmed")
	await pad_tap(0, JOY_BUTTON_DPAD_RIGHT)
	check(j.slots[0].char_index == posmod(at + 1, ids.size()) and picked.call(j.slots[0].char_index),
			"right: the next character's frame is picked")
	# One row of readable portraits, scrolled to keep the pick in view.
	var u := UiTheme.tuning()
	var side := u.lobby_compact_portrait_size if j._ui[0]["compact"] else u.lobby_portrait_size
	check(picker.frame(0).size.x >= side - 0.5
			and is_equal_approx(picker.frame(0).global_position.y, picker.frame(ids.size() - 1).global_position.y),
			"portraits %d px, all on one row" % int(side))
	var in_view := func() -> bool:
		var view := Rect2(picker._scroll.global_position, picker._scroll.size)
		return view.grow(1.0).encloses(picker.frame(j.slots[0].char_index).get_global_rect())
	var overflows := picker._center.size.x > picker._scroll.size.x + 1.0
	check(overflows, "the roster outgrows the card: the strip scrolls")
	for step in ids.size():
		await pad_tap(0, JOY_BUTTON_DPAD_RIGHT)
		# The ease runs on real time (headless frames are faster).
		await get_tree().create_timer(u.stage_scroll_seconds + 0.05).timeout
		await frames(2)
		var k := j.slots[0].char_index
		if not (in_view.call() and picker._scroll.scroll_horizontal == picker.scroll_target(k)):
			check(false, "pick %d: the strip settles with it in view (scroll %d, target %d, view %s, frame %s)" % [
					k, picker._scroll.scroll_horizontal, picker.scroll_target(k),
					Rect2(picker._scroll.global_position, picker._scroll.size), picker.frame(k).get_global_rect()])
			break
		# The ends: nothing more past their own edge, more past the other.
		var ends_wrong := (k == 0 and (picker.more_left() or not picker.more_right())) \
				or (k == ids.size() - 1 and (picker.more_right() or not picker.more_left()))
		if ends_wrong \
				or picker._arrows[0].modulate.a > 0.5 != picker.more_left() \
				or picker._fades[1].visible != picker.more_right():
			check(false, "pick %d: chevrons / fades only on sides with more portraits" % k)
			break
	check(in_view.call(), "every pick scrolls into view, chevrons and fades follow")
	j.queue_free()
	await frames(2)


## Bindings.second_keyboard: off, ENTER never joins a second keyboard player,
## it readies the one there is (like their LIGHT key, J); on, it joins one
## on layout B.
func _test_second_keyboard() -> void:
	Lobby.pending_mode = MatchConfig.Mode.LOCAL_VERSUS
	var j := spawn(Game.SCENE_LOBBY) as Lobby
	j.auto_start = false
	await frames(3)
	await key_tap(KEY_ENTER)
	check(j.slots[0].state == Lobby.SlotState.JOINED and j.slots[0].device_kind == Bindings.Kind.KEYBOARD,
			"off: Enter joins the keyboard player")
	await key_tap(KEY_ENTER)
	check(j.slots[1].state == Lobby.SlotState.EMPTY, "off: Enter again joins nobody else")
	check(j.slots[0].state == Lobby.SlotState.READY, "off: it readies the keyboard player, like J")
	await key_tap(KEY_ENTER)
	check(j.slots[1].type == Lobby.SlotType.CPU and j.slots[0].state == Lobby.SlotState.JOINED and not j.all_ready(),
			"off: Enter while ready and alone seats a CPU opponent and un-readies the player")
	check(j.focus_of(0) == 1 and j._focus[0]["row"] == Lobby.Row.CPU_CHARACTER,
			"off: the player's cursor is on the new CPU's fighter")
	var cpu_char := j.slots[1].char_index
	var cpu_level := j.slots[1].cpu_level
	await key_tap(KEY_RIGHT)
	check(j.slots[1].char_index != cpu_char and j.slots[0].state == Lobby.SlotState.JOINED,
			"off: right changes the CPU's fighter")
	await key_tap(KEY_DOWN)
	await key_tap(KEY_RIGHT)
	check(j.slots[1].cpu_level != cpu_level, "off: down, right changes the CPU's level")
	await key_tap(KEY_ENTER)
	check(j.focus_of(0) == -1 and j.slots[0].state == Lobby.SlotState.READY and j.all_ready(),
			"off: Enter on the CPU's card readies the player: the match can start")
	await key_tap(KEY_ENTER)
	check(j.slots.filter(func(s: LobbyModel.Slot) -> bool: return s.type == Lobby.SlotType.CPU).size() == 1
			and j.slots[0].state == Lobby.SlotState.READY, "off: Enter with the CPU seated adds no other")
	await key_tap(KEY_ESCAPE)
	check(j.slots[0].state == Lobby.SlotState.JOINED, "Esc un-readies")
	# B / Esc while setting the CPU up: back on their own card, still not ready.
	j.change_seat(1, Lobby.Row.SEAT_TYPE, 1)  # out again: ready, then Enter re-seats it
	await key_tap(KEY_ENTER)
	await key_tap(KEY_ENTER)
	check(j.slots[1].type == Lobby.SlotType.CPU and j.focus_of(0) == 1, "off: the cursor goes to the CPU again")
	await key_tap(KEY_ESCAPE)
	check(j.focus_of(0) == -1 and j.slots[0].state == Lobby.SlotState.JOINED and j.slots[1].type == Lobby.SlotType.CPU,
			"off: Esc leaves the CPU's card, the CPU stays and the player isn't ready")
	await key_tap(KEY_ENTER)
	check(j.slots[0].state == Lobby.SlotState.READY, "off: Enter on their own card readies")
	await key_tap(KEY_ESCAPE)
	check(j.slots[0].state == Lobby.SlotState.JOINED, "Esc un-readies")
	j.change_seat(1, Lobby.Row.SEAT_TYPE, 1)  # take it out: slot 1 is for the second keyboard below
	var light: Dictionary = Bindings.get_binding(0, Bindings.Kind.KEYBOARD, "LIGHT")
	await key_tap(light["i"])
	check(j.slots[0].state == Lobby.SlotState.READY, "J readies the same way")
	await key_tap(KEY_ESCAPE)

	Bindings.set_second_keyboard(true)
	await key_tap(KEY_ENTER)
	check(j.slots[1].state == Lobby.SlotState.JOINED and j.slots[1].device_kind == Bindings.Kind.KEYBOARD
			and j.binding_slot(1) == 1, "on: Enter joins a second keyboard player on layout B")
	check(j.slots[0].state == Lobby.SlotState.JOINED, "on: and doesn't ready P1")
	Bindings.set_second_keyboard(false)
	j.queue_free()
	await frames(2)


func _test_join_screen_cpu() -> void:
	LobbyModel._memory = {}
	# Change Setup after an old Versus CPU match: there's no such tab any more.
	Lobby.pending_mode = MatchConfig.Mode.VERSUS_CPU
	var j := spawn(Game.SCENE_LOBBY) as Lobby
	j.auto_start = false
	var requested: Array = []
	j.match_requested.connect(func(c: MatchConfig) -> void: requested.append(c))
	await frames(3)
	check(j.model.mode == MatchConfig.Mode.LOCAL_VERSUS and j._tab_buttons.size() == 3 and j.cpu_slot() < 0,
			"Versus CPU opens as Versus (three tabs, no pre-seated CPU)")

	await pad_tap(0, JOY_BUTTON_START)
	check(j.slots[0].state == Lobby.SlotState.JOINED, "pad 0 joins the first slot")
	await pad_tap(0, JOY_BUTTON_X)
	await pad_tap(0, JOY_BUTTON_A)
	var cpu := j.cpu_slot()
	check(cpu == 1 and j.slots[cpu].state == Lobby.SlotState.READY and j.focus_of(0) == cpu,
			"X, A: a CPU seated in the next slot, ready")
	var start_level := j.model.level_of(j.slots[cpu].cpu_level)
	check(j.slots[cpu].cpu_level == LobbyModel.LEVEL_ALL and start_level == Tuning.cpu.clamp_level(-1)
			and (j._ui[cpu]["level"] as Label).text.contains("(all)"),
			"a new CPU follows the CPU level rule, at the default")
	await pad_tap(0, JOY_BUTTON_DPAD_DOWN)
	check(j._focus[0]["row"] == Lobby.Row.CPU_CHARACTER and j.row_has_cursor(cpu, "character"),
			"down: the CPU's fighter")
	await pad_tap(0, JOY_BUTTON_DPAD_DOWN)
	check(j._focus[0]["row"] == Lobby.Row.CPU_LEVEL, "next row is CPU level")
	await pad_tap(0, JOY_BUTTON_DPAD_LEFT)
	check(j.slots[cpu].cpu_level == maxi(start_level - 1, 0), "left lowers the CPU level (its own, now)")
	for i in Tuning.cpu.level_count() + 2:
		await pad_tap(0, JOY_BUTTON_DPAD_RIGHT)
	check(j.slots[cpu].cpu_level == Tuning.cpu.level_count() - 1, "CPU level clamps at the top")
	check(j.model.change_rule(Lobby.Row.CPU_LEVEL_ALL, -1) and j.slots[cpu].cpu_level == Tuning.cpu.level_count() - 1,
			"the CPU level rule leaves an overridden CPU alone")
	j.model.change_rule(Lobby.Row.CPU_LEVEL_ALL, 1)
	check((j._ui[cpu]["level"] as Label).text.contains(Tuning.cpu.level_name(Tuning.cpu.level_count() - 1))
			and (j._ui[cpu]["hint"] as PromptLabel).get_parsed_text() == Tuning.cpu.level_blurb(Tuning.cpu.level_count() - 1),
			"the CPU's card shows the level name and what it means")

	await pad_tap(0, JOY_BUTTON_A)
	check(j.focus_of(0) == -1 and j.slots[0].state == Lobby.SlotState.JOINED, "A on a CPU row: done, back to the own card")
	await pad_tap(0, JOY_BUTTON_A)
	check(j.all_ready(), "human ready + CPU ready")
	await seconds(UiTheme.tuning().join_start_delay + 0.3)
	await pad_tap(0, JOY_BUTTON_A)  # the stage picker
	check(requested.size() == 1, "CPU match requested after countdown and stage")
	if requested.size() == 1:
		var cfg: MatchConfig = requested[0]
		check(cfg.mode == MatchConfig.Mode.LOCAL_VERSUS and cfg.players.size() == 2, "config: versus, the player and the CPU")
		check(cfg.players[1].input_kind == PlayerSlotConfig.InputKind.CPU
				and cfg.players[1].cpu_level == Tuning.cpu.level_count() - 1, "config carries CPU and its level")
		check(cfg.player_tag(1) == "CPU" and cfg.player_tag(0) == "P1", "player tags name the CPU")
		var src := cfg.players[1].create_input_source() as CpuInput
		check(src != null and src.brain.level == Tuning.cpu.level_count() - 1, "CPU input source built at that level")
	j.queue_free()
	await frames(2)

	# Change Setup after the match: the same seats come back, nobody ready.
	Lobby.pending_mode = MatchConfig.Mode.LOCAL_VERSUS
	Lobby.pending_players = true
	var back := spawn(Game.SCENE_LOBBY) as Lobby
	back.auto_start = false
	await frames(3)
	check(not Lobby.pending_players, "the lobby takes the pending players flag")
	check(back.cpu_slot() == 1 and back.slots[1].cpu_level == Tuning.cpu.level_count() - 1,
			"Change Setup: the CPU is seated again at its level")
	var pad_kept := 0 in Input.get_connected_joypads()
	check(back.slots[0].state == (Lobby.SlotState.JOINED if pad_kept else Lobby.SlotState.EMPTY) and not back.all_ready(),
			"Change Setup: P1 is seated again (un-readied) only while its pad is connected")
	back.queue_free()
	await frames(2)
	LobbyModel._memory = {}
	LobbyModel._memory_level_all = -1
	Lobby.pending_mode = MatchConfig.Mode.LOCAL_VERSUS


func _test_join_screen_coop() -> void:
	LobbyModel._coop_memory = {}
	Lobby.pending_mode = MatchConfig.Mode.COOP
	var j := spawn(Game.SCENE_LOBBY) as Lobby
	j.auto_start = false
	var requested: Array = []
	j.match_requested.connect(func(c: MatchConfig) -> void: requested.append(c))
	await frames(3)
	var rules := func() -> Array[int]: return j.model.rule_rows()
	check(j.is_coop() and j.cpu_slot() < 0, "co-op join screen has only human slots")
	check(not rules.call().has(Lobby.Row.ROUNDS) and rules.call().has(Lobby.Row.ENEMY_COUNT), "co-op rows replace rounds")
	check(not rules.call().has(Lobby.Row.WAVES), "Waves row hidden in Brawl")
	check(not rules.call().has(Lobby.Row.ALLY_LEVEL), "ally rows hidden without an ally")
	check(not j.all_ready(), "nobody joined: not ready")

	# The mode tabs work before anyone joined (LB / RB, Q / E).
	await pad_tap(2, JOY_BUTTON_RIGHT_SHOULDER)
	check(j.is_story(), "RB with nobody joined: the next mode (Story)")
	await pad_tap(2, JOY_BUTTON_RIGHT_SHOULDER)
	check(j.model.mode == MatchConfig.Mode.LOCAL_VERSUS and j.nobody_joined() and j._ui.size() == Tuning.net.max_fighters,
			"RB again: wraps to Versus, with its cards")
	await pad_tap(2, JOY_BUTTON_LEFT_SHOULDER)
	await pad_tap(2, JOY_BUTTON_LEFT_SHOULDER)
	check(j.is_coop(), "LB twice: back to Co-op")
	await key_tap(KEY_Q)
	check(j.model.mode == MatchConfig.Mode.LOCAL_VERSUS and j._ui.size() == Tuning.net.max_fighters, "Q: the previous mode (Versus)")
	await key_tap(KEY_E)
	check(j.is_coop() and j._tab_buttons.size() == 3, "E: Co-op again")
	j._tab_buttons[0].pressed.emit()
	check(j.model.mode == MatchConfig.Mode.LOCAL_VERSUS, "a tab can be clicked")
	j._tab_buttons[1].pressed.emit()
	check(j.is_coop(), "and another")

	await pad_tap(0, JOY_BUTTON_START)
	await pad_tap(0, JOY_BUTTON_Y)
	check(j.options_open() and j._options_item == Lobby.Row.COOP_STRUCTURE, "Y opens the run options on Run")
	await pad_tap(0, JOY_BUTTON_DPAD_RIGHT)
	check(j.model.coop_structure == CoopConfig.Structure.WAVES and rules.call().has(Lobby.Row.WAVES), "Run -> Waves shows the Waves row")
	check((j._row_labels[Lobby.Row.WAVES] as Label).is_visible_in_tree(), "Waves label visible in Waves mode")
	check((j._row_labels[Lobby.Row.ENEMY_COUNT] as Label).text.contains("per wave"), "enemy count reads per wave")
	j._options_item = Lobby.Row.WAVES
	j.change_rule(Lobby.Row.COOP_STRUCTURE, 1)
	check(j.model.coop_structure == CoopConfig.Structure.BRAWL and j._options_item == Lobby.Row.COOP_STRUCTURE
			and not (j._row_labels[Lobby.Row.WAVES] as Label).is_visible_in_tree(), "cursor on a hidden row falls back to the first row")
	# Pages: LB / RB (Q / E, a tab click) turn them while the options are open.
	var names := j.option_pages().map(func(p: Dictionary) -> String: return p["name"])
	check(names.slice(0, 3) == ["Run", "Enemies", "Ally"] and j._page_bar.visible
			and j._page_buttons.size() == names.size(), "co-op options in pages: Run, Enemies, Ally (%s)" % [names])
	await pad_tap(0, JOY_BUTTON_RIGHT_SHOULDER)
	check(j.is_coop() and j._options_page == 1 and j._options_item == Lobby.Row.CPU_LEVEL_ALL,
			"RB in the options: the Enemies page (not the next mode), cursor on its first row")
	check((j._row_labels[Lobby.Row.ENEMY_SPECIALS] as Label).is_visible_in_tree()
			and (j._row_labels[Lobby.Row.ENEMY_HEALTH] as Label).is_visible_in_tree()
			and not (j._row_labels[Lobby.Row.COOP_STRUCTURE] as Label).is_visible_in_tree(),
			"Enemies shows enemy specials and health, not the Run rows")
	var page := j.page_items()
	check(page.find(Lobby.Row.ENEMY_HEALTH) > page.find(Lobby.Row.ENEMY_SPECIALS)
			and j._options_col.get_children().find(j._option_controls[Lobby.Row.ENEMY_HEALTH])
				> j._options_col.get_children().find(j._option_controls[Lobby.Row.ENEMY_SPECIALS]),
			"the rows sit in the page's order")
	while j._options_item != Lobby.Row.ENEMY_SPECIALS:
		await pad_tap(0, JOY_BUTTON_DPAD_DOWN)
	await pad_tap(0, JOY_BUTTON_DPAD_RIGHT)
	check(not j.model.coop_enemy_specials and (j._row_labels[Lobby.Row.ENEMY_SPECIALS] as Label).text.contains("Off")
			and j._rules_label.text.contains("No enemy specials"), "enemy specials off (row and top bar)")
	await pad_tap(0, JOY_BUTTON_DPAD_DOWN)
	await pad_tap(0, JOY_BUTTON_DPAD_LEFT)
	var hp := Tuning.coop.default_enemy_health_percent - Tuning.coop.enemy_health_step_percent
	check(j.model.coop_enemy_health == hp and (j._row_labels[Lobby.Row.ENEMY_HEALTH] as Label).text.contains("%d%%" % hp)
			and j._options_hint.template.contains("health"), "enemy health stepped down, with its blurb")
	await key_tap(KEY_Q)
	check(j.is_coop() and j._options_page == 0, "Q: back to the Run page")
	j._page_buttons[2].pressed.emit()
	check(j._options_page == 2 and j._options_item == Lobby.Row.ALLY, "a page tab can be clicked")
	await pad_tap(0, JOY_BUTTON_LEFT_SHOULDER)
	await pad_tap(0, JOY_BUTTON_LEFT_SHOULDER)
	j.model.coop_enemy_specials = true
	j.model.coop_enemy_health = CoopConfig.FULL_HEALTH_PERCENT
	j.change_rule(Lobby.Row.ALLY, 1)
	check(j.model.coop_ally and rules.call().has(Lobby.Row.ALLY_LEVEL) and rules.call().has(Lobby.Row.ALLY_CHARACTER),
			"Ally -> CPU shows ally level and fighter rows")
	await pad_tap(0, JOY_BUTTON_Y)
	var place := j.model.ally_place()
	check(not j.options_open() and place == j.slots.size() - 1 and (j._ui[place]["header"] as Label).text == "CPU ALLY",
			"Y closes the options; the ally shows in the last free card")
	await pad_tap(0, JOY_BUTTON_X)
	await pad_tap(0, JOY_BUTTON_DPAD_LEFT)
	check(not j.model.coop_ally and j.focus_of(0) == place and (j._ui[place]["seat"] as Label).text.contains("No ally"),
			"X then left on the ally's card switches it off")
	await pad_tap(0, JOY_BUTTON_B)

	# Solo run: P2 stays empty.
	await pad_tap(0, JOY_BUTTON_A)
	check(j.all_ready(), "solo human ready is enough")
	await seconds(UiTheme.tuning().join_start_delay + 0.3)
	await pad_tap(0, JOY_BUTTON_A)  # the stage picker
	check(requested.size() == 1, "co-op run requested after countdown and stage")
	if requested.size() == 1:
		var cfg: MatchConfig = requested[0]
		check(cfg.mode == MatchConfig.Mode.COOP and cfg.players.size() == 1, "solo config: mode COOP, one player")
		check(cfg.players[0].team == 0 and cfg.players[0].slot == 0
				and cfg.players[0].input_kind == PlayerSlotConfig.InputKind.LOCAL and cfg.players[0].device_id == 0,
				"solo player is pad 0 on team 0")
		check(cfg.coop != null and cfg.coop.structure == CoopConfig.Structure.BRAWL
				and cfg.coop.enemy_count == Tuning.coop.default_enemy_count and not cfg.coop.ally_enabled,
				"coop fields from defaults")
		check(cfg.is_infinite_time() == (Tuning.match_rules.round_time_options.find(0) >= 0), "co-op defaults to no time limit")
		check(not cfg.friendly_fire, "friendly fire off by default")

	# Solo + ally, waves, friendly fire (built directly).
	j.model.coop_ally = true
	j.model.coop_ally_level = 2
	j.model.coop_ally_char = 0
	j.model.coop_structure = CoopConfig.Structure.WAVES
	j.model.coop_waves = 3
	j.model.friendly_fire = true
	var cfg2 := j.build_config()
	check(cfg2.players.size() == 2 and cfg2.players[1].input_kind == PlayerSlotConfig.InputKind.CPU
			and cfg2.players[1].team == 0 and cfg2.players[1].cpu_level == 2 and cfg2.players[1].slot == 1,
			"ally is a CPU slot on team 0 at its level")
	check(cfg2.player_tag(1) == "CPU", "ally tagged CPU")
	check(cfg2.coop.ally_enabled and cfg2.coop.ally_level == 2, "coop records the ally")
	check(cfg2.coop.structure == CoopConfig.Structure.WAVES and cfg2.coop.waves.size() == 3 and not cfg2.coop.endless,
			"3 waves")
	check(cfg2.friendly_fire, "friendly fire on")
	j.model.coop_waves = Tuning.coop.max_wave_count + 1
	var cfg3 := j.build_config()
	check(cfg3.coop.endless and cfg3.coop.waves.is_empty(), "past the max wave count = endless")
	j.model.coop_roster = 1
	check(j.build_config().coop.enemy_character == MenuHelpers.character_ids()[0], "roster pick sets the enemy character")
	j.model.coop_roster = 0
	check(j.build_config().coop.enemy_character == &"", "roster Random = empty id")

	# Two humans: keyboard joins P2.
	j.model.coop_ally = false
	j._started = false
	j.slots[0].state = Lobby.SlotState.JOINED
	await key_tap(KEY_ENTER)
	check(j.slots[1].state == Lobby.SlotState.JOINED, "keyboard joins P2 in co-op")
	var cfg4 := j.build_config()
	check(cfg4.players.size() == 2 and cfg4.players[1].device_kind == Bindings.Kind.KEYBOARD
			and cfg4.players[0].team == 0 and cfg4.players[1].team == 0, "two humans on team 0")
	check(not j.all_ready(), "a joined but unready P2 blocks the start")

	# Memory: a new visit restores the last run setup.
	j.model.coop_enemy_count = 7
	j.model.remember()
	j.queue_free()
	await frames(2)
	var j2 := spawn(Game.SCENE_LOBBY) as Lobby
	j2.auto_start = false
	await frames(3)
	check(j2.model.coop_enemy_count == 7, "co-op setup remembered across visits")
	j2.queue_free()
	LobbyModel._coop_memory = {}
	Lobby.pending_mode = MatchConfig.Mode.LOCAL_VERSUS
	await frames(2)


func _test_controls_screen() -> void:
	for s in Bindings.SLOT_COUNT:
		Bindings.reset_defaults(s)
	var c := spawn(Game.SCENE_CONTROLS) as ControlsScreen
	await frames(3)
	check(get_viewport().gui_get_focus_owner() == c._player_sel, "controls focuses Player selector")
	# Rebindable rows first; the fixed ones under them are reached by the pad too.
	var rows := c._rows_box.get_children()
	var n := c._row_buttons.size()
	check(rows.slice(0, n) == c._row_buttons.values() and (rows[n] as Label).text == ControlsScreen.FIXED_TITLE
			and rows.size() == n + 1 + ControlsScreen.PAD_FIXED_ROWS.size() + ControlsScreen.COMBO_ROWS.size(),
			"actions to rebind come first, then the fixed ones")
	check((rows[n - 1] as Control).get_node((rows[n - 1] as Control).focus_neighbor_bottom) == rows[n + 1],
			"down goes from the last action to the fixed rows")
	(rows[-1] as Control).grab_focus()
	await frames(2)
	check(c._scroll.get_global_rect().grow(1.0).encloses((rows[-1] as Control).get_global_rect()),
			"the last fixed row scrolls into view")
	c._device_sel.cycle(1)  # -> Keyboard
	await frames(2)
	check(c.kind == Bindings.Kind.KEYBOARD and c._row_buttons.has("MOVE_FORWARD"), "keyboard rows listed")

	# Real flow: focus the LIGHT row, press+release Enter, then press Z.
	var row: Button = c._row_buttons["LIGHT"]
	row.grab_focus()
	await frames(2)
	await key(KEY_ENTER, true)
	await key(KEY_ENTER, false)
	check(c.is_listening(), "Enter on a row starts listening")
	check(Bindings.get_binding(0, Bindings.Kind.KEYBOARD, "LIGHT")["i"] == KEY_J, "Enter press did not bind itself")
	await seconds(UiTheme.tuning().rebind_arm_delay + 0.1)
	await key_tap(KEY_Z)
	check(not c.is_listening(), "listening ends after key")
	check(Bindings.get_binding(0, Bindings.Kind.KEYBOARD, "LIGHT") == {"t": "key", "i": KEY_Z}, "LIGHT rebound to Z")

	# Swap: bind HEAVY (I) to Z -> LIGHT gets I.
	c.begin_listen("HEAVY")
	await seconds(UiTheme.tuning().rebind_arm_delay + 0.1)
	await key_tap(KEY_Z)
	check(Bindings.get_binding(0, Bindings.Kind.KEYBOARD, "HEAVY")["i"] == KEY_Z
			and Bindings.get_binding(0, Bindings.Kind.KEYBOARD, "LIGHT")["i"] == KEY_I, "duplicate binding swaps")

	# Escape is bindable on keyboard; gamepad B cancels.
	c.begin_listen("PAUSE")
	await seconds(UiTheme.tuning().rebind_arm_delay + 0.1)
	await pad_tap(0, JOY_BUTTON_B)
	check(not c.is_listening() and Bindings.get_binding(0, Bindings.Kind.KEYBOARD, "PAUSE")["i"] == KEY_ESCAPE,
			"pad B cancels keyboard rebind")

	# Gamepad profile for P2: bind JUMP to RT trigger via motion.
	c._player_sel.cycle(1)
	c._device_sel.cycle(-1)
	await frames(2)
	check(c.slot == 1 and c.kind == Bindings.Kind.PAD, "switched to P2 gamepad")
	c.begin_listen("JUMP")
	await seconds(UiTheme.tuning().rebind_arm_delay + 0.1)
	var m := InputEventJoypadMotion.new()
	m.device = 1
	m.axis = JOY_AXIS_TRIGGER_LEFT
	m.axis_value = 1.0
	Input.parse_input_event(m)
	await frames(2)
	m = m.duplicate()
	m.axis_value = 0.0
	Input.parse_input_event(m)
	await frames(2)
	check(Bindings.get_binding(1, Bindings.Kind.PAD, "JUMP") == {"t": "axis", "i": JOY_AXIS_TRIGGER_LEFT, "s": 1}
			and Bindings.get_binding(1, Bindings.Kind.PAD, "CHARGE")["i"] == JOY_BUTTON_A, "pad trigger bind + swap")

	# Timeout cancels.
	c.begin_listen("DASH")
	await seconds(UiTheme.tuning().rebind_timeout_seconds + 0.2)
	check(not c.is_listening(), "listening times out")

	for s in Bindings.SLOT_COUNT:
		Bindings.reset_defaults(s)
	check(Bindings.get_binding(0, Bindings.Kind.KEYBOARD, "LIGHT")["i"] == KEY_J, "defaults restored")
	c.queue_free()
	await frames(2)


func _test_controls_overlay() -> void:
	get_tree().paused = true
	var cs := ControlsScreen.open_overlay(self)
	var closed := [false]
	cs.closed.connect(func() -> void: closed[0] = true)
	await frames(3)
	check(get_viewport().gui_get_focus_owner() == cs._player_sel, "overlay gets focus while paused")
	var ev := InputEventAction.new()
	ev.action = "ui_cancel"
	ev.pressed = true
	Input.parse_input_event(ev)
	await frames(3)
	check(closed[0] and not is_instance_valid(cs), "overlay closes on ui_cancel")
	get_tree().paused = false
	await frames(2)


func _test_results_screen() -> void:
	var cfg := MatchConfig.from_defaults()
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		cfg.players.append(p)
	Game.last_result = {"winner_slot": 0, "wins": PackedInt32Array([2, 1]), "config": cfg}
	var r := spawn(Game.SCENE_RESULTS) as ResultsScreen
	await frames(3)
	check(r._headline.text == "PLAYER 1 WINS!", "results headline")
	check(r._tally == null and r._plate_list.size() == 2 and r._plate_list[0].wins == 2
			and r._plate_list[1].wins == 1 and r._plate_list[0].winner and not r._plate_list[1].winner,
			"results: a plate per fighter with its wins, the winner's lit")
	check(get_viewport().gui_get_focus_owner() == r._rematch_btn, "results focuses Rematch")
	r.queue_free()
	Game.last_result = {}
	await frames(2)


func _test_results_screen_coop() -> void:
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.COOP)
	var p := PlayerSlotConfig.new()
	p.slot = 0
	p.team = 0
	cfg.players.append(p)
	cfg.coop = CoopConfig.new()
	Game.last_result = {"winner_slot": 0, "wins": PackedInt32Array([1, 0]), "config": cfg}
	var r := spawn(Game.SCENE_RESULTS) as ResultsScreen
	await frames(3)
	check(r._headline.text == "STAGE CLEAR!", "co-op results: cleared headline")
	check(r._tally.text.contains("Brawl"), "co-op results summarize the run")
	check(r._rematch_btn.text == "Retry", "co-op results offer Retry")
	r.queue_free()
	await frames(2)
	check(ResultsScreen.headline_text({"winner_slot": -1, "config": cfg}) == "WIPED OUT", "wipe headline")
	check(ResultsScreen.headline_text({"winner_slot": 5, "config": cfg}) == "WIPED OUT", "an enemy slot winning = wiped")
	check(ResultsScreen.headline_text({"winner_slot": -1, "config": cfg, "cleared": true}) == "STAGE CLEAR!",
			"explicit cleared flag wins")
	Game.last_result = {}


func _test_restart_match() -> void:
	var prev := Game.current_config
	Game.current_config = null
	Game.restart_match()  # no config: must not change scene or crash
	check(Game.current_config == null, "restart_match without a config is a no-op")
	Game.current_config = prev


# --- controls.cfg safety ---------------------------------------------------------------

func _backup_cfg() -> void:
	_cfg_existed = FileAccess.file_exists(Bindings.SAVE_PATH)
	if _cfg_existed:
		_cfg_bytes = FileAccess.get_file_as_bytes(Bindings.SAVE_PATH)


func _restore_cfg() -> void:
	if _cfg_existed:
		var f := FileAccess.open(Bindings.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(_cfg_bytes)
		f.close()
	elif FileAccess.file_exists(Bindings.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Bindings.SAVE_PATH))
	# Bring the in-memory bindings back to what the user had.
	for s in Bindings.SLOT_COUNT:
		Bindings.reset_defaults(s)
	Bindings.load_from_disk()
