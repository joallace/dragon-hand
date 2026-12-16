extends CanvasLayer
## Autoload "TouchUi": what a touch screen needs around the menus, shown
## while the touch screen is the last device used (Prompts.touch_active).
## Presentation only.
##
## Back: a button in the top-left corner that does what a pad's B does on
## every screen: it sends `ui_cancel` (`send_back`), which the screens,
## overlays and prompts already answer (the lobby too: Lobby._input). A
## scene can say when it's wanted with `touch_back_visible() -> bool` (the
## main menu: only over How to Play; a match: only over the pause menu,
## the Pause chip opens it). Hidden while loading.
##
## Upright screens need nothing here: the canvas turns with the screen
## (Settings.canvas_base_for) and every menu lays out for it
## (MenuHelpers.is_portrait). Above every overlay (LAYER).

const LAYER := 120

var back_button: Button

var _root: Control


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	var t := Tuning.touch
	_root = Control.new()
	_root.name = "Root"
	_root.theme = UiTheme.get_theme()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	back_button = Button.new()
	back_button.name = "Back"
	back_button.text = "Back"
	back_button.theme_type_variation = &"BarButton"
	back_button.focus_mode = Control.FOCUS_NONE
	back_button.custom_minimum_size = t.back_min_size
	back_button.add_theme_font_size_override("font_size", t.back_font_size)
	back_button.position = t.back_margin
	back_button.visible = false
	back_button.pressed.connect(send_back)
	_root.add_child(back_button)


func _process(_delta: float) -> void:
	var touch := Prompts.touch_active() and not Game.is_loading()
	var scene := get_tree().current_scene
	back_button.visible = touch and scene != null and _ask(scene, &"touch_back_visible", true)


static func _ask(scene: Node, method: StringName, fallback: bool) -> bool:
	if scene != null and scene.has_method(method):
		return bool(scene.call(method))
	return fallback


## What a pad's B does: `ui_cancel` pressed then released, through the
## engine's input, so the top screen or overlay answers it.
static func send_back() -> void:
	for pressed: bool in [true, false]:
		var e := InputEventAction.new()
		e.action = &"ui_cancel"
		e.pressed = pressed
		Input.parse_input_event(e)
