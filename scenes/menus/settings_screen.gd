class_name SettingsScreen
extends Control
## Settings hub: tabs Graphics / Audio / Controls / Online, switched with
## LB/RB on any pad or Q/E / PageUp/PageDown on a keyboard (or by clicking a
## tab). Each tab is a page (SettingsPage contract; Controls is the
## embedded ControlsScreen) that edits and saves its own settings:
## Settings.video (user://video.cfg), Settings.audio (user://audio.cfg),
## Bindings (user://controls.cfg), Net.settings (user://online.cfg).
##
## The status line shows the focused row's help or the page's last message.
## ui_cancel / Back leaves (main menu, or `closed` as an overlay) unless the
## page still needs the player: rebinding, typing, a prompt, or a staged
## display change (which is applied and confirmed first).
##
## Overlay use (pause menu; works while the tree is paused):
##   var s := SettingsScreen.open_overlay(self, layer, true)
##   s.closed.connect(_on_settings_closed)
## `in_match` locks the Online page's session settings.
##
## Without online play (Net.online_available() false: web) there is no
## Online tab and `online` stays null.

signal closed

const SCENE_PATH := "res://scenes/menus/settings_screen.tscn"
enum Tab { GRAPHICS, AUDIO, CONTROLS, ONLINE }
const HINT := "{tab_prev}/{tab_next} tabs     {accept} select     {back} back"

## Back emits `closed` and frees this node instead of going to the main menu.
var as_overlay := false
## Opened during a match (Online page read-only).
var in_match := false
var initial_tab: int = Tab.GRAPHICS

var graphics: GraphicsPage
var audio: AudioPage
var controls: ControlsScreen
## null when this platform has no online play.
var online: OnlinePage
## Pages in tab order.
var pages: Array[Control] = []
var tab_buttons: Array[Button] = []
var current := -1
var status: Label
var _col: VBoxContainer
var _title_label: Label
var _tab_bar: HBoxContainer
var _portrait := false
var _message := ""
var _message_error := false


## Instantiate as an overlay on its own CanvasLayer under `parent`.
static func open_overlay(parent: Node, layer: int = 100, p_in_match := true) -> SettingsScreen:
	var cl := CanvasLayer.new()
	cl.name = "SettingsOverlay"
	cl.layer = layer
	cl.process_mode = Node.PROCESS_MODE_ALWAYS
	var s: SettingsScreen = (load(SCENE_PATH) as PackedScene).instantiate()
	s.as_overlay = true
	s.in_match = p_in_match
	cl.add_child(s)
	s.tree_exited.connect(cl.queue_free)
	parent.add_child(cl)
	return s


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	var u := UiTheme.tuning()
	MenuHelpers.setup_screen(self)
	if as_overlay:
		var dim := ColorRect.new()
		dim.color = Tuning.hud.pause_dim_color
		dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(dim)
	else:
		add_child(AnimatedBackground.new())

	var col := VBoxContainer.new()
	_col = col
	col.add_theme_constant_override("separation", u.settings_separation)
	add_child(col)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var title_label := MenuHelpers.title("SETTINGS")
	_title_label = title_label
	col.add_child(title_label)

	graphics = GraphicsPage.new()
	audio = AudioPage.new()
	controls = (load(ControlsScreen.SCENE_PATH) as PackedScene).instantiate()
	controls.embedded = true
	controls.in_match = in_match
	pages = [graphics, audio, controls]
	if Net.online_available():
		online = OnlinePage.new()
		online.locked = in_match
		pages.append(online)

	var bar := HBoxContainer.new()
	_tab_bar = bar
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", u.settings_tab_separation)
	bar.add_child(MenuHelpers.prompt("{tab_prev}", &"PromptText"))
	for i in pages.size():
		var b := Button.new()
		b.text = str(pages[i].get("title"))
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", u.settings_tab_font)
		b.pressed.connect(func() -> void: select_tab(i))
		bar.add_child(b)
		tab_buttons.append(b)
	bar.add_child(MenuHelpers.prompt("{tab_next}", &"PromptText"))
	col.add_child(bar)

	var area := Control.new()
	area.name = "Pages"
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	area.clip_contents = true
	col.add_child(area)
	for p in pages:
		area.add_child(p)
		p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		p.visible = false
		if p.has_signal(&"status"):
			p.connect(&"status", _on_page_status)

	status = MenuHelpers.label("", &"HintLabel", HORIZONTAL_ALIGNMENT_CENTER)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(status)
	var hint := MenuHelpers.prompt(HINT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(hint)
	# Upright (a narrow phone screen): slim margins and smaller tabs.
	resized.connect(_fit_chrome)
	Settings.video_applied.connect(_fit_chrome)
	MenuHelpers.follow_orientation(self, func(portrait: bool) -> void:
		_portrait = portrait
		for b in tab_buttons:
			MenuHelpers.set_slim_tab(b, portrait)
		_fit_chrome())

	get_viewport().gui_focus_changed.connect(_on_focus_changed)
	select_tab(initial_tab)


func _exit_tree() -> void:
	if Settings.video_applied.is_connected(_fit_chrome):
		Settings.video_applied.disconnect(_fit_chrome)


func _fit_chrome() -> void:
	if _col == null or not is_inside_tree():
		return
	var u := UiTheme.tuning()
	var m := u.settings_margin_portrait if _portrait else u.settings_margin
	_col.offset_left = m.x
	_col.offset_right = -m.x
	_col.offset_top = m.y
	_col.offset_bottom = -m.y
	var avail_w := maxf(size.x - 2.0 * m.x, 0.0)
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
	var sep := u.settings_tab_separation_portrait if _portrait else u.settings_tab_separation
	var fs := u.settings_tab_font_portrait if _portrait else u.settings_tab_font
	_tab_bar.add_theme_constant_override("separation", sep)
	for b in tab_buttons:
		b.add_theme_font_size_override("font_size", fs)
	if _portrait and avail_w > 0.0:
		while fs > u.settings_tab_min_font and _tab_bar.get_combined_minimum_size().x > avail_w:
			if sep > u.join_touch_button_gap:
				sep = u.join_touch_button_gap
				_tab_bar.add_theme_constant_override("separation", sep)
			else:
				fs -= 1
				for b in tab_buttons:
					b.add_theme_font_size_override("font_size", fs)


func page() -> Control:
	return pages[current]


## Show tab `i` (wraps). Stays put while the current page still needs the
## player (e.g. a display change awaiting confirmation).
func select_tab(i: int) -> void:
	i = posmod(i, pages.size())
	if i == current:
		return
	if current >= 0:
		var old := page()
		if old.call(&"is_busy") or old.call(&"flush"):
			return
		old.call(&"on_close")
		old.visible = false
	current = i
	page().visible = true
	var u := UiTheme.tuning()
	for j in tab_buttons.size():
		tab_buttons[j].add_theme_color_override("font_color", u.color_focus if j == i else u.color_text_dim)
	_message = ""
	_refresh_status()
	page().call(&"focus_first")


## Leave the hub, saving every page; waits while a page needs the player.
func back() -> void:
	var p := page()
	if p.call(&"is_busy") or p.call(&"flush"):
		return
	for pg in pages:
		pg.call(&"on_close")
	if as_overlay:
		closed.emit()
		queue_free()
	else:
		Game.goto(Game.SCENE_MAIN_MENU)


func _unhandled_input(event: InputEvent) -> void:
	if current < 0 or page().call(&"is_busy"):
		return
	var dir := tab_direction(event)
	if dir != 0:
		get_viewport().set_input_as_handled()
		Sfx.play(&"ui_move")
		select_tab(current + dir)
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		Sfx.play(&"ui_back")
		back()
	elif get_viewport().gui_get_focus_owner() == null and (
			event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down")):
		get_viewport().set_input_as_handled()
		page().call(&"focus_first")


## -1 / +1 for a previous / next tab press (LB/RB on any pad, Q/E or
## PageUp/PageDown), else 0.
static func tab_direction(event: InputEvent) -> int:
	if event is InputEventJoypadButton and event.pressed:
		match (event as InputEventJoypadButton).button_index:
			JOY_BUTTON_LEFT_SHOULDER:
				return -1
			JOY_BUTTON_RIGHT_SHOULDER:
				return 1
	elif event is InputEventKey and event.pressed and not event.is_echo():
		match (event as InputEventKey).keycode:
			KEY_Q, KEY_PAGEUP:
				return -1
			KEY_E, KEY_PAGEDOWN:
				return 1
	return 0


func _on_page_status(text: String, error: bool) -> void:
	_message = text
	_message_error = error
	_refresh_status()


func _on_focus_changed(_c: Control) -> void:
	if not _message_error:
		_message = ""
	_refresh_status()


func _refresh_status() -> void:
	var u := UiTheme.tuning()
	var text := _message
	if text.is_empty():
		var f := get_viewport().gui_get_focus_owner()
		if f != null and is_ancestor_of(f) and f.has_meta(&"help"):
			text = str(f.get_meta(&"help"))
	status.text = text
	status.add_theme_color_override("font_color", u.color_error if _message_error and not _message.is_empty()
			else u.color_text_dim)
