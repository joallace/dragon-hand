class_name CharacterStrip
extends HFlowContainer
## A lobby card's character picker: a small framed portrait per character
## (CharacterRegistry.portrait; a character without one shows its initial),
## so the whole roster is visible at a glance. The picked one is framed in
## the card's colour (one px thicker while the player's cursor is on the
## row), the others are dimmed. Wraps onto a second line if the roster
## outgrows the card. Display only: the card's rows pick the character.

var _ids: Array[StringName] = []
var _frames: Array[PanelContainer] = []
var _compact := false


func _init() -> void:
	alignment = FlowContainer.ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Show `ids`, `selected` picked in `color`; `focused`: the player's cursor
## is on the row.
func show_pick(ids: Array[StringName], selected: int, color: Color, focused: bool, compact: bool) -> void:
	if ids != _ids or compact != _compact:
		_build(ids, compact)
	var u := UiTheme.tuning()
	for i in _frames.size():
		var on := i == selected
		var sb := _frames[i].get_theme_stylebox("panel") as StyleBoxFlat
		sb.border_color = color if on else u.color_text_dim
		sb.set_border_width_all(u.lobby_portrait_border + (1 if on and focused else 0))
		_frames[i].modulate.a = 1.0 if on else u.lobby_portrait_dim_alpha


## The frame of character `i` (tests).
func frame(i: int) -> PanelContainer:
	return _frames[i] if i >= 0 and i < _frames.size() else null


func _build(ids: Array[StringName], compact: bool) -> void:
	for f in _frames:
		remove_child(f)
		f.queue_free()
	_frames.clear()
	_ids = ids.duplicate()
	_compact = compact
	var u := UiTheme.tuning()
	var multi := ids.size() > u.lobby_portrait_row_cap
	var gap := u.lobby_multi_portrait_gap if multi else u.lobby_portrait_gap
	add_theme_constant_override("h_separation", gap)
	add_theme_constant_override("v_separation", gap)
	var side := (u.lobby_compact_multi_portrait_size if compact else u.lobby_multi_portrait_size) if multi \
			else (u.lobby_compact_portrait_size if compact else u.lobby_portrait_size)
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
			f.add_child(r)
		else:
			var l := MenuHelpers.label(CharacterRegistry.display_name(id).left(1), &"HeaderLabel",
					HORIZONTAL_ALIGNMENT_CENTER)
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			# Half the frame: the initial never grows it.
			l.add_theme_font_size_override("font_size", int(side * 0.5))
			f.add_child(l)
		add_child(f)
		_frames.append(f)
