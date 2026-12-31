class_name ControlsScreen
extends Control
## Controls settings: pick Player (P1/P2) and Device (Gamepad/Keyboard), then
## select an action row to rebind it; the fixed inputs and combos are listed
## under them (FIXED_TITLE), focusable only to scroll to. Bindings show as button glyphs
## (PromptLabel). Two more rows set the button prompts every menu shows:
## which device (Auto = the last one used) and the gamepad glyph style
## (Auto = per controller); see the Prompts autoload. "2nd keyboard player"
## lets a second keyboard player (layout B) join the lobby (off by default:
## ENTER then readies the one keyboard player). "Upright touch screen" (on a
## touch screen) picks how a match plays in portrait: Deck (the fight in a
## band over the controls) or Overlay (Bindings.touch_portrait; TouchControls).
## Edits the Bindings autoload directly
## (LocalDeviceInput reads it live); "Save & Back" persists to disk. On web,
## "Controller setup" (PadSetupScreen) teaches the game a pad the browser
## reads wrong, next to how each connected pad is read now.
##
## Rebinding ("Press a button..."):
##  - Input is swallowed while listening. The prompt arms only after
##    Tuning.ui.rebind_arm_delay AND once ui_accept is released, so the press
##    that opened the prompt can never bind itself.
##  - The first event that Bindings.binding_from_event() accepts for the
##    selected device kind is assigned. If another action in the same profile
##    already uses it, the two actions swap bindings.
##  - Cancel: timeout (Tuning.ui.rebind_timeout_seconds), any mouse click, or
##    a press on the *other* device type: Esc cancels while rebinding a
##    gamepad action, B/Back on any pad cancels while rebinding a keyboard
##    action. This keeps Esc bindable for keyboard profiles (it is P1's
##    default Pause key) and B bindable for gamepads.
##
## Overlay use (e.g. from the pause menu while the tree is paused):
##   var cs := ControlsScreen.open_overlay(self)
##   cs.closed.connect(_on_controls_closed)
## process_mode is ALWAYS, so it works while get_tree().paused is true.
##
## Embedded use (`embedded = true`): the Controls tab of SettingsScreen. No
## background, title or Back button and no ui_cancel handling (the hub owns
## those); it meets the SettingsPage contract (focus_first, is_busy, flush,
## on_close).

signal closed

const SCENE_PATH := "res://scenes/menus/controls_screen.tscn"

const ACTION_NAMES := {
	"LIGHT": "Light Attack", "HEAVY": "Heavy Attack", "BLAST": "Ki Blast (shortcut)",
	"JUMP": "Jump", "GUARD": "Guard / Teleport", "CHARGE": "Charge Ki / Special",
	"SPECIAL": "Special (shortcut)", "TELEPORT": "Teleport (shortcut)", "DASH": "Dash (shortcut)",
	"PAUSE": "Pause", "THROW": "Throw", "TAUNT": "Taunt",
	"TARGET": "Target / turn (tap), free roam (hold)",
	"MOVE_FORWARD": "Move Forward", "MOVE_BACK": "Move Back",
	"MOVE_LEFT": "Move Left", "MOVE_RIGHT": "Move Right",
	"DODGE_FORWARD": "Dodge Forward", "DODGE_BACK": "Dodge Back",
	"DODGE_LEFT": "Dodge Left", "DODGE_RIGHT": "Dodge Right",
}
const PAD_FIXED_ROWS := [
	["Move", "{lstick} / {dpad}"],
	["Dodge", "{rstick} flick"],
]
## Button combos (Fighter's BT overloads), shown for every device.
const COMBO_ROWS := [
	["Ki Blast", "Heavy at range (also while jumping)"],
	["Jump attacks", "Jump + Light / Heavy / Special"],
	["Duck kick", "Heavy during a forward dodge (duck)"],
	["Dash", "Forward twice"],
	["Special", "Charge + Heavy  (+Fwd: Super 1, +Back: Ultimate)"],
	["Teleport", "Guard right after a hit / just before one"],
	["Guard height", "Guard + Fwd: high, Back: low"],
	["Counter stance", "Guard + Fwd + Light"],
	["Throw break", "Guard as you're grabbed (facing the thrower)"],
	["Smash", "Hold Light, release + Fwd / Back / Left / Right"],
]

const FIXED_TITLE := "Moves and combos (fixed)"

## When true, Back emits `closed` and frees this node instead of going to
## the main menu.
var as_overlay: bool = false
## Inside SettingsScreen as its Controls tab.
var embedded: bool = false
## Opened from the in-match pause menu: the 2nd keyboard player row is
## locked (the running match keeps the keyboard layouts it started with).
var in_match: bool = false
var title := "CONTROLS"
## Currently edited profile.
var slot: int = 0
var kind: int = Bindings.Kind.PAD

var _player_sel: OptionSelector
var _device_sel: OptionSelector
var _prompt_sel: OptionSelector
var _style_sel: OptionSelector
var _kb2_sel: OptionSelector
var _touch_sel: OptionSelector
var _pad_setup_btn: Button
var _pads_label: Label
var _rows_box: VBoxContainer
var _scroll: ScrollContainer
var _reset_btn: Button
var _back_btn: Button
var _status: PromptLabel
var _row_buttons: Dictionary = {}  # action -> Button
var _row_values: Dictionary = {}  # action -> PromptLabel

var _listen_action := ""
var _listen_time := 0.0
var _armed := false
var _portrait := false
var _col: VBoxContainer
var _title_label: Label
## The rows of paired controls (side by side; stacked upright).
var _pairs: Array[BoxContainer] = []


## A centred row for a pair of controls (_pairs).
func _pair_row() -> BoxContainer:
	var row := BoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_pairs.append(row)
	return row


## Instantiate as an overlay on its own CanvasLayer under `parent`.
static func open_overlay(parent: Node, layer: int = 100) -> ControlsScreen:
	var cl := CanvasLayer.new()
	cl.layer = layer
	cl.process_mode = Node.PROCESS_MODE_ALWAYS
	var cs: ControlsScreen = (load(SCENE_PATH) as PackedScene).instantiate()
	cs.as_overlay = true
	cl.add_child(cs)
	cs.tree_exited.connect(cl.queue_free)
	parent.add_child(cl)
	return cs


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	MenuHelpers.setup_screen(self)
	if embedded:
		pass
	elif as_overlay:
		var dim := ColorRect.new()
		dim.color = Color(0, 0, 0, 0.82)
		dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(dim)
	else:
		add_child(AnimatedBackground.new())

	var col := VBoxContainer.new()
	_col = col
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(col)

	var title_label: Label = null
	if not embedded:
		title_label = MenuHelpers.title(title)
		_title_label = title_label
		col.add_child(title_label)

	# Pairs of controls side by side; stacked upright (_pairs).
	var sel_row := _pair_row()
	_player_sel = MenuHelpers.selector("Player", PackedStringArray(["P1", "P2"]), slot)
	_device_sel = MenuHelpers.selector("Device", PackedStringArray(["Gamepad", "Keyboard"]),
			0 if kind == Bindings.Kind.PAD else 1)
	_player_sel.value_changed.connect(func(i: int) -> void:
		slot = i
		_rebuild_rows())
	_device_sel.value_changed.connect(func(i: int) -> void:
		kind = Bindings.Kind.PAD if i == 0 else Bindings.Kind.KEYBOARD
		_rebuild_rows())
	sel_row.add_child(_player_sel)
	sel_row.add_child(_device_sel)
	col.add_child(sel_row)

	# Button prompts (Bindings.PromptDevice / PadStyle, same order).
	var prompt_row := _pair_row()
	_prompt_sel = MenuHelpers.selector("Prompts", PackedStringArray(["Auto", "Keyboard", "Gamepad"]),
			Bindings.prompt_device)
	_style_sel = MenuHelpers.selector("Pad style", PackedStringArray(["Auto", "Xbox", "PlayStation", "Nintendo"]),
			Bindings.pad_style)
	_prompt_sel.value_changed.connect(func(i: int) -> void:
		Bindings.set_prompt_prefs(i as Bindings.PromptDevice, Bindings.pad_style))
	_style_sel.value_changed.connect(func(i: int) -> void:
		Bindings.set_prompt_prefs(Bindings.prompt_device, i as Bindings.PadStyle))
	prompt_row.add_child(_prompt_sel)
	prompt_row.add_child(_style_sel)
	col.add_child(prompt_row)

	# A second keyboard player in the lobby (Bindings.second_keyboard).
	var kb_row := _pair_row()
	_kb2_sel = MenuHelpers.selector("2nd keyboard player", PackedStringArray(["Off", "On"]),
			1 if Bindings.second_keyboard else 0)
	_kb2_sel.value_changed.connect(func(i: int) -> void: Bindings.set_second_keyboard(i == 1))
	_kb2_sel.disabled = in_match
	kb_row.add_child(_kb2_sel)
	# Touch screens: how a match plays upright (Bindings.touch_portrait),
	# live, the match's controls re-lay out at once.
	_touch_sel = MenuHelpers.selector("Upright touch screen", PackedStringArray(["Deck", "Overlay"]),
			Bindings.touch_portrait)
	_touch_sel.value_changed.connect(func(i: int) -> void:
		Bindings.set_touch_portrait(i as Bindings.TouchPortrait))
	_touch_sel.visible = show_touch_row()
	kb_row.add_child(_touch_sel)
	col.add_child(kb_row)

	# Web: set up a pad the browser reads wrong (WebGamepads).
	var pad_row := _pair_row()
	_pad_setup_btn = MenuHelpers.button("Controller setup", _open_pad_setup)
	_pads_label = MenuHelpers.label("", &"HintLabel")
	_pads_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pads_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad_row.add_child(_pad_setup_btn)
	pad_row.add_child(_pads_label)
	# link_vertical skips hidden controls: hide the button itself too.
	_pad_setup_btn.visible = WebGamepads.active()
	pad_row.visible = _pad_setup_btn.visible
	col.add_child(pad_row)
	if pad_row.visible:
		Input.joy_connection_changed.connect(_on_pads_changed)
		Bindings.pad_layouts_changed.connect(_refresh_pads)
		_refresh_pads()

	var panel := PanelContainer.new()
	panel.theme_type_variation = &"PanelBox"
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(panel)
	_scroll = ScrollContainer.new()
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(_scroll)
	_rows_box = VBoxContainer.new()
	_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_box.add_theme_constant_override("separation", 8)
	_scroll.add_child(_rows_box)

	_status = MenuHelpers.prompt("")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override(&"normal_font_size", UiTheme.tuning().font_body)
	col.add_child(_status)

	var bottom := _pair_row()
	_reset_btn = MenuHelpers.button("Reset to defaults", _on_reset)
	_back_btn = MenuHelpers.button("Save & Back", save_and_back)
	bottom.add_child(_reset_btn)
	bottom.add_child(_back_btn)
	_back_btn.visible = not embedded
	col.add_child(bottom)

	# Upright (a narrow phone screen): the pairs stack, slim margins.
	resized.connect(_fit_controls)
	MenuHelpers.follow_orientation(self, func(portrait: bool) -> void:
		_portrait = portrait
		var u := UiTheme.tuning()
		for row in _pairs:
			row.vertical = portrait
			row.add_theme_constant_override("separation", u.list_separation if portrait else u.controls_pair_separation)
		_fit_controls()
		_fit_row_padding())

	_rebuild_rows()
	if not embedded:
		_player_sel.grab_focus.call_deferred()


func _fit_controls() -> void:
	if _col == null:
		return
	var u := UiTheme.tuning()
	var m := Vector2.ZERO if embedded else (u.settings_margin_portrait if _portrait else u.settings_margin)
	_col.offset_left = m.x
	_col.offset_right = -m.x
	_col.offset_top = m.y
	_col.offset_bottom = -m.y
	var avail_w := maxf(size.x - 2.0 * m.x, 0.0)
	if _title_label != null:
		if _portrait and size.x > 0.0:
			var back := MenuHelpers.back_button_rect()
			var max_beside := maxf((size.x * 0.5 - (back.end.x + u.back_clearance_gap)) * 2.0, 0.0)
			MenuHelpers.fit_title(_title_label, true, max_beside if max_beside > 0.0 else avail_w)
			var title_w := _title_label.get_theme_font(&"font").get_string_size(_title_label.text,
					HORIZONTAL_ALIGNMENT_LEFT, -1, _title_label.get_theme_font_size(&"font_size")).x
			if (size.x - title_w) * 0.5 < back.end.x + u.back_clearance_gap:
				_col.offset_top = back.end.y + u.back_clearance_gap
				MenuHelpers.fit_title(_title_label, true, avail_w)
				_title_label.custom_minimum_size.y = 0.0
		else:
			MenuHelpers.fit_title(_title_label, _portrait)
	if avail_w > 0.0:
		var ctrl_w := minf(u.button_min_size.x, avail_w) if _portrait else u.button_min_size.x
		for c: Control in [_player_sel, _device_sel, _prompt_sel, _style_sel, _kb2_sel, _touch_sel,
				_pad_setup_btn, _reset_btn, _back_btn]:
			if c != null:
				c.custom_minimum_size.x = ctrl_w
		# Lower than the buttons: the list keeps the height.
		for c: Button in [_player_sel, _device_sel, _prompt_sel, _style_sel, _kb2_sel, _touch_sel]:
			c.theme_type_variation = &"CompactButton"
			c.custom_minimum_size.y = u.compact_button_height
	_fit_row_padding()


func _combo_font_size() -> int:
	var u := UiTheme.tuning()
	var narrow := _portrait and size.x > 0.0 and size.x < u.portrait_narrow_width
	return u.controls_combo_font_narrow if narrow else u.font_hint


func _fit_row_padding() -> void:
	if _rows_box == null:
		return
	var u := UiTheme.tuning()
	var left := u.controls_row_padding_portrait if _portrait else 30.0
	var right := -(u.controls_row_right_padding_portrait if _portrait else 30.0)
	var combo_fs := _combo_font_size()
	for row in _rows_box.get_children():
		if row is PanelContainer:
			var sb := (row as PanelContainer).get_theme_stylebox(&"panel") as StyleBoxFlat
			if sb != null:
				sb.content_margin_left = left
				sb.content_margin_right = -right
		elif row.get_child_count() > 0 and row.get_child(0) is HBoxContainer:
			var hb := row.get_child(0) as HBoxContainer
			hb.offset_left = left
			hb.offset_right = right
		if not bool(row.get_meta("focusable_row", true)):
			var nl := row.get_meta("name_label") as Label
			var vl := row.get_meta("value_label") as PromptLabel
			if _portrait:
				if nl != null:
					nl.add_theme_font_size_override(&"font_size", combo_fs)
				if vl != null:
					vl.add_theme_font_size_override(&"normal_font_size", combo_fs)
			else:
				if nl != null and nl.has_theme_font_size_override(&"font_size"):
					nl.remove_theme_font_size_override(&"font_size")
				if vl != null and vl.has_theme_font_size_override(&"normal_font_size"):
					vl.remove_theme_font_size_override(&"normal_font_size")


func _rebuild_rows() -> void:
	cancel_listen()
	for c in _rows_box.get_children():
		_rows_box.remove_child(c)
		c.queue_free()
	_row_buttons.clear()
	_row_values.clear()

	for action in Bindings.actions_for(kind):
		var row := _make_row(ACTION_NAMES.get(action, String(action).capitalize()), "", true)
		var btn := row as Button
		btn.pressed.connect(begin_listen.bind(action))
		_row_buttons[action] = btn
		_row_values[action] = row.get_meta("value_label")
		_rows_box.add_child(row)
	var head := MenuHelpers.label(FIXED_TITLE)
	head.add_theme_color_override("font_color", UiTheme.tuning().color_gold)
	_rows_box.add_child(head)
	for fr: Array in (PAD_FIXED_ROWS if kind == Bindings.Kind.PAD else []) + COMBO_ROWS:
		_rows_box.add_child(_make_row(fr[0], fr[1], false))
	# The status line's glyphs are this profile's.
	_status.kind = kind
	_status.slot = slot
	_status.refresh()
	_update_values()
	_relink_focus()
	_set_status_idle()


## Row = Button (focusable) or Panel (fixed) holding "Name ........ Binding".
func _make_row(name_text: String, value_text: String, focusable: bool) -> Control:
	var u := UiTheme.tuning()
	var row: Control
	if focusable:
		var b := Button.new()
		b.theme_type_variation = &"RowButton"
		b.custom_minimum_size = Vector2(0, 46)
		b.focus_mode = Control.FOCUS_ALL
		b.pressed.connect(func() -> void: MenuHelpers.punch(b))
		row = b
	else:
		row = PanelContainer.new()
		row.custom_minimum_size = Vector2(0, 46)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(u.color_panel_raised, 0.5)
		sb.set_corner_radius_all(u.corner_radius)
		sb.content_margin_left = u.controls_row_padding_portrait if _portrait else 30.0
		sb.content_margin_right = u.controls_row_right_padding_portrait if _portrait else 30.0
		row.add_theme_stylebox_override("panel", sb)
		# Focusable: a pad scrolls down to it like to any row.
		sb.border_color = u.color_focus
		row.focus_mode = Control.FOCUS_ALL
		row.focus_entered.connect(sb.set_border_width_all.bind(u.controls_info_focus_width))
		row.focus_exited.connect(sb.set_border_width_all.bind(0))
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = u.controls_row_padding_portrait if _portrait else 30.0
	hb.offset_right = -(u.controls_row_right_padding_portrait if _portrait else 30.0)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_label := MenuHelpers.label(name_text)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# The binding keeps its room on a narrow (upright) screen; the name trims.
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var value_label := MenuHelpers.prompt(value_text, &"PromptText", HORIZONTAL_ALIGNMENT_RIGHT)
	value_label.kind = kind
	value_label.slot = slot
	value_label.set_color(u.color_gold_light if focusable else u.color_text_dim)
	if not focusable:
		name_label.add_theme_color_override("font_color", u.color_text_dim)
		if _portrait:
			var combo_fs := _combo_font_size()
			name_label.add_theme_font_size_override(&"font_size", combo_fs)
			value_label.add_theme_font_size_override(&"normal_font_size", combo_fs)
	hb.add_child(name_label)
	hb.add_child(value_label)
	row.add_child(hb)
	row.set_meta("value_label", value_label)
	row.set_meta("name_label", name_label)
	row.set_meta("focusable_row", focusable)
	return row


## The upright touch screen row: on a touch screen (or once one was used).
static func show_touch_row() -> bool:
	return DisplayServer.is_touchscreen_available() or Prompts.touch_active()


func _relink_focus() -> void:
	var chain: Array = [_player_sel, _device_sel, _prompt_sel, _style_sel, _kb2_sel, _touch_sel, _pad_setup_btn]
	for action in _row_buttons:
		chain.append(_row_buttons[action])
	chain.append_array(_rows_box.get_children().filter(
			func(c: Node) -> bool: return not bool(c.get_meta("focusable_row", true))))
	chain.append(_reset_btn)
	if not embedded:
		chain.append(_back_btn)
	MenuHelpers.link_vertical(chain)
	if embedded:
		return
	# Selectors use left/right to cycle; bottom buttons move between each other.
	_reset_btn.focus_neighbor_right = _reset_btn.get_path_to(_back_btn)
	_reset_btn.focus_neighbor_left = _reset_btn.get_path_to(_back_btn)
	_back_btn.focus_neighbor_left = _back_btn.get_path_to(_reset_btn)
	_back_btn.focus_neighbor_right = _back_btn.get_path_to(_reset_btn)


func _update_values() -> void:
	for action in _row_values:
		var l: PromptLabel = _row_values[action]
		l.template = "Press a button..." if action == _listen_action else "{@%s}" % action


func _set_status_idle(extra: String = "") -> void:
	var t := "Select an action to rebind  -  {left_right} on Player/Device to switch profile"
	_status.template = extra if extra != "" else t


# --- Listening -----------------------------------------------------------------

func is_listening() -> bool:
	return _listen_action != ""


func begin_listen(action: String) -> void:
	_listen_action = action
	_listen_time = 0.0
	_armed = false
	_update_values()
	_status_listen()


func cancel_listen() -> void:
	if not is_listening():
		return
	_listen_action = ""
	_update_values()
	_set_status_idle("Cancelled.")


func _status_listen() -> void:
	var u := UiTheme.tuning()
	var left := ceili(maxf(u.rebind_timeout_seconds - _listen_time, 0.0))
	var cancel_hint := "{key:back}" if kind == Bindings.Kind.PAD else "{pad:back} on a gamepad"
	var what := "a gamepad button or trigger" if kind == Bindings.Kind.PAD else "a key"
	_status.template = "%s:  press %s  (%s / click to cancel - %d)" % [
			ACTION_NAMES.get(_listen_action, _listen_action), what, cancel_hint, left]


func _process(delta: float) -> void:
	if not is_listening():
		return
	var u := UiTheme.tuning()
	_listen_time += delta
	if not _armed and _listen_time >= u.rebind_arm_delay and not Input.is_action_pressed("ui_accept"):
		_armed = true
	if _listen_time >= u.rebind_timeout_seconds:
		cancel_listen()
		return
	_status_listen()


func _input(event: InputEvent) -> void:
	if not is_listening():
		return
	# Swallow everything while listening so the GUI never sees it.
	get_viewport().set_input_as_handled()
	if not _armed:
		return
	if event is InputEventMouseButton and event.pressed:
		cancel_listen()
		return
	if kind == Bindings.Kind.PAD and event is InputEventKey and event.pressed \
			and (event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE):
		cancel_listen()
		return
	if kind == Bindings.Kind.KEYBOARD and event is InputEventJoypadButton and event.pressed \
			and event.button_index in [JOY_BUTTON_B, JOY_BUTTON_BACK]:
		cancel_listen()
		return
	var b := Bindings.binding_from_event(event, kind)
	if b.is_empty():
		return
	assign(_listen_action, b)


## Assign `b` to `action` in the current profile, swapping with any other
## action that already uses it.
func assign(action: String, b: Dictionary) -> void:
	var old := Bindings.get_binding(slot, kind, action)
	var swapped := ""
	for other in Bindings.actions_for(kind):
		if other != action and Bindings.get_binding(slot, kind, other) == b:
			Bindings.set_binding(slot, kind, other, old)
			swapped = other
	Bindings.set_binding(slot, kind, action, b)
	_listen_action = ""
	_update_values()
	var msg := "%s = {@%s}" % [ACTION_NAMES.get(action, action), action]
	if swapped != "":
		msg += "   (swapped with %s)" % ACTION_NAMES.get(swapped, swapped)
	if kind == Bindings.Kind.KEYBOARD:
		var other_slot := 1 - slot
		for a in Bindings.actions_for(kind):
			if Bindings.get_binding(other_slot, kind, a) == b:
				msg += "   WARNING: P%d keyboard also uses it (%s)" % [other_slot + 1, ACTION_NAMES.get(a, a)]
				break
	_set_status_idle(msg)
	if _row_buttons.has(action):
		(_row_buttons[action] as Button).grab_focus()


# --- Buttons ---------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if is_listening() or embedded:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		Sfx.play(&"ui_back")
		save_and_back()
	elif get_viewport().gui_get_focus_owner() == null and (
			event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down")):
		get_viewport().set_input_as_handled()
		_player_sel.grab_focus()


## Web: the controller setup over this screen; focus comes back here.
func _open_pad_setup() -> void:
	cancel_listen()
	PadSetup.open(-1)


func _on_pads_changed(_device: int, _connected: bool) -> void:
	_refresh_pads.call_deferred()


## Every connected pad and how it is read ("needs setup" when nothing knew it).
func _refresh_pads() -> void:
	if not is_instance_valid(_pads_label):
		return
	var parts: PackedStringArray = []
	var pads := WebGamepads.pads()
	for d: int in pads:
		parts.append(PadSetupScreen.pad_line(pads[d]))
	_pads_label.text = "No controller connected." if parts.is_empty() else "\n".join(parts)


func _on_reset() -> void:
	cancel_listen()
	Bindings.reset_defaults(slot)
	_update_values()
	_set_status_idle("P%d controls reset to defaults (gamepad and keyboard)." % (slot + 1))


func save_and_back() -> void:
	cancel_listen()
	Bindings.save_to_disk()
	if as_overlay:
		closed.emit()
		queue_free()
	else:
		Game.goto(Game.SCENE_MAIN_MENU)


# --- SettingsPage contract (embedded) ---------------------------------------------

func focus_first() -> void:
	_player_sel.grab_focus.call_deferred()


func is_busy() -> bool:
	return is_listening()


func flush() -> bool:
	return false


func on_close() -> void:
	cancel_listen()
	Bindings.save_to_disk()
