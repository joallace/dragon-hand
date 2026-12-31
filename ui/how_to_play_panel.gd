class_name HowToPlayPanel
extends Control
## Modal "How to play" overlay listing the controls (P1's bindings, as
## button glyphs for the device on screen; see Prompts). Emits `closed` and
## frees itself on ui_cancel / Back.

signal closed

## [action, pad template, keyboard template ("" = the same), touch screen
## (the on-screen controls' names, TouchControls)].
const ROWS := [
	["Move", "{lstick} / {dpad}", "{@MOVE_FORWARD}{@MOVE_LEFT}{@MOVE_BACK}{@MOVE_RIGHT}",
		"The stick under your left thumb (it appears where you touch)"],
	["Dodge (God Hand style)", "{rstick} flick", "{@DODGE_FORWARD}{@DODGE_LEFT}{@DODGE_BACK}{@DODGE_RIGHT}",
		"Swipe in the open space: up ducks, sideways sways, down backflips"],
	["Light / Heavy attack", "{@LIGHT} / {@HEAVY}", "", "Light / Heavy (hold to charge)"],
	["Ki Blast", "{@HEAVY} at range", "", "Heavy at range"],
	["Jump", "{@JUMP}", "", "Jump"],
	["Jump attacks (blast / special too)", "{@JUMP}, then {@LIGHT} / {@HEAVY} / {@CHARGE} + {@HEAVY}", "",
		"Jump, then Light / Heavy / Special"],
	["Duck kick", "{rstick_up} + {@HEAVY}", "{@DODGE_FORWARD} + {@HEAVY}", "Swipe up, then Heavy"],
	["Guard (Fwd: high, Back: low)", "{@GUARD}", "", "Guard (hold)"],
	["Deflect a ki blast", "{@GUARD} just before it hits", "", "Guard just before it hits"],
	["Teleport (timed guard)", "{@GUARD} on hit / just before one", "", "Guard on hit / just before one"],
	["Charge Ki", "{@CHARGE} (hold)", "", "Ki (hold)"],
	["Special (Fwd: Super 1, Back: Ultimate)", "{@CHARGE} + {@HEAVY}", "",
		"Special (its ring is your ki), or slide from Ki onto Heavy"],
	["Throw (break: guard)", "{@THROW}", "", "Throw"],
	["Taunt (gains ki)", "{@TAUNT}", "", "Taunt"],
	["Target / cycle lock", "{@TARGET} (tap)", "", "Tap the enemy, or tap Target"],
	["Free roam on/off (Stick: turn / walk, God Hand camera)", "{@TARGET} (hold)", "", "Hold Target"],
	["Turn around (in free roam)", "{@TARGET} (tap)", "", "Tap Target"],
	["Revive a downed ally (co-op)", "Tap {@TAUNT} near them", "", "Tap Taunt near them"],
	["Dash", "{lstick_up} twice", "{@MOVE_FORWARD} {@MOVE_FORWARD}",
		"Push the stick past its rim, forward (or forward twice)"],
	["Pause", "{@PAUSE}", "", "The pause chip under the timer"],
]
## Slide from one button to the next: Guard and Ki stay held.
const TOUCH_NOTE := "Touch: a button acts the moment your thumb lands. Slide onto a neighbour to press it too: Guard and Ki stay held while you slide (Ki, then Heavy = special; Guard, then Light with the stick forward = counter)."

## "Online" section, per backend (PlatformCaps): room codes, direct IP (%d =
## Tuning.net.default_port), then lines for both.
const ONLINE_LINES_CODES := [
	"Host: in the lobby (Play), press {options} for the options and open a room to get a room code. Share it (Copy on the same screen; in a browser it copies an invite link that joins in one click).",
	"Others pick Join online and type the code. No port forwarding needed.",
	"In a browser, keep the game's tab in front during a match: a hidden tab pauses the match for everyone.",
]
const ONLINE_LINES_DIRECT := [
	"Direct IP: open the room with the lobby's Direct IP option. Others pick Join online and type your address.",
	"Your UDP port %d must be reachable. UPnP is tried automatically; if it fails, forward the port on your router, or play over LAN or a VPN such as Tailscale or ZeroTier.",
	"Windows shows a firewall prompt the first time you host: allow it.",
]
const ONLINE_LINES_COMMON := [
	"The host picks the game in the lobby: Versus (1 on 1) or Co-op (everyone against CPU enemies; a CPU ally can take a free place).",
	"Your profile name and input delay are in Settings > Online.",
]


## The Online section's lines for this platform's backends.
static func online_lines() -> Array[String]:
	var out: Array[String] = []
	if PlatformCaps.room_codes():
		out.append_array(ONLINE_LINES_CODES)
	if PlatformCaps.direct_ip():
		var direct: Array = ONLINE_LINES_DIRECT.duplicate()
		if not PlatformCaps.room_codes():
			direct[0] = "Host: open a room from the lobby (Play > Open online). Others pick Join online and type your address."
		for line: String in direct:
			out.append(line % Tuning.net.default_port if line.contains("%d") else line)
	out.append_array(ONLINE_LINES_COMMON)
	return out


var _scroll: ScrollContainer
var _grid: GridContainer
## Scrolled content: the controls grid, then the Online section (only
## where online play exists).
var _content: VBoxContainer
var _col: VBoxContainer
var _panel: PanelContainer
var _back_btn: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.get_theme()
	var u := UiTheme.tuning()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	_panel = PanelContainer.new()
	_col = VBoxContainer.new()
	_panel.add_child(_col)
	_col.add_child(MenuHelpers.title("HOW TO PLAY", &"HeaderLabel"))
	# Only the controls grid scrolls; title, tip and Back stay put. Back keeps
	# focus: ui_up / ui_down, the right stick and the mouse wheel scroll.
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_col.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", u.how_to_grid_separation.x)
	_grid.add_theme_constant_override("v_separation", u.how_to_grid_separation.y)
	var action_head := MenuHelpers.label("Action")
	action_head.add_theme_color_override("font_color", u.color_gold)
	_grid.add_child(action_head)
	var device_head := MenuHelpers.prompt("Gamepad", &"PromptText", HORIZONTAL_ALIGNMENT_LEFT, "Keyboard (P1)")
	device_head.touch_template = "Touch screen"
	device_head.set_color(u.color_gold)
	_grid.add_child(device_head)
	for r in ROWS:
		_grid.add_child(MenuHelpers.label(r[0]))
		var how := MenuHelpers.prompt(r[1], &"HintPrompt", HORIZONTAL_ALIGNMENT_LEFT, r[2])
		how.touch_template = r[3]
		_grid.add_child(how)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(_grid)
	# Touch: the slide rules, for whoever plays on the touch screen.
	var note := MenuHelpers.label(TOUCH_NOTE, &"HintLabel")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.visible = Prompts.touch_active()
	_content.add_child(note)
	if Net.online_available():
		var online := MenuHelpers.label("Online")
		online.add_theme_color_override("font_color", u.color_gold)
		_content.add_child(online)
		for line in online_lines():
			var l := MenuHelpers.prompt(line, &"HintPrompt", HORIZONTAL_ALIGNMENT_LEFT)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_content.add_child(l)
	_scroll.add_child(_content)
	var tip := MenuHelpers.label("Land hits to build ki. Read the attack, %s to slip it, punish!"
			% ("swipe" if Prompts.touch_active() else "flick the right stick"),
			&"HintLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_col.add_child(tip)
	_back_btn = MenuHelpers.button("Back", close)
	_back_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_col.add_child(_back_btn)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(MenuHelpers.centered(_panel))
	resized.connect(_fit)
	_content.minimum_size_changed.connect(_fit)
	# Upright (a narrow phone screen): one column, each action over how to
	# do it, wrapped to the screen's width.
	MenuHelpers.follow_orientation(self, func(portrait: bool) -> void:
		_portrait = portrait
		_grid.columns = 1 if portrait else 2
		for c in _grid.get_children():
			(c as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL if portrait else Control.SIZE_FILL
			c.set(&"autowrap_mode", TextServer.AUTOWRAP_WORD_SMART if portrait else TextServer.AUTOWRAP_OFF)
		# One column: the device's heading alone heads it.
		(_grid.get_child(0) as Control).visible = not portrait
		_fit())
	_back_btn.grab_focus.call_deferred()


var _portrait := false


## Size the scroll area to the whole grid, or to what is left of the screen
## (minus margins and the panel's fixed parts) when the grid is taller.
## Upright the grid wraps, so it takes the screen's width.
func _fit() -> void:
	if _scroll == null:
		return
	var u := UiTheme.tuning()
	var margin := u.how_to_margin_portrait if _portrait else u.how_to_margin
	var view_h := size.y if size.y > 0.0 else get_viewport_rect().size.y
	var view_w := size.x if size.x > 0.0 else get_viewport_rect().size.x
	# Keep the grid's width plus room for the scrollbar, bounded by the screen.
	var bar_w := _scroll.get_v_scroll_bar().get_combined_minimum_size().x
	var panel_extra := _panel.get_combined_minimum_size().x - _col.get_combined_minimum_size().x
	var room := maxf(view_w - 2.0 * margin.x - panel_extra, 0.0)
	if _back_btn != null:
		_back_btn.custom_minimum_size.x = minf(u.button_min_size.x, room)
	_scroll.custom_minimum_size.x = room if _portrait else minf(_grid.get_combined_minimum_size().x + bar_w, room)
	_scroll.custom_minimum_size.y = 0.0
	var fixed := _panel.get_combined_minimum_size().y - _scroll.get_combined_minimum_size().y
	var grid_h := _content.get_combined_minimum_size().y
	_scroll.custom_minimum_size.y = clampf(grid_h, 0.0, maxf(view_h - 2.0 * margin.y - fixed, 0.0))


## Scroll the controls list by `steps` ui steps (negative = up).
func scroll_by(steps: float) -> void:
	_scroll.scroll_vertical = roundi(_scroll.scroll_vertical + steps * UiTheme.tuning().how_to_scroll_step)


func _process(delta: float) -> void:
	var u := UiTheme.tuning()
	var axis := 0.0
	for device in Input.get_connected_joypads():
		var v := Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y)
		if absf(v) > absf(axis):
			axis = v
	if absf(axis) >= u.how_to_stick_deadzone:
		_scroll.scroll_vertical = roundi(_scroll.scroll_vertical + axis * u.how_to_stick_scroll_speed * delta)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_down", true):
		get_viewport().set_input_as_handled()
		scroll_by(1)
	elif event.is_action_pressed("ui_up", true):
		get_viewport().set_input_as_handled()
		scroll_by(-1)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		Sfx.play(&"ui_back")
		close()


func close() -> void:
	closed.emit()
	queue_free()
