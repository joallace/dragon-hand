class_name HudHeatBar
extends Control
## Slanted furnace heat gauge (Flame General's exclusive skill), drawn under
## the ki bar when a fighter has the `&"furnace"` skill. Presentation only.

var mirrored := false
var ratio := 0.0
var venting := false
var stoked := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_heat(r: float, is_venting: bool, is_stoked: bool) -> void:
	var nr := clampf(r, 0.0, 1.0)
	if is_equal_approx(nr, ratio) and is_venting == venting and is_stoked == stoked:
		return
	ratio = nr
	venting = is_venting
	stoked = is_stoked
	queue_redraw()


func _draw() -> void:
	var t := Tuning.hud
	var w := size.x
	var h := size.y
	if w <= 1.0 or h <= 1.0:
		return
	if mirrored:
		draw_set_transform(Vector2(w, 0.0), 0.0, Vector2(-1.0, 1.0))
	var s := t.bar_skew * 0.5
	_poly(HudHealthBar.slanted(-2.0, w + 2.0, h + 2.0, s), t.outline_color)
	_poly(HudHealthBar.slanted(0.0, w, h, s), t.bar_bg_color)
	if ratio > 0.0:
		var fill_col := t.heat_vent_color if venting else t.heat_low_color.lerp(t.heat_high_color, ratio)
		_poly(HudHealthBar.slanted(0.0, w * ratio, h, s), fill_col)
	var border := HudHealthBar.slanted(0.0, w, h, s)
	if border.size() >= 3:
		border.append(border[0])
		var frame_col := t.heat_high_color if stoked or venting else t.bar_border_color
		draw_polyline(border, frame_col, 1.5)
	draw_set_transform(Vector2.ZERO)


func _poly(pts: PackedVector2Array, c: Color) -> void:
	if pts.size() >= 3:
		draw_colored_polygon(pts, c)
