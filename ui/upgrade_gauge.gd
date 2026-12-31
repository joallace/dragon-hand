class_name UpgradeGauge
extends Control
## A slanted gauge in `segments` parts that shows what a purchase adds: the
## parts held are filled, what it would add (`gain`) pulses after them.
## Everything is counted in segments. Drawn; colours and sizes from Tuning.ui
## (shop_gauge_*).

var segments := 1
var filled := 0.0
var gain := 0.0
var color := Color.WHITE


func _init() -> void:
	name = "Gauge"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_values(p_segments: int, p_filled: float, p_gain: float, p_color: Color) -> void:
	segments = maxi(p_segments, 1)
	filled = p_filled
	gain = p_gain
	color = p_color
	queue_redraw()


func _process(_delta: float) -> void:
	if gain > 0.0 and is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	var u := UiTheme.tuning()
	var skew := size.y * u.shop_gauge_skew
	var gap := u.shop_gauge_gap
	var w := (size.x - skew - gap * (segments - 1)) / segments
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * TAU * u.shop_gauge_pulse_hz)
	for i in segments:
		var x := i * (w + gap)
		_part(x, w, skew, 0.0, 1.0, Color(u.color_outline, u.shop_gauge_empty_alpha))
		var have := clampf(filled - i, 0.0, 1.0)
		var then := clampf(filled + gain - i, 0.0, 1.0)
		_part(x, w, skew, 0.0, have, color)
		_part(x, w, skew, have, then, color.lerp(u.color_text, pulse))


## The slice `from`..`to` (shares) of the part at `x`.
func _part(x: float, w: float, skew: float, from: float, to: float, c: Color) -> void:
	if (to - from) * w < 0.5:
		return
	draw_colored_polygon(PackedVector2Array([Vector2(x + w * from + skew, 0), Vector2(x + w * to + skew, 0),
			Vector2(x + w * to, size.y), Vector2(x + w * from, size.y)]), c)
