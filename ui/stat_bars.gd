class_name StatBars
extends Control
## "LABEL ■■■□□" pip bars, drawn (the fonts have no block glyphs): the lobby
## card's stat bars and difficulty. Laid out in up to
## Tuning.ui.lobby_stat_columns columns (fewer when the card is too narrow),
## centred as one block. Sizes from Tuning.ui (lobby_*); `compact` scales
## the pips down for narrow cards.

## [{"name": String, "value": int, "max": int, "color": Color}, ...]
var rows: Array[Dictionary] = []:
	set(v):
		rows = v
		_resize()
		queue_redraw()
var compact := false:
	set(v):
		compact = v
		_resize()
		queue_redraw()
## Bigger bars (story fighter select): label font size (0: the lobby's) and
## a scale on the pips; most columns (0: Tuning.ui.lobby_stat_columns).
var font_size := 0:
	set(v):
		font_size = v
		_resize()
var pip_scale := 1.0:
	set(v):
		pip_scale = v
		_resize()
var max_columns := 0:
	set(v):
		max_columns = v
		_resize()


func _ready() -> void:
	resized.connect(_resize)
	_resize()


## Columns that fit the current width.
func columns() -> int:
	var u := UiTheme.tuning()
	var cols := maxi(max_columns if max_columns > 0 else u.lobby_stat_columns, 1)
	while cols > 1 and _block_width(cols) > size.x:
		cols -= 1
	return cols


func _pip() -> Vector2:
	var u := UiTheme.tuning()
	return u.lobby_pip_size * (u.lobby_compact_pip_scale if compact else 1.0) * pip_scale


## Unspaced, trimmed bold: two columns fit a compact card.
static func _font() -> Font:
	return UiTheme.tight_bold_font()


func _font_size() -> int:
	var u := UiTheme.tuning()
	if font_size > 0:
		return font_size
	return u.lobby_compact_info_font if compact else u.lobby_info_font


func _row_height() -> float:
	return maxf(_font().get_height(_font_size()), _pip().y)


## Widest label in column `col` of `cols`.
func _label_width(col: int, cols: int) -> float:
	var w := 0.0
	for n in range(col, rows.size(), cols):
		w = maxf(w, _font().get_string_size(String(rows[n].get("name", "")),
				HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size()).x)
	return w


func _bar_width() -> float:
	var most := 1
	for r in rows:
		most = maxi(most, int(r.get("max", 1)))
	return most * _pip().x + (most - 1) * UiTheme.tuning().lobby_pip_gap


func _cell_width(col: int, cols: int) -> float:
	return _label_width(col, cols) + UiTheme.tuning().lobby_stat_label_gap + _bar_width()


func _block_width(cols: int) -> float:
	var w := (cols - 1) * UiTheme.tuning().lobby_stat_column_gap
	for col in cols:
		w += _cell_width(col, cols)
	return w


func _resize() -> void:
	var u := UiTheme.tuning()
	var lines := ceili(rows.size() / float(columns()))
	var h := lines * _row_height() + maxi(lines - 1, 0) * u.lobby_stat_row_gap
	if not is_equal_approx(custom_minimum_size.y, h):
		custom_minimum_size.y = h
	queue_redraw()


func _draw() -> void:
	var u := UiTheme.tuning()
	var font := _font()
	var fs := _font_size()
	var pip := _pip()
	var rh := _row_height()
	var cols := columns()
	# Left edge of each column.
	var lefts := PackedFloat32Array()
	var x := maxf((size.x - _block_width(cols)) * 0.5, 0.0)
	for col in cols:
		lefts.append(x)
		x += _cell_width(col, cols) + u.lobby_stat_column_gap
	for n in rows.size():
		var r := rows[n]
		var col := n % cols
		x = lefts[col]
		var label_w := _label_width(col, cols)
		var y := (n / cols) * (rh + u.lobby_stat_row_gap)
		var c: Color = r.get("color", u.color_text)
		var base := y + (rh + font.get_ascent(fs) - font.get_descent(fs)) * 0.5
		draw_string(font, Vector2(x, base), String(r.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
				u.color_text_dim)
		var px := x + label_w + u.lobby_stat_label_gap
		var py := y + (rh - pip.y) * 0.5
		for k in int(r.get("max", 1)):
			var on := k < int(r.get("value", 0))
			draw_rect(Rect2(px + k * (pip.x + u.lobby_pip_gap), py, pip.x, pip.y),
					c if on else Color(c, u.lobby_pip_off_alpha))
