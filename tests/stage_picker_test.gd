extends Node
## Stage select: ArenaCatalog's per-stage data (every stage has a name, a
## blurb and a picker thumbnail), StagePicker's grid navigation and drawing,
## and the local lobby flow (ready -> countdown -> picker -> fight / back).
## The online flow (host steers, guests watch) is in tests/lobby_test.
## Run as a scene:  godot --headless res://tests/stage_picker_test.tscn

var _fails := 0


func _ready() -> void:
	_test_catalog()
	_test_step()
	await _test_picker()
	await _test_lobby_flow()
	await _test_guest_without_players_leaves()
	await seconds(1.0)  # let the last menu sound finish (no leaked playback at exit)
	print("STAGE_PICKER %s (%d failures)" % ["OK" if _fails == 0 else "FAIL", _fails])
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


func pad_tap(device: int, button: int) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = device
		e.button_index = button
		e.pressed = pressed
		e.pressure = 1.0 if pressed else 0.0
		Input.parse_input_event(e)
		await frames(2)


func key_tap(code: int) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = pressed
		Input.parse_input_event(e)
		await frames(2)


func _click() -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	return e


# --- catalog -------------------------------------------------------------------

func _test_catalog() -> void:
	check(ArenaCatalog.choice_count() == ArenaCatalog.IDS.size() + 1
			and ArenaCatalog.is_random(ArenaCatalog.IDS.size()), "the choices are every stage, then Random")
	for id: StringName in ArenaCatalog.IDS:
		check(ArenaCatalog.NAMES.has(id) and not ArenaCatalog.blurb(id).is_empty(),
				"stage %s has a name and a blurb" % id)
		var tex := ArenaCatalog.preview(id)
		check(tex != null and tex.get_width() > tex.get_height(),
				"stage %s has a landscape thumbnail (tools/stage_thumbnails.tscn)" % id)
	check(ArenaCatalog.preview(&"no_such_stage") == null, "an unknown stage has no thumbnail (placeholder card)")
	check(ArenaCatalog.resolve(ArenaCatalog.IDS.size() + 5, 3) == ArenaCatalog.IDS[0]
			and ArenaCatalog.choice_name(ArenaCatalog.random_choice()) == ArenaCatalog.RANDOM_NAME,
			"an unknown choice plays on the first stage; Random is named")


func _test_step() -> void:
	var C := LobbyModel.Cmd
	check(StagePicker.step(0, C.LEFT, 5, 5) == 4 and StagePicker.step(4, C.RIGHT, 5, 5) == 0,
			"left / right wrap around the list")
	check(StagePicker.step(2, C.UP, 5, 5) == 2 and StagePicker.step(2, C.DOWN, 5, 5) == 2,
			"one row: up / down stay put")
	# 7 cards, 3 columns: rows [0 1 2] [3 4 5] [6].
	check(StagePicker.step(1, C.DOWN, 7, 3) == 4 and StagePicker.step(4, C.DOWN, 7, 3) == 1,
			"down moves a row, from the last full row back to the top of the column")
	check(StagePicker.step(5, C.DOWN, 7, 3) == 2 and StagePicker.step(0, C.UP, 7, 3) == 6
			and StagePicker.step(2, C.UP, 7, 3) == 5, "up / down wrap within a column of a ragged grid")


func _test_picker() -> void:
	var p := StagePicker.new()
	add_child(p)
	await frames(2)
	check(p._cards.size() == ArenaCatalog.choice_count(), "a card per stage, plus Random")
	var clicked: Array[int] = []
	p.choice_clicked.connect(func(c: int) -> void: clicked.append(c))
	(p._cards[2]["panel"] as Control).gui_input.emit(_click())
	check(clicked == [2], "a click on a card reports its choice")
	p.show_choice(1)
	check(p._name.text == ArenaCatalog.display_name(ArenaCatalog.IDS[1]).to_upper()
			and p._preview.texture == ArenaCatalog.preview(ArenaCatalog.IDS[1]) and not p._preview_fallback.visible,
			"the focused stage's name and thumbnail fill the preview")
	p.show_choice(ArenaCatalog.random_choice(), false)
	check(p._preview_fallback.visible and p._preview_fallback.text == "?" and p._hint.template.contains("host"),
			"Random shows a '?'; a guest's legend says the host picks")
	# The strip: cut-off cards are signalled on the side they lie.
	check(p._pips.count == ArenaCatalog.choice_count() and p._pips.current == p.choice,
			"a pip per card, the focused one lit")
	var last := ArenaCatalog.choice_count() - 1
	p.show_choice(0)
	await seconds(UiTheme.tuning().stage_scroll_seconds + 0.1)
	var overflows := p._content.size.x > p._scroll.size.x + 1.0
	check(not overflows or (not p.more_left() and p.more_right() and p._arrows[1].modulate.a > 0.5
			and p._arrows[0].modulate.a < 0.5 and p._fades[1].visible and not p._fades[0].visible),
			"on the first card only the right chevron and fade show (more cards that way)")
	var mid := last / 2
	p.show_choice(mid)
	await seconds(UiTheme.tuning().stage_scroll_seconds + 0.1)
	check(p._scroll.scroll_horizontal == p.scroll_target(mid), "the strip settles on the focused card's offset")
	check(not overflows or (p.more_left() and p.more_right()), "a middle card: more cards on both sides")
	p.show_choice(last)
	await seconds(UiTheme.tuning().stage_scroll_seconds + 0.1)
	var card: Control = p._cards[last]["panel"]
	var view := Rect2(p._scroll.global_position, p._scroll.size)
	check(view.encloses(card.get_global_rect()), "the strip scrolls the focused last card fully into view")
	check(not overflows or (p.more_left() and not p.more_right() and p._arrows[0].modulate.a > 0.5
			and p._arrows[1].modulate.a < 0.5), "on the last card only the left chevron shows")
	check(overflows, "with the current roster the strip overflows (so the cues are exercised)")
	clicked.clear()
	(p._arrows[1] as Control).gui_input.emit(_click())
	check(clicked == [0], "the right chevron on the last card focuses the first (wraps like the cursor)")
	p.show_choice(ArenaCatalog.random_choice(), false)
	var first := p.previewed_stage()
	await seconds(UiTheme.tuning().stage_random_cycle_seconds * 2.5)
	check(p.previewed_stage() != first or ArenaCatalog.IDS.size() == 1, "Random's preview flips through the stages")
	p.queue_free()
	await frames(2)


# --- lobby ---------------------------------------------------------------------

func _test_lobby_flow() -> void:
	Lobby.pending_mode = MatchConfig.Mode.LOCAL_VERSUS
	var j := (load(Game.SCENE_LOBBY) as PackedScene).instantiate() as Lobby
	j.auto_start = false
	var requested: Array[MatchConfig] = []
	j.match_requested.connect(func(c: MatchConfig) -> void: requested.append(c))
	add_child(j)
	await frames(3)
	j.model.stage_index = 0
	await pad_tap(0, JOY_BUTTON_START)
	await pad_tap(1, JOY_BUTTON_START)
	await pad_tap(0, JOY_BUTTON_A)
	await pad_tap(1, JOY_BUTTON_A)
	check(j.all_ready() and not j.picking_stage(), "both ready: the countdown, no picker yet")
	await seconds(UiTheme.tuning().join_start_delay + 0.3)
	check(j.picking_stage() and j._stage_picker.visible and not j._root.visible and requested.is_empty(),
			"the countdown opens the stage picker over the lobby (no match yet)")

	check(j.join(Bindings.Kind.PAD, 2) == -1 and j.slots[2].state == Lobby.SlotState.EMPTY and j.picking_stage(),
			"no joining while it is up")
	await pad_tap(1, JOY_BUTTON_Y)
	check(not j.options_open(), "no options screen over it")
	await pad_tap(1, JOY_BUTTON_DPAD_RIGHT)
	check(j.model.stage_index == 1 and j._stage_picker.choice == 1, "any player's right moves the cursor")
	await key_tap(KEY_LEFT)
	check(j.model.stage_index == 0, "the keyboard steers it too")
	await pad_tap(0, JOY_BUTTON_DPAD_LEFT)
	check(j.model.stage_index == ArenaCatalog.random_choice(), "left from the first stage wraps to Random")

	await pad_tap(1, JOY_BUTTON_B)
	check(not j.picking_stage() and not j._stage_picker.visible and j._root.visible
			and j.slots[0].state == Lobby.SlotState.JOINED and j.slots[1].state == Lobby.SlotState.JOINED,
			"B: back to character select, everyone un-ready")
	await seconds(UiTheme.tuning().join_start_delay + 0.3)
	check(not j.picking_stage() and requested.is_empty(), "it stays closed until everyone readies again")

	await pad_tap(0, JOY_BUTTON_A)
	await pad_tap(1, JOY_BUTTON_A)
	await seconds(UiTheme.tuning().join_start_delay + 0.3)
	check(j.picking_stage() and j.model.stage_index == ArenaCatalog.random_choice(), "ready again: the picker, cursor kept")
	var wall := ArenaCatalog.IDS.find(ArenaCatalog.GREAT_WALL)
	(j._stage_picker._cards[wall]["panel"] as Control).gui_input.emit(_click())
	await frames(2)
	check(j.model.stage_index == wall and requested.is_empty(), "a click focuses a card")
	(j._stage_picker._cards[wall]["panel"] as Control).gui_input.emit(_click())
	await frames(2)
	check(requested.size() == 1 and requested[0].arena_id == ArenaCatalog.GREAT_WALL,
			"a click on the focused card fights there")
	check(j._stage_picker.visible and j._stage_picker._status.template == "FIGHT!",
			"the picker stays up, saying FIGHT!, until the match scene takes over")
	j.model.set_stage(0)
	j.model.remember()  # static memory: leave the default stage for other tests
	j.queue_free()
	await frames(2)


## An online guest with no ready player of its own (watching the room) can
## still leave while the host's stage picker is up: B / ESC leaves the room.
func _test_guest_without_players_leaves() -> void:
	var net := LoopbackNetwork.new(5)
	Net.auto_pump = false
	var ht := net.create_host()
	var hs := Session.create_host(ht, "Host", {"content_hash": ContentHash.compute()})
	hs.clock = net.now_ms
	var host := OnlineRoom.new(hs)
	var gt := net.create_client()
	Net.start_guest(gt)
	Net.session.clock = net.now_ms
	net.connect_client(gt, ht)
	var j := (load(Game.SCENE_LOBBY) as PackedScene).instantiate() as Lobby
	j.auto_start = false
	j.auto_exit = false
	add_child(j)
	var pump := func(n: int) -> void:
		for i in n:
			net.advance_frame()
			hs.update()
			host.tick()
			Net.update()
	for i in 200:
		pump.call(1)
		if Net.session.state == Session.State.CONNECTED:
			break
	pump.call(5)
	check(j.is_online() and not j.can_manage() and j.local_slots().is_empty(), "a guest watching the room, no slot")
	host.join_local(Bindings.Kind.PAD, 0)
	host.join_local(Bindings.Kind.PAD, 1)
	for slot in host.my_slots():
		host.request({"op": OnlineRoom.OP_CMD, "slot": slot, "cmd": LobbyModel.Cmd.CONFIRM})
	pump.call(Tuning.net.lobby_countdown_frames + 10)
	await frames(2)
	check(j.picking_stage() and j._stage_picker.visible, "the host's stage picker shows on the guest")
	await key_tap(KEY_ESCAPE)
	check(not Net.is_online(), "ESC leaves the room (nothing of its own to un-ready)")
	j.queue_free()
	host.detach()
	hs.close()
	Net.leave()
	Net.auto_pump = true
	await frames(2)
