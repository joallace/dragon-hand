class_name StagePicker
extends Control
## The lobby's stage select, shown once everyone is ready (LobbyModel
## picking_stage): a big preview of the focused stage with its name and
## blurb, then one strip of cards, one per ArenaCatalog stage in IDS order
## and Random last (an ArenaCatalog "choice"). The strip scrolls sideways to
## keep the focused card centred; while more cards lie past an edge they are
## cut off under a fade, a bobbing chevron (clickable) points that way, and
## pips under the strip count the cards and light the focused one. A stage
## without a thumbnail yet (tools/stage_thumbnails.tscn) gets a placeholder
## card.
##
## Draw-only: the Lobby owns the cursor (LobbyModel.stage_index), calls
## `show_choice` and turns clicks / taps (`choice_clicked`) into commands.
## Random's preview flips through the stages' thumbnails.

## A card was clicked / tapped (the Lobby focuses it, again = confirm).
signal choice_clicked(choice: int)

var choice: int = 0
## Thumbnails by stage id (null = none yet).
var _thumbs: Dictionary = {}
var _cards: Array[Dictionary] = []
var _header: Label
var _root: VBoxContainer
var _body: BoxContainer
var _aspect: AspectRatioContainer
var _info: VBoxContainer
var _preview: TextureRect
var _preview_fallback: Label
var _name: Label
var _blurb: Label
var _status: PromptLabel
var _hint: PromptLabel
var _portrait := false
var _scroll: ScrollContainer
## The scroll's content (glow margin) > centring box > the row of cards.
var _content: MarginContainer
var _center: CenterContainer
var _grid: HBoxContainer
var _arrows: Array[ScrollArrow] = []
## The edge fades, left then right.
var _fades: Array[Control] = []
var _pips: PagePips
var _scroll_tween: Tween
var _bob_t := 0.0
var _cycle := 0.0
var _cycle_at := 0
## Every thumbnail / preview picture (pixel look: UiTheme.pixel_image_material).
var _pictures: Array[TextureRect] = []


func _init() -> void:
	name = "StagePicker"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for id: StringName in ArenaCatalog.IDS:
		_thumbs[id] = ArenaCatalog.preview(id)
	_build()
	show_choice(0)


func _ready() -> void:
	Settings.video_applied.connect(_apply_pixel_look)
	resized.connect(_fit)
	MenuHelpers.follow_orientation(self, _apply_orientation)


func _exit_tree() -> void:
	if Settings.video_applied.is_connected(_apply_pixel_look):
		Settings.video_applied.disconnect(_apply_pixel_look)


## Pictures in the pixel look's pixels while it's on (live).
func _apply_pixel_look() -> void:
	UiTheme.sync_settings()  # may run before UiTheme's own video_applied handler
	var m := UiTheme.pixel_image_material()
	for t in _pictures:
		t.material = m
	for a in _arrows:
		a.queue_redraw()
	_pips.queue_redraw()
	_fit()


## Where the cursor goes from `from` on a grid of `count` cards, `columns`
## wide: left / right step through the list (wrapping), up / down change row
## in the same column (wrapping to the other end of that column).
static func step(from: int, cmd: int, count: int, columns: int) -> int:
	if count <= 0:
		return 0
	columns = clampi(columns, 1, count)
	match cmd:
		LobbyModel.Cmd.LEFT:
			return posmod(from - 1, count)
		LobbyModel.Cmd.RIGHT:
			return posmod(from + 1, count)
		LobbyModel.Cmd.UP:
			if from - columns >= 0:
				return from - columns
			var col := from % columns
			return col + columns * ((count - 1 - col) / columns)
		LobbyModel.Cmd.DOWN:
			return from + columns if from + columns < count else from % columns
	return from


## Focus card `c`; `editable` = this machine moves the cursor (else it
## watches the host's); `status` is the line under the blurb.
func show_choice(c: int, editable: bool = true, status: String = "") -> void:
	var moved := c != choice
	choice = ArenaCatalog.clamp_choice(c)
	var u := UiTheme.tuning()
	for i in _cards.size():
		var card: Dictionary = _cards[i]
		var on := i == choice
		var sb: LacquerBox = card["style"]
		sb.border_color = u.color_focus if on else Color(u.color_gold, u.stage_card_border_alpha)
		sb.glow_color = Color(u.color_jade, u.focus_glow_alpha) if on else Color.TRANSPARENT
		sb.glow_size = u.focus_glow_size if on else 0.0
		(card["panel"] as Control).modulate.a = 1.0 if on else u.stage_card_dim_alpha
		(card["label"] as Label).add_theme_color_override("font_color", u.color_focus if on else u.color_text)
	_name.text = ArenaCatalog.choice_name(choice).to_upper()
	_blurb.text = ArenaCatalog.RANDOM_BLURB if ArenaCatalog.is_random(choice) \
			else ArenaCatalog.blurb(ArenaCatalog.IDS[choice])
	_status.template = status
	_hint.template = "{left_right} stage     {accept} fight!     {back} back" if editable \
			else "The host picks the stage     {back} back"
	_hint.touch_template = "Tap a stage to preview  ·  Tap again to fight!" if editable \
			else "The host picks the stage"
	_pips.current = choice
	if moved:
		_cycle = 0.0
		if is_inside_tree() and choice < _cards.size():
			MenuHelpers.punch(_cards[choice]["panel"])
	_show_preview()
	_fit()
	_center_on_choice.call_deferred(moved)


## Scroll the strip so the focused card sits in the middle (clamped to the
## ends), eased when `animate`.
func _center_on_choice(animate: bool) -> void:
	if not is_inside_tree() or choice >= _cards.size():
		return
	var target := scroll_target(choice)
	if _scroll_tween != null:
		_scroll_tween.kill()
	var secs := UiTheme.tuning().stage_scroll_seconds
	if animate and secs > 0.0 and is_visible_in_tree():
		_scroll_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_scroll_tween.tween_property(_scroll, "scroll_horizontal", target, secs)
	else:
		_scroll.scroll_horizontal = target


func _recenter_later() -> void:
	_center_on_choice.call_deferred(false)


## The strip's scroll offset that centres card `c`, clamped to the ends.
func scroll_target(c: int) -> int:
	var card: Control = _cards[c]["panel"]
	var x := card.position.x + _grid.position.x + _center.position.x
	var room := maxf(_content.size.x - _scroll.size.x, 0.0)
	return roundi(clampf(x + card.size.x * 0.5 - _scroll.size.x * 0.5, 0.0, room))


## Cards lie past the strip's left / right edge (scrolled out of view).
func more_left() -> bool:
	return _scroll.scroll_horizontal > 0


func more_right() -> bool:
	return _scroll.scroll_horizontal + _scroll.size.x < _content.size.x - 1.0


## The stage the big preview shows now (Random: the one it is flipping past).
func previewed_stage() -> StringName:
	if ArenaCatalog.is_random(choice):
		return ArenaCatalog.IDS[posmod(_cycle_at, ArenaCatalog.IDS.size())]
	return ArenaCatalog.IDS[choice]


func _process(delta: float) -> void:
	if not visible:
		return
	_update_edges(delta)
	var every := UiTheme.tuning().stage_random_cycle_seconds
	if not ArenaCatalog.is_random(choice) or every <= 0.0:
		return
	_cycle += delta
	if _cycle >= every:
		_cycle -= every
		_cycle_at += 1
		_show_preview()


## Chevrons and fades on the sides with more cards; the chevrons bob.
func _update_edges(delta: float) -> void:
	var u := UiTheme.tuning()
	_bob_t = fposmod(_bob_t + delta * u.stage_arrow_bob_hz, 1.0)
	# 0 -> 1 -> 0 once per cycle, eased at both ends.
	var bob := u.stage_arrow_bob * 0.5 * (1.0 - cos(TAU * _bob_t))
	var more: Array[bool] = [more_left(), more_right()]
	for i in 2:
		var a := _arrows[i]
		a.modulate.a = 1.0 if more[i] else 0.0
		a.mouse_filter = Control.MOUSE_FILTER_STOP if more[i] else Control.MOUSE_FILTER_IGNORE
		_fades[i].visible = more[i]
		if more[i] and not is_equal_approx(a.bob, bob):
			a.bob = bob
			a.queue_redraw()


func _show_preview() -> void:
	var u := UiTheme.tuning()
	var id := previewed_stage()
	var tex: Texture2D = _thumbs.get(id)
	var random := ArenaCatalog.is_random(choice)
	_preview.texture = tex
	_preview.modulate = Color(1, 1, 1, u.stage_random_preview_alpha) if random else Color.WHITE
	_preview_fallback.visible = random or tex == null
	_preview_fallback.text = "?" if random else ArenaCatalog.display_name(id)
	_preview_fallback.add_theme_font_size_override("font_size",
			u.stage_random_preview_glyph_font if random else u.stage_name_font)


# --- UI ------------------------------------------------------------------------

func _build() -> void:
	var u := UiTheme.tuning()
	add_child(AnimatedBackground.new())
	_root = VBoxContainer.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.offset_left = u.stage_margin.x
	_root.offset_right = -u.stage_margin.x
	_root.offset_top = u.stage_margin.y
	_root.offset_bottom = -u.stage_margin.y
	_root.add_theme_constant_override("separation", u.stage_separation)
	add_child(_root)
	var root := _root

	_header = MenuHelpers.label("SELECT STAGE", &"HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
	root.add_child(_header)

	# The focused stage: sideways preview left / info right; upright preview
	# full-width on top with name and blurb centered underneath.
	_body = BoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", u.stage_body_separation)
	root.add_child(_body)
	_aspect = AspectRatioContainer.new()
	_aspect.ratio = u.stage_preview_aspect
	_aspect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_aspect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(_aspect)
	var frame := PanelContainer.new()
	var fsb := UiTheme.panel_box(u.color_gold, u)
	fsb.bg_color = u.stage_missing_color
	fsb.set_content_margin_all(u.join_panel_border)
	frame.add_theme_stylebox_override("panel", fsb)
	_aspect.add_child(frame)
	var shot := _thumb_holder(Vector2.ZERO)
	frame.add_child(shot["holder"])
	_preview = shot["texture"]
	_preview_fallback = shot["fallback"]

	_info = VBoxContainer.new()
	_info.custom_minimum_size.x = u.stage_info_width
	_info.alignment = BoxContainer.ALIGNMENT_CENTER
	_info.add_theme_constant_override("separation", u.stage_separation)
	_body.add_child(_info)
	_name = MenuHelpers.label("", &"", HORIZONTAL_ALIGNMENT_LEFT)
	_name.add_theme_font_override("font", UiTheme.display_font())
	_name.add_theme_font_size_override("font_size", u.stage_name_font)
	_name.add_theme_color_override("font_color", u.color_gold_light)
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.add_child(_name)
	_blurb = MenuHelpers.label("", &"", HORIZONTAL_ALIGNMENT_LEFT)
	_blurb.add_theme_font_size_override("font_size", u.stage_blurb_font)
	_blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.add_child(_blurb)
	_status = MenuHelpers.prompt("", &"HeaderPrompt")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.add_child(_status)

	# Every choice as a card, in one strip: [chevron] [strip + fades] [chevron].
	var strip_row := HBoxContainer.new()
	strip_row.add_theme_constant_override("separation", u.stage_arrow_gap)
	root.add_child(strip_row)
	var strip := MarginContainer.new()  # the scroll with the fades over its edges
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll = ScrollContainer.new()
	# Scrolls (to centre the focused card) without a bar; as tall as the cards.
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# Deferred: the scroll range catches up with a new size on its own sort.
	_scroll.resized.connect(_recenter_later)
	strip.add_child(_scroll)
	# Room for the focused card's glow.
	_content = MarginContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		_content.add_theme_constant_override(side, ceili(u.focus_glow_size))
	_scroll.add_child(_content)
	_content.resized.connect(_recenter_later)
	_center = CenterContainer.new()  # centres the strip when it fits
	_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(_center)
	_grid = HBoxContainer.new()
	_grid.add_theme_constant_override("separation", u.stage_card_separation)
	_center.add_child(_grid)
	for c in ArenaCatalog.choice_count():
		var card := _build_card(c)
		_cards.append(card)
		_grid.add_child(card["panel"])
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
		a.custom_minimum_size = u.stage_arrow_size
		a.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		a.color = u.color_gold_light
		a.shadow = u.color_outline
		a.gui_input.connect(_on_arrow_input.bind(-1 if i == 0 else 1))
		_arrows.append(a)
	strip_row.add_child(_arrows[0])
	strip_row.add_child(strip)
	strip_row.add_child(_arrows[1])

	_pips = PagePips.new()
	_pips.count = ArenaCatalog.choice_count()
	_pips.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	root.add_child(_pips)

	_hint = MenuHelpers.prompt("")
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_hint)


## Sideways: preview left, name and blurb right. Upright: preview full-width
## on top (so the picture fills the screen width) with name and blurb below.
func _apply_orientation(portrait: bool) -> void:
	_portrait = portrait
	var u := UiTheme.tuning()
	_body.vertical = portrait
	_body.alignment = BoxContainer.ALIGNMENT_CENTER if portrait else BoxContainer.ALIGNMENT_BEGIN
	_body.add_theme_constant_override("separation",
			u.stage_body_separation_portrait if portrait else u.stage_body_separation)
	_aspect.size_flags_vertical = Control.SIZE_FILL if portrait else Control.SIZE_EXPAND_FILL
	_info.custom_minimum_size.x = 0.0 if portrait else u.stage_info_width
	_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL if portrait else Control.SIZE_FILL
	_info.size_flags_vertical = Control.SIZE_FILL if portrait else Control.SIZE_EXPAND_FILL
	var align := HORIZONTAL_ALIGNMENT_CENTER if portrait else HORIZONTAL_ALIGNMENT_LEFT
	_name.horizontal_alignment = align
	_blurb.horizontal_alignment = align
	_status.horizontal_alignment = align
	_fit()


## Margins, header clearance from TouchUi's Back button upright, and stage
## name width fitting.
func _fit() -> void:
	if _root == null or not is_inside_tree():
		return
	var u := UiTheme.tuning()
	var m := u.stage_margin_portrait if _portrait else u.stage_margin
	_root.offset_left = m.x
	_root.offset_right = -m.x
	_root.offset_bottom = -m.y
	var avail_w := maxf(size.x - 2.0 * m.x, 0.0)
	if _portrait:
		var back := MenuHelpers.back_button_rect()
		MenuHelpers.fit_label_width(_header, avail_w, u.font_header, u.stage_name_min_font)
		var hdr_w := _header.get_theme_font(&"font").get_string_size(_header.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				_header.get_theme_font_size(&"font_size")).x
		var fits_beside := size.x > 0.0 and (size.x - hdr_w) * 0.5 >= back.end.x + u.back_clearance_gap
		if fits_beside:
			_root.offset_top = m.y
			_header.custom_minimum_size.y = MenuHelpers.back_clearance_y(m.y)
		else:
			_root.offset_top = back.end.y + u.back_clearance_gap
			_header.custom_minimum_size.y = 0.0
		MenuHelpers.fit_label_width(_name, avail_w, u.stage_name_font_portrait, u.stage_name_min_font)
		var ideal_h := avail_w / maxf(u.stage_preview_aspect, 0.1)
		var max_h := maxf(size.y * u.stage_preview_max_height_ratio, u.stage_preview_min_height) if size.y > 0.0 else ideal_h
		_aspect.custom_minimum_size.y = minf(ideal_h, max_h)
	else:
		_root.offset_top = m.y
		_header.custom_minimum_size.y = 0.0
		_aspect.custom_minimum_size.y = 0.0
		if _header.has_theme_font_size_override(&"font_size"):
			_header.remove_theme_font_size_override(&"font_size")
		_name.add_theme_font_size_override("font_size", u.stage_name_font)


## Lacquer fading out from one edge of the strip over the cards cut off there.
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
	r.custom_minimum_size.x = u.stage_edge_fade_width
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.visible = false
	return r


func _build_card(c: int) -> Dictionary:
	var u := UiTheme.tuning()
	var panel := PanelContainer.new()
	var sb := UiTheme.panel_box(u.color_gold, u)
	sb.set_content_margin_all(u.join_compact_panel_margin)
	panel.add_theme_stylebox_override("panel", sb)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.gui_input.connect(_on_card_input.bind(c))
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(col)
	var thumb := _thumb_holder(u.stage_card_size)
	col.add_child(thumb["holder"])
	var random := ArenaCatalog.is_random(c)
	var tex: Texture2D = null if random else _thumbs.get(ArenaCatalog.IDS[c])
	(thumb["texture"] as TextureRect).texture = tex
	var fallback: Label = thumb["fallback"]
	fallback.visible = random or tex == null
	fallback.text = "?" if random else ArenaCatalog.display_name(ArenaCatalog.IDS[c])
	fallback.add_theme_font_size_override("font_size", u.stage_random_glyph_font if random else u.stage_card_font)
	var label := MenuHelpers.label(ArenaCatalog.choice_name(c), &"", HORIZONTAL_ALIGNMENT_CENTER)
	label.add_theme_font_override("font", UiTheme.button_font())
	label.add_theme_font_size_override("font_size", u.stage_card_font)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.custom_minimum_size.x = u.stage_card_size.x
	col.add_child(label)
	return {"panel": panel, "style": sb, "label": label, "texture": thumb["texture"]}


## A clipped box with a thumbnail filling it (cropped to cover) and a label
## over it for a missing thumbnail / Random's "?".
func _thumb_holder(min_size: Vector2) -> Dictionary:
	var u := UiTheme.tuning()
	var holder := Control.new()
	holder.custom_minimum_size = min_size
	holder.clip_contents = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := ColorRect.new()
	bg.color = u.stage_missing_color
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(bg)
	var tex := TextureRect.new()
	tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tex.material = UiTheme.pixel_image_material()
	_pictures.append(tex)
	holder.add_child(tex)
	var fallback := Label.new()
	fallback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fallback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fallback.add_theme_font_override("font", UiTheme.display_font())
	fallback.add_theme_color_override("font_color", u.color_gold_light)
	fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(fallback)
	return {"holder": holder, "texture": tex, "fallback": fallback}


## A chevron click focuses the next card that way (like a card click).
func _on_arrow_input(event: InputEvent, dir: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		choice_clicked.emit(posmod(choice + dir, _cards.size()))
		accept_event()


func _on_card_input(event: InputEvent, c: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		choice_clicked.emit(c)
		accept_event()
