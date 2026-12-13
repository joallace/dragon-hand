extends Node
## Controller setup (web) end to end without a browser: Bindings.pad_layouts
## saved and loaded (a temp file: the player's controls.cfg is never
## written), the setup overlay (PadSetupScreen through the PadSetup
## autoload) driven by a fake browser side through a whole capture of the
## reported 8BitDo pad, its test view read through the engine's Input, the
## hold to save; cancel, modality (nothing behind it sees keys or pads),
## pick, unplugging, skip / duplicate, removing a setup, when the autoload
## asks, and the Settings > Controls entry.
## Run as a scene:  godot --headless res://tests/pad_setup_test.tscn

const DEVICE := 7
const OTHER := 3
const KEY := "8BitDo Ultimate 2 Wireless (Vendor: 2dc8 Product: 6012)||15|10"
const HAT_CENTER := 1.2857
const TICK := 1.0 / 60.0
## The reported pad's controls in setup order, as Chrome on Windows reads
## them (PadCalibration's test has the same pad).
const PRESSES := [
	{"b0": 1.0}, {"b1": 1.0}, {"b3": 1.0}, {"b4": 1.0},
	{"a9": -1.0}, {"a9": 0.1429}, {"a9": 0.7143}, {"a9": -0.4286},
	{"b6": 1.0}, {"b7": 1.0}, {"b8": 1.0, "a3": 1.0}, {"b9": 1.0, "a4": 1.0},
	{"b11": 1.0}, {"b10": 1.0}, {"a0": 1.0}, {"a1": -1.0}, {"a2": 1.0}, {"a5": -1.0},
	{"b13": 1.0}, {"b14": 1.0},
]


## The browser side, scripted.
class FakeBackend:
	extends PadSetupScreen.Backend

	var pad_list := {}
	var raws := {}
	var muted := {}
	var previews: Array = []
	var saves: Array = []
	var saved := {}

	func pads() -> Dictionary:
		return pad_list.duplicate(true)

	func raw(device: int) -> Dictionary:
		return raws.get(device, {}).duplicate(true)

	func mute(device: int, on: bool) -> void:
		muted[device] = on

	func preview(layouts: Dictionary) -> void:
		previews.append(layouts.duplicate())

	func saved_layouts() -> Dictionary:
		return saved

	func save(key: String, layout: String) -> void:
		saves.append([key, layout])
		if layout.is_empty():
			saved.erase(key)
		else:
			saved[key] = layout


## A screen behind the overlay that reads input in _input, as the lobby does.
class Behind:
	extends Node

	var seen := 0

	func _input(e: InputEvent) -> void:
		if e is InputEventKey or e is InputEventJoypadButton:
			seen += 1


var _failures := 0


func _ready() -> void:
	_check_bindings()
	await _frames(1)  # the root is still adding this scene: overlays go on it next frame
	await _check_capture_and_save()
	await _check_cancel_and_modal()
	await _check_pick_and_unplug()
	await _check_skip_duplicate_remove()
	await _check_auto_open()
	await _check_controls_entry()
	print("PAD SETUP TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check_bindings() -> void:
	var tmp := "user://pad_setup_test_%d.cfg" % OS.get_process_id()
	var before := Bindings.pad_layouts.duplicate()
	Bindings.pad_layouts = {}
	var signals := [0]
	var count := func() -> void: signals[0] += 1
	Bindings.pad_layouts_changed.connect(count)
	Bindings.set_pad_layout(KEY, "a:b0")
	Bindings.set_pad_layout(KEY, "a:b0")
	_check(Bindings.pad_layouts == {KEY: "a:b0"} and signals[0] == 1, "set_pad_layout: kept, signalled once per change")
	Bindings.save_to_disk(tmp)
	var cfg := ConfigFile.new()
	_check(cfg.load(tmp) == OK and cfg.get_value("pads", "layouts", {}) == {KEY: "a:b0"}, "saved under [pads]")
	Bindings.set_pad_layout(KEY, "")
	_check(Bindings.pad_layouts.is_empty() and signals[0] == 2, "an empty layout removes the setup")
	Bindings.load_from_disk(tmp)
	_check(Bindings.pad_layouts == {KEY: "a:b0"} and signals[0] == 3, "loaded back")
	cfg.set_value("pads", "layouts", {KEY: "a:b1", "": "a:b0", "junk": 3, 4: "a:b2", "empty": ""})
	cfg.set_value("meta", "version", 1)
	cfg.save(tmp)
	Bindings.load_from_disk(tmp)
	_check(Bindings.pad_layouts == {KEY: "a:b1"}, "loaded from a save too old for its bindings; junk entries dropped (%s)"
			% str(Bindings.pad_layouts))
	Bindings.set_pad_layout(KEY, "")
	Bindings.save_to_disk(tmp)
	cfg = ConfigFile.new()
	cfg.load(tmp)
	_check(not cfg.has_section("pads"), "no setups: no [pads] section (the file stays as it was)")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	Bindings.pad_layouts_changed.disconnect(count)
	Bindings.pad_layouts = before


func _check_capture_and_save() -> void:
	var fake := _fake({DEVICE: _u2_info()})
	var s := _open(DEVICE, true, fake)
	_check(s.view == PadSetupScreen.View.CAPTURE and fake.muted.get(DEVICE) == true and PadSetup.is_open(),
			"one pad given: straight to the capture, the pad muted")
	_check(PadSetup.open(-1) == s, "one setup open at a time")
	for press: Dictionary in PRESSES:
		_act(s, fake, DEVICE, press)
	_check(s.view == PadSetupScreen.View.TEST and fake.muted.get(DEVICE) == false, "every control captured: test view, unmuted")
	var pending: Dictionary = fake.previews.back() if not fake.previews.is_empty() else {}
	_check(_targets(str(pending.get(KEY, ""))) == _without(_targets(WebPadsJs.ULTIMATE_2_HID), "guide") and fake.saves.is_empty(),
			"the test view tries the captured layout live, unsaved (%s)" % str(pending.get(KEY, "")))
	# The engine reads the pad through it: its rows light up.
	var u := UiTheme.tuning()
	_pad_button(DEVICE, JOY_BUTTON_X, true)
	_pad_axis(DEVICE, JOY_AXIS_LEFT_X, -1.0)
	s.tick(TICK)
	var x: Label = s._test_labels["x"]
	var lx: Label = s._test_labels["leftx"]
	_check(x.get_theme_color("font_color") == u.color_ready and lx.text.ends_with(": left")
			and (s._test_labels["y"] as Label).get_theme_color("font_color") == u.color_text_dim,
			"test view: what the game reads lights up, sticks with their direction (%s)" % lx.text)
	_pad_button(DEVICE, JOY_BUTTON_X, false)
	_pad_axis(DEVICE, JOY_AXIS_LEFT_X, 0.0)
	s.tick(TICK)
	_check(x.get_theme_color("font_color") == u.color_text_dim and not lx.text.contains(":"), "released: dim again")
	var closed := [null]
	s.closed.connect(func(saved: bool) -> void: closed[0] = saved)
	_pad_button(DEVICE, JOY_BUTTON_START, true)
	s.tick(u.pad_setup_hold_seconds * 0.5)
	_check(closed[0] == null and fake.saves.is_empty(), "half a Start hold: not saved (a tap only tests it)")
	s.tick(u.pad_setup_hold_seconds * 0.5 + TICK)
	_check(closed[0] == true and fake.saves.size() == 1 and fake.saves[0] == [KEY, pending.get(KEY, "")],
			"Start held: the layout saved for this pad model (%s)" % str(fake.saves))
	_pad_button(DEVICE, JOY_BUTTON_START, false)
	await _frames(2)
	_check(not PadSetup.is_open() and not is_instance_valid(s), "closed and freed")


func _check_cancel_and_modal() -> void:
	var behind := Behind.new()
	get_tree().root.add_child(behind)
	var fake := _fake({DEVICE: _u2_info(), OTHER: _u2_info(OTHER)})
	var s := _open(DEVICE, true, fake)
	await _frames(1)
	_key(KEY_ENTER)
	_check(s.calibration.step == 1 and behind.seen == 0, "Enter presses the focused button (Skip); nothing behind sees it")
	_pad_press(OTHER, JOY_BUTTON_A)
	_check(s.calibration.step == 2 and behind.seen == 0, "another pad drives the overlay's buttons too")
	_pad_press(DEVICE, JOY_BUTTON_A)
	_check(s.calibration.step == 2 and behind.seen == 0, "the pad being set up doesn't (only its steps count)")
	var closed := [null]
	s.closed.connect(func(saved: bool) -> void: closed[0] = saved)
	_key(KEY_ESCAPE)
	_check(closed[0] == false and fake.muted.get(DEVICE) == false and fake.previews.back() == fake.saved and fake.saves.is_empty(),
			"Esc cancels: unmuted, saved setups back live, nothing saved")
	_check(not PadSetup.wants_setup({"source": WebGamepads.Source.GUESS, "key": KEY}),
			"cancelled when it asked by itself: not asked again for that pad this session")
	_check(PadSetup.wants_setup({"source": WebGamepads.Source.GUESS, "key": "Other pad||12|4"})
			and not PadSetup.wants_setup({"source": WebGamepads.Source.BROWSER, "key": "Std||17|4"})
			and not PadSetup.wants_setup({"source": WebGamepads.Source.USER, "key": "Mine||12|4"}),
			"asks only for pads nothing recognized")
	await _frames(2)
	_key(KEY_ENTER)
	_check(behind.seen > 0 and PadSetup.can_open_now(), "closed: input reaches the screen again")
	behind.queue_free()


func _check_pick_and_unplug() -> void:
	var fake := _fake({OTHER: _u2_info(OTHER), DEVICE: _u2_info()})
	var s := _open(-1, false, fake)
	_check(s.view == PadSetupScreen.View.PICK and s._pick_box.get_child_count() == 2, "several pads: pick one")
	s.tick(TICK)
	fake.raws[OTHER]["buttons"][12] = 1.0  # Home: no step asks for it, but it picks
	s.tick(TICK)
	_check(s.view == PadSetupScreen.View.CAPTURE and s.device == OTHER and fake.muted.get(OTHER) == true,
			"any button of a pad picks it (%d)" % s.device)
	fake.raws[OTHER]["buttons"][12] = 0.0
	var closed := [null]
	s.closed.connect(func(saved: bool) -> void: closed[0] = saved)
	Input.joy_connection_changed.emit(OTHER, false)
	_check(closed[0] == false and fake.muted.get(OTHER) == false, "unplugged mid-setup: cancelled, its slot unmuted")
	await _frames(2)
	# Unplugged (or a Bluetooth drop) while it asked by itself: no "no".
	var info := _u2_info()
	info["key"] = "Unplugged pad||15|10"
	_open(DEVICE, true, _fake({DEVICE: info}))
	Input.joy_connection_changed.emit(DEVICE, false)
	_check(not PadSetup.is_open() and PadSetup.wants_setup({"source": WebGamepads.Source.GUESS, "key": info["key"]}),
			"unplugged while it asked by itself: asked again next time")
	await _frames(2)
	var none := _open(-1, false, _fake({}))
	_check(none.view == PadSetupScreen.View.PICK and none._intro.text.begins_with("Connect"), "no pad: asks to connect one")
	none.cancel()
	await _frames(2)


func _check_skip_duplicate_remove() -> void:
	var fake := _fake({DEVICE: _u2_info()})
	var s := _open(DEVICE, false, fake)
	_act(s, fake, DEVICE, {"b0": 1.0})
	_act(s, fake, DEVICE, {"b1": 1.0})
	_act(s, fake, DEVICE, {"b0": 1.0})
	_check(s.calibration.target() == "x" and s._feedback.text.contains("bottom face button"),
			"a control already used: refused, says which (%s)" % s._feedback.text)
	_check(s._hint.text.contains("skip"), "after the right face button: the skip hint shows")
	_act(s, fake, DEVICE, {"b1": 1.0})
	_check(s.calibration.target() == "y" and not s.calibration.captured.has("x"), "the right face button again skips")
	s.previous_step()
	_check(s.calibration.target() == "x", "Previous: back one step")
	s.cancel()
	await _frames(2)
	# A pad with the player's own setup can drop it.
	var info := _u2_info()
	info["source"] = WebGamepads.Source.USER
	fake = _fake({DEVICE: info})
	fake.saved = {KEY: "a:b0"}
	s = _open(DEVICE, false, fake)
	_check(s._clear_btn.visible, "a pad with the player's setup: Remove my setup offered")
	PadSetup._dismissed.erase(KEY)  # turned down earlier in this test: start clean
	var asked := PadSetup.wants_setup({"source": WebGamepads.Source.GUESS, "key": KEY})
	s.remove_setup()
	_check(fake.saves == [[KEY, ""]] and fake.saved.is_empty() and s.removed, "removed: back to what the browser makes of it")
	_check(asked and not PadSetup.wants_setup({"source": WebGamepads.Source.GUESS, "key": KEY}), "and not asked again this session")
	await _frames(2)


## The autoload asks by itself when a pad nothing recognized presses a
## button, but not if that press started a match meanwhile (the lobby's
## stage picker does, the same frame).
func _check_auto_open() -> void:
	var info := _u2_info()
	info["key"] = "Race pad||15|10"
	var fake := _fake({DEVICE: info})
	PadSetup.note_press(DEVICE, info, fake)
	var curtain := CanvasLayer.new()  # what Game.start_match puts up
	Game.curtain = curtain
	await _frames(2)
	_check(not PadSetup.is_open(), "a press that started a match: no setup over it")
	Game.curtain = null
	curtain.free()
	await _frames(1)
	PadSetup.note_press(DEVICE, info, fake)
	await _frames(1)
	var s := PadSetup.screen()
	_check(s != null and s.auto and s.device == DEVICE, "a pad nothing recognized presses a button: the setup asks by itself")
	if s != null:
		s.set_physics_process(false)
		s.cancel()
	await _frames(2)


func _check_controls_entry() -> void:
	var cs: ControlsScreen = (load(ControlsScreen.SCENE_PATH) as PackedScene).instantiate()
	add_child(cs)
	await _frames(1)
	_check(not cs._pad_setup_btn.visible, "no browser wrapper: no Controller setup entry")
	cs.queue_free()
	await _frames(1)
	# As in a browser (the wrapper's queries answer empty here).
	WebGamepads._active = true
	cs = (load(ControlsScreen.SCENE_PATH) as PackedScene).instantiate()
	add_child(cs)
	await _frames(1)
	_check(cs._pad_setup_btn.visible and cs._kb2_sel.focus_neighbor_bottom == cs._kb2_sel.get_path_to(cs._pad_setup_btn)
			and cs._pads_label.text == "No controller connected.", "web: Controller setup in the focus chain, pads listed")
	cs.queue_free()
	WebGamepads._active = false
	await _frames(1)


# --- Helpers -----------------------------------------------------------------------

func _fake(infos: Dictionary) -> FakeBackend:
	var f := FakeBackend.new()
	f.pad_list = infos
	for d: int in infos:
		var b := []
		b.resize(15)
		b.fill(0.0)
		f.raws[d] = {"buttons": b, "axes": [0.0, 0.0, 0.0, -1.0, -1.0, 0.0, 0.0, 0.0, 0.0, HAT_CENTER]}
	return f


func _u2_info(index := DEVICE) -> Dictionary:
	return {"index": index, "id": "8BitDo Ultimate 2 Wireless (Vendor: 2dc8 Product: 6012)", "mapping": "",
		"guid": "Windows2dc86012", "key": KEY, "source": WebGamepads.Source.GUESS, "layout": "", "buttons": 15,
		"axes": 10, "vendor": "2dc8", "product": "6012", "muted": false}


## Open through the autoload, ticked by hand (no real frames).
func _open(device: int, auto: bool, fake: FakeBackend) -> PadSetupScreen:
	var s := PadSetup.open(device, auto, fake)
	s.set_physics_process(false)
	return s


## Rest, hold `press` (control -> value), back to rest: as calibration sees it.
func _act(s: PadSetupScreen, fake: FakeBackend, device: int, press: Dictionary) -> void:
	var pad: Dictionary = fake.raws[device]
	var saved := {}
	_ticks(s, 8)
	for k: String in press:
		var arr: Array = pad["buttons" if k.begins_with("b") else "axes"]
		saved[k] = arr[k.substr(1).to_int()]
		arr[k.substr(1).to_int()] = press[k]
	_ticks(s, 10)
	for k: String in press:
		pad["buttons" if k.begins_with("b") else "axes"][k.substr(1).to_int()] = saved[k]
	_ticks(s, 10)


func _ticks(s: PadSetupScreen, n: int) -> void:
	for i in n:
		if is_instance_valid(s):
			s.tick(TICK)


func _pad_button(device: int, button: JoyButton, pressed: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = button
	e.pressed = pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _pad_press(device: int, button: JoyButton) -> void:
	_pad_button(device, button, true)
	_pad_button(device, button, false)


func _pad_axis(device: int, axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = device
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = pressed
		Input.parse_input_event(e)
		Input.flush_buffered_events()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _targets(layout: String) -> Dictionary:
	var d := {}
	for part in layout.split(",", false):
		var kv := part.split(":")
		if kv.size() == 2:
			d[kv[0]] = kv[1]
	return d


func _without(d: Dictionary, key: String) -> Dictionary:
	var out := d.duplicate()
	out.erase(key)
	return out


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond
