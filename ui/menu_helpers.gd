class_name MenuHelpers
extends RefCounted
## Small builders shared by every menu screen: themed roots, titles, vertical
## button lists with wrap-around focus, option selectors, press feedback.

## Where a row remembers a finger's landing spot until it lifts (tap_step).
const TAP_META := &"_touch_tap_from"


## Make `root` a full-rect themed screen.
static func setup_screen(root: Control) -> void:
	root.theme = UiTheme.get_theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## `c`'s screen is upright (taller than wide by Tuning.video.portrait_aspect):
## a phone held upright gets a 648-wide canvas (Settings.canvas_base_for),
## so screens stack what sits side by side.
static func is_portrait(c: CanvasItem) -> bool:
	if not c.is_inside_tree():
		return false
	var s := c.get_viewport_rect().size
	return s.x > 0.0 and s.y > s.x * Tuning.video.portrait_aspect


## Call `apply(portrait: bool)` now and again whenever `c`'s screen turns
## upright or sideways (a phone rotated, a window resized). `c` must be in
## the tree; the hook goes with it.
static func follow_orientation(c: Control, apply: Callable) -> void:
	var was := [is_portrait(c)]
	apply.call(was[0])
	c.resized.connect(func() -> void:
		var now := is_portrait(c)
		if now != was[0]:
			was[0] = now
			apply.call(now))


static func title(text: String, variation: StringName = &"TitleLabel") -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## A gold, letter-spaced line between two short gold rules (taglines,
## section titles).
static func ruled_label(text: String) -> HBoxContainer:
	var u := UiTheme.tuning()
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	var l := label(text, &"HintLabel", HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_color_override("font_color", u.color_gold)
	l.add_theme_font_override("font", UiTheme.button_font())
	for i in 3:
		if i == 1:
			row.add_child(l)
			continue
		var line := ColorRect.new()
		line.color = u.color_gold
		line.custom_minimum_size = u.ruled_line_size
		line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(line)
	return row


## Empty fixed-height gap in a VBox.
static func spacer(height: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = height
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func label(text: String, variation: StringName = &"", align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	if variation != &"":
		l.theme_type_variation = variation
	return l


## A PromptLabel showing `template` (and `key_template` on the keyboard).
static func prompt(template: String, variation: StringName = &"HintPrompt",
		align := HORIZONTAL_ALIGNMENT_CENTER, key_template := "") -> PromptLabel:
	var l := PromptLabel.new()
	l.theme_type_variation = variation
	l.horizontal_alignment = align
	l.template = template
	l.key_template = key_template
	return l


## A themed Button with press punch feedback. `on_press` may be an invalid
## Callable for disabled placeholders.
static func button(text: String, on_press: Callable = Callable(), disabled := false, sound := &"ui_confirm") -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = UiTheme.tuning().button_min_size
	b.disabled = disabled
	b.focus_mode = Control.FOCUS_NONE if disabled else Control.FOCUS_ALL
	b.pressed.connect(func() -> void:
		punch(b)
		Sfx.play(sound))
	if on_press.is_valid():
		b.pressed.connect(on_press)
	return b


static func selector(text: String, options: PackedStringArray, index := 0) -> OptionSelector:
	var s := OptionSelector.new()
	s.setup(text, options, index)
	s.custom_minimum_size = UiTheme.tuning().button_min_size
	return s


## VBox of controls with vertical focus neighbours that wrap top<->bottom.
static func vlist(items: Array, center := true) -> VBoxContainer:
	var box := VBoxContainer.new()
	if center:
		box.alignment = BoxContainer.ALIGNMENT_CENTER
	for c in items:
		if center and c is Control:
			(c as Control).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(c)
	link_vertical(box.get_children())
	return box


## Chain focus neighbours of the focusable controls in `items` (wrapping).
static func link_vertical(items: Array) -> void:
	var f: Array[Control] = []
	for c in items:
		if c is Control and (c as Control).focus_mode != Control.FOCUS_NONE and (c as Control).visible:
			f.append(c)
	for i in f.size():
		var prev := f[posmod(i - 1, f.size())]
		var next := f[posmod(i + 1, f.size())]
		f[i].focus_neighbor_top = f[i].get_path_to(prev)
		f[i].focus_neighbor_bottom = f[i].get_path_to(next)
		f[i].focus_previous = f[i].get_path_to(prev)
		f[i].focus_next = f[i].get_path_to(next)
		# Left/right stay on the same control (selectors use them to cycle).
		f[i].focus_neighbor_left = NodePath(".")
		f[i].focus_neighbor_right = NodePath(".")


## Grab focus on the first focusable control under `node` (deferred-safe).
static func focus_first(node: Node) -> void:
	var c := find_first_focusable(node)
	if c != null:
		c.grab_focus.call_deferred()


static func find_first_focusable(node: Node) -> Control:
	for child in node.get_children():
		if child is Control and child.visible:
			var ctl := child as Control
			if ctl.focus_mode == Control.FOCUS_ALL and not (ctl is BaseButton and (ctl as BaseButton).disabled):
				return ctl
			var deeper := find_first_focusable(ctl)
			if deeper != null:
				return deeper
	return null


## The click the engine makes from a touch, press or lift (a real mouse's
## device is 0). "<  value  >" rows swallow these and step on tap_step.
static func is_touch_click(event: InputEvent) -> bool:
	return event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and event.device == InputEvent.DEVICE_ID_EMULATION


## A tap's step on a "<  value  >" row `c`, given each of its touch clicks:
## on the lift, -1 when the finger came down on its left third, 1
## elsewhere, if it lifted on the row without travelling (a slide is a
## scroll or a change of mind: 0); 0 for the press and anything else (a
## real mouse keeps clicking as before, keys and pads use left / right).
static func tap_step(event: InputEvent, c: Control) -> int:
	if not is_touch_click(event):
		return 0
	var mb := event as InputEventMouseButton
	if mb.pressed:
		c.set_meta(TAP_META, mb.position)
		return 0
	if not c.has_meta(TAP_META):
		return 0
	var from: Vector2 = c.get_meta(TAP_META)
	c.remove_meta(TAP_META)
	var vp := c.get_viewport_rect().size if c.is_inside_tree() else c.size
	var reach := Tuning.touch.tap_travel * minf(vp.x, vp.y) / 100.0
	if mb.position.distance_to(from) >= reach or not Rect2(Vector2.ZERO, c.size).has_point(mb.position):
		return 0
	return -1 if from.x < c.size.x / 3.0 else 1


## Give the value row `row` (a Button: OptionSelector, NumberStepper) its
## "<" / ">" StepArrows at its two ends, inside its plate; `on_step(dir)`
## runs on a press. Returns [back, forward]. The row's text is centred
## between them, and its width is the row's to choose (its container's /
## custom_minimum_size): text that doesn't fit between the arrows steps its
## font down (fit_row_text).
static func add_step_arrows(row: Button, on_step: Callable) -> Array[StepArrow]:
	var out: Array[StepArrow] = []
	for d: int in [-1, 1]:
		var a := StepArrow.new(d)
		a.stepped.connect(on_step)
		row.add_child(a)
		out.append(a)
	row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var place := func() -> void:
		var u := UiTheme.tuning()
		var inset := u.step_arrow_inset + u.button_point
		for a in out:
			# The minimum shrinks too on a compact row, else it holds the full size.
			var s := Vector2(u.step_arrow_size.x,
					clampf(row.size.y - 2.0 * u.step_arrow_inset, 0.0, u.step_arrow_size.y))
			a.custom_minimum_size = s
			a.size = s
			var x := inset if a.dir < 0 else row.size.x - inset - s.x
			a.position = Vector2(x, (row.size.y - s.y) * 0.5).round()
			a.disabled = row.disabled
		fit_row_text(row)
	row.resized.connect(place)
	row.ready.connect(place)
	return out


## Fit a value row's text between its StepArrows: the theme's size when it
## fits, else a step smaller per pixel over, down to
## UiTuning.step_row_min_font (then the ellipsis).
static func fit_row_text(row: Button) -> void:
	if not row.is_inside_tree() or row.size.x <= 0.0 or row.has_meta(&"_fitting_row"):
		return
	row.set_meta(&"_fitting_row", true)
	var u := UiTheme.tuning()
	if not row.has_meta(&"_fit_row_managed"):
		row.set_meta(&"_fit_row_managed", true)
		if row.has_theme_font_size_override(&"font_size"):
			row.set_meta(&"_base_font_size", row.get_theme_font_size(&"font_size"))
	var base: int
	if row.has_meta(&"_base_font_size"):
		base = row.get_meta(&"_base_font_size")
	else:
		if row.has_theme_font_size_override(&"font_size"):
			row.remove_theme_font_size_override(&"font_size")
		base = row.get_theme_font_size(&"font_size")
	var room := row.size.x - 2.0 * row_text_inset()
	var font := row.get_theme_font(&"font")
	var fs := base
	while fs > u.step_row_min_font and font.get_string_size(row.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
		fs -= 1
	if fs == base and not row.has_meta(&"_base_font_size"):
		if row.has_theme_font_size_override(&"font_size"):
			row.remove_theme_font_size_override(&"font_size")
	elif not row.has_theme_font_size_override(&"font_size") or row.get_theme_font_size(&"font_size") != fs:
		row.add_theme_font_size_override(&"font_size", fs)
	row.remove_meta(&"_fitting_row")


## Where a value row's text starts and ends, from the row's sides: past the
## StepArrows.
static func row_text_inset() -> float:
	var u := UiTheme.tuning()
	return 2.0 * u.step_arrow_inset + u.button_point + u.step_arrow_size.x + u.step_row_text_gap


## Hide the Button's own (centred) text: draw_row_text draws it instead.
static func hide_own_text(row: Button) -> void:
	for c: StringName in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color",
			&"font_hover_pressed_color", &"font_disabled_color", &"font_outline_color"]:
		row.add_theme_color_override(c, Color.TRANSPARENT)


## A value row's text (from its _draw): the label at the left arrow, the
## value at the right one, so a column of rows reads down each side. The
## font size is fit_row_text's (label and value together fit the row).
static func draw_row_text(row: Button, label_text: String, value: String) -> void:
	var th := UiTheme.get_theme()
	var color := &"font_color"
	if row.disabled:
		color = &"font_disabled_color"
	elif row.has_focus() or row.get_draw_mode() in [BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED]:
		color = &"font_focus_color"
	elif row.is_hovered():
		color = &"font_hover_color"
	var c := th.get_color(color, &"Button")
	var value_c := UiTheme.tuning().color_gold_light if color == &"font_color" else c
	var font := row.get_theme_font(&"font")
	var fs := row.get_theme_font_size(&"font_size")
	var inset := row_text_inset()
	var room := maxf(row.size.x - 2.0 * inset, 0.0)
	var y := (row.size.y - font.get_height(fs)) * 0.5 + font.get_ascent(fs)
	var at := Vector2(inset, y)
	if label_text == "":
		row.draw_string(font, at, value, HORIZONTAL_ALIGNMENT_CENTER, room, fs, value_c)
		return
	# The smallest font still too wide: the label gives way (ellipsis), the value stays whole.
	var value_w := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var label_room := maxf(room - value_w - UiTheme.tuning().step_row_text_gap, 0.0)
	var line := TextLine.new()
	line.add_string(label_text, font, fs)
	line.width = label_room
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.draw(row.get_canvas_item(), Vector2(inset, y - line.get_line_ascent()), c)
	row.draw_string(font, at, value, HORIZONTAL_ALIGNMENT_RIGHT, room, fs, value_c)


## The rectangle TouchUi's Back button occupies on touch screens.
static func back_button_rect() -> Rect2:
	return Rect2(Tuning.touch.back_margin, Tuning.touch.back_min_size)


## Minimum header height below `top_margin` so the next row starts clear of
## TouchUi's Back button.
static func back_clearance_y(top_margin: float) -> float:
	var back := back_button_rect()
	return maxf(0.0, back.end.y - top_margin)


## Step `l`'s font size down from `max_font` to `min_font` until every line
## fits within `max_width` (leaving `max_font` when `max_width <= 0`).
static func fit_label_width(l: Label, max_width: float, max_font: int, min_font: int) -> void:
	if l == null:
		return
	var fs := max_font
	if max_width > 0.0:
		var font := l.get_theme_font(&"font")
		if font != null:
			var lines := l.text.split("\n")
			while fs > min_font:
				var widest := 0.0
				for line in lines:
					widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
				if widest <= max_width:
					break
				fs -= 1
	l.add_theme_font_size_override(&"font_size", fs)


## Fit a `ruled_label` HBox ([line, label, line]) inside `max_width` by
## shrinking the gold rules first, then stepping the label's font down.
static func fit_ruled_label(row: HBoxContainer, max_width: float) -> void:
	if row == null or row.get_child_count() < 3 or max_width <= 0.0:
		return
	var u := UiTheme.tuning()
	var left_line := row.get_child(0) as ColorRect
	var l := row.get_child(1) as Label
	var right_line := row.get_child(2) as ColorRect
	if left_line == null or l == null or right_line == null:
		return
	var sep := row.get_theme_constant(&"separation")
	var font := l.get_theme_font(&"font")
	var fs := u.font_hint
	var text_w := font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x if font != null else 0.0
	var line_w := clampf((max_width - text_w - 2.0 * sep) * 0.5, 0.0, u.ruled_line_size.x)
	if line_w < u.ruled_line_min_width:
		line_w = 0.0
	left_line.visible = line_w > 0.0
	right_line.visible = line_w > 0.0
	left_line.custom_minimum_size.x = line_w
	right_line.custom_minimum_size.x = line_w
	if line_w <= 0.0:
		fit_label_width(l, max_width, fs, u.ruled_label_min_font)
	elif l.has_theme_font_size_override(&"font_size"):
		l.remove_theme_font_size_override(&"font_size")


## A screen's top title (under a settings_margin_portrait top margin
## upright) at the theme's size, or upright, where TouchUi's Back shares the
## top-left corner of a narrow screen, at UiTuning.title_font_portrait (or
## smaller to clear Back / fit `max_width`) and as tall as that corner, so
## what follows starts below the button.
static func fit_title(l: Label, portrait: bool, max_width := 0.0) -> void:
	var u := UiTheme.tuning()
	if portrait:
		var fs := u.title_font_portrait
		if max_width > 0.0:
			fit_label_width(l, max_width, fs, u.main_menu_title_min_font)
		else:
			l.add_theme_font_size_override(&"font_size", fs)
		l.custom_minimum_size.y = back_clearance_y(u.settings_margin_portrait.y)
	else:
		l.custom_minimum_size.y = 0.0
		if max_width > 0.0:
			fit_label_width(l, max_width, u.font_title, u.main_menu_title_min_font)
		elif l.has_theme_font_size_override(&"font_size"):
			l.remove_theme_font_size_override(&"font_size")


## A flat tab button (screen tabs, page tabs) with its plate's padding
## (`slim` = false) or a slim one (upright: the tabs share a narrow screen).
static func set_slim_tab(b: Button, slim: bool) -> void:
	for st: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"]:
		if slim:
			var box := StyleBoxEmpty.new()
			box.content_margin_left = UiTheme.tuning().tab_slim_padding
			box.content_margin_right = UiTheme.tuning().tab_slim_padding
			b.add_theme_stylebox_override(st, box)
		elif b.has_theme_stylebox_override(st):
			b.remove_theme_stylebox_override(st)


## Quick scale punch for press feedback.
static func punch(c: Control) -> void:
	if not c.is_inside_tree():
		return
	var u := UiTheme.tuning()
	c.pivot_offset = c.size * 0.5
	var tw := c.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(c, "scale", Vector2.ONE * u.press_punch_scale, u.press_punch_time * 0.4)
	tw.tween_property(c, "scale", Vector2.ONE, u.press_punch_time * 0.6) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Centered container filling the screen with `child` inside.
static func centered(child: Control) -> CenterContainer:
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.add_child(child)
	return cc


## CharacterRegistry is loaded dynamically so the menus keep working (with a
## fallback roster) even while gameplay scripts are mid-refactor.
const CHARACTER_REGISTRY_PATH := "res://gameplay/characters/character_registry.gd"
const FALLBACK_CHARACTER := &"brawler"


static func _registry() -> Script:
	var s := load(CHARACTER_REGISTRY_PATH) as Script
	return s if s != null and s.can_instantiate() else null


static func _registry_has(s: Script, method: String) -> bool:
	for m in s.get_script_method_list():
		if m["name"] == method:
			return true
	return false


static func character_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	var s := _registry()
	if s != null:
		var method := "playable_ids" if _registry_has(s, "playable_ids") else ("ids" if _registry_has(s, "ids") else "")
		if method != "":
			for id in s.call(method):
				out.append(StringName(id))
	if out.is_empty():
		out.append(FALLBACK_CHARACTER)
	return out


## Display name for a character id; uses CharacterRegistry.display_name(id)
## when that API exists, else a capitalized id.
static func character_name(id: StringName) -> String:
	var s := _registry()
	if s != null and _registry_has(s, "display_name"):
		return str(s.call("display_name", id))
	return String(id).capitalize()


static func round_time_label(seconds: int) -> String:
	return "∞" if seconds <= 0 else str(seconds)


static func device_label(device_kind: int, device_id: int, slot: int) -> String:
	if device_kind == Bindings.Kind.KEYBOARD:
		return "Keyboard (%s)" % ["WASD layout" if slot == 0 else "Arrows layout"]
	if device_kind == Bindings.Kind.TOUCH:
		return "Touch screen"
	var n := Input.get_joy_name(device_id)
	return n if n != "" else "Gamepad %d" % (device_id + 1)
