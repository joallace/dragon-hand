extends Node
## Headless test of the menus by touch only: the touch screen as the last
## device used (Prompts; legends that name a button step aside, PromptLabel
## touch_template), TouchUi's Back button (sends ui_cancel: How to Play,
## the lobby, the pause menu; upright too), taps on value rows and their
## "<" / ">" arrow buttons, the lobby (tap a free card to join, rows stepped
## by tap or arrow, Ready / Add CPU / Leave on the touch player's card, Back through
## the stage picker, un-ready, leave, the menu), the Controls page toggle,
## and a match with a touch player (TouchControls built, Pause chip ->
## pause menu -> Back resumes). Leaves the prompt device on the keyboard.

## Frames to wait before quitting: sounds and tweens still running at exit
## show up as leaks.
const SETTLE_FRAMES := 60
## Loopback frames to get into the room / for a request's round trip.
const ONLINE_CONNECT_FRAMES := 300
const ONLINE_PUMP_FRAMES := 20

var _fails := 0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_test_prompt_labels()
	await _test_touch_ui()
	await _test_tap_rows()
	await _test_lobby()
	await _test_online_rows()
	await _test_controls_toggle()
	await _test_match()
	Prompts.note_event(_key())
	await frames(SETTLE_FRAMES)  # let the menu sounds and punches finish
	print("TOUCH MENUS %s (%d failures)" % ["OK" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(0 if _fails == 0 else 1)


## Real pads plugged into the machine reach headless runs too: keep them
## off the screens under test.
func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()


func check(cond: bool, what: String) -> void:
	print("%s: %s" % ["PASS" if cond else "FAIL", what])
	if not cond:
		_fails += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _touch() -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.pressed = true
	return e


func _key() -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = KEY_SHIFT
	e.physical_keycode = KEY_SHIFT
	e.pressed = true
	return e


## The click the engine makes from a tap, at `pos` (local to its control).
func _tap(pos: Vector2) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.device = InputEvent.DEVICE_ID_EMULATION
	e.position = pos
	return e


## ...and its lift.
func _lift(pos: Vector2) -> InputEventMouseButton:
	var e := _tap(pos)
	e.pressed = false
	return e


## A whole tap (down and up at `pos`) through `handler`, a control's gui input.
func _tap_through(handler: Callable, pos: Vector2) -> void:
	handler.call(_tap(pos))
	handler.call(_lift(pos))


func _test_prompt_labels() -> void:
	Prompts.note_event(_key())
	check(not Prompts.touch_active(), "a key: not touch")
	Prompts.note_event(_tap(Vector2.ZERO))
	check(Prompts.touch_active(), "the engine's click from a tap switches to touch (it comes before the tap)")
	Prompts.note_event(_key())
	Prompts.note_event(_touch())
	check(Prompts.touch_active() and Prompts.kind() == Bindings.Kind.TOUCH, "a finger on the screen: touch is the last device")
	var plain := MenuHelpers.prompt("CHOOSE!")
	var glyphs := MenuHelpers.prompt("{accept} select     {back} back")
	var both := MenuHelpers.prompt("PRESS {pad:start}")
	both.touch_template = "TAP TO JOIN"
	for l in [plain, glyphs, both]:
		add_child(l)
	check(plain.text == "CHOOSE!", "touch: a legend without buttons still shows")
	check(glyphs.text == "", "touch: a legend that names buttons steps aside")
	check(both.text == "TAP TO JOIN", "touch: a legend's touch_template shows instead")
	Prompts.note_event(_key())
	check(glyphs.text != "" and both.text.contains("PRESS"), "a key again: the legends come back")
	Prompts.note_event(_touch())
	for l in [plain, glyphs, both]:
		l.queue_free()


func _test_touch_ui() -> void:
	Prompts.note_event(_touch())
	await frames(2)
	check(TouchUi.back_button.visible, "touch: the Back button shows on a screen without a say")
	# How to Play closes on Back, like a pad's B; it shows the touch controls.
	var how := HowToPlayPanel.new()
	var closed := [false]
	how.closed.connect(func() -> void: closed[0] = true)
	add_child(how)
	await frames(2)
	var found := false
	for c in how.find_children("*", "PromptLabel", true, false):
		if (c as PromptLabel).text.contains("Swipe in the open space"):
			found = true
	check(found, "How to Play on touch: the dodge row says swipe")
	TouchUi.back_button.pressed.emit()
	await frames(3)
	check(closed[0], "Back closes How to Play (ui_cancel)")
	# The main menu has nothing to go back to (How to Play has its own Back).
	var menu := (load(Game.SCENE_MAIN_MENU) as PackedScene).instantiate()
	check(not TouchUi._ask(menu, &"touch_back_visible", true), "the main menu wants no Back button")
	menu.free()
	# Upright: the menus lay out for it (no "turn your phone" card), Back stays.
	var root: Control = TouchUi._root
	var was := root.size
	root.size = Vector2(was.y, was.x * 2.0)
	TouchUi._process(0.0)
	check(TouchUi.back_button.visible and TouchUi.find_children("*", "ColorRect", true, false).is_empty(),
			"upright menus: Back shows, nothing covers them")
	root.size = was
	TouchUi._process(0.0)
	Prompts.note_event(_key())
	await frames(1)
	check(not TouchUi.back_button.visible, "a key: the Back button goes")


func _test_tap_rows() -> void:
	var sel := MenuHelpers.selector("Mode", PackedStringArray(["A", "B", "C"]), 1)
	sel.size = Vector2(300, 40)
	add_child(sel)
	sel._gui_input(_tap(Vector2(20, 20)))
	check(sel.index == 1, "a finger landing on a selector doesn't step it yet (it may be a scroll)")
	sel._gui_input(_lift(Vector2(22, 21)))
	check(sel.index == 0, "a tap on a selector's left third steps back as it lifts")
	_tap_through(sel._gui_input, Vector2(250, 20))
	check(sel.index == 1, "a tap elsewhere steps forward")
	sel._gui_input(_tap(Vector2(250, 20)))
	sel._gui_input(_lift(Vector2(250, 20 + 60)))
	check(sel.index == 1, "a finger that slides off (a scroll) doesn't step")
	sel._gui_input(_tap(Vector2(150, 20)))
	sel._gui_input(_lift(Vector2(150 + Tuning.touch.tap_travel * 20.0, 20)))
	check(sel.index == 1, "nor one that travels along the row")
	var real := _tap(Vector2(20, 20))
	real.device = 0
	sel._gui_input(real)
	check(sel.index == 1, "a real mouse click isn't a tap (the button's own press cycles)")
	# The "<" / ">" are buttons at the row's ends, inside it.
	await frames(1)
	check(sel.arrows.size() == 2 and not sel.text.contains("<") and not sel.text.contains(">"),
			"a selector has arrow buttons, no chevrons in its text")
	var row := Rect2(Vector2.ZERO, sel.size)
	check(sel.arrows.all(func(a: StepArrow) -> bool: return row.encloses(Rect2(a.position, a.size)))
			and sel.arrows[0].position.x < sel.size.x * 0.25 and sel.arrows[1].position.x > sel.size.x * 0.75,
			"...at its left and right ends")
	sel.arrows[0].pressed.emit()
	check(sel.index == 0, "the < button steps back")
	sel.arrows[1].pressed.emit()
	sel.arrows[1].pressed.emit()
	check(sel.index == 2, "the > button steps forward")
	sel.disabled = true
	await frames(1)
	check(sel.arrows.all(func(a: StepArrow) -> bool: return a.disabled), "a disabled row's arrows are disabled")
	sel.queue_free()
	var st := NumberStepper.new().setup("Delay", 0, 10, 5)
	st.size = Vector2(300, 40)
	add_child(st)
	_tap_through(st._gui_input, Vector2(20, 20))
	check(st.value == 4 and not st.is_typing(), "a tap on a stepper steps it, no typing (no keyboard)")
	_tap_through(st._gui_input, Vector2(280, 20))
	check(st.value == 5, "...forward on the right")
	st.arrows[0].pressed.emit()
	check(st.value == 4, "a stepper's < button steps it back")
	st.begin_typing()
	st.arrows[1].pressed.emit()
	check(st.value == 5 and not st.is_typing(), "...> forward, leaving the typing")
	st.queue_free()
	await frames(1)


func _lobby() -> Lobby:
	Lobby.pending_mode = MatchConfig.Mode.LOCAL_VERSUS
	Lobby.pending_players = false
	var lobby := (load(Game.SCENE_LOBBY) as PackedScene).instantiate() as Lobby
	lobby.auto_start = false
	lobby.auto_exit = false
	add_child(lobby)
	return lobby


func _test_lobby() -> void:
	Prompts.note_event(_touch())
	var lobby := _lobby()
	await frames(2)
	var Row := LobbyModel.Row
	var S := LobbyModel.SlotState
	check(lobby.touch_slot() < 0, "nobody on the touch screen yet")
	var state: PromptLabel = lobby._ui[1]["state"]
	check(state.text == "TAP TO JOIN", "an empty card says TAP TO JOIN")
	check(lobby._status_label.text.containsn("tap a free card") and lobby._hint_label.text == "",
			"the status line says to tap a free card, the hint doesn't repeat it")
	lobby._on_card_gui_input(_tap(Vector2(10, 10)), 1)
	var me := lobby.touch_slot()
	check(me == 0 and lobby.slots[0].device_kind == Bindings.Kind.TOUCH and lobby.slots[0].state == S.JOINED,
			"a tap on a free card joins the touch screen (next free slot)")
	lobby._on_card_gui_input(_tap(Vector2(10, 10)), 2)
	check(lobby.local_slots() == ([0] as Array[int]) and lobby.slots[2].type == LobbyModel.SlotType.CPU,
			"the touch screen joins once: a second tap on an empty card seats a CPU")
	lobby._on_card_gui_input(_tap(Vector2(10, 10)), 2)
	check(lobby.slots[2].type == LobbyModel.SlotType.HUMAN, "...and another takes it out")
	await frames(1)
	var bar: Control = lobby._ui[0]["touch_bar"]
	check(bar.visible and (lobby._ui[0]["touch_ok"] as Button).text == "Ready", "the touch player's card has Ready")
	check(not (lobby._ui[1]["touch_bar"] as Control).visible, "...and only theirs")
	var ch: Label = lobby._ui[0]["character"]
	var arrows := Lobby.row_arrows(lobby._ui[0], "character")
	check(ch.mouse_filter == Control.MOUSE_FILTER_STOP and arrows.all(func(a: StepArrow) -> bool:
			return a.modulate.a == 1.0 and a.mouse_filter == Control.MOUSE_FILTER_STOP),
			"their fighter row shows its arrow buttons and takes taps")
	var other := Lobby.row_arrows(lobby._ui[1], "character")
	check(other.all(func(a: StepArrow) -> bool: return a.mouse_filter == Control.MOUSE_FILTER_IGNORE),
			"...another player's rows don't take taps")
	var picked: int = lobby.slots[0].char_index
	arrows[1].pressed.emit()
	check(lobby.slots[0].char_index == posmod(picked + 1, MenuHelpers.character_ids().size()),
			"the > button picks the next fighter")
	arrows[0].pressed.emit()
	check(lobby.slots[0].char_index == picked, "...and < the one before")
	var before: int = lobby.slots[0].char_index
	ch.size = Vector2(300, 30)
	lobby._on_row_input(_tap(Vector2(280, 10)), 0, "character", ch)
	check(lobby.slots[0].char_index == before, "a finger landing on the fighter row doesn't step it yet")
	lobby._on_row_input(_lift(Vector2(280, 10)), 0, "character", ch)
	check(lobby.slots[0].char_index == posmod(before + 1, MenuHelpers.character_ids().size()), "a tap on the right of the fighter row: next fighter")
	_tap_through(lobby._on_row_input.bind(0, "character", ch), Vector2(10, 10))
	check(lobby.slots[0].char_index == before, "on its left third: the previous one")
	var colors := lobby.model.resolved_colors()[0]
	var sw: Label = lobby._ui[0]["swatch"]
	sw.size = Vector2(300, 30)
	_tap_through(lobby._on_row_input.bind(0, "swatch", sw), Vector2(280, 10))
	check(lobby.model.resolved_colors()[0] != colors and lobby.slots[0].cursor == Row.COLOR,
			"a tap on the colour row moves the cursor there and changes it")
	# Ready, alone: Add CPU seats an opponent (no seat cursor for touch).
	(lobby._ui[0]["touch_ok"] as Button).pressed.emit()
	check(lobby.slots[0].state == S.READY, "Ready readies the touch player")
	await frames(1)
	var ok: Button = lobby._ui[0]["touch_ok"]
	check(ok.visible and ok.text == "Add CPU" and (lobby._ui[0]["touch_back"] as Button).text == "Cancel",
			"alone and ready: Add CPU and Cancel")
	ok.pressed.emit()
	var cpu := lobby.model.cpu_slot()
	check(cpu >= 0 and lobby.slots[0].state == S.JOINED and not lobby._focus.has(0),
			"Add CPU seats one (the player sets it up by tapping its card)")
	await frames(1)
	var level: Label = lobby._ui[cpu]["level"]
	check(level.mouse_filter == Control.MOUSE_FILTER_STOP, "the CPU's level row takes taps")
	var lvl: int = lobby.slots[cpu].cpu_level
	level.size = Vector2(300, 30)
	_tap_through(lobby._on_row_input.bind(cpu, "level", level), Vector2(280, 10))
	check(lobby.slots[cpu].cpu_level != lvl, "a tap steps the CPU's level")
	# Ready again: everyone ready, the stage picker; Back leaves it.
	(lobby._ui[0]["touch_ok"] as Button).pressed.emit()
	check(lobby.all_ready(), "Ready again: everyone ready")
	lobby._open_stage_pick()
	check(lobby.picking_stage(), "the stage picker opens")
	TouchUi.send_back()
	await frames(3)
	check(not lobby.picking_stage() and lobby.slots[0].state == S.JOINED,
			"Back (ui_cancel through the engine) leaves the stage picker, un-readied like a pad's Back")
	# The match plays the touch player through TouchInput.
	var cfg := lobby.build_config()
	var touch_cfg: PlayerSlotConfig = null
	for p in cfg.players:
		if p.device_kind == Bindings.Kind.TOUCH and p.input_kind == PlayerSlotConfig.InputKind.LOCAL:
			touch_cfg = p
	check(touch_cfg != null and touch_cfg.create_input_source() is TouchInput,
			"the match config plays the touch player through TouchInput")
	# The options overlay closes on Back too.
	lobby.open_options()
	check(lobby.options_open(), "Options open")
	lobby.touch_back()
	check(not lobby.options_open(), "Back closes the options")
	# Back walks out: un-ready, leave, then the menu.
	(lobby._ui[0]["touch_ok"] as Button).pressed.emit()
	check(lobby.slots[0].state == S.READY, "Ready")
	lobby.touch_back()
	check(lobby.slots[0].state == S.JOINED, "Back un-readies")
	lobby.touch_back()
	check(lobby.touch_slot() < 0 and lobby.slots[0].state == S.EMPTY and not lobby._started,
			"Back again leaves the seat (the lobby stays)")
	lobby._on_card_gui_input(_tap(Vector2(10, 10)), 0)
	check(lobby.touch_slot() == 0, "a tap joins again")
	(lobby._ui[0]["touch_back"] as Button).pressed.emit()
	check(lobby.touch_slot() < 0, "Leave on the card leaves too")
	lobby.touch_back()
	check(lobby._started, "with nobody joined, Back goes to the main menu")
	lobby.queue_free()
	await frames(1)


## Online guest: two quick row taps before the host answers. The cursor
## moves go to the host, so the second tap must count from where the first
## left it (it used to count from the stale row and step the wrong one).
func _test_online_rows() -> void:
	var net := LoopbackNetwork.new(5)
	Net.auto_pump = false
	var hs := Session.create_host(net.create_host(), "Host", {"content_hash": ContentHash.compute()})
	var host_room := OnlineRoom.new(hs)
	var gt := net.create_client()
	Net.start_guest(gt)
	net.connect_client(gt, hs.transport as LoopbackTransport)
	var pump := func(frames: int) -> void:
		for f in frames:
			net.advance_frame()
			hs.update()
			host_room.tick()
			Net.update()
	for f in ONLINE_CONNECT_FRAMES:
		pump.call(1)
		if Net.room != null and Net.room.welcomed:
			break
	check(Net.room != null and Net.room.welcomed, "online: the guest is in the room")
	if Net.room == null or not Net.room.welcomed:
		Net.leave()
		Net.auto_pump = true
		return
	var lobby := (load(Game.SCENE_LOBBY) as PackedScene).instantiate() as Lobby
	lobby.auto_start = false
	lobby.auto_exit = false
	add_child(lobby)
	await frames(1)
	var free := -1
	for i in lobby.slots.size():
		if lobby.slots[i].state == LobbyModel.SlotState.EMPTY and lobby.slots[i].type == LobbyModel.SlotType.HUMAN:
			free = i
			break
	lobby._on_card_gui_input(_tap(Vector2(10, 10)), free)
	pump.call(ONLINE_PUMP_FRAMES)
	var me := lobby.touch_slot()
	check(me >= 0, "online: a tap joins the guest's touch screen")
	if me >= 0:
		var hm := host_room.model
		var rows := lobby.model.rows_for(me)
		check(rows.has(LobbyModel.Row.COLOR) and rows.has(LobbyModel.Row.TEAM), "online: colour and team rows")
		var ch0 := hm.slots[me].char_index
		var col0 := hm.resolved_colors()[me]
		var team0 := hm.slots[me].team
		lobby.touch_step_row(me, LobbyModel.Row.COLOR, 1)
		lobby.touch_step_row(me, LobbyModel.Row.TEAM, 1)  # before the host's answer
		pump.call(ONLINE_PUMP_FRAMES)
		check(hm.resolved_colors()[me] != col0 and hm.slots[me].team != team0 and hm.slots[me].char_index == ch0,
				"online: two quick taps step colour then team, not the fighter")
		check(lobby.slots[me].cursor == LobbyModel.Row.TEAM, "online: the guest's cursor agrees with the host's")
	remove_child(lobby)
	lobby.free()
	Net.leave()
	hs.close()
	host_room.detach()
	Net.auto_pump = true
	await frames(1)


func _test_controls_toggle() -> void:
	var before := Bindings.touch_portrait
	var cs := (load(ControlsScreen.SCENE_PATH) as PackedScene).instantiate() as ControlsScreen
	cs.embedded = true
	add_child(cs)
	await frames(1)
	var sel: OptionSelector = cs._touch_sel
	check(sel != null and sel.visible == ControlsScreen.show_touch_row(), "Controls: the upright touch screen row (on touch)")
	Bindings.set_touch_portrait(Bindings.TouchPortrait.DECK)
	sel.cycle(1)
	check(Bindings.touch_portrait == Bindings.TouchPortrait.OVERLAY, "the toggle switches Deck -> Overlay")
	sel.cycle(1)
	check(Bindings.touch_portrait == Bindings.TouchPortrait.DECK, "...and back")
	Bindings.set_touch_portrait(before)
	cs.queue_free()
	await frames(1)


func _test_match() -> void:
	Prompts.note_event(_touch())
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.LOCAL_VERSUS)
	var p0 := PlayerSlotConfig.new()
	p0.slot = 0
	p0.device_kind = Bindings.Kind.TOUCH
	var p1 := PlayerSlotConfig.new()
	p1.slot = 1
	p1.input_kind = PlayerSlotConfig.InputKind.CPU
	cfg.players.append(p0)
	cfg.players.append(p1)
	Game.current_config = cfg
	var m := (load(Game.SCENE_MATCH) as PackedScene).instantiate() as MatchScene
	add_child(m)
	m.director.auto_step = false
	await frames(2)
	check(m.touch != null and m.touch.slot == 0, "a match with a touch player builds its controls")
	check(m.director.sources[0] is TouchInput, "the touch player plays through TouchInput")
	# (Here the test is the current scene, so ask the match itself.)
	check(not m.touch_back_visible() and not TouchUi._ask(m, &"touch_back_visible", true),
			"in the fight: no Back button (the Pause chip)")
	var pad := TouchPad.shared()
	for i in 600:
		if m.director.phase == MatchDirector.Phase.FIGHT:
			break
		m.director.step()
	check(m.director.phase == MatchDirector.Phase.FIGHT, "the fight starts")
	# Light reaches the fighter as a press.
	pad.set_held(InputFrame.Btn.LIGHT)
	pad.set_held(0)
	var frames_seen: Array = []
	m.director.inputs_polled.connect(func(_t: int, _s: PackedInt32Array, f: Array[InputFrame]) -> void:
		frames_seen.append(f[0]), CONNECT_ONE_SHOT)
	m.director.step()
	check(not frames_seen.is_empty() and (frames_seen[0] as InputFrame).just_pressed(InputFrame.Btn.LIGHT),
			"a tap on Light is a press in the fighter's frame")
	# The Pause chip opens the pause menu; Back resumes.
	var chip: Dictionary = m.touch.control("PAUSE")
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = chip["center"]
	e.pressed = true
	m.touch._input(e)
	e = e.duplicate()
	e.pressed = false
	m.touch._input(e)
	m.director.step()
	await frames(2)
	check(m.pause_menu.is_open and m.touch_back_visible(), "the Pause chip opens the pause menu; Back is wanted there")
	TouchUi.send_back()
	await frames(3)
	check(not m.pause_menu.is_open and not get_tree().paused, "Back resumes")
	get_tree().paused = false
	m.queue_free()
	Game.current_config = null
	await frames(2)
	check(pad.held == 0, "the match gone: nothing held on the touch screen")
