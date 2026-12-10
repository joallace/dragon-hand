class_name PagePips
extends Control
## A row of `count` small diamonds with the `current` one lit: how many
## items a scrolling strip holds and where the cursor is among them
## (squares on the pixel grid in the pixel look). Set count / current.

var count: int = 0:
	set(v):
		count = maxi(v, 0)
		update_minimum_size()
		queue_redraw()
var current: int = 0:
	set(v):
		current = v
		queue_redraw()


func _init() -> void:
	name = "PagePips"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _get_minimum_size() -> Vector2:
	var u := UiTheme.tuning()
	if count <= 0:
		return Vector2.ZERO
	return Vector2(count * u.stage_pip_size + (count - 1) * u.stage_pip_separation, u.stage_pip_size)


func _draw() -> void:
	var u := UiTheme.tuning()
	var s := u.stage_pip_size
	var step := s + u.stage_pip_separation
	var x0 := (size.x - _get_minimum_size().x) * 0.5
	var y := (size.y - s) * 0.5
	var g := LacquerBox.grid
	var pixel := UiTheme.pixel_look() and g > 0.0
	for i in count:
		var on := i == current
		var c := u.color_focus if on else Color(u.color_text_dim, u.stage_pip_dim_alpha)
		# The lit pip is full size, the rest a little smaller.
		var k := 1.0 if on else u.stage_pip_dim_scale
		var center := Vector2(x0 + i * step + s * 0.5, y + s * 0.5)
		var half := s * 0.5 * k
		if pixel:
			var side := maxf(roundf(half * 2.0 / g) * g, g)
			var at := (center - Vector2(side, side) * 0.5).snappedf(g)
			draw_rect(Rect2(at, Vector2(side, side)), c)
		else:
			draw_colored_polygon(PackedVector2Array([
				center + Vector2(0, -half), center + Vector2(half, 0),
				center + Vector2(0, half), center + Vector2(-half, 0)]), c)
