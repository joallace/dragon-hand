class_name StepArrow
extends Button
## The "<" / ">" of a value row as a real button: a small lacquer plate
## ("ArrowButton") with a chevron (ScrollArrow, so it steps on the pixel
## grid in the pixel look) pointing the way it steps. Never focused: the
## row keeps focus, and pads / keys step it with left / right. `stepped`
## fires on a click or a tap (on the lift, inside the plate).
##
## Rows: OptionSelector and NumberStepper (Settings, Controls), the lobby's
## options rows and its card rows (fighter, colour, team, a CPU's level).

signal stepped(dir: int)

## -1 steps back (points left), +1 forward.
var dir: int = 1
## The chevron's colour while idle; transparent = the theme's text colour.
var tint: Color = Color.TRANSPARENT:
	set(v):
		tint = v
		queue_redraw()

var _chevron: ScrollArrow


func _init(direction: int = 1, min_size: Vector2 = Vector2.ZERO) -> void:
	dir = signi(direction) if direction != 0 else 1
	name = "StepBack" if dir < 0 else "StepForward"
	theme_type_variation = &"ArrowButton"
	focus_mode = Control.FOCUS_NONE
	# No text: its (empty) line mustn't set the height, custom_minimum_size does.
	add_theme_font_size_override(&"font_size", 1)
	custom_minimum_size = min_size if min_size != Vector2.ZERO else UiTheme.tuning().step_arrow_size
	_chevron = ScrollArrow.new(dir)
	_chevron.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_chevron)
	resized.connect(_place)
	pressed.connect(func() -> void:
		MenuHelpers.punch(self)
		stepped.emit(dir))


func _ready() -> void:
	_place()


func _place() -> void:
	var share := UiTheme.tuning().step_arrow_chevron
	var s := Vector2(size.y * share.x, size.y * share.y)
	_chevron.size = s
	_chevron.position = ((size - s) * 0.5).round()


func _draw() -> void:
	var c: Color
	match get_draw_mode():
		DRAW_DISABLED:
			c = get_theme_color(&"font_disabled_color")
		DRAW_PRESSED, DRAW_HOVER_PRESSED:
			c = get_theme_color(&"font_pressed_color")
		DRAW_HOVER:
			c = get_theme_color(&"font_hover_color")
		_:
			c = tint if tint.a > 0.0 else get_theme_color(&"font_color")
	if _chevron.color != c:
		_chevron.color = c
		_chevron.shadow = Color(get_theme_color(&"font_outline_color"), c.a)
		_chevron.queue_redraw()
