class_name StoryCard
extends VBoxContainer
## The top of the story map's panel: the picture of the stage the player
## looks at (the node the run stands on, or the exit under the cursor:
## show_node) with its name over it, then a row per player: portrait, name,
## gold (a coin and a number), health bar; a party's rows are slim, each
## player's tag and name in their colour. Reads a StoryRun, never changes it.

const COIN := preload("res://assets/ui/coin.svg")

var run: StoryRun
var _shown := -1
var _picture: TextureRect
var _emblem: TextureRect
var _back: ColorRect
var _kicker: Label
var _place: Label
var _pictures: Array[TextureRect] = []


static func create(p_run: StoryRun, portrait: bool) -> StoryCard:
	var c := StoryCard.new()
	c.name = "Card"
	c.run = p_run
	c._build(portrait)
	c.show_node(p_run.node)
	return c


func _ready() -> void:
	Settings.video_applied.connect(_apply_pixel_look)
	resized.connect(_fit)
	_fit()


## The node the picture shows.
func shown_node() -> int:
	return _shown


## The stage picture on screen (null: a stop that isn't a fight).
func stage_picture() -> Texture2D:
	return _picture.texture


## Show node `i`'s picture and name.
func show_node(i: int) -> void:
	var m := run.map()
	var n := m.node(i) if m != null else null
	if n == null:
		return
	_shown = i
	_picture.texture = ArenaCatalog.preview(n.arena_id) if n.is_fight() else null
	_emblem.visible = _picture.texture == null
	_back.color = StoryMapView.kind_color(n.kind).darkened(0.7)
	_kicker.text = kicker_text(run, i).to_upper()
	_place.text = StoryMapView.node_name(m, i)
	_fit()


## The small line over the name: "Stage 2 of 5  ·  New York", "Shop".
static func kicker_text(p_run: StoryRun, i: int) -> String:
	var m := p_run.map()
	var n := m.node(i)
	match n.kind:
		StoryMapNode.Kind.STAGE:
			var k := m.stage_index(i)
			return "Stage %d of %d  ·  %s" % [k + 1, p_run.stage_count(),
					"Beaten" if k < p_run.stage else n.place_name]
		StoryMapNode.Kind.HQ:
			return "Final stage"
		StoryMapNode.Kind.SHOP:
			return "Shop"
		StoryMapNode.Kind.GIVE:
			return "Give gold back"
	return "The journey starts"


## A coin and `amount`, for a row.
static func coin_label(amount: int, text_name: String) -> HBoxContainer:
	var u := UiTheme.tuning()
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", u.story_map_card_separation)
	var coin := _image(COIN, TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	coin.name = "Coin"
	coin.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	coin.custom_minimum_size = Vector2.ONE * u.story_map_coin_size
	row.add_child(coin)
	var l := MenuHelpers.label(str(amount), &"")
	l.name = text_name
	l.add_theme_font_override("font", UiTheme.tight_bold_font())
	l.add_theme_color_override("font_color", u.color_gold_light)
	row.add_child(l)
	return row


static func _image(tex: Texture2D, mode: TextureRect.StretchMode) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = mode
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _build(portrait: bool) -> void:
	var u := UiTheme.tuning()
	add_theme_constant_override("separation", u.story_map_card_separation)
	add_child(_build_banner(portrait))
	for p in run.players:
		add_child(_build_player(p))
	_apply_pixel_look()


func _build_banner(portrait: bool) -> Control:
	var u := UiTheme.tuning()
	var frame := Panel.new()
	frame.name = "Banner"
	frame.clip_contents = true
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.custom_minimum_size.y = u.story_map_party_banner_height if run.is_party() \
			else (u.story_map_banner_height_portrait if portrait else u.story_map_banner_height)
	_back = ColorRect.new()
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture = _image(null, TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	_picture.name = "StagePicture"
	_pictures.append(_picture)
	# A shop or a give stop: a big coin over the caption.
	_emblem = _image(COIN, TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	_pictures.append(_emblem)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.35, 1.0])
	g.colors = PackedColorArray([Color(u.color_outline, 0.0), Color(u.color_outline, u.story_map_banner_shade)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 1
	gt.fill_to = Vector2(0, 1)
	var shade := _image(gt, TextureRect.STRETCH_SCALE)
	var text := VBoxContainer.new()
	text.alignment = BoxContainer.ALIGNMENT_END
	text.add_theme_constant_override("separation", 0)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kicker = MenuHelpers.label("", &"", HORIZONTAL_ALIGNMENT_CENTER)
	_kicker.add_theme_font_override("font", UiTheme.tight_bold_font())
	_kicker.add_theme_font_size_override("font_size", u.story_map_kicker_font)
	_kicker.add_theme_color_override("font_color", u.color_gold_light)
	_place = MenuHelpers.label("", &"", HORIZONTAL_ALIGNMENT_CENTER)
	_place.name = "Place"
	_place.add_theme_font_override("font", UiTheme.display_font())
	_place.add_theme_font_size_override("font_size", u.story_map_name_font)
	for l: Label in [_kicker, _place]:
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_color_override("font_outline_color", u.color_outline)
		l.add_theme_constant_override("outline_size", u.story_map_text_outline)
		text.add_child(l)
	var border := Panel.new()
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	border.add_theme_stylebox_override("panel", _frame_box())
	for c: Control in [_back, _picture, _emblem, shade, text, border]:
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		frame.add_child(c)
	text.offset_bottom = -u.story_map_card_separation
	_emblem.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_emblem.offset_top = u.story_map_card_separation
	_emblem.offset_bottom = u.story_map_card_separation + u.story_map_banner_emblem
	return frame


## A thin gold frame over a picture.
static func _frame_box() -> LacquerBox:
	var u := UiTheme.tuning()
	var b := UiTheme.panel_box(u.color_gold, u)
	b.bg_color = Color.TRANSPARENT
	b.inner_line_color = Color.TRANSPARENT
	b.corner_cut = 0.0
	return b


func _build_player(p: Dictionary) -> Control:
	var u := UiTheme.tuning()
	var id := StringName(p["character"])
	var party := run.is_party()
	var row := HBoxContainer.new()
	row.name = "Player%d" % int(p.get("slot", 0))
	row.add_theme_constant_override("separation", u.story_map_card_separation * 2)
	var face := Control.new()
	face.name = "Portrait"
	face.clip_contents = true
	face.custom_minimum_size = Vector2.ONE * (u.story_map_party_portrait_size if party else u.story_map_portrait_size)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := ColorRect.new()
	bg.color = u.color_panel_raised
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic := _image(CharacterRegistry.portrait(id), TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	_pictures.append(pic)
	var border := Panel.new()
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	border.add_theme_stylebox_override("panel", _frame_box())
	for c: Control in [bg, pic, border]:
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		face.add_child(c)
	row.add_child(face)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 0 if party else u.story_map_card_separation / 2)
	row.add_child(col)
	# Name and gold at the two ends of the bar under them.
	var top := HBoxContainer.new()
	var who := MenuHelpers.label(MenuHelpers.character_name(id))
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	who.add_theme_font_override("font", UiTheme.tight_bold_font())
	top.add_child(who)
	var gold := coin_label(int(p["gold"]), "Gold")
	if party:
		who.text = "P%d  %s" % [int(p["slot"]) + 1, who.text]
		who.add_theme_color_override("font_color", StoryRun.color_of(p))
		for l: Label in [who, gold.get_node("Gold")]:
			l.add_theme_font_size_override("font_size", u.story_map_party_font)
		(gold.get_node("Coin") as Control).custom_minimum_size = Vector2.ONE * u.story_map_party_font
	_pictures.append(gold.get_node("Coin"))
	top.add_child(gold)
	col.add_child(top)
	var ratio := int(p["health_permille"]) / 1000.0
	var bar := HudHealthBar.new()
	bar.name = "HealthBar"
	bar.custom_minimum_size.y = u.story_map_party_health_height if party else u.story_map_health_height
	bar.set_ratio(ratio, true)
	col.add_child(bar)
	if party:
		return row
	var under := HBoxContainer.new()
	var percent := MenuHelpers.label("%d%%" % roundi(ratio * 100.0))
	percent.name = "HealthPercent"
	percent.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# A player who ended the last stage down gets no top-up
	# (StoryRun.start_health); at full health there is nothing to add.
	var note := MenuHelpers.label("", &"", HORIZONTAL_ALIGNMENT_RIGHT)
	note.name = "TopUp"
	if bool(p.get("revived", false)):
		note.text = "No top-up after a knockout"
	elif ratio < 1.0:
		note.text = "+%d%% next stage" % roundi(Tuning.story.stage_start_heal_ratio * 100.0)
	note.add_theme_color_override("font_color", u.color_jade)
	for l: Label in [percent, note]:
		l.add_theme_font_override("font", UiTheme.tight_bold_font())
		l.add_theme_font_size_override("font_size", u.story_map_kicker_font)
		under.add_child(l)
	col.add_child(under)
	return row


func _apply_pixel_look() -> void:
	var m := UiTheme.pixel_image_material()
	for t in _pictures:
		t.material = m
	_fit()


func _fit() -> void:
	if not is_inside_tree() or size.x <= 0.0:
		return
	var u := UiTheme.tuning()
	# The picture covers the banner's width; the height left over is cropped
	# mostly from the bottom (landmarks stand tall, the floor is dull).
	if _picture.texture != null:
		var box := (_picture.get_parent() as Control).size
		var tex := _picture.texture.get_size()
		var k := maxf(size.x / tex.x, box.y / tex.y)
		_picture.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_picture.size = tex * k
		_picture.position = Vector2((size.x - tex.x * k) * 0.5, (box.y - tex.y * k) * u.story_map_banner_crop)
	MenuHelpers.fit_label_width(_place, size.x - 4.0 * u.story_map_card_separation, u.story_map_name_font,
			u.story_map_name_min_font)
