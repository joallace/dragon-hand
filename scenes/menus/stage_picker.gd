class_name StagePicker
extends Control
## The lobby's stage select, shown once everyone is ready (LobbyModel
## picking_stage): a big preview of the focused stage with its name and
## blurb, then a grid of cards, one per ArenaCatalog stage in IDS order and
## Random last (an ArenaCatalog "choice"). More stages add cards and rows;
## past Tuning.ui stage_visible_rows the grid scrolls. A stage without a
## thumbnail yet (tools/stage_thumbnails.tscn) gets a placeholder card.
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
var _preview: TextureRect
var _preview_fallback: Label
var _name: Label
var _blurb: Label
var _status: PromptLabel
var _hint: PromptLabel
var _scroll: ScrollContainer
var _grid: GridContainer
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


## Pictures in the pixel look's pixels while it's on (live).
func _apply_pixel_look() -> void:
	UiTheme.sync_settings()  # may run before UiTheme's own video_applied handler
	var m := UiTheme.pixel_image_material()
	for t in _pictures:
		t.material = m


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
	if moved:
		_cycle = 0.0
		if is_inside_tree() and choice < _cards.size():
			MenuHelpers.punch(_cards[choice]["panel"])
	_show_preview()
	(func() -> void:
		if is_inside_tree() and choice < _cards.size():
			_scroll.ensure_control_visible(_cards[choice]["panel"])).call_deferred()


## The stage the big preview shows now (Random: the one it is flipping past).
func previewed_stage() -> StringName:
	if ArenaCatalog.is_random(choice):
		return ArenaCatalog.IDS[posmod(_cycle_at, ArenaCatalog.IDS.size())]
	return ArenaCatalog.IDS[choice]


func _process(delta: float) -> void:
	var every := UiTheme.tuning().stage_random_cycle_seconds
	if not visible or not ArenaCatalog.is_random(choice) or every <= 0.0:
		return
	_cycle += delta
	if _cycle >= every:
		_cycle -= every
		_cycle_at += 1
		_show_preview()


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
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = u.stage_margin.x
	root.offset_right = -u.stage_margin.x
	root.offset_top = u.stage_margin.y
	root.offset_bottom = -u.stage_margin.y
	root.add_theme_constant_override("separation", u.stage_separation)
	add_child(root)

	_header = MenuHelpers.label("SELECT STAGE", &"HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
	root.add_child(_header)

	# The focused stage: preview on the left, name and blurb on the right.
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", u.stage_body_separation)
	root.add_child(body)
	var aspect := AspectRatioContainer.new()
	aspect.ratio = u.stage_preview_aspect
	aspect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	aspect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(aspect)
	var frame := PanelContainer.new()
	var fsb := UiTheme.panel_box(u.color_gold, u)
	fsb.bg_color = u.stage_missing_color
	fsb.set_content_margin_all(u.join_panel_border)
	frame.add_theme_stylebox_override("panel", fsb)
	aspect.add_child(frame)
	var shot := _thumb_holder(Vector2.ZERO)
	frame.add_child(shot["holder"])
	_preview = shot["texture"]
	_preview_fallback = shot["fallback"]

	var info := VBoxContainer.new()
	info.custom_minimum_size.x = u.stage_info_width
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", u.stage_separation)
	body.add_child(info)
	_name = MenuHelpers.label("", &"", HORIZONTAL_ALIGNMENT_LEFT)
	_name.add_theme_font_override("font", UiTheme.display_font())
	_name.add_theme_font_size_override("font_size", u.stage_name_font)
	_name.add_theme_color_override("font_color", u.color_gold_light)
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(_name)
	_blurb = MenuHelpers.label("", &"", HORIZONTAL_ALIGNMENT_LEFT)
	_blurb.add_theme_font_size_override("font_size", u.stage_blurb_font)
	_blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(_blurb)
	_status = MenuHelpers.prompt("", &"HeaderPrompt")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(_status)

	# Every choice as a card, in rows of stage_columns.
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# Scrolls (to the focused card) without a bar.
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	root.add_child(_scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Room for the focused card's glow.
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		pad.add_theme_constant_override(side, ceili(u.focus_glow_size))
	pad.add_child(center)
	_scroll.add_child(pad)
	_grid = GridContainer.new()
	_grid.columns = clampi(u.stage_columns, 1, ArenaCatalog.choice_count())
	_grid.add_theme_constant_override("h_separation", u.stage_card_separation)
	_grid.add_theme_constant_override("v_separation", u.stage_card_separation)
	center.add_child(_grid)
	for c in ArenaCatalog.choice_count():
		var card := _build_card(c)
		_cards.append(card)
		_grid.add_child(card["panel"])
	_grid.resized.connect(_fit_scroll)

	_hint = MenuHelpers.prompt("")
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_hint)


## The grid area: tall enough for stage_visible_rows rows (and the glow
## margin); more rows scroll. Sized from the laid-out grid.
func _fit_scroll() -> void:
	var u := UiTheme.tuning()
	var rows := ceili(float(ArenaCatalog.choice_count()) / _grid.columns)
	var row_h := (_grid.size.y + u.stage_card_separation) / rows
	var shown := mini(rows, maxi(u.stage_visible_rows, 1))
	_scroll.custom_minimum_size.y = shown * row_h - u.stage_card_separation + 2.0 * ceili(u.focus_glow_size)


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


func _on_card_input(event: InputEvent, c: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		choice_clicked.emit(c)
		accept_event()
