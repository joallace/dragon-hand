class_name StoryShopPanel
extends VBoxContainer
## The story shop (docs/SPEC_story.md §7), shown by StoryScreen between
## stages in place of the ladder. Built in code. One row per item
## (StoryItems, in shop order), the move offers (StoryRun.shop_moves: drawn
## for this stop + the moves unlocked on this machine, StoryUnlocks) and the
## ally on offer; pressing a row buys it for the shopping player
## (StoryRun.buy) or says why it can't. Every purchase saves the run; a
## bought move is unlocked for good. Done (or back) closes it.
##
## Presentation only: the run's rules live in StoryRun.

signal closed

const ROLE_NAMES := {
	&"super1": "Super 1", &"super2": "Super 2", &"ultimate": "Ultimate", &"heavy": "Heavy",
	&"heavy_high": "High Heavy", &"heavy_low": "Low Heavy", &"dash_attack": "Dash Attack",
	&"throw": "Throw", &"counter": "Counter", &"getup_attack": "Get-up Attack", &"air_smash": "Air Smash",
}
const REASONS := {
	"sold out": "Sold out.", "not enough gold": "Not enough gold.", "health full": "Health is full.",
	"max ki": "Ki bars are maxed out.", "max armour": "Armour is maxed out.", "owned": "Already yours.",
	"ally hired": "You already have an ally.", "team full": "The team is full.",
	"not offered": "Not on offer here.", "closed": "The shop is closed.", "unknown": "Not for sale.",
}

var run: StoryRun
## The shopping player's slot.
var slot: int = 0
## Tests: replaces StoryUnlocks.moves() when set.
var unlocked_override: Variant = null
## Tests: no save / unlock writes when false.
var persist := true

var _header: Label
## Under the header: the coins held and the health.
var _purse: HBoxContainer
var _panel: PanelContainer
var _rows: VBoxContainer
var _scroll: ScrollContainer
var _status: Label
var _done: Button
## Per row: [item id, arg].
var _row_items: Array = []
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
	add_theme_constant_override("separation", u.list_separation)
	_header = MenuHelpers.label("", &"HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_header.name = "Header"
	_header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_header)
	_purse = HBoxContainer.new()
	_purse.name = "Purse"
	_purse.alignment = BoxContainer.ALIGNMENT_CENTER
	_purse.add_theme_constant_override("separation", u.story_select_body_separation)
	add_child(_purse)
	_panel = PanelContainer.new()
	_panel.theme_type_variation = &"PanelBox"
	_panel.custom_minimum_size = u.story_shop_list_size_portrait if _portrait else u.story_shop_list_size
	add_child(_panel)
	_scroll = ScrollContainer.new()
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.name = "Items"
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", u.list_separation)
	_scroll.add_child(_rows)
	_status = MenuHelpers.label("", &"", HORIZONTAL_ALIGNMENT_CENTER)
	_status.name = "Status"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	_done = MenuHelpers.button("Done", _close)
	_done.name = "Done"
	_done.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(_done)
	refresh()
	MenuHelpers.focus_first(_rows)


## Fit the shop header, list panel and Done button into the screen's room.
func fit_to(avail_w: float, avail_h: float) -> void:
	_avail_w = avail_w
	_avail_h = avail_h
	if _panel == null or avail_w <= 0.0:
		return
	var u := UiTheme.tuning()
	var target := u.story_shop_list_size_portrait if _portrait else u.story_shop_list_size
	var w := minf(target.x, avail_w)
	_header.custom_minimum_size.x = w
	MenuHelpers.fit_label_width(_header, w, u.font_header, u.stage_name_min_font)
	_status.custom_minimum_size.x = w
	_done.custom_minimum_size.x = minf(u.button_min_size.x, w)
	var lines := maxi(_header.text.count("\n") + 1, 1)
	var header_h := _header.get_theme_font(&"font").get_height(_header.get_theme_font_size(&"font_size")) * lines
	var reserve := header_h + u.button_min_size.y + u.font_body * 4.5 + u.list_separation * 7.0 + u.font_title
	var h := clampf(avail_h - reserve, u.story_shop_min_height, target.y) if avail_h > 0.0 else target.y
	_panel.custom_minimum_size = Vector2(w, h)


func unlocked() -> Array[String]:
	if unlocked_override is Array:
		var out: Array[String] = []
		for r: Variant in unlocked_override:
			out.append(String(r))
		return out
	return StoryUnlocks.moves()


## Dragon generals beaten on this machine (their moves join the draw);
## none while a test overrides the unlocks.
func generals() -> Array[StringName]:
	if unlocked_override is Array:
		return []
	return StoryUnlocks.generals()


## Rebuild the header and rows (after a purchase), keeping the focused row.
func refresh() -> void:
	var focused := -1
	for i in _rows.get_child_count():
		if _rows.get_child(i).has_focus():
			focused = i
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	_row_items.clear()
	var p := run.player(slot)
	_header.text = "SHOP  ·  %s" % MenuHelpers.character_name(StringName(p["character"]))
	for c in _purse.get_children():
		_purse.remove_child(c)
		c.queue_free()
	_purse.add_child(StoryCard.coin_label(int(p["gold"]), "Gold"))
	_purse.add_child(MenuHelpers.label("Health %d%%" % roundi(int(p["health_permille"]) / 10.0)))
	if _avail_w > 0.0:
		fit_to(_avail_w, _avail_h)
	var have := unlocked()
	for item in StoryItems.all():
		match item.kind:
			StoryItem.Kind.MOVE:
				for ref in run.shop_moves(slot, have, generals()):
					_add_row(item, ref, "%s: %s" % [ROLE_NAMES.get(StoryBuild.role_of(ref), "Move"), move_name(ref)])
			StoryItem.Kind.ALLY:
				var who := run.ally_offer()
				var label := "%s: %s" % [item.display_name, MenuHelpers.character_name(who)]
				if not run.ally.is_empty():
					label = "Ally: %s (hired)" % MenuHelpers.character_name(StringName(run.ally["character"]))
				_add_row(item, String(who), label)
			_:
				_add_row(item, "", item.display_name + _count_text(item))
	if focused >= 0:
		_focus_row.call_deferred(focused)


## Focus row `index` (or the last one) once the rebuilt rows are in.
func _focus_row(index: int) -> void:
	if not is_inside_tree() or _rows.get_child_count() == 0:
		return
	var row := _rows.get_child(mini(index, _rows.get_child_count() - 1)) as Control
	if row != null and row.is_inside_tree() and not row.is_queued_for_deletion():
		row.grab_focus()


func _count_text(item: StoryItem) -> String:
	var n := run.bought(slot, item.id)
	if item.max_count > 1:
		return "  (%d/%d)" % [n, item.max_count]
	return ""


func _add_row(item: StoryItem, arg: String, label: String) -> void:
	var why := run.can_buy(slot, item.id, arg, unlocked(), generals())
	var b := MenuHelpers.button(label)
	b.name = "Row%d" % _row_items.size()
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.x = 0.0
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if _portrait:
		b.add_theme_font_size_override("font_size", UiTheme.tuning().font_body)
	if why != "":
		b.add_theme_color_override("font_color", UiTheme.tuning().color_text_dim)
		b.add_theme_color_override("font_focus_color", UiTheme.tuning().color_text_dim)
	var index := _row_items.size()
	_row_items.append([item.id, arg])
	b.pressed.connect(func() -> void: buy_row(index))
	b.focus_entered.connect(func() -> void: _status.text = _describe(item, arg, why))
	_rows.add_child(b)
	_add_price(b, run.price(slot, item), why != "")


## The price at `b`'s right end: a coin and a number, the label kept clear.
func _add_price(b: Button, price: int, dim: bool) -> void:
	var u := UiTheme.tuning()
	var pad := 0.0
	for st: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"]:
		var box := b.get_theme_stylebox(st).duplicate() as StyleBox
		pad = maxf(pad, box.content_margin_right)
		box.content_margin_right += u.story_shop_price_width
		b.add_theme_stylebox_override(st, box)
	var row := StoryCard.coin_label(price, "Price")
	row.name = "PriceRow"
	row.alignment = BoxContainer.ALIGNMENT_END
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_right = -pad
	b.add_child(row)
	var number := row.get_node("Price") as Label
	var plain := u.color_text_dim if dim else u.color_gold_light
	number.add_theme_constant_override("outline_size", 0)  # it blots dark digits on the focused row
	number.add_theme_color_override("font_color", plain)
	b.focus_entered.connect(func() -> void:
		number.add_theme_color_override("font_color", u.color_text_dim if dim else u.color_text_on_jade))
	b.focus_exited.connect(func() -> void: number.add_theme_color_override("font_color", plain))


func _describe(item: StoryItem, arg: String, why: String) -> String:
	var text := item.shop_text
	if item.kind == StoryItem.Kind.MOVE:
		text = "%s's %s into your %s. %s" % [MenuHelpers.character_name(StringName(arg.get_slice("/", 0))),
				move_name(arg, false), ROLE_NAMES.get(StoryBuild.role_of(arg), "move"), item.shop_text]
	return text if why == "" else "%s  %s" % [text, REASONS.get(why, "")]


## "Titan · Upper Hook" (the move id without its character prefix).
static func move_name(ref: String, with_owner := true) -> String:
	var who := ref.get_slice("/", 0)
	var id := ref.get_slice("/", 1).trim_prefix(who + "_").capitalize()
	return "%s · %s" % [MenuHelpers.character_name(StringName(who)), id] if with_owner else id


## Row count (tests).
func row_count() -> int:
	return _row_items.size()


## [item id, arg] of row `index` (tests).
func row_item(index: int) -> Array:
	return _row_items[index]


## Buy row `index` for the shopping player. True when bought.
func buy_row(index: int) -> bool:
	if index < 0 or index >= _row_items.size():
		return false
	var id: StringName = _row_items[index][0]
	var arg: String = _row_items[index][1]
	var have := unlocked()
	var beaten := generals()
	var why := run.can_buy(slot, id, arg, have, beaten)
	if why != "":
		_status.text = REASONS.get(why, "")
		Sfx.play(&"ui_back")
		return false
	run.buy(slot, id, arg, have, beaten)
	var item := StoryItems.get_item(id)
	if persist:
		if item.kind == StoryItem.Kind.MOVE:
			StoryUnlocks.unlock_move(arg)
		StorySave.save(run)
	_status.text = "Bought: %s." % (move_name(arg) if item.kind == StoryItem.Kind.MOVE else item.display_name)
	refresh()
	return true


func _close() -> void:
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()
	elif get_viewport().gui_get_focus_owner() == null and (event.is_action_pressed("ui_up")
			or event.is_action_pressed("ui_down") or event.is_action_pressed("ui_accept")):
		MenuHelpers.focus_first(_rows)  # a mouse click cleared the focus
		get_viewport().set_input_as_handled()
