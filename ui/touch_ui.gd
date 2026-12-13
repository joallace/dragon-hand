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
## Portrait menus: the menus are laid out for landscape, so a card asks to
## turn the phone sideways (the design's "rotate your phone first, reflow
## later"), with a button to go on anyway (for the session). A scene that
## plays in portrait opts out with `touch_rotate_hint() -> bool` (a match:
## the portrait deck). Above every overlay (LAYER).

const LAYER := 120

var back_button: Button
var rotate_card: Control
## "Continue anyway" was tapped: no rotate card again this session.
var rotate_dismissed := false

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

	rotate_card = _build_rotate_card()
	rotate_card.visible = false
	_root.add_child(rotate_card)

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


func _build_rotate_card() -> Control:
	var t := Tuning.touch
	var card := ColorRect.new()
	card.name = "RotateCard"
	card.color = Color(UiTheme.tuning().color_lacquer, t.rotate_dim_alpha)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", roundi(t.rotate_gap))
	var title := MenuHelpers.title("TURN YOUR PHONE SIDEWAYS")
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(title)
	var body := MenuHelpers.label("The menus are made for landscape. Matches play either way: upright, the fight sits above the controls.",
			&"HintLabel", HORIZONTAL_ALIGNMENT_CENTER)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(body)
	var go := MenuHelpers.button("Continue anyway", func() -> void: rotate_dismissed = true)
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(go)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, roundi(t.rotate_gap * 2.0))
	margin.add_child(col)
	card.add_child(margin)
	return card


func _process(_delta: float) -> void:
	var touch := Prompts.touch_active() and not Game.is_loading()
	var scene := get_tree().current_scene
	rotate_card.visible = touch and not rotate_dismissed and is_portrait() \
			and _ask(scene, &"touch_rotate_hint", true)
	back_button.visible = touch and not rotate_card.visible and scene != null \
			and _ask(scene, &"touch_back_visible", true)


## The screen is taller than wide.
func is_portrait() -> bool:
	var s := _root.size
	return s.y > s.x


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
