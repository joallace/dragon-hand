class_name StoryFighterSelect
extends VBoxContainer
## Story mode's new-run screen body (StoryScreen with no run): the picked
## fighter large in the middle (a one-slot LobbyLineup: shows off a move
## when picked, powers up while Start Run is focused), its card at the side
## (name, tagline, CharacterSheet stat bars + difficulty, strength /
## weakness), the menu column on the other side (Difficulty, Start Run, Play
## Together = a party, in the lobby, Main Menu), and under them a strip of
## roster portraits that scrolls sideways to keep the pick centred (chevrons
## and fades past an edge, like the stage picker's).
##
## Left / right pick the fighter from the strip and from the Start Run /
## Main Menu buttons (the Difficulty row steps its own value); accept on the
## strip starts the run. A click / tap on a portrait picks it, on a chevron
## steps that way. Upright: preview, card, strip and menu stacked.
##
## Difficulty is hidden (Tuning.ui.story_difficulty_shown) until a run uses
## its pick (`difficulty_index`).

## Start Run (the button, or accept on the strip).
signal start_requested
## Play Together: a party, gathered in the lobby.
signal party_requested
## Main Menu.
signal main_menu_requested

## Starting a run sounds bigger than a plain confirm.
const START_SOUND := &"ui_start"

var ids: Array[StringName] = []
## Index of the picked fighter in `ids`.
var pick: int = 0
var difficulty: OptionSelector
var start_button: Button
var party_button: Button
var menu_button: Button
## The portrait strip (focusable: left / right pick).
var roster: PanelContainer
var _portrait := false
var _lineup: LobbyLineup
var _info_panel: PanelContainer
var _roster_box: LacquerBox
var _name: Label
var _tagline: Label
var _stats: StatBars
var _traits: Array[Label] = []
var _scroll: ScrollContainer
var _content: MarginContainer
var _center: CenterContainer
var _row: HBoxContainer
## Per fighter: {"panel", "style", "label"}.
var _cards: Array[Dictionary] = []
var _arrows: Array[ScrollArrow] = []
var _fades: Array[Control] = []
var _pictures: Array[TextureRect] = []
var _scroll_tween: Tween
var _bob_t := 0.0


## `p_ids` the fighters, `p_pick` the one picked first, `p_difficulty` the
## Difficulty row's pick; `portrait`: lay out upright.
static func create(p_ids: Array[StringName], p_pick: int, p_difficulty: int, portrait: bool) -> StoryFighterSelect:
	var s := StoryFighterSelect.new()
	s.name = "FighterSelect"
	s.ids = p_ids.duplicate()
	s._portrait = portrait
	s._build(p_difficulty)
	s.pick = clampi(p_pick, 0, maxi(s.ids.size() - 1, 0))
	return s


func _ready() -> void:
	Settings.video_applied.connect(_apply_pixel_look)
	# One loop, up / down: strip, Difficulty (if shown), Start Run, Main Menu, strip
	# (beside the preview, geometry alone would wander). Left / right never
	# leave the menu (they pick the fighter there).
	var top: Control = difficulty if difficulty.visible else start_button
	roster.focus_neighbor_bottom = roster.get_path_to(top)
	top.focus_neighbor_top = top.get_path_to(roster)
	menu_button.focus_neighbor_bottom = menu_button.get_path_to(roster)
	roster.focus_neighbor_top = roster.get_path_to(menu_button)
	# Tab follows the same loop.
	roster.focus_next = roster.get_path_to(top)
	top.focus_previous = top.get_path_to(roster)
	menu_button.focus_next = menu_button.get_path_to(roster)
	roster.focus_previous = roster.get_path_to(menu_button)
	for c: Control in [roster, difficulty, start_button, party_button, menu_button]:
		c.focus_neighbor_left = c.get_path_to(c)
		c.focus_neighbor_right = c.get_path_to(c)
	_show_pick(false)


## The Difficulty row's pick.
func difficulty_index() -> int:
	return difficulty.index


func picked_id() -> StringName:
	return ids[pick] if pick >= 0 and pick < ids.size() else &""


## Focus the strip (the screen's first focus).
func focus_default() -> void:
	_focus_roster.call_deferred()


## Deferred: a rebuild may have taken the strip off screen since.
func _focus_roster() -> void:
	if roster.is_inside_tree():
		roster.grab_focus()


## Pick fighter `i` (wraps).
func set_pick(i: int) -> void:
	if ids.is_empty():
		return
	var n := posmod(i, ids.size())
	if n == pick:
		return
	pick = n
	Sfx.play(&"ui_move")
	if pick < _cards.size():
		MenuHelpers.punch(_cards[pick]["panel"])
	_show_pick(true)


func step(dir: int) -> void:
	set_pick(pick + dir)


## The big preview (tests).
func lineup() -> LobbyLineup:
	return _lineup


func _apply_pixel_look() -> void:
	UiTheme.sync_settings()
	var m := UiTheme.pixel_image_material()
	for t in _pictures:
		t.material = m
	for a in _arrows:
		a.queue_redraw()
	_fit_info_name()
	_fit_card_labels()
	if difficulty != null:
		MenuHelpers.fit_row_text(difficulty)


func _build(p_difficulty: int) -> void:
	var u := UiTheme.tuning()
	add_theme_constant_override("separation", u.story_select_separation)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_lineup = LobbyLineup.new(u.story_select_view_height, u.story_select_look_y, 0.0)
	_lineup.name = "Preview"
	_lineup.fit_scale = fit_scale_for_roster(ids)
	_lineup.set_slot_count(1)
	_lineup.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lineup.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lineup.custom_minimum_size.y = u.story_select_preview_min_height

	var info := _build_info()
	var menu := _build_menu(p_difficulty)
	var strip := _build_strip()
	if _portrait:
		add_child(_lineup)
		add_child(info)
		add_child(strip)
		add_child(menu)
		return
	var body := HBoxContainer.new()
	body.name = "Body"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", u.story_select_body_separation)
	menu.custom_minimum_size.x = u.story_select_side_width
	menu.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.custom_minimum_size.x = u.story_select_side_width
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	body.add_child(menu)
	body.add_child(_lineup)
	body.add_child(info)
	add_child(body)
	add_child(strip)


## The menu column: Difficulty, Start Run, Main Menu.
func _build_menu(p_difficulty: int) -> VBoxContainer:
	var u := UiTheme.tuning()
	difficulty = MenuHelpers.selector("Difficulty", u.story_difficulties,
			clampi(p_difficulty, 0, maxi(u.story_difficulties.size() - 1, 0)))
	difficulty.name = "Difficulty"
	difficulty.visible = u.story_difficulty_shown  # before vlist links the focus
	start_button = MenuHelpers.button("Start Run", func() -> void: start_requested.emit(), false, START_SOUND)
	start_button.name = "StartRun"
	party_button = MenuHelpers.button("Play Together", func() -> void: party_requested.emit())
	party_button.name = "PlayTogether"
	menu_button = MenuHelpers.button("Main Menu", func() -> void: main_menu_requested.emit())
	menu_button.name = "MainMenu"
	var menu := MenuHelpers.vlist([difficulty, start_button, party_button, menu_button], _portrait)
	menu.name = "Menu"
	if not _portrait:
		for c: Control in [difficulty, start_button, party_button, menu_button]:
			c.custom_minimum_size.x = u.story_select_side_width
			c.size_flags_horizontal = Control.SIZE_FILL
	for b: Control in [start_button, party_button, menu_button]:
		b.gui_input.connect(_on_side_input)
	# Power up while the run is one press away.
	start_button.focus_entered.connect(_refresh_preview)
	start_button.focus_exited.connect(_refresh_preview)
	return menu


## The picked fighter's card.
func _build_info() -> PanelContainer:
	var u := UiTheme.tuning()
	var panel := PanelContainer.new()
	panel.name = "Info"
	panel.add_theme_stylebox_override("panel", UiTheme.panel_box(u.color_gold, u))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.resized.connect(_fit_info_name)
	_info_panel = panel
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", u.story_select_info_separation)
	panel.add_child(col)
	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", u.story_select_info_group_separation)
	col.add_child(header)
	_name = MenuHelpers.label("", &"", HORIZONTAL_ALIGNMENT_CENTER)
	_name.name = "FighterName"
	_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name.add_theme_font_override("font", UiTheme.display_font())
	_name.add_theme_font_size_override("font_size", u.story_select_name_font)
	_name.add_theme_color_override("font_color", u.color_focus)
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_child(_name)
	_tagline = MenuHelpers.label("", &"", HORIZONTAL_ALIGNMENT_CENTER)
	_tagline.add_theme_font_override("font", UiTheme.button_font())
	_tagline.add_theme_font_size_override("font_size", u.story_select_tagline_font)
	_tagline.add_theme_color_override("font_color", u.color_gold_light)
	_tagline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(_tagline)
	_stats = StatBars.new()
	_stats.name = "Stats"
	_stats.font_size = u.story_select_stat_font
	_stats.pip_scale = u.story_select_pip_scale
	# Beside the preview: one column; upright the card is wide.
	_stats.max_columns = 0 if _portrait else 1
	col.add_child(_stats)
	var traits_box := VBoxContainer.new()
	traits_box.add_theme_constant_override("separation", u.story_select_info_group_separation)
	col.add_child(traits_box)
	# Strength in jade, weakness in ember (CharacterDef.traits order).
	for c: Color in [u.color_jade, u.color_ember]:
		var t := MenuHelpers.label("", &"", HORIZONTAL_ALIGNMENT_CENTER)
		t.add_theme_font_override("font", UiTheme.tight_font())
		t.add_theme_color_override("font_color", c)
		t.add_theme_font_size_override("font_size", u.story_select_trait_font)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		traits_box.add_child(t)
		_traits.append(t)
	return panel


## The portrait strip with its chevrons and edge fades.
func _build_strip() -> HBoxContainer:
	var u := UiTheme.tuning()
	var strip_row := HBoxContainer.new()
	strip_row.name = "Strip"
	strip_row.add_theme_constant_override("separation", u.stage_arrow_gap)
	roster = PanelContainer.new()
	roster.name = "Fighter"
	roster.focus_mode = Control.FOCUS_ALL
	roster.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roster_box = UiTheme.panel_box(Color(u.color_gold, u.stage_card_border_alpha), u)
	_roster_box.set_content_margin_all(u.join_compact_panel_margin)
	roster.add_theme_stylebox_override("panel", _roster_box)
	roster.gui_input.connect(_on_roster_input)
	roster.focus_entered.connect(_refresh_roster_focus)
	roster.focus_exited.connect(_refresh_roster_focus)
	var stack := MarginContainer.new()  # the scroll with the fades over its edges
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	roster.add_child(stack)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	_scroll.resized.connect(_recenter_later)
	stack.add_child(_scroll)
	_content = MarginContainer.new()  # room for the picked card's glow
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.mouse_filter = Control.MOUSE_FILTER_PASS
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		_content.add_theme_constant_override(side, ceili(u.focus_glow_size))
	_content.resized.connect(_recenter_later)
	_scroll.add_child(_content)
	_center = CenterContainer.new()  # centres the strip when it fits
	_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_center.mouse_filter = Control.MOUSE_FILTER_PASS
	_content.add_child(_center)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", u.story_select_card_separation)
	_row.mouse_filter = Control.MOUSE_FILTER_PASS
	_center.add_child(_row)
	for i in ids.size():
		var card := _build_card(i)
		_cards.append(card)
		_row.add_child(card["panel"])
	_fit_card_labels()
	var fades := HBoxContainer.new()
	fades.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(fades)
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
	strip_row.add_child(roster)
	strip_row.add_child(_arrows[1])
	return strip_row


func _build_card(i: int) -> Dictionary:
	var u := UiTheme.tuning()
	var id := ids[i]
	var panel := PanelContainer.new()
	panel.name = "Card%d" % i
	var sb := UiTheme.panel_box(u.color_gold, u)
	sb.set_content_margin_all(u.lobby_portrait_border)
	panel.add_theme_stylebox_override("panel", sb)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.gui_input.connect(_on_card_input.bind(i))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", u.story_select_card_label_gap)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(col)
	var holder := Control.new()
	holder.custom_minimum_size = u.story_select_portrait_size
	holder.clip_contents = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(holder)
	var bg := ColorRect.new()
	bg.color = u.color_lacquer
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(bg)
	var tex := CharacterRegistry.portrait(id)
	if tex != null:
		var r := TextureRect.new()
		r.texture = tex
		r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.material = UiTheme.pixel_image_material()
		_pictures.append(r)
		holder.add_child(r)
	else:
		var l := MenuHelpers.label(CharacterRegistry.display_name(id).left(1), &"HeaderLabel",
				HORIZONTAL_ALIGNMENT_CENTER)
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", int(u.story_select_portrait_size.y * u.story_select_initial_ratio))
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(l)
	var label := MenuHelpers.label(MenuHelpers.character_name(id), &"", HORIZONTAL_ALIGNMENT_CENTER)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", UiTheme.tight_bold_font())
	label.add_theme_font_size_override("font_size", u.story_select_card_font)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.custom_minimum_size.x = u.story_select_portrait_size.x
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(label)
	return {"panel": panel, "style": sb, "label": label}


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


## Cards, card and preview follow the pick.
func _show_pick(animate: bool) -> void:
	var u := UiTheme.tuning()
	for i in _cards.size():
		var card: Dictionary = _cards[i]
		var on := i == pick
		var sb: LacquerBox = card["style"]
		sb.border_color = u.color_focus if on else Color(u.color_gold, u.stage_card_border_alpha)
		sb.glow_color = Color(u.color_jade, u.focus_glow_alpha) if on else Color.TRANSPARENT
		sb.glow_size = u.focus_glow_size if on else 0.0
		(card["panel"] as Control).modulate.a = 1.0 if on else u.story_select_card_dim_alpha
		(card["label"] as Label).add_theme_color_override("font_color", u.color_focus if on else u.color_text)
	_refresh_info()
	_refresh_preview()
	_refresh_roster_focus()
	_center_on_pick.call_deferred(animate)


func _refresh_info() -> void:
	var u := UiTheme.tuning()
	var id := picked_id()
	var d := CharacterRegistry.load_def(id) if id != &"" else null
	_name.text = MenuHelpers.character_name(id).to_upper() if id != &"" else ""
	_fit_info_name()
	_tagline.visible = d != null and d.tagline != ""
	_stats.visible = d != null
	for k in _traits.size():
		_traits[k].visible = d != null and k < d.traits.size()
		if _traits[k].visible:
			_traits[k].text = d.traits[k]
	if d == null:
		return
	_tagline.text = d.tagline.to_upper()
	# A story run starts with balanced stats (StoryRun.create's default).
	var pips := CharacterSheet.pips(id)
	var rows: Array[Dictionary] = []
	for st in CharacterSheet.Stat.size():
		rows.append({"name": CharacterSheet.NAMES[st], "value": pips[st], "max": u.lobby_stat_pips,
			"color": u.color_jade})
	rows.append({"name": "DIFFICULTY", "value": clampi(d.difficulty, 1, u.lobby_difficulty_max),
		"max": u.lobby_difficulty_max, "color": u.color_gold})
	_stats.rows = rows


func _info_inner_width() -> float:
	if _info_panel == null:
		return 0.0
	var sb := _info_panel.get_theme_stylebox("panel")
	var pad := (sb.content_margin_left + sb.content_margin_right) if sb != null else 0.0
	var w := _info_panel.size.x if _info_panel.size.x > 0.0 else _info_panel.custom_minimum_size.x
	return maxf(w - pad, 0.0)


func _fit_info_name() -> void:
	if _name == null:
		return
	var u := UiTheme.tuning()
	MenuHelpers.fit_label_width(_name, _info_inner_width(), u.story_select_name_font,
			u.story_select_name_min_font)


func _fit_card_labels() -> void:
	var u := UiTheme.tuning()
	var h := UiTheme.tight_bold_font().get_height(u.story_select_card_font)
	for card in _cards:
		var l: Label = card["label"]
		MenuHelpers.fit_label_width(l, u.story_select_portrait_size.x, u.story_select_card_font,
				u.story_select_card_min_font)
		l.custom_minimum_size.y = h


func _refresh_preview() -> void:
	var id := picked_id()
	if id == &"" or _lineup == null:
		return
	var ready := start_button != null and start_button.has_focus()
	var d := CharacterRegistry.load_def(id)
	var color := d.color if d != null else Color.WHITE
	_lineup.show_slot(0, id, color, ready)


## How much the preview's view grows to fit fighter `id` (1 up to the framing's
## body height, else its height over that; horned / crested generals add
## headroom).
static func fit_scale_for(id: StringName) -> float:
	var d := CharacterRegistry.load_def(id)
	var u := UiTheme.tuning()
	var fit := u.story_select_fit_body_scale
	if d == null or fit <= 0.0 or d.body_scale.y <= fit:
		return 1.0
	var headroom := u.story_select_fit_headroom if CharacterRegistry.is_general(id) else 0.0
	return d.body_scale.y / fit * (1.0 + headroom)


## One fixed framing scale for the whole roster `p_ids`: fits the tallest
## fighter so it occupies 1.0 of the preview height and shorter fighters scale
## to their true fraction ([0, 1]) without zooming the camera.
static func fit_scale_for_roster(p_ids: Array[StringName]) -> float:
	var best := 1.0
	for id in p_ids:
		best = maxf(best, fit_scale_for(id))
	return best


## The strip's frame lights while it has the cursor.
func _refresh_roster_focus() -> void:
	var u := UiTheme.tuning()
	var on := roster.has_focus()
	_roster_box.border_color = u.color_focus if on else Color(u.color_gold, u.stage_card_border_alpha)


## Scroll the strip so the picked card sits in the middle (clamped to the
## ends), eased when `animate`.
func _center_on_pick(animate: bool) -> void:
	if not is_inside_tree() or pick >= _cards.size():
		return
	var target := scroll_target(pick)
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


## The strip's scroll offset that centres card `i`, clamped to the ends.
func scroll_target(i: int) -> int:
	var card: Control = _cards[i]["panel"]
	var x := card.position.x + _row.position.x + _center.position.x
	var room := maxf(_content.size.x - _scroll.size.x, 0.0)
	return roundi(clampf(x + card.size.x * 0.5 - _scroll.size.x * 0.5, 0.0, room))


## Cards lie past the strip's left / right edge.
func more_left() -> bool:
	return _scroll.scroll_horizontal > 0


func more_right() -> bool:
	return _scroll.scroll_horizontal + _scroll.size.x < _content.size.x - 1.0


## Chevrons and fades on the sides with more cards; the chevrons bob.
func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var u := UiTheme.tuning()
	_bob_t = fposmod(_bob_t + delta * u.stage_arrow_bob_hz, 1.0)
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


func _on_roster_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left", true):
		step(-1)
		roster.accept_event()
	elif event.is_action_pressed("ui_right", true):
		step(1)
		roster.accept_event()
	elif event.is_action_pressed("ui_accept"):
		roster.accept_event()
		Sfx.play(START_SOUND)
		start_requested.emit()


## Left / right on Start Run / Main Menu pick the fighter too.
func _on_side_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left", true):
		step(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_right", true):
		step(1)
		get_viewport().set_input_as_handled()


func _on_card_input(event: InputEvent, i: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		roster.grab_focus()
		set_pick(i)
		get_viewport().set_input_as_handled()


func _on_arrow_input(event: InputEvent, dir: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		step(dir)
		get_viewport().set_input_as_handled()
