class_name CharacterStrip
extends HBoxContainer
## A lobby card's character picker: one row of framed portraits, one per
## character (CharacterRegistry.portrait; a character without one shows its
## initial). The picked one is framed in the card's colour (one px thicker
## while the player's cursor is on the row), the others are dimmed. Like the
## stage picker's strip, the row scrolls sideways to keep the pick centred
## (clamped to the ends); while more portraits lie past an edge they are cut
## off under a fade and a bobbing chevron points that way. Display only: the
## card's rows pick the character.

var _ids: Array[StringName] = []
var _frames: Array[PanelContainer] = []
var _compact := false
var _selected := -1
var _scroll: ScrollContainer
## The scroll's content: a centring box (the row fits: centred) > the row.
var _center: CenterContainer
var _row: HBoxContainer
## Chevrons and edge fades, left then right.
var _arrows: Array[ScrollArrow] = []
var _fades: Array[Control] = []
var _scroll_tween: Tween
var _bob_t := 0.0
## Every portrait picture (pixel look: UiTheme.pixel_image_material).
var _pictures: Array[TextureRect] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var u := UiTheme.tuning()
	add_theme_constant_override("separation", u.lobby_portrait_arrow_gap)
	var strip := MarginContainer.new()  # the scroll with the fades over its edges
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll = ScrollContainer.new()
	# Scrolls (to centre the pick) without a bar; as tall as the portraits.
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.resized.connect(_recenter_later)
	strip.add_child(_scroll)
	_center = CenterContainer.new()
	_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center.resized.connect(_recenter_later)
	_scroll.add_child(_center)
	_row = HBoxContainer.new()
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center.add_child(_row)
	var fades := HBoxContainer.new()
	fades.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(fades)
	for i in 2:
		var fade := _edge_fade(i == 1)
		fades.add_child(fade)
		_fades.append(fade)
		if i == 0:
			var gap := Control.new()
			gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			fades.add_child(gap)
	for i in 2:
		var a := ScrollArrow.new(-1 if i == 0 else 1)
		a.custom_minimum_size = u.lobby_portrait_arrow_size
		a.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		a.color = u.color_gold_light
		a.shadow = u.color_outline
		a.mouse_filter = Control.MOUSE_FILTER_IGNORE
		a.modulate.a = 0.0
		_arrows.append(a)
	add_child(_arrows[0])
	add_child(strip)
	add_child(_arrows[1])


func _ready() -> void:
	Settings.video_applied.connect(_apply_pixel_look)


## Show `ids`, `selected` picked in `color`; `focused`: the player's cursor
## is on the row.
func show_pick(ids: Array[StringName], selected: int, color: Color, focused: bool, compact: bool) -> void:
	var rebuilt := ids != _ids or compact != _compact
	if rebuilt:
		_build(ids, compact)
	var u := UiTheme.tuning()
	for i in _frames.size():
		var on := i == selected
		var sb := _frames[i].get_theme_stylebox("panel") as StyleBoxFlat
		sb.border_color = color if on else u.color_text_dim
		sb.set_border_width_all(u.lobby_portrait_border + (1 if on and focused else 0))
		_frames[i].modulate.a = 1.0 if on else u.lobby_portrait_dim_alpha
	var moved := selected != _selected
	_selected = selected
	if moved or rebuilt:
		_center_on_pick.call_deferred(moved and not rebuilt)


## The frame of character `i` (tests).
func frame(i: int) -> PanelContainer:
	return _frames[i] if i >= 0 and i < _frames.size() else null


## The scroll offset that centres portrait `i`, clamped to the ends.
func scroll_target(i: int) -> int:
	if i < 0 or i >= _frames.size():
		return 0
	var f := _frames[i]
	var x := f.position.x + _row.position.x
	var room := maxf(_center.size.x - _scroll.size.x, 0.0)
	return roundi(clampf(x + f.size.x * 0.5 - _scroll.size.x * 0.5, 0.0, room))


## Portraits lie past the strip's left / right edge (scrolled out of view).
func more_left() -> bool:
	return _scroll.scroll_horizontal > 0


func more_right() -> bool:
	return _scroll.scroll_horizontal + _scroll.size.x < _center.size.x - 1.0


## Scroll so the pick sits in the middle, eased when `animate`.
func _center_on_pick(animate: bool) -> void:
	if not is_inside_tree() or _selected < 0 or _selected >= _frames.size():
		return
	var target := scroll_target(_selected)
	if _scroll_tween != null:
		_scroll_tween.kill()
	var secs := UiTheme.tuning().stage_scroll_seconds
	if animate and secs > 0.0 and is_visible_in_tree():
		_scroll_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_scroll_tween.tween_property(_scroll, "scroll_horizontal", target, secs)
	else:
		_scroll.scroll_horizontal = target


func _recenter_later() -> void:
	_center_on_pick.call_deferred(false)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var u := UiTheme.tuning()
	_bob_t = fposmod(_bob_t + delta * u.stage_arrow_bob_hz, 1.0)
	# 0 -> 1 -> 0 once per cycle, eased at both ends (a menu cue, not sim).
	var bob := u.stage_arrow_bob * 0.5 * (1.0 - cos(TAU * _bob_t))
	var more: Array[bool] = [more_left(), more_right()]
	for i in 2:
		var a := _arrows[i]
		a.modulate.a = 1.0 if more[i] else 0.0
		_fades[i].visible = more[i]
		if more[i] and not is_equal_approx(a.bob, bob):
			a.bob = bob
			a.queue_redraw()


## Pictures in the pixel look's pixels while it's on (live).
func _apply_pixel_look() -> void:
	UiTheme.sync_settings()  # may run before UiTheme's own video_applied handler
	var m := UiTheme.pixel_image_material()
	for t in _pictures:
		t.material = m
	for a in _arrows:
		a.queue_redraw()


## Lacquer fading out from one edge of the strip over the portraits cut off there.
func _edge_fade(right: bool) -> TextureRect:
	var u := UiTheme.tuning()
	var g := Gradient.new()
	var edge := Color(u.color_lacquer, u.stage_edge_fade_alpha)
	var clear := Color(u.color_lacquer, 0.0)
	g.colors = PackedColorArray([clear, edge] if right else [edge, clear])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 64
	tex.height = 1
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.custom_minimum_size.x = u.lobby_portrait_fade_width
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.visible = false
	return r


func _build(ids: Array[StringName], compact: bool) -> void:
	for f in _frames:
		_row.remove_child(f)
		f.queue_free()
	_frames.clear()
	_pictures.clear()
	_selected = -1
	_ids = ids.duplicate()
	_compact = compact
	var u := UiTheme.tuning()
	_row.add_theme_constant_override("separation", u.lobby_portrait_gap)
	var side := u.lobby_compact_portrait_size if compact else u.lobby_portrait_size
	for id in _ids:
		var f := PanelContainer.new()
		f.custom_minimum_size = Vector2(side, side)
		f.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxFlat.new()
		sb.bg_color = u.color_lacquer
		sb.set_content_margin_all(u.lobby_portrait_border)
		f.add_theme_stylebox_override("panel", sb)
		var tex := CharacterRegistry.portrait(id)
		if tex != null:
			var r := TextureRect.new()
			r.texture = tex
			r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			r.material = UiTheme.pixel_image_material()
			_pictures.append(r)
			f.add_child(r)
		else:
			var l := MenuHelpers.label(CharacterRegistry.display_name(id).left(1), &"HeaderLabel",
					HORIZONTAL_ALIGNMENT_CENTER)
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			# Half the frame: the initial never grows it.
			l.add_theme_font_size_override("font_size", int(side * 0.5))
			f.add_child(l)
		_row.add_child(f)
		_frames.append(f)
