extends Node
## Autoload "PadSetup": opens the controller setup (PadSetupScreen) on web.
## A pad nothing recognized (WebGamepads.needs_setup: not the browser, not a
## built-in layout, no setup of the player's) opens it the first time it
## presses a button, outside matches and the loading curtain. Cancelling it
## doesn't ask again for that pad model this session; Settings > Controls
## opens it any time (open()). Presentation only: the sim never sees it.

## Pad keys (WebPadsJs) whose automatic setup was cancelled this session.
var _dismissed: Dictionary = {}
var _screen: PadSetupScreen


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if PlatformCaps.web:
		# window_input fires before any node's _input (screens swallow pads).
		get_tree().root.window_input.connect(note_event)


## The setup is open.
func is_open() -> bool:
	return is_instance_valid(_screen) and not _screen.is_queued_for_deletion()


## The open setup (null when none).
func screen() -> PadSetupScreen:
	return _screen if is_open() else null


## Open the setup for `device` (-1: the player picks the pad), or bring back
## the one already open. `auto`: opened because the pad wasn't recognized
## (says so, and cancelling stops asking for it).
func open(device: int = -1, auto := false, backend: PadSetupScreen.Backend = null) -> PadSetupScreen:
	if is_open():
		return _screen
	_screen = PadSetupScreen.open(device, auto, backend)
	_screen.closed.connect(_on_closed.bind(_screen))
	return _screen


## Every input event (window_input: before any screen swallows it).
func note_event(e: InputEvent) -> void:
	if e is InputEventJoypadButton and e.pressed and can_open_now():
		note_press(e.device, WebGamepads.info(e.device))


## A button press on pad `device`, which `info` (WebGamepads.info) says
## needs a setup the player hasn't turned down: open it, if nothing is in
## the way. `backend`: the browser side (null: the real one; tests fake it).
func note_press(device: int, info: Dictionary, backend: PadSetupScreen.Backend = null) -> void:
	if can_open_now() and wants_setup(info):
		_auto_open.call_deferred(device, info, backend)


## The press may have started a match by now (the lobby's stage picker
## starts one the same frame) or opened a setup: ask again before opening.
func _auto_open(device: int, info: Dictionary, backend: PadSetupScreen.Backend) -> void:
	if can_open_now() and wants_setup(info):
		open(device, true, backend)


func wants_setup(info: Dictionary) -> bool:
	return info.get("source", WebGamepads.Source.NONE) == WebGamepads.Source.GUESS \
		and not _dismissed.has(str(info.get("key", "")))


## No setup open, no match on screen or loading.
func can_open_now() -> bool:
	if is_open() or Game.is_loading():
		return false
	var scene := get_tree().current_scene
	return scene == null or scene.scene_file_path != Game.SCENE_MATCH


func _on_closed(saved: bool, screen: PadSetupScreen) -> void:
	# Turned down (not just unplugged), or the player's setup removed on
	# purpose: don't ask again.
	var declined := screen.auto and not saved and not screen.unplugged
	if (declined or screen.removed) and not screen.pad_key().is_empty():
		_dismissed[screen.pad_key()] = true
	if _screen == screen:
		_screen = null
