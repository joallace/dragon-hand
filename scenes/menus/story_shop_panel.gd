class_name StoryShopPanel
extends VBoxContainer
## The story shop (docs/SPEC_story.md §7), shown by StoryScreen between
## stages in place of the map. Pictures over words: a grid of tiles, one per
## item (StoryItems, in shop order; its icon in ICON_DIR), per move offer
## (StoryRun.shop_moves: drawn for this stop + the moves unlocked on this
## machine, StoryUnlocks; its fighter's portrait) and for the ally on offer,
## each with its price, and a big preview of the tile under the cursor: a
## move in a little fight (BoonDemo), a passive at work (PassiveDemo), the
## ally showing off (LobbyLineup), an upgrade as a gauge before and after.
## One live preview at a time, built once the cursor rests.
##
## Pressing a tile buys it for the shopping player (StoryRun.buy) or says why
## it can't; by touch the first tap looks, the second buys. Every purchase
## saves the run; a bought move is unlocked for good. Done (or back) closes
## it.
##
## Presentation only: the run's rules live in StoryRun.

signal closed

const ICON_DIR := "res://assets/ui/shop/"
const ROLE_NAMES := {
	&"super1": "Super 1", &"super2": "Super 2", &"ultimate": "Ultimate", &"heavy": "Heavy",
	&"heavy_high": "High Heavy", &"heavy_low": "Low Heavy", &"dash_attack": "Dash Attack",
	&"throw": "Throw", &"counter": "Counter", &"getup_attack": "Get-up Attack", &"air_smash": "Air Smash",
}
const REASONS := {
	"sold out": "Sold out", "not enough gold": "Not enough gold", "health full": "Health is full",
	"max ki": "Ki bars are maxed out", "max armour": "Armour is maxed out", "owned": "Already yours",
	"ally hired": "You already have an ally", "team full": "The team is full",
	"not offered": "Not on offer here", "closed": "The shop is closed", "unknown": "Not for sale",
}
## Reasons that mean the player has it: the tile gets a tick.
const HAVE_REASONS: Array[String] = ["sold out", "owned", "ally hired", "max ki", "max armour"]


## How many of an item are bought: small squares, the bought ones lit.
class Pips:
	extends Control

	var count := 0
	var lit := 0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var u := UiTheme.tuning()
		var step := u.shop_pip_size + u.shop_pip_gap
		for i in count:
			var at := Rect2(0.0, size.y - i * step - u.shop_pip_size, u.shop_pip_size, u.shop_pip_size)
			draw_rect(at.grow(1.0), u.color_outline)
			draw_rect(at, u.color_ready if i < lit else u.color_disabled)


var run: StoryRun
## The shopping player's slot.
var slot: int = 0
## Tests: replaces StoryUnlocks.moves() when set.
var unlocked_override: Variant = null
## Tests: no save / unlock writes when false.
var persist := true
## What plays in the preview (BoonDemo, PassiveDemo or LobbyLineup; null: a
## picture only, or not built yet).
var live: SubViewportContainer

var _header: HBoxContainer
var _title: Label
var _purse: HBoxContainer
var _health: UpgradeGauge
var _body: BoxContainer
var _panel: PanelContainer
var _scroll: ScrollContainer
var _rows: GridContainer
var _preview: PanelContainer
var _stage: Control
var _glow: TextureRect
var _picture: TextureRect
var _corner: TextureRect
var _name: Label
var _gauge_row: HBoxContainer
var _gauge: UpgradeGauge
var _delta: Label
var _keys: PromptLabel
var _text: Label
var _status: Label
var _done: Button
## Per tile: [item id, arg].
var _row_items: Array = []
## What the preview shows: [item id, arg], and its tile.
var _shown: Array = []
var _shown_index := -1
## "Bought: ..." and the tile it stays on until the cursor leaves it.
var _note := ""
var _note_index := -1
## Seconds until the live preview starts (< 0: not waiting).
var _wait := -1.0
## Touch: the tile the next tap buys.
var _armed := -1
var _portrait := false
var _avail_w := 0.0
var _avail_h := 0.0


static func create(p_run: StoryRun, p_slot: int, portrait := false) -> StoryShopPanel:
	var s := StoryShopPanel.new()
	s.run = p_run
	s.slot = p_slot
	s._portrait = portrait
	s.name = "Shop"
	return s


func _ready() -> void:
	var u := UiTheme.tuning()
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", u.shop_gap)
	add_child(_build_header())
	_body = BoxContainer.new()
	_body.name = "Body"
	_body.vertical = _portrait
	_body.add_theme_constant_override("separation", u.shop_gap)
	_panel = PanelContainer.new()
	_panel.theme_type_variation = &"PanelBox"
	_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll = ScrollContainer.new()
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(_scroll)
	var middle := CenterContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(middle)
	_rows = GridContainer.new()
	_rows.name = "Items"
	_rows.add_theme_constant_override("h_separation", u.shop_tile_gap)
	_rows.add_theme_constant_override("v_separation", u.shop_tile_gap)
	middle.add_child(_rows)
	_preview = _build_preview()
	for c: Control in ([_preview, _panel] if _portrait else [_panel, _preview]):
		_body.add_child(c)
	add_child(_body)
	_done = MenuHelpers.button("Done", _close)
	_done.name = "Done"
	_done.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(_done)
	Settings.video_applied.connect(_apply_pixel_look)
	refresh()
	_apply_pixel_look()
	MenuHelpers.focus_first(_rows)


func _build_header() -> Control:
	var u := UiTheme.tuning()
	var p := run.player(slot)
	_header = HBoxContainer.new()
	_header.name = "Header"
	_header.add_theme_constant_override("separation", u.shop_gap)
	_header.add_child(StoryBoonPanel._medallion(StringName(p["character"]), u.shop_portrait_size))
	_title = MenuHelpers.label("SHOP" if not run.is_party() else "P%d  SHOP" % (slot + 1), &"HeaderLabel")
	if run.is_party():
		_title.add_theme_color_override("font_color", StoryRun.color_of(p))
	_title.name = "Title"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.add_child(_title)
	_health = UpgradeGauge.new()
	_health.name = "Health"
	_health.custom_minimum_size = u.shop_health_size
	_health.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header.add_child(_health)
	_purse = HBoxContainer.new()
	_purse.name = "Purse"
	_purse.alignment = BoxContainer.ALIGNMENT_END
	_header.add_child(_purse)
	return _header


func _build_preview() -> PanelContainer:
	var u := UiTheme.tuning()
	var box := PanelContainer.new()
	box.name = "Preview"
	box.theme_type_variation = &"PanelBox"
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", u.shop_gap / 2)
	box.add_child(col)
	_stage = Control.new()
	_stage.name = "Stage"
	_stage.clip_contents = true
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.resized.connect(_fit_picture)
	col.add_child(_stage)
	_glow = StoryCard._image(null, TextureRect.STRETCH_SCALE)
	_glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.add_child(_glow)
	_picture = StoryCard._image(null, TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	_picture.name = "Picture"
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_stage.add_child(_picture)
	_corner = StoryCard._image(null, TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	_corner.name = "Corner"
	_corner.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_corner.size = Vector2.ONE * u.shop_corner_size
	_stage.add_child(_corner)
	_name = MenuHelpers.label("", &"", HORIZONTAL_ALIGNMENT_CENTER)
	_name.name = "Name"
	_name.add_theme_font_override("font", UiTheme.display_font())
	_name.add_theme_color_override("font_color", u.color_gold_light)
	col.add_child(_name)
	_gauge_row = HBoxContainer.new()
	_gauge_row.name = "GaugeRow"
	_gauge_row.add_theme_constant_override("separation", u.shop_gap)
	_gauge = UpgradeGauge.new()
	_gauge.custom_minimum_size.y = u.shop_gauge_height
	_gauge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gauge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_gauge_row.add_child(_gauge)
	_delta = MenuHelpers.label("")
	_delta.name = "Delta"
	_delta.add_theme_font_override("font", UiTheme.tight_bold_font())
	_delta.add_theme_color_override("font_color", u.color_ready)
	_gauge_row.add_child(_delta)
	col.add_child(_gauge_row)
	_keys = MenuHelpers.prompt("", &"PromptText")
	_keys.name = "Input"
	_keys.size_flags_horizontal = Control.SIZE_FILL
	col.add_child(_keys)
	_text = MenuHelpers.label("", &"", HORIZONTAL_ALIGNMENT_CENTER)
	_text.name = "Text"
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_size_override("font_size", u.shop_text_font)
	col.add_child(_text)
	_status = MenuHelpers.label("", &"", HORIZONTAL_ALIGNMENT_CENTER)
	_status.name = "Status"
	_status.add_theme_font_override("font", UiTheme.tight_bold_font())
	_status.add_theme_font_size_override("font_size", u.shop_text_font)
	col.add_child(_status)
	return box


func _apply_pixel_look() -> void:
	for t: TextureRect in find_children("*", "TextureRect", true, false):
		if t.has_meta(&"pixel"):
			t.material = UiTheme.pixel_image_material()
	_picture.material = UiTheme.pixel_image_material()
	_corner.material = UiTheme.pixel_image_material()
	fit_to(_avail_w, _avail_h)


## Fit the header, the tiles, the preview and Done into the screen's room.
func fit_to(avail_w: float, avail_h: float) -> void:
	_avail_w = avail_w
	_avail_h = avail_h
	if _body == null or avail_w <= 0.0:
		return
	var u := UiTheme.tuning()
	var most := u.shop_body_size_portrait if _portrait else u.shop_body_size
	var w := minf(most.x, avail_w)
	_header.custom_minimum_size.x = w
	_health.custom_minimum_size.x = minf(u.shop_health_size.x, w * 0.25)
	_done.custom_minimum_size.x = minf(u.button_min_size.x, w)
	var h := most.y
	if avail_h > 0.0:
		var others := _header.get_combined_minimum_size().y + _done.get_combined_minimum_size().y + 2.0 * u.shop_gap
		h = clampf(avail_h - others, u.shop_body_min_height, most.y)
	_body.custom_minimum_size = Vector2(w, h)
	var side := w
	if _portrait:
		_preview.custom_minimum_size = Vector2(w, (h - u.shop_gap) * u.shop_preview_share_portrait)
	else:
		_preview.custom_minimum_size = Vector2(w * u.shop_preview_share, h)
		side = w - _preview.custom_minimum_size.x - u.shop_gap
	var inner := side - _panel.get_theme_stylebox("panel").get_minimum_size().x \
			- _scroll.get_v_scroll_bar().get_combined_minimum_size().x
	_rows.columns = maxi(floori((inner + u.shop_tile_gap) / (u.shop_tile_size.x + u.shop_tile_gap)), 1)
	_fit_name()
	_fit_picture()


func _fit_name() -> void:
	var u := UiTheme.tuning()
	var room := _preview.custom_minimum_size.x - _preview.get_theme_stylebox("panel").get_minimum_size().x
	MenuHelpers.fit_label_width(_name, room, u.shop_name_font, u.shop_name_min_font)


func _fit_picture() -> void:
	var side := minf(_stage.size.x, _stage.size.y) * UiTheme.tuning().shop_picture_share
	_picture.size = Vector2.ONE * side
	_picture.position = (_stage.size - _picture.size) * 0.5


func unlocked() -> Array[String]:
	if unlocked_override is Array:
		var out: Array[String] = []
		for r: Variant in unlocked_override:
			out.append(String(r))
		return out
	return StoryUnlocks.moves()


## Rebuild the purse and the tiles (after a purchase), keeping the focus.
func refresh() -> void:
	var u := UiTheme.tuning()
	var focused := -1
	for i in _rows.get_child_count():
		if (_rows.get_child(i) as Control).has_focus():
			focused = i
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	_row_items.clear()
	_armed = -1
	var p := run.player(slot)
	for c in _purse.get_children():
		_purse.remove_child(c)
		c.queue_free()
	var gold := StoryCard.coin_label(int(p["gold"]), "Gold")
	(gold.get_node("Gold") as Label).add_theme_font_size_override("font_size", u.shop_purse_font)
	(gold.get_node("Coin") as Control).custom_minimum_size = Vector2.ONE * u.shop_purse_font
	_purse.add_child(gold)
	_health.show_values(1, _health_ratio(), 0.0, u.color_ready)
	var have := unlocked()
	for item in StoryItems.all():
		match item.kind:
			StoryItem.Kind.MOVE:
				for ref in run.shop_moves(slot, have):
					_add_tile(item, ref, have)
			StoryItem.Kind.ALLY:
				_add_tile(item, String(run.ally_offer() if run.ally.is_empty() else run.ally["character"]), have)
			_:
				_add_tile(item, "", have)
	if focused >= 0:
		_focus_row.call_deferred(focused)
	if _shown_index >= 0:
		_show(mini(_shown_index, _row_items.size() - 1))


func _health_ratio() -> float:
	return int(run.player(slot)["health_permille"]) / float(StoryRun.FULL_PERMILLE)


## Focus tile `index` (or the last one) once the rebuilt tiles are in.
func _focus_row(index: int) -> void:
	if not is_inside_tree() or _rows.get_child_count() == 0:
		return
	var row := _rows.get_child(mini(index, _rows.get_child_count() - 1)) as Control
	if row != null and row.is_inside_tree() and not row.is_queued_for_deletion():
		row.grab_focus()


## The picture of an item: its icon, or the fighter whose move it is / who
## joins.
static func picture_of(item: StoryItem, arg: String) -> Texture2D:
	match item.kind:
		StoryItem.Kind.MOVE, StoryItem.Kind.ALLY:
			return CharacterRegistry.portrait(StringName(arg.get_slice("/", 0)))
	return icon(item.id)


static func icon(id: StringName) -> Texture2D:
	var path := ICON_DIR + String(id) + ".svg"
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


func _add_tile(item: StoryItem, arg: String, have: Array[String]) -> void:
	var u := UiTheme.tuning()
	var why := run.can_buy(slot, item.id, arg, have)
	var owned := why in HAVE_REASONS
	var index := _row_items.size()
	_row_items.append([item.id, arg])
	var b := Button.new()
	b.name = "Row%d" % index
	b.custom_minimum_size = u.shop_tile_size
	StoryBoonPanel.skin_card(b)
	var box := Control.new()
	box.name = "Picture"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, int(u.shop_tile_padding))
	box.offset_bottom = -u.shop_tile_padding - u.shop_price_height
	b.add_child(box)
	var pic := StoryCard._image(picture_of(item, arg), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.set_meta(&"pixel", true)
	pic.material = UiTheme.pixel_image_material()
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pic.modulate.a = u.shop_blocked_alpha if why != "" else 1.0
	box.add_child(pic)
	if item.kind in [StoryItem.Kind.MOVE, StoryItem.Kind.ALLY]:
		box.add_child(_corner_mark(icon(&"badge_move" if item.kind == StoryItem.Kind.MOVE else &"badge_ally"),
				u.shop_badge_size))
	if item.kind == StoryItem.Kind.MOVE:
		# Two moves of one fighter share the portrait: say which is which.
		var role := MenuHelpers.label(ROLE_NAMES.get(StoryBuild.role_of(arg), ""), &"", HORIZONTAL_ALIGNMENT_CENTER)
		role.name = "Role"
		role.add_theme_font_override("font", UiTheme.tight_bold_font())
		role.add_theme_color_override("font_outline_color", u.color_outline)
		role.add_theme_constant_override("outline_size", u.story_map_text_outline)
		role.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		role.mouse_filter = Control.MOUSE_FILTER_IGNORE
		MenuHelpers.fit_label_width(role, u.shop_tile_size.x - 2.0 * u.shop_tile_padding, u.shop_role_font, 8)
		role.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		box.add_child(role)
	if item.max_count > 1:
		var pips := Pips.new()
		pips.name = "Pips"
		pips.count = item.max_count
		pips.lit = run.bought(slot, item.id)
		pips.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		box.add_child(pips)
	if owned:
		var tick := _corner_mark(icon(&"owned"), u.shop_price_height)
		tick.name = "Owned"
		tick.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		tick.offset_left = -u.shop_price_height * 0.5
		tick.offset_right = u.shop_price_height * 0.5
		tick.offset_top = -u.shop_tile_padding * 0.5 - u.shop_price_height
		tick.offset_bottom = -u.shop_tile_padding * 0.5
		b.add_child(tick)
	var price := StoryCard.coin_label(run.price(slot, item), "Price")
	price.name = "PriceRow"
	price.visible = not owned
	price.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(price.get_node("Coin") as Control).custom_minimum_size = Vector2.ONE * u.shop_price_font
	var number := price.get_node("Price") as Label
	number.add_theme_font_size_override("font_size", u.shop_price_font)
	if why == "not enough gold":
		number.add_theme_color_override("font_color", u.color_ember)
	price.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	price.offset_top = -u.shop_tile_padding * 0.5 - u.shop_price_height
	price.offset_bottom = -u.shop_tile_padding * 0.5
	b.add_child(price)
	b.pressed.connect(_press.bind(index))
	b.focus_entered.connect(_show.bind(index))
	b.mouse_entered.connect(func() -> void:
		if not Prompts.touch_active():
			b.grab_focus())
	_rows.add_child(b)


## A small picture in the top right corner.
static func _corner_mark(tex: Texture2D, side: float) -> TextureRect:
	var r := StoryCard._image(tex, TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	r.offset_left = -side
	r.offset_bottom = side
	return r


# --- preview --------------------------------------------------------------------

## Tile `index` in the preview: its picture at once, the live one once the
## cursor rests on it. The same tile again (a purchase) only updates.
func _show(index: int) -> void:
	if index < 0 or index >= _row_items.size():
		return
	var u := UiTheme.tuning()
	var item := StoryItems.get_item(_row_items[index][0])
	var arg: String = _row_items[index][1]
	var why := run.can_buy(slot, item.id, arg, unlocked())
	_shown_index = index
	if _shown != _row_items[index]:
		_shown = _row_items[index]
		_drop_live()
		_picture.texture = picture_of(item, arg)
		_picture.visible = true
		_corner.visible = false
		_glow.texture = StoryBoonPanel.glow_texture(_tint(item, arg))
		_wait = u.shop_live_delay if item.kind in [StoryItem.Kind.MOVE, StoryItem.Kind.ALLY, StoryItem.Kind.PASSIVE] \
				else -1.0
	_keys.visible = item.kind == StoryItem.Kind.MOVE
	match item.kind:
		StoryItem.Kind.MOVE:
			var role := StoryBuild.role_of(arg)
			_name.text = move_name(arg, false).to_upper()
			_text.text = "Replaces your %s" % ROLE_NAMES.get(role, "move")
			var how: Array = StoryBoonPanel.INPUTS.get(role, ["", "", ""])
			_keys.template = how[0]
			_keys.key_template = how[1]
			_keys.touch_template = how[2]
		StoryItem.Kind.ALLY:
			_name.text = MenuHelpers.character_name(StringName(arg)).to_upper()
			_text.text = item.shop_text
		_:
			_name.text = item.display_name.to_upper()
			_text.text = item.shop_text
	if index == _note_index:
		_say(_note, true)
	else:
		_note_index = -1
		_say(REASONS.get(why, ""), why in HAVE_REASONS)
	_show_gauge(item, why == "" or why == "not enough gold")
	_fit_name()


func _tint(item: StoryItem, arg: String) -> Color:
	var u := UiTheme.tuning()
	match item.kind:
		StoryItem.Kind.MOVE, StoryItem.Kind.ALLY:
			return CharacterRegistry.load_def(StringName(arg.get_slice("/", 0))).color
		StoryItem.Kind.PASSIVE:
			return u.color_jade
	return u.color_gold


func _say(text: String, good: bool) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", UiTheme.tuning().color_ready if good
			else UiTheme.tuning().color_ember)


## What an upgrade adds to what the player has (nothing pulses when it can't
## be had any more); the gauges of the live demos follow the fight.
func _show_gauge(item: StoryItem, open: bool) -> void:
	var u := UiTheme.tuning()
	var t := Tuning.story
	var n := run.bought(slot, item.id)
	var add := 1.0 if open else 0.0
	_gauge_row.visible = true
	_delta.text = ""
	match item.kind:
		StoryItem.Kind.DRINK:
			var now := _health_ratio()
			_gauge.show_values(1, now, minf(t.drink_heal_ratio, 1.0 - now), u.color_ready)
			_delta.text = "+%d%%" % roundi(t.drink_heal_ratio * 100.0)
		StoryItem.Kind.MAX_HEALTH:
			_gauge.show_values(item.max_count, n, add, u.color_ready)
			_delta.text = "+%d%%" % t.max_health_step
		StoryItem.Kind.KI:
			var bars := StoryRun.base_ki_bars(StringName(run.player(slot)["character"])) + n
			_gauge.show_values(bars + int(add), bars, add, Tuning.hud.ki_full_color)
			_delta.text = "+1"
		StoryItem.Kind.ARMOR:
			_gauge.show_values(item.max_count, n, add, u.color_gold)
			_delta.text = "-%d%%" % t.armor_step
		_:
			_gauge_row.visible = item.id in [&"second_wind", &"ki_thief"]
			_gauge.show_values(1, 0.0, 0.0, u.color_ready)


func _drop_live() -> void:
	if live != null:
		live.queue_free()
		_stage.remove_child(live)
		live = null


func _process(delta: float) -> void:
	if _wait >= 0.0:
		_wait -= delta
		if _wait < 0.0:
			start_live()
	if live is PassiveDemo:
		_follow_demo(live as PassiveDemo)


## Build the live preview of what is shown (tests: without the wait).
func start_live() -> void:
	_wait = -1.0
	if live != null or _shown.is_empty():
		return
	var u := UiTheme.tuning()
	var p := run.player(slot)
	var me := StringName(p["character"])
	var color := int(p.get("color", -1))
	var item := StoryItems.get_item(_shown[0])
	var arg: String = _shown[1]
	match item.kind:
		StoryItem.Kind.MOVE:
			live = BoonDemo.create(me, arg, color)
		StoryItem.Kind.PASSIVE:
			live = PassiveDemo.create_for(me, item.id, color)
		StoryItem.Kind.ALLY:
			var lineup := LobbyLineup.new(u.story_select_view_height, u.story_select_look_y, 0.0)
			lineup.fit_scale = StoryFighterSelect.fit_scale_for(StringName(arg))
			lineup.set_slot_count(1)
			live = lineup
		_:
			return
	live.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.add_child(live)
	_stage.move_child(live, _picture.get_index())
	if live is LobbyLineup:
		var who := CharacterRegistry.load_def(StringName(arg))
		(live as LobbyLineup).show_slot(0, who.id, who.color, false)
	_picture.visible = false
	_corner.texture = _picture.texture
	_corner.visible = item.kind != StoryItem.Kind.ALLY


func _follow_demo(d: PassiveDemo) -> void:
	var f := d.fighter()
	if d.id == &"second_wind":
		_gauge.show_values(1, f.health_ratio(), 0.0, UiTheme.tuning().color_ember)
	elif d.id == &"ki_thief":
		var bar := f.tuning.ki_bar_size
		_gauge.show_values(roundi(f.ki_max() / bar), f.ki / bar, 0.0, Tuning.hud.ki_full_color)


## "Titan · Upper Hook" (the move id without its character prefix).
static func move_name(ref: String, with_owner := true) -> String:
	var who := ref.get_slice("/", 0)
	var id := ref.get_slice("/", 1).trim_prefix(who + "_").capitalize()
	return "%s · %s" % [MenuHelpers.character_name(StringName(who)), id] if with_owner else id


## Tile count (tests).
func row_count() -> int:
	return _row_items.size()


## [item id, arg] of tile `index` (tests).
func row_item(index: int) -> Array:
	return _row_items[index]


# --- buying ---------------------------------------------------------------------

func _press(index: int) -> void:
	if Prompts.touch_active() and _armed != index:
		_show(index)
		_armed = index
		return
	buy_row(index)


## Buy tile `index` for the shopping player. True when bought.
func buy_row(index: int) -> bool:
	if index < 0 or index >= _row_items.size():
		return false
	var id: StringName = _row_items[index][0]
	var arg: String = _row_items[index][1]
	var have := unlocked()
	var why := run.can_buy(slot, id, arg, have)
	_note_index = -1
	_show(index)
	if why != "":
		Sfx.play(&"ui_back")
		MenuHelpers.punch(_status)
		return false
	run.buy(slot, id, arg, have)
	var item := StoryItems.get_item(id)
	if persist:
		if item.kind == StoryItem.Kind.MOVE:
			StoryUnlocks.unlock_move(arg)
		StorySave.save(run)
	Sfx.play(&"ui_confirm")
	refresh()
	_note = "Bought: %s" % (move_name(arg, false) if item.kind == StoryItem.Kind.MOVE else item.display_name)
	_note_index = _shown_index  # outlives the focus coming back to the rebuilt tile
	_say(_note, true)
	MenuHelpers.punch(_status)
	MenuHelpers.punch(_purse)
	return true


func _close() -> void:
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()
	elif get_viewport().gui_get_focus_owner() == null and (event.is_action_pressed("ui_up")
			or event.is_action_pressed("ui_down") or event.is_action_pressed("ui_left")
			or event.is_action_pressed("ui_right") or event.is_action_pressed("ui_accept")):
		_focus_row(maxi(_shown_index, 0))  # a mouse click cleared the focus
		get_viewport().set_input_as_handled()
