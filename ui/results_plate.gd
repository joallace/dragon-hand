class_name ResultsPlate
extends PanelContainer
## A versus results plate, one under each fighter of the results lineup: the
## player's tag (slot colour; dim for a CPU) over the character's name, and
## a row of win pips (one diamond per round needed to win, filled per round
## won; past Tuning.ui.results_plate_max_pips the wins as a number), then
## the match's stats when there are any (`stats`: [label, value] rows). The
## winning team's plates are lit in their slot colour with a glow and a
## WINNER tab drawn over the top edge (outside the layout: it takes no
## height); with `dimmed` (a loser, not a draw) the plate is tinted down.
## Sizes from Tuning.ui (results_plate_*).

var tag_text: String
var name_text: String
var wins: int
var rounds: int
var color: Color
var winner: bool
var dimmed: bool

var _tag: Label
var _name: Label
var _pips: Pips
var _count: Label
## The stats' values, in order.
var _stats: Array[Label] = []
var _tab_box: LacquerBox


func _init(p_tag: String, p_name: String, p_wins: int, p_rounds: int, p_color: Color,
		p_winner: bool, p_dimmed: bool, tag_color := Color(0, 0, 0, 0), stats: Array[PackedStringArray] = []) -> void:
	tag_text = p_tag
	name_text = p_name
	wins = p_wins
	rounds = p_rounds
	color = p_color
	winner = p_winner
	dimmed = p_dimmed
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var u := UiTheme.tuning()
	if dimmed:
		modulate = u.results_plate_dim
	add_theme_stylebox_override("panel", _plate_box(u))
	var lines := VBoxContainer.new()
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override("separation", u.results_plate_line_gap)
	add_child(lines)
	_tag = _line(tag_text, _tag_font(), u.results_plate_tag_font, tag_color if tag_color.a > 0.0 else color)
	lines.add_child(_tag)
	_name = _line(name_text, UiTheme.tight_font(), u.results_plate_name_font, u.color_text_dim)
	lines.add_child(_name)
	if rounds > 0 and rounds <= u.results_plate_max_pips:
		_pips = Pips.new(wins, rounds, color, winner)
		_pips.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		lines.add_child(_pips)
	else:
		_count = _line(str(wins), _tag_font(), u.results_plate_tag_font, u.color_text)
		lines.add_child(_count)
	if not stats.is_empty():
		lines.add_child(MenuHelpers.spacer(u.results_plate_stat_gap))
	for s in stats:
		lines.add_child(_stat_row(s[0], s[1]))
	if winner:
		_tab_box = LacquerBox.new()
		_tab_box.bg_color = color
		_tab_box.border_width = 0.0
		_tab_box.point = u.results_plate_tab_point


## Fit the plate's tag font and pips inside `width` so narrow 4-fighter rows
## never widen past their column and overlap neighbouring plates.
func fit_width(width: float) -> void:
	var u := UiTheme.tuning()
	custom_minimum_size.x = width
	var sb := get_theme_stylebox(&"panel") as LacquerBox
	var pad := minf(u.results_plate_padding.x, maxf(width * 0.08, 4.0))
	if sb != null:
		sb.content_margin_left = pad
		sb.content_margin_right = pad
	var inner := maxf(width - 2.0 * pad, 16.0)
	if width < u.results_plate_width - 0.5:
		MenuHelpers.fit_label_width(_tag, inner, u.results_plate_tag_font, u.results_plate_tag_min_font)
	else:
		_tag.add_theme_font_size_override(&"font_size", u.results_plate_tag_font)
	if _pips != null:
		_pips.fit_width(inner)


## The plate: lacquer framed in the slot colour; a winner's is lit and glows.
func _plate_box(u: UiTuning) -> LacquerBox:
	var b := LacquerBox.new()
	b.bg_color = u.color_panel
	b.border_color = color
	b.border_width = u.border_width
	b.corner_cut = u.corner_radius
	if winner:
		b.bg_color = Color(u.color_panel.lerp(color, u.results_plate_win_fill_mix), u.color_panel.a)
		b.glow_color = Color(color, u.results_plate_glow_alpha)
		b.glow_size = u.results_plate_glow_size
	b.content_margin_left = u.results_plate_padding.x
	b.content_margin_right = u.results_plate_padding.x
	# Every plate keeps the tab's overlap clear, so a row lines up; the
	# bottom matches, so the lines sit centred.
	b.content_margin_top = u.results_plate_padding.y + u.results_plate_tab_overlap
	b.content_margin_bottom = b.content_margin_top
	return b


## The display face with a trimmed line box (its own is tall for a stack).
static func _tag_font() -> Font:
	var v := FontVariation.new()
	v.base_font = UiTheme.display_font()
	v.spacing_top = UiTheme.tuning().font_tight_trim_top
	v.spacing_bottom = UiTheme.tuning().font_tight_trim_bottom
	return v


## A centred line that never widens the plate: long online names end in "…".
static func _line(text: String, font: Font, font_size: int, c: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", c)
	l.add_theme_constant_override("outline_size", 0)
	return l


## "Damage ... 432": the label trims first on a narrow plate.
func _stat_row(label: String, value: String) -> HBoxContainer:
	var u := UiTheme.tuning()
	var row := HBoxContainer.new()
	var l := _line(label, UiTheme.tight_font(), u.results_plate_stat_font, u.color_text_dim)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var v := _line(value, UiTheme.tight_bold_font(), u.results_plate_stat_font, u.color_text)
	v.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	row.add_child(v)
	_stats.append(v)
	return row


## The WINNER tab, centred on the top edge (half over it), after the plate's
## own box; the lines sit below it.
func _draw() -> void:
	if _tab_box == null:
		return
	var u := UiTheme.tuning()
	var font := UiTheme.button_font()
	var fs := u.results_plate_tab_font
	var text_w := font.get_string_size(u.results_text_winner, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var r := tab_rect()
	_tab_box.draw(get_canvas_item(), r)
	var base := r.position.y + (r.size.y - font.get_height(fs)) * 0.5 + font.get_ascent(fs)
	draw_string(font, Vector2(r.get_center().x - text_w * 0.5, base), u.results_text_winner,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, u.color_outline)


## The tab's rect in the plate's space (empty for a plate without one).
func tab_rect() -> Rect2:
	if _tab_box == null:
		return Rect2()
	var u := UiTheme.tuning()
	var font := UiTheme.button_font()
	var fs := u.results_plate_tab_font
	var w := font.get_string_size(u.results_text_winner, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x \
			+ 2.0 * (u.results_plate_tab_padding + u.results_plate_tab_point)
	var h := font.get_height(fs)
	return Rect2((size.x - w) * 0.5, u.results_plate_tab_overlap - h, w, h)


## True when the wins show as pips (else as a number).
func shows_pips() -> bool:
	return _pips != null


func shows_tab() -> bool:
	return _tab_box != null


func tag_label() -> Label:
	return _tag


func count_label() -> Label:
	return _count


func stat_values() -> Array:
	return _stats.map(func(l: Label) -> String: return l.text)


## Diamond pips, drawn (the fonts have no such glyph); a winner's glow past
## their rect, so every plate is the same height.
class Pips:
	extends Control

	var filled: int
	var total: int
	var color: Color
	var glow: bool
	var pip_size: float
	var pip_gap: float

	func _init(p_filled: int, p_total: int, p_color: Color, p_glow: bool) -> void:
		filled = clampi(p_filled, 0, p_total)
		total = p_total
		color = p_color
		glow = p_glow
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var u := UiTheme.tuning()
		pip_size = u.results_plate_pip_size
		pip_gap = u.results_plate_pip_gap
		custom_minimum_size = Vector2(total * pip_size + (total - 1) * pip_gap, pip_size)

	func fit_width(max_width: float) -> void:
		var u := UiTheme.tuning()
		var base_w := total * u.results_plate_pip_size + maxi(total - 1, 0) * u.results_plate_pip_gap
		var scale := clampf(max_width / base_w, u.results_plate_min_pip_size / u.results_plate_pip_size, 1.0) \
				if base_w > 0.0 else 1.0
		pip_size = u.results_plate_pip_size * scale
		pip_gap = u.results_plate_pip_gap * scale
		custom_minimum_size = Vector2(total * pip_size + maxi(total - 1, 0) * pip_gap, pip_size)
		queue_redraw()

	func _draw() -> void:
		var u := UiTheme.tuning()
		var s := pip_size
		var g := pip_gap
		var glow_r := u.results_plate_pip_glow * (s / u.results_plate_pip_size)
		for i in total:
			var c := Vector2(s * 0.5 + i * (s + g), size.y * 0.5)
			var on := i < filled
			if on and glow:
				draw_colored_polygon(_diamond(c, s * 0.5 + glow_r),
						Color(color, u.results_plate_pip_glow_alpha))
			var d := _diamond(c, s * 0.5)
			if on:
				draw_colored_polygon(d, color)
			else:
				var closed := d.duplicate()
				closed.append(d[0])
				draw_polyline(closed, color, u.results_plate_pip_border, true)

	static func _diamond(c: Vector2, r: float) -> PackedVector2Array:
		return PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
