class_name FullscreenButton
extends Button
## The page's fullscreen toggle (web, where PlatformCaps.fullscreen_toggle):
## a small plate for a screen's corner with four corner marks, pointing out
## (go fullscreen) or in (leave it). A press is Settings.set_fullscreen (a
## tap / click: the gesture the browser wants); it redraws as the page goes
## or leaves (Settings.fullscreen_changed, the browser's own exit too).


func _init() -> void:
	name = "Fullscreen"
	theme_type_variation = &"ArrowButton"
	focus_mode = Control.FOCUS_NONE
	# No text: its (empty) line mustn't set the height.
	add_theme_font_size_override(&"font_size", 1)
	custom_minimum_size = UiTheme.tuning().fullscreen_button_size
	pressed.connect(func() -> void:
		MenuHelpers.punch(self)
		Sfx.play(&"ui_confirm")
		Settings.set_fullscreen(not Settings.is_fullscreen()))


func _ready() -> void:
	Settings.fullscreen_changed.connect(_on_fullscreen_changed)


func _on_fullscreen_changed(_on: bool) -> void:
	queue_redraw()


## The marks: an L at each corner of the glyph's square, its corner out
## (expand) or in toward the middle (collapse); on the pixel grid in the
## pixel look.
func _draw() -> void:
	var u := UiTheme.tuning()
	var c: Color
	match get_draw_mode():
		DRAW_PRESSED, DRAW_HOVER_PRESSED:
			c = get_theme_color(&"font_pressed_color")
		DRAW_HOVER:
			c = get_theme_color(&"font_hover_color")
		_:
			c = get_theme_color(&"font_color")
	var side := minf(size.x, size.y) * (1.0 - 2.0 * u.fullscreen_glyph_margin)
	var box := Rect2((size - Vector2(side, side)) * 0.5, Vector2(side, side))
	var arm := side * u.fullscreen_glyph_arm
	var th := maxf(side * u.fullscreen_glyph_thickness, 1.0)
	var out := not Settings.is_fullscreen()
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		# Toward the middle from this corner, per axis.
		var inward := Vector2(1.0 - 2.0 * corner.x, 1.0 - 2.0 * corner.y)
		var tip := box.position + corner * side
		var vertex := tip if out else tip + inward * arm
		# The two arms run from the vertex: inward (expand) or back out to
		# the corner's edges (collapse).
		var away := inward if out else -inward
		_bar(Rect2(vertex, Vector2(away.x * arm, away.y * th)).abs(), c)
		_bar(Rect2(vertex, Vector2(away.x * th, away.y * arm)).abs(), c)


func _bar(r: Rect2, c: Color) -> void:
	var g := LacquerBox.grid
	if UiTheme.pixel_look() and g > 0.0:
		r = Rect2(r.position.snappedf(g), r.size.snappedf(g).max(Vector2(g, g)))
	draw_rect(r, c)
