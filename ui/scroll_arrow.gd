class_name ScrollArrow
extends Control
## A chevron pointing left or right: the "more this way" cue at the end of a
## scrolling strip. Filled in `color` over a drop shadow, nudged `bob` pixels
## the way it points (the owner animates it); on the pixel grid in the pixel
## look. Set `color` / `bob`, then queue_redraw().

## -1 points left, +1 right.
var dir: int = 1
var color: Color = Color.WHITE
var shadow: Color = Color.BLACK
var bob: float = 0.0


func _init(direction: int = 1) -> void:
	dir = signi(direction) if direction != 0 else 1
	name = "ScrollArrow"


func _draw() -> void:
	var u := UiTheme.tuning()
	var off := Vector2(bob * dir, 0.0)
	var drop := Vector2(u.stage_arrow_shadow, u.stage_arrow_shadow)
	var g := LacquerBox.grid
	if UiTheme.pixel_look() and g > 0.0:
		# Whole cells: the chevron steps instead of sliding off the grid.
		off = off.snappedf(g)
		drop = drop.snappedf(g)
	_chevron(off + drop, shadow)
	_chevron(off, color)


## The chevron's band: on row `y` it covers [x, x + thickness] (pointing
## right; mirrored for left), x running from 0 at the tips to w - thickness
## at the middle.
func _chevron(off: Vector2, c: Color) -> void:
	var w := size.x
	var h := size.y
	var th := minf(w * UiTheme.tuning().stage_arrow_thickness, w)
	var g := LacquerBox.grid
	if UiTheme.pixel_look() and g > 0.0:
		var rows := LacquerBox.pixel_rows(0.0, h, g)
		for i in range(0, rows.size(), 2):
			var yc := (rows[i] + rows[i + 1]) * 0.5
			var x0 := roundf(_inner(yc, w, h, th) / g) * g
			var x1 := minf(x0 + roundf(th / g) * g, w)
			var r := _mirror(Rect2(x0, rows[i], x1 - x0, rows[i + 1] - rows[i]))
			r.position += off
			draw_rect(r, c)
		return
	var pts := PackedVector2Array([
		Vector2(0, 0), Vector2(th, 0), Vector2(w, h * 0.5),
		Vector2(th, h), Vector2(0, h), Vector2(w - th, h * 0.5)])
	for i in pts.size():
		pts[i] = Vector2(pts[i].x if dir > 0 else w - pts[i].x, pts[i].y) + off
	draw_colored_polygon(pts, c)


static func _inner(y: float, w: float, h: float, th: float) -> float:
	var d := absf(y - h * 0.5) / (h * 0.5)
	return (w - th) * (1.0 - d)


func _mirror(r: Rect2) -> Rect2:
	return r if dir > 0 else Rect2(size.x - r.end.x, r.position.y, r.size.x, r.size.y)
