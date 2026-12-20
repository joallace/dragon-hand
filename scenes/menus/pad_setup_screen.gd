class_name PadSetupScreen
extends Control
## Controller setup (web): the player presses each control of a pad the
## browser reads wrong (WebGamepads), tries the result, and saves it for this
## browser (Bindings.pad_layouts, per pad model). Opened through the
## PadSetup autoload: by a pad nothing recognized, or from Settings >
## Controls. A modal overlay on its own CanvasLayer under the root, so it
## outlives scene changes and works while the tree is paused.
##
## Views:
##  - PICK (no pad given, several connected): a press on any button of a pad
##    picks it (read raw, so even a button the browser drops counts), or
##    pick it from the list.
##  - CAPTURE: the pad is muted (the game reads it released) while each
##    control is asked for in turn (PadCalibration), its glyph drawn in the
##    three pad styles and its position in words. Pressing the right face
##    button's control again skips a control the pad lacks.
##  - TEST: the new layout is live but not saved; every control lights up as
##    the game reads it. Holding Start saves, holding Back starts over (a tap
##    only tests them).
## Modal: every key and pad event stops here (the lobby reads pads in its own
## _input). Keys and other pads drive the overlay's buttons, the pad being
## set up only its steps and holds. The browser side goes through `backend`
## (tests use a fake).

## `saved`: a setup was saved (or removed: see `removed`).
signal closed(saved: bool)

enum View { PICK, CAPTURE, TEST }

## PadCalibration target -> [its name, the binding its glyph shows, what a
## step asks].
const TARGETS := {
	"a": ["Bottom face button", {"t": "btn", "i": JOY_BUTTON_A}, "Press the bottom face button"],
	"b": ["Right face button", {"t": "btn", "i": JOY_BUTTON_B}, "Press the right face button"],
	"x": ["Left face button", {"t": "btn", "i": JOY_BUTTON_X}, "Press the left face button"],
	"y": ["Top face button", {"t": "btn", "i": JOY_BUTTON_Y}, "Press the top face button"],
	"dpup": ["D-pad up", {"t": "btn", "i": JOY_BUTTON_DPAD_UP}, "Press up on the D-pad"],
	"dpdown": ["D-pad down", {"t": "btn", "i": JOY_BUTTON_DPAD_DOWN}, "Press down on the D-pad"],
	"dpleft": ["D-pad left", {"t": "btn", "i": JOY_BUTTON_DPAD_LEFT}, "Press left on the D-pad"],
	"dpright": ["D-pad right", {"t": "btn", "i": JOY_BUTTON_DPAD_RIGHT}, "Press right on the D-pad"],
	"leftshoulder": ["Left shoulder button", {"t": "btn", "i": JOY_BUTTON_LEFT_SHOULDER},
		"Press the left shoulder button (above the trigger)"],
	"rightshoulder": ["Right shoulder button", {"t": "btn", "i": JOY_BUTTON_RIGHT_SHOULDER},
		"Press the right shoulder button (above the trigger)"],
	"lefttrigger": ["Left trigger", {"t": "axis", "i": JOY_AXIS_TRIGGER_LEFT}, "Pull the left trigger all the way"],
	"righttrigger": ["Right trigger", {"t": "axis", "i": JOY_AXIS_TRIGGER_RIGHT}, "Pull the right trigger all the way"],
	"start": ["Right center button", {"t": "btn", "i": JOY_BUTTON_START},
		"Press the right one of the center buttons (pause)"],
	"back": ["Left center button", {"t": "btn", "i": JOY_BUTTON_BACK}, "Press the left one of the center buttons"],
	"leftx": ["Left stick left / right", {"t": "shape", "i": "lstick"}, "Push the left stick right, then let go"],
	"lefty": ["Left stick up / down", {"t": "shape", "i": "lstick_up"}, "Push the left stick up, then let go"],
	"rightx": ["Right stick left / right", {"t": "shape", "i": "rstick"}, "Push the right stick right, then let go"],
	"righty": ["Right stick up / down", {"t": "shape", "i": "rstick_up"}, "Push the right stick up, then let go"],
	"leftstick": ["Left stick click", {"t": "btn", "i": JOY_BUTTON_LEFT_STICK}, "Click the left stick in"],
	"rightstick": ["Right stick click", {"t": "btn", "i": JOY_BUTTON_RIGHT_STICK}, "Click the right stick in"],
}
## The stick targets' engine axes (TEST view).
const STICK_AXES := {
	"leftx": JOY_AXIS_LEFT_X, "lefty": JOY_AXIS_LEFT_Y, "rightx": JOY_AXIS_RIGHT_X, "righty": JOY_AXIS_RIGHT_Y,
}
## The pad's own style is unknown: its glyphs are drawn in all three.
const STYLES := [PromptGlyphs.Style.XBOX, PromptGlyphs.Style.PLAYSTATION, PromptGlyphs.Style.NINTENDO]
## How a pad's layout was picked, in words (WebGamepads.Source).
const SOURCE_TEXT := {
	WebGamepads.Source.BROWSER: "recognized by the browser",
	WebGamepads.Source.FIREFOX: "recognized by the browser",
	WebGamepads.Source.USER: "your setup",
	WebGamepads.Source.KNOWN: "built-in layout",
	WebGamepads.Source.ANDROID: "recognized by the browser",
	WebGamepads.Source.GUESS: "not recognized, needs setup",
}
## What a step of each kind takes (a press that fits none is refused).
const KIND_TEXT := {
	PadCalibration.Kind.BUTTON: "a button",
	PadCalibration.Kind.TRIGGER: "a trigger",
	PadCalibration.Kind.DPAD: "the D-pad",
	PadCalibration.Kind.STICK: "a stick",
}


## Everything the setup asks of the browser and the saved settings.
class Backend:
	extends RefCounted

	## WebGamepads.pads(): device -> status.
	func pads() -> Dictionary:
		return WebGamepads.pads()

	## WebGamepads.raw(): the pad before any layout.
	func raw(device: int) -> Dictionary:
		return WebGamepads.raw(device)

	func mute(device: int, on: bool) -> void:
		WebGamepads.mute(device, on)

	## Try `layouts` (pad key -> layout) live, without saving them.
	func preview(layouts: Dictionary) -> void:
		WebGamepads.set_layouts(layouts)

	## The saved setups.
	func saved_layouts() -> Dictionary:
		return Bindings.pad_layouts

	## Save `layout` for pad `key` ("" removes it).
	func save(key: String, layout: String) -> void:
		Bindings.set_pad_layout(key, layout)
		Bindings.save_to_disk()


## The pad being set up (-1 while picking).
var device := -1
## Opened because the pad wasn't recognized (PadSetup).
var auto := false
var backend: Backend = Backend.new()
var view := View.PICK
var calibration: PadCalibration
## Closed by removing the pad's saved setup.
var removed := false
## Closed because the pad being set up went away (unplugged, a Bluetooth
## drop): not the player turning it down.
var unplugged := false

var _info: Dictionary = {}
var _pads: Dictionary = {}
var _pick_prev: Dictionary = {}
var _muted := -1
var _held: Dictionary = {}
var _closing := false
var _prev_focus: Control

var _title: Label
var _pad_name: Label
var _intro: Label
var _step: Label
var _glyphs: RichTextLabel
var _ask: Label
var _feedback: Label
var _hint: RichTextLabel
var _pick_box: VBoxContainer
var _test_box: HBoxContainer
var _test_labels: Dictionary = {}
## target -> what its test label shows now (_reads).
var _readings: Dictionary = {}
## The action buttons: side by side, stacked upright (_fit_panel).
var _buttons_row: BoxContainer
var _panel: PanelContainer
## Control names per column in the test view (_lay_out_test).
var _test_rows := 0
var _prev_btn: Button
var _skip_btn: Button
var _clear_btn: Button
var _save_btn: Button
var _restart_btn: Button
var _cancel_btn: Button


## Open the setup over everything for `device` (-1: let the player pick).
## Use PadSetup.open(), which keeps one open at a time.
static func open(device_: int = -1, auto_ := false, backend_: Backend = null, parent: Node = null) -> PadSetupScreen:
	var cl := CanvasLayer.new()
	cl.layer = UiTheme.tuning().pad_setup_layer
	cl.process_mode = Node.PROCESS_MODE_ALWAYS
	var s := PadSetupScreen.new()
	s.device = device_
	s.auto = auto_
	if backend_ != null:
		s.backend = backend_
	cl.add_child(s)
	s.tree_exited.connect(cl.queue_free)
	var host: Node = parent if parent != null else (Engine.get_main_loop() as SceneTree).root
	host.add_child(cl)
	return s


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	MenuHelpers.setup_screen(self)
	_prev_focus = get_viewport().gui_get_focus_owner()
	_build()
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_pads = backend.pads()
	if device >= 0 and _pads.has(device):
		start_capture(device)
	elif _pads.size() == 1:
		start_capture(_pads.keys()[0])
	else:
		show_pick()


func _exit_tree() -> void:
	# A muted pad reads released everywhere: never leave one muted.
	if _muted >= 0:
		backend.mute(_muted, false)
		_muted = -1


## The pad key (WebPadsJs) of the pad being set up ("" while picking).
func pad_key() -> String:
	return str(_info.get("key", ""))


# --- Views -------------------------------------------------------------------------

func show_pick() -> void:
	_unmute()
	device = -1
	_info = {}
	view = View.PICK
	_pads = backend.pads()
	_pick_prev.clear()
	for c in _pick_box.get_children():
		_pick_box.remove_child(c)
		c.queue_free()
	for d: int in _pads:
		var b := MenuHelpers.button(pad_line(_pads[d]), start_capture.bind(d))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# A browser's pad name can be long: it wraps in the panel's width
		# (an upright screen's too) instead of widening it.
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size.x = 0.0
		_pick_box.add_child(b)
	refresh()


func start_capture(device_: int) -> void:
	_unmute()
	device = device_
	_info = backend.pads().get(device, {})
	calibration = PadCalibration.new()
	_held.clear()
	backend.preview(backend.saved_layouts())
	backend.mute(device, true)
	_muted = device
	view = View.CAPTURE
	_feedback.text = ""
	refresh()


func start_test() -> void:
	var layouts := backend.saved_layouts().duplicate()
	layouts[pad_key()] = calibration.layout()
	backend.preview(layouts)
	_unmute()
	_held.clear()
	_readings.clear()
	view = View.TEST
	_feedback.text = ""
	refresh()


## Capture again from the first control.
func restart() -> void:
	if device >= 0:
		start_capture(device)


func save() -> void:
	if view != View.TEST:
		return
	backend.save(pad_key(), calibration.layout())
	Sfx.play(&"ui_confirm")
	_close(true)


## Forget this pad's saved setup: back to what the browser makes of it.
func remove_setup() -> void:
	backend.save(pad_key(), "")
	removed = true
	_close(true)


func cancel() -> void:
	_close(false)


func skip_step() -> void:
	if view != View.CAPTURE:
		return
	calibration.skip()
	_after_step(PadCalibration.Event.DONE if calibration.done() else PadCalibration.Event.SKIPPED)


func previous_step() -> void:
	if view != View.CAPTURE:
		return
	calibration.back()
	_feedback.text = ""
	refresh()


# --- Every frame -------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	tick(delta)


## One frame of the current view (`_physics_process`: a fixed rate, which
## PadCalibration counts in).
func tick(delta: float) -> void:
	if _closing:
		return
	match view:
		View.PICK:
			_tick_pick()
		View.CAPTURE:
			var snap := backend.raw(device)
			if not snap.is_empty():
				_after_step(calibration.feed(snap))
		View.TEST:
			_tick_test(delta)


func _tick_pick() -> void:
	for d: int in _pads:
		var now: Array = backend.raw(d).get("buttons", [])
		var before: Array = _pick_prev.get(d, [])
		_pick_prev[d] = now
		for i in mini(now.size(), before.size()):
			if float(now[i]) >= PadCalibration.PRESS_DELTA and float(before[i]) < PadCalibration.PRESS_DELTA:
				Sfx.play(&"ui_confirm")
				start_capture(d)
				return


func _after_step(ev: PadCalibration.Event) -> void:
	var u := UiTheme.tuning()
	match ev:
		PadCalibration.Event.NONE:
			return
		PadCalibration.Event.CAPTURED:
			_flash("Got it.", u.color_ok)
			Sfx.play(&"ui_move")
		PadCalibration.Event.SKIPPED:
			_flash("Skipped.", u.color_text_dim)
			Sfx.play(&"ui_move")
		PadCalibration.Event.DUPLICATE:
			_flash("That one is already the %s." % str(TARGETS[calibration.duplicate_of][0]).to_lower(), u.color_error)
			Sfx.play(&"ui_back")
		PadCalibration.Event.IGNORED:
			_flash("That wasn't %s." % KIND_TEXT[calibration.kind()], u.color_error)
			Sfx.play(&"ui_back")
		PadCalibration.Event.DONE:
			Sfx.play(&"ui_confirm")
			start_test()
			return
	refresh()


func _tick_test(delta: float) -> void:
	var u := UiTheme.tuning()
	for t: String in _test_labels:
		var reading := _reads(t)
		if _readings.get(t, null) == reading:
			continue
		_readings[t] = reading
		var l: Label = _test_labels[t]
		l.text = str(TARGETS[t][0]) + ("" if reading.is_empty() or reading == "on" else ": " + reading)
		l.add_theme_color_override("font_color", u.color_ready if not reading.is_empty() else u.color_text_dim)
	_tick_hold(JOY_BUTTON_START, delta, save, "Keep holding to save...")
	_tick_hold(JOY_BUTTON_BACK, delta, restart, "Keep holding to start over...")


## How the game reads target `t` now: "" released, "on", or a stick's
## direction.
func _reads(t: String) -> String:
	var u := UiTheme.tuning()
	if STICK_AXES.has(t):
		var v := Input.get_joy_axis(device, STICK_AXES[t])
		if absf(v) < u.pad_setup_stick_threshold:
			return ""
		if t.ends_with("x"):
			return "right" if v > 0.0 else "left"
		return "down" if v > 0.0 else "up"
	var b: Dictionary = TARGETS[t][1]
	if b["t"] == "axis":
		return "on" if Input.get_joy_axis(device, b["i"]) >= u.pad_setup_stick_threshold else ""
	return "on" if Input.is_joy_button_pressed(device, b["i"]) else ""


func _tick_hold(button: JoyButton, delta: float, then: Callable, message: String) -> void:
	if not Input.is_joy_button_pressed(device, button):
		if _held.has(button):
			_held.erase(button)
			_feedback.text = ""
		return
	_held[button] = float(_held.get(button, 0.0)) + delta
	if _held[button] >= UiTheme.tuning().pad_setup_hold_seconds:
		_held.clear()
		then.call()
	else:
		_flash(message, UiTheme.tuning().color_gold_light)


# --- Input -------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag:
		return  # the overlay covers the screen: clicks reach only its controls
	get_viewport().set_input_as_handled()
	if _closing:
		return
	var pad := event is InputEventJoypadButton or event is InputEventJoypadMotion
	# Pads pick themselves (raw reads); the pad being set up only answers steps / holds.
	if pad and (view == View.PICK or event.device == device):
		return
	if event is InputEventJoypadMotion:
		return  # sticks would cycle the focus every frame
	navigate(event)


## Keys and other pads: move between the overlay's buttons, press one, cancel.
func navigate(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Sfx.play(&"ui_back")
		cancel()
		return
	var list := _focusables()
	if list.is_empty():
		return
	var focus := get_viewport().gui_get_focus_owner()
	var at := list.find(focus)
	if event.is_action_pressed("ui_accept"):
		if at >= 0:
			(list[at] as Button).pressed.emit()
		else:
			list[0].grab_focus()
		return
	var step := 0
	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_up") or event.is_action_pressed("ui_focus_prev"):
		step = -1
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("ui_down") or event.is_action_pressed("ui_focus_next"):
		step = 1
	if step != 0:
		list[posmod(at + step, list.size()) if at >= 0 else 0].grab_focus()
		Sfx.play(&"ui_move")


func _focusables() -> Array[Button]:
	var out: Array[Button] = []
	var groups: Array[Node] = [_pick_box, _buttons_row]
	for g in groups:
		if not (g as Control).visible:
			continue
		for c in g.get_children():
			if c is Button and (c as Button).visible and not (c as Button).disabled and not c.is_queued_for_deletion():
				out.append(c)
	return out


func _on_joy_connection_changed(d: int, connected: bool) -> void:
	if _closing:
		return
	if view == View.PICK:
		show_pick()
	elif d == device and not connected:
		unplugged = true
		cancel()  # unmutes the slot too, for whatever pad lands there next


# --- Building ----------------------------------------------------------------------

func _build() -> void:
	var u := UiTheme.tuning()
	var dim := ColorRect.new()
	dim.color = Tuning.hud.pause_dim_color
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.theme_type_variation = &"PanelBox"
	_panel = panel
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, u.pad_setup_padding)
	panel.add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", u.pad_setup_separation)
	margin.add_child(col)

	_title = MenuHelpers.title("CONTROLLER SETUP", &"HeaderLabel")
	col.add_child(_title)
	_pad_name = _wrapped_label(&"HintLabel")
	_intro = _wrapped_label()
	_step = MenuHelpers.label("", &"HintLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_glyphs = _rich(&"PromptText")
	_ask = _wrapped_label(&"HeaderLabel")
	_feedback = _wrapped_label(&"HintLabel")
	_hint = _rich(&"HintPrompt")
	_pick_box = VBoxContainer.new()
	_test_box = HBoxContainer.new()
	_test_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_test_box.add_theme_constant_override("separation", u.confirm_padding)
	for t: String in TARGETS:
		var tl := MenuHelpers.label(str(TARGETS[t][0]), &"HintLabel")
		tl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_test_labels[t] = tl
	for c: Control in [_pad_name, _intro, _step, _glyphs, _ask, _feedback, _pick_box, _test_box, _hint]:
		col.add_child(c)

	_buttons_row = BoxContainer.new()
	_buttons_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons_row.add_theme_constant_override("separation", u.pad_setup_padding)
	_prev_btn = MenuHelpers.button("Previous", previous_step)
	_skip_btn = MenuHelpers.button("Skip", skip_step)
	_clear_btn = MenuHelpers.button("Remove my setup", remove_setup)
	_save_btn = MenuHelpers.button("Save", save)
	_restart_btn = MenuHelpers.button("Start over", restart)
	_cancel_btn = MenuHelpers.button("Cancel", cancel)
	for b: Button in [_prev_btn, _skip_btn, _clear_btn, _save_btn, _restart_btn, _cancel_btn]:
		_buttons_row.add_child(b)
	col.add_child(_buttons_row)
	add_child(MenuHelpers.centered(panel))
	resized.connect(_fit_panel)
	_fit_panel()


## The panel at pad_setup_width, or the screen's width less a margin when
## that is narrower (upright: a 648-wide canvas). Sideways the buttons sit
## side by side, text-wide, and the test view's controls run in short
## columns (the height is short); upright the buttons stack at the panel's
## width and the columns run longer.
func _fit_panel() -> void:
	var u := UiTheme.tuning()
	var screen := get_viewport_rect().size.x if is_inside_tree() else float(u.pad_setup_width)
	var panel_w := minf(float(u.pad_setup_width), maxf(screen - 2.0 * u.settings_margin_portrait.x, 0.0))
	_panel.custom_minimum_size.x = panel_w
	var portrait := MenuHelpers.is_portrait(self)
	_buttons_row.vertical = portrait
	for b in _buttons_row.get_children():
		(b as Control).custom_minimum_size.x = 0.0 if portrait else u.pad_setup_button_width
	_test_box.add_theme_constant_override("separation", u.join_column_separation if portrait else u.confirm_padding)
	_lay_out_test(u.pad_setup_test_rows if portrait else u.pad_setup_test_rows_landscape)
	var box := _panel.get_theme_stylebox(&"panel")
	var pad := (box.content_margin_left + box.content_margin_right) if box != null else 40.0
	var inner := maxf(panel_w - pad - 2.0 * u.pad_setup_padding, 0.0)
	MenuHelpers.fit_label_width(_title, inner, u.font_header, u.stage_name_min_font)
	var cols := maxi(_test_box.get_child_count(), 1)
	var col_w := maxf((inner - (cols - 1) * _test_box.get_theme_constant(&"separation")) / cols, 80.0)
	for t: String in _test_labels:
		var tl: Label = _test_labels[t]
		tl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if portrait else TextServer.OVERRUN_NO_TRIMMING
	for c in _test_box.get_children():
		if c is Control:
			(c as Control).custom_minimum_size.x = col_w if portrait else 0.0


## The test view's control names, `rows` to a column (in TARGETS order,
## down each column).
func _lay_out_test(rows: int) -> void:
	rows = maxi(rows, 1)
	if rows == _test_rows:
		return
	_test_rows = rows
	for c in _test_box.get_children():
		for l in c.get_children():
			c.remove_child(l)
		_test_box.remove_child(c)
		c.free()
	var column: VBoxContainer
	var i := 0
	for t: String in TARGETS:
		if i % rows == 0:
			column = VBoxContainer.new()
			_test_box.add_child(column)
		column.add_child(_test_labels[t])
		i += 1


func _wrapped_label(variation: StringName = &"") -> Label:
	var l := MenuHelpers.label("", variation, HORIZONTAL_ALIGNMENT_CENTER)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _rich(variation: StringName) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.theme_type_variation = variation
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Redraw the current view (after `calibration` changed, say).
func refresh() -> void:
	var u := UiTheme.tuning()
	var capture := view == View.CAPTURE
	var test := view == View.TEST
	_pad_name.visible = view != View.PICK
	# The test view tries a new layout: how the pad was read before doesn't apply.
	_pad_name.text = short_name(str(_info.get("id", ""))) if test else pad_line(_info)
	_step.visible = capture
	_glyphs.visible = capture
	_ask.visible = capture
	_pick_box.visible = view == View.PICK
	_test_box.visible = test
	_prev_btn.visible = capture
	_skip_btn.visible = capture
	_clear_btn.visible = capture and _info.get("source", WebGamepads.Source.NONE) == WebGamepads.Source.USER
	_save_btn.visible = test
	_restart_btn.visible = test
	match view:
		View.PICK:
			_intro.text = "Press any button on the controller to set up." if not _pads.is_empty() \
				else "Connect a controller, then press one of its buttons."
			_hint.text = ""
		View.CAPTURE:
			_intro.text = ("This browser doesn't know this controller, so its buttons may be mixed up. " if auto else "") \
				+ "Press each control when asked; Cancel keeps the controller as it is."
			var t := calibration.target()
			_step.text = "%d / %d" % [calibration.step + 1, PadCalibration.STEPS.size()]
			_glyphs.text = _glyph_row(TARGETS[t][1], u.pad_setup_glyph_size)
			_ask.text = str(TARGETS[t][2])
			_prev_btn.disabled = calibration.step == 0
			_hint.text = "" if not calibration.captured.has(PadCalibration.SKIP_TARGET) \
				else "This controller has no such control? Press %s again to skip it." % _glyph_row(
					TARGETS[PadCalibration.SKIP_TARGET][1], _hint_glyph_size())
		View.TEST:
			_intro.text = "Try every control: each one lights up as the game reads it."
			_hint.text = "Hold %s to save     Hold %s to start over" % [
				_glyph_row(TARGETS["start"][1], _hint_glyph_size()), _glyph_row(TARGETS["back"][1], _hint_glyph_size())]
	_prev_btn.focus_mode = Control.FOCUS_NONE if _prev_btn.disabled else Control.FOCUS_ALL
	var list := _focusables()
	if not list.is_empty() and not list.has(get_viewport().gui_get_focus_owner()):
		var first: Button = _save_btn if test else (_skip_btn if capture else list[0])
		first.grab_focus.call_deferred()


func _flash(text: String, color: Color) -> void:
	_feedback.text = text
	_feedback.add_theme_color_override("font_color", color)


## Binding `b`'s glyph in every pad style (once where they look the same).
func _glyph_row(b: Dictionary, size: int) -> String:
	var u := UiTheme.tuning()
	var parts: PackedStringArray = []
	for style: PromptGlyphs.Style in STYLES:
		var bb := PromptGlyphs.bbcode(PromptGlyphs.glyph(b, style), style, size, u)
		if not parts.has(bb):
			parts.append(bb)
	return " ".join(parts)


func _hint_glyph_size() -> int:
	var u := UiTheme.tuning()
	return roundi(u.font_hint * u.prompt_glyph_scale)


## "<the pad's name>: <how it is read>".
static func pad_line(info: Dictionary) -> String:
	if info.is_empty():
		return ""
	return "%s: %s" % [short_name(str(info.get("id", ""))), SOURCE_TEXT.get(info.get("source"), "unknown")]


## The browser's name for a pad without its ids ("8BitDo Pro 2 (Vendor: 2dc8
## Product: 6003)" on Chrome, "2dc8-6003-8BitDo Pro 2" on Firefox).
static func short_name(id: String) -> String:
	var n := id
	var re := RegEx.create_from_string("^[0-9a-fA-F]{1,4}-[0-9a-fA-F]{1,4}-")
	var m := re.search(n)
	if m:
		n = n.substr(m.get_end())
	var cut := n.find(" (")
	if cut > 0 and n.contains("Vendor"):
		n = n.substr(0, cut)
	n = n.strip_edges()
	return n if not n.is_empty() else "Controller"


func _unmute() -> void:
	if _muted >= 0:
		backend.mute(_muted, false)
		_muted = -1


func _close(saved: bool) -> void:
	if _closing:
		return
	_closing = true
	_unmute()
	if not saved:
		backend.preview(backend.saved_layouts())
	if is_instance_valid(_prev_focus) and _prev_focus.is_inside_tree():
		_prev_focus.grab_focus.call_deferred()
	closed.emit(saved)
	queue_free()
