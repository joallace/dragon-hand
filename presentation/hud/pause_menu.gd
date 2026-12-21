class_name PauseMenu
extends CanvasLayer
## In-match pause overlay. Opens on MatchDirector.pause_requested: sets
## director.paused (and pauses the tree so visuals freeze too). Navigable
## with any joypad / keyboard through the default ui_* actions.
## Resume: Resume button, ui_cancel, or pressing any local player's Pause
## binding again (the director doesn't poll inputs while paused, so this menu
## polls the bindings itself). The subtitle names who paused; offline matches
## add "Restart Run" (co-op) / "Restart Match" (versus): same config, fresh
## match scene; and "Change Setup", the results screen's button: back to the
## lobby in the match's mode with the same players seated (Lobby.prepare_return).
##
## Online (`setup_online(driver)`, docs/SPEC_online.md §10.3): the sim never
## pauses. The menu opens / closes on the driver's `pause_pressed` (a local
## PAUSE edge), sets `driver.local_paused` (local slots send neutral frames)
## and tells the room (`{"op": "pause"}`: the "⏸ <name>" tag on the other
## peers). Items: Resume, Settings, Net Stats (debug overlay, saved in
## Net.settings), Forfeit (versus) / Leave Run (co-op) and Quit to Menu (leaves the session).

const LAYER := 50
const UI_THEME_PATH := "res://ui/theme/ui_theme.gd"

var director: MatchDirector
## Online only: the match's RollbackDriver (null offline).
var driver: RollbackDriver
var is_open := false
## Scene changes go through this when set (tests); else Game.goto.
var navigate: Callable
## The scene path the menu left for ("" until then).
var went_to := ""

var _root: Control
var _dim: ColorRect
var _panel: Control
var _subtitle: Label
var _box: VBoxContainer
var _net_stats_button: Button
var _buttons: Array[Button] = []
## The open settings overlay (its CanvasLayer), if any.
var _controls_overlay: Node
var _pause_held: Dictionary = {}  # slot -> bool (previous frame)


func _init() -> void:
	name = "PauseMenu"
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS


func setup(p_director: MatchDirector) -> void:
	director = p_director
	director.pause_requested.connect(open)
	director.fighters_spawned.connect(_on_fighters_spawned.unbind(1))
	_build()
	visible = false


func _build() -> void:
	var root := Control.new()
	_root = root
	root.name = "Root"
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var th := _load_theme()
	if th != null:
		root.theme = th

	_dim = ColorRect.new()
	_dim.color = Tuning.hud.pause_dim_color
	root.add_child(_dim)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = center

	var box := VBoxContainer.new()
	_box = box
	box.add_theme_constant_override("separation", 14)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(box)

	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.theme_type_variation = &"TitleLabel"
	box.add_child(title)

	_subtitle = Label.new()
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_subtitle)

	_add_button(box, "Resume", resume)
	_add_button(box, "Settings", _open_settings)
	_add_button(box, "Change Setup", _change_setup)  # offline; setup_online rebuilds
	_add_button(box, "Quit to Menu", _quit)
	_wire_focus()
	root.resized.connect(_fit_buttons)
	_fit_buttons.call_deferred()


func _fit_buttons() -> void:
	if not is_instance_valid(_root) or _root.size.x <= 0.0:
		return
	var u := UiTheme.tuning()
	var w := minf(u.pause_button_width, maxf(_root.size.x - 2.0 * u.settings_margin_portrait.x, 0.0))
	for b in _buttons:
		b.custom_minimum_size.x = w


## Offline matches get a restart under Resume: "Restart Run" in co-op,
## "Restart Match" in versus (the config is only known once the director has
## set up, after this menu's setup; once only: fighters spawn again in co-op).
func _on_fighters_spawned() -> void:
	if driver != null or director.config == null or _buttons.size() < 1 \
			or _buttons.any(func(b: Button) -> bool: return b.pressed.is_connected(_restart)):
		return
	var box := _buttons[0].get_parent()
	if director.config.story != null:
		_story_items()
		return
	var coop := director.config.mode == MatchConfig.Mode.COOP
	_add_button(box, "Restart Run" if coop else "Restart Match", _restart)
	var b: Button = _buttons.pop_back()
	_buttons.insert(1, b)
	box.move_child(b, _buttons[0].get_index() + 1)
	_wire_focus()
	_fit_buttons()


## A story stage (docs/SPEC_story.md §11): no restart (no retrying a stage
## for free) and no setup to change; leaving the stage abandons the run,
## after a confirmation.
func _story_items() -> void:
	for b in _buttons.duplicate():
		if b.pressed.is_connected(_change_setup):
			_buttons.erase(b)
			b.get_parent().remove_child(b)
			b.queue_free()
		elif b.pressed.is_connected(_quit):
			b.text = "Abandon Run"
			b.pressed.disconnect(_quit)
			b.pressed.connect(_ask_abandon_run)
	_wire_focus()


## Pressed in a story stage: confirm, then the run is lost and we leave.
func _ask_abandon_run() -> void:
	var root := get_node_or_null(^"Root")
	var p := ConfirmPrompt.open(root if root != null else self, "Abandon this run?", "Abandon", "Keep playing")
	p.resolved.connect(func(yes: bool) -> void:
		if not yes:
			return
		if Game.story_run != null:
			Game.story_run.abandon()
			StorySave.save(Game.story_run)  # an ended run deletes the file
		_quit())


## Online: the sim never pauses, so open on the driver's local PAUSE edges
## instead of the director's pause_requested, and swap in the online items.
## Call after driver.start() (the config decides Forfeit).
func setup_online(p_driver: RollbackDriver) -> void:
	driver = p_driver
	if director.pause_requested.is_connected(open):
		director.pause_requested.disconnect(open)
	driver.pause_pressed.connect(_on_pause_pressed)
	for b in _buttons:
		_box.remove_child(b)
		b.queue_free()
	_buttons.clear()
	_add_button(_box, "Resume", resume)
	_add_button(_box, "Settings", _open_settings)
	_add_button(_box, "Net Stats", _toggle_net_stats)
	_net_stats_button = _buttons.back()
	_refresh_net_stats_text()
	if director.config != null and director.config.mode != MatchConfig.Mode.COOP:
		_add_button(_box, "Forfeit", _forfeit)
	elif director.config != null:
		_add_button(_box, "Leave Run", _leave_run)
	_add_button(_box, "Quit to Menu", _quit)
	_wire_focus()
	_fit_buttons()


func _wire_focus() -> void:
	for i in _buttons.size():
		var b := _buttons[i]
		var prev := _buttons[(i - 1 + _buttons.size()) % _buttons.size()]
		var next := _buttons[(i + 1) % _buttons.size()]
		b.focus_neighbor_top = b.get_path_to(prev)
		b.focus_neighbor_bottom = b.get_path_to(next)
		b.focus_previous = b.focus_neighbor_top
		b.focus_next = b.focus_neighbor_bottom


func _add_button(box: Container, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.name = text.replace(" ", "")
	b.text = text
	b.custom_minimum_size = Vector2(380, 56)
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(cb)
	box.add_child(b)
	_buttons.append(b)


func _load_theme() -> Theme:
	if not ResourceLoader.exists(UI_THEME_PATH):
		return null
	var script: Script = load(UI_THEME_PATH)
	var th: Variant = script.call("get_theme") if script != null else null
	return th as Theme if th is Theme else null


# --- open / close ---------------------------------------------------------------

func open(slot: int) -> void:
	if is_open or director == null:
		return
	is_open = true
	if driver != null:
		driver.local_paused = true
		_room_pause(true)
	else:
		director.paused = true
		get_tree().paused = true
	visible = true
	Sfx.play(&"pause")
	var tag := director.config.player_tag(slot) if director.config != null else "P%d" % (slot + 1)
	_subtitle.text = Tuning.hud.text_online_paused % tag if driver != null else "%s paused" % tag
	# The press that opened us must not immediately resume.
	_pause_held = _sample_pause_buttons()
	_buttons[0].grab_focus.call_deferred()


func resume() -> void:
	if not is_open:
		return
	_close_controls()
	is_open = false
	visible = false
	if driver != null:
		driver.local_paused = false
		_room_pause(false)
		return
	get_tree().paused = false
	if director != null:
		director.paused = false


func _quit() -> void:
	is_open = false
	if driver != null:
		# Leaving is a disconnect: the host forfeits / CPU-takes-over our slots.
		Net.end_with_message("")
		return
	_goto(Game.SCENE_MAIN_MENU)


## Offline only: the results screen's Change Setup, mid-match.
func _change_setup() -> void:
	is_open = false
	Lobby.prepare_return(director.config if director != null else null)
	_goto(Game.SCENE_LOBBY)


func _goto(path: String) -> void:
	went_to = path
	if navigate.is_valid():
		navigate.call(path)
	else:
		Game.goto(path)


# --- online ----------------------------------------------------------------------

## A local PAUSE edge (online): toggles the overlay.
func _on_pause_pressed(slot: int) -> void:
	if not is_open:
		open(slot)
	elif not _controls_open():
		resume()


func _room_pause(on: bool) -> void:
	if Net.room != null:
		Net.room.request({"op": OnlineRoom.OP_PAUSE, "on": on})


func _forfeit() -> void:
	if Net.room != null:
		Net.room.request({"op": OnlineRoom.OP_FORFEIT})
	resume()


## Co-op: this machine's slots become CPUs (like a disconnect) and the
## run goes on; we stay to watch.
func _leave_run() -> void:
	if Net.room != null:
		Net.room.request({"op": OnlineRoom.OP_LEAVE_RUN})
	resume()


func _toggle_net_stats() -> void:
	Net.settings.net_overlay = not Net.settings.net_overlay
	Net.settings.save()
	_refresh_net_stats_text()


func _refresh_net_stats_text() -> void:
	if _net_stats_button != null:
		_net_stats_button.text = "Net Stats: %s" % ("On" if Net.settings.net_overlay else "Off")


## Offline: the match restarts in place (Game.restart_match), so the menu
## closes for real (hidden, sim and tree unpaused) first.
func _restart() -> void:
	resume()
	Game.restart_match()


func _open_settings() -> void:
	var settings := SettingsScreen.open_overlay(self, LAYER + 1, true)
	_controls_overlay = settings.get_parent()
	settings.closed.connect(_on_controls_closed)
	settings.tree_exited.connect(_on_controls_closed)
	_panel.visible = false


func _on_controls_closed() -> void:
	if _controls_overlay != null and is_instance_valid(_controls_overlay):
		_controls_overlay.queue_free()
	_controls_overlay = null
	_panel.visible = true
	if is_open:
		_pause_held = _sample_pause_buttons()
		_buttons[0].grab_focus.call_deferred()


func _close_controls() -> void:
	if _controls_overlay != null and is_instance_valid(_controls_overlay):
		_controls_overlay.queue_free()
	_controls_overlay = null
	_panel.visible = true


func _controls_open() -> bool:
	return _controls_overlay != null and is_instance_valid(_controls_overlay)


# --- input ---------------------------------------------------------------------

func _process(_delta: float) -> void:
	if driver != null:
		# Online the driver's pause_pressed toggles (the sim samples PAUSE).
		if is_open:
			_refresh_net_stats_text()  # F3 toggles the setting too
		return
	if not is_open or _controls_open():
		return
	var now := _sample_pause_buttons()
	for slot: int in now:
		if now[slot] and not _pause_held.get(slot, false):
			resume()
			return
	_pause_held = now


func _unhandled_input(event: InputEvent) -> void:
	if not is_open or _controls_open():
		return
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		Sfx.play(&"ui_back")
		resume()


## slot -> is that local player's Pause binding held right now.
func _sample_pause_buttons() -> Dictionary:
	var out := {}
	if director == null or director.config == null:
		return out
	for p in director.config.players:
		if p.input_kind != PlayerSlotConfig.InputKind.LOCAL:
			continue
		var profile := director.config.binding_profile(p.slot)
		var b: Dictionary = Bindings.get_binding(profile, p.device_kind, "PAUSE")
		out[p.slot] = Bindings.is_binding_active(b, p.device_id, 0.5)
	return out
