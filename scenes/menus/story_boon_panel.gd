class_name StoryBoonPanel
extends Control
## The reward for beating a dragon general (docs/SPEC_story.md §7.5): pick one
## of its powers (StoryRun.boon_offers), shown by StoryScreen before the map.
## Pictures over words: a card per power with a little fight in which the
## player's own fighter uses it (BoonDemo), its name and the buttons it is
## done with. The pick is taken and saved at once (StoryRun.take_boon); then
## it is celebrated: the card in the middle of golden rays, the fighter
## charging up in it, a choir (SOUND), and `closed`.
##
## There is no way back out of the choice but the main menu (`left`): the run
## keeps it until a power is picked.

signal closed
signal left

const SOUND := &"ui_power_chosen"
## Role -> how the move is done: [pad, keyboard ("" = the same), touch].
const INPUTS := {
	&"heavy": ["{@HEAVY}", "", "Heavy"],
	&"heavy_high": ["{lstick_up} + {@HEAVY}", "{@MOVE_FORWARD} + {@HEAVY}", "Forward + Heavy"],
	&"heavy_low": ["{lstick_down} + {@HEAVY}", "{@MOVE_BACK} + {@HEAVY}", "Back + Heavy"],
	&"dash_attack": ["{lstick_up}{lstick_up} + {@HEAVY}", "{@MOVE_FORWARD}{@MOVE_FORWARD} + {@HEAVY}",
		"Dash, then Heavy"],
	&"counter": ["{@GUARD} + {lstick_up} + {@LIGHT}", "{@GUARD} + {@MOVE_FORWARD} + {@LIGHT}",
		"Guard, then forward + Light"],
	&"super1": ["{@CHARGE} + {lstick_up} + {@HEAVY}", "{@CHARGE} + {@MOVE_FORWARD} + {@HEAVY}", "Forward + Special"],
	&"super2": ["{@CHARGE} + {@HEAVY}", "", "Special"],
	&"ultimate": ["{@CHARGE} + {lstick_down} + {@HEAVY}", "{@CHARGE} + {@MOVE_BACK} + {@HEAVY}", "Back + Special"],
	&"throw": ["{@THROW}", "", "Throw"],
	&"getup_attack": ["{@LIGHT} while down", "", "Light while down"],
	&"air_smash": ["{lstick_down} + {@HEAVY} on an airborne foe", "{@MOVE_BACK} + {@HEAVY} on an airborne foe",
		"Back + Heavy on an airborne foe"],
}


## Rays of light turning around its middle.
class Rays:
	extends Control

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var u := UiTheme.tuning()
		var turn := deg_to_rad(u.boon_ray_speed_deg) * Time.get_ticks_msec() / 1000.0
		var far := size.length()
		var bright := Color(u.color_gold_light, u.boon_ray_alpha)
		var none := Color(u.color_gold, 0.0)
		for i in u.boon_ray_count:
			var a := turn + TAU * i / u.boon_ray_count
			var half := TAU / u.boon_ray_count * (u.boon_ray_width.x + u.boon_ray_width.y * (i % 3))
			var mid := size * 0.5
			draw_polygon(PackedVector2Array([mid, mid + Vector2.from_angle(a - half) * far,
					mid + Vector2.from_angle(a + half) * far]), PackedColorArray([bright, none, none]))


var run: StoryRun
## The choosing player's slot.
var slot := 0
var offers: Array[String] = []
var cards: Array[Button] = []
var demos: Array[BoonDemo] = []
## Index of the power taken (-1: still choosing).
var picked := -1
## Tests: no save when false.
var persist := true

var _portrait := false
var _col: VBoxContainer
var _header: HBoxContainer
var _title: Label
var _row: BoxContainer
var _prompt: PromptLabel
var _rays: Rays
## Seconds since the panel opened, then since the pick.
var _clock := 0.0
var _closing := false
## Cards coming in or taking the focus: stopped by the pick, which moves them too.
var _tweens: Array[Tween] = []
## The screen changed size: the cards are laid out anew this frame (nested
## containers: more than once).
var _relaid := false


static func create(p_run: StoryRun, p_slot: int, portrait := false) -> StoryBoonPanel:
	var s := StoryBoonPanel.new()
	s.name = "Boon"
	s.run = p_run
	s.slot = p_slot
	s._portrait = portrait
	return s


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var u := UiTheme.tuning()
	offers = run.boon_offers(slot)
	var general := StringName(run.player(slot)["boon"])
	_rays = Rays.new()
	_rays.name = "Rays"
	_rays.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rays.modulate.a = 0.0
	add_child(_rays)
	_rays.visible = false
	_col = VBoxContainer.new()
	_col.alignment = BoxContainer.ALIGNMENT_CENTER
	_col.add_theme_constant_override("separation", u.boon_card_gap / 2)
	_header = HBoxContainer.new()
	_header.name = "Header"
	_header.alignment = BoxContainer.ALIGNMENT_CENTER
	_header.add_theme_constant_override("separation", u.boon_card_gap / 2)
	_header.add_child(_medallion(general, u.boon_portrait_size))
	_title = MenuHelpers.label("CHOOSE A POWER", &"HeaderLabel")
	if run.is_party():
		_title.text = "P%d: %s" % [slot + 1, _title.text]
		_title.add_theme_color_override("font_color", StoryRun.color_of(run.player(slot)))
	_title.name = "Title"
	_header.add_child(_title)
	_col.add_child(_header)
	_row = BoxContainer.new()
	_row.name = "Cards"
	_row.vertical = _portrait
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", u.boon_card_gap)
	for i in offers.size():
		_row.add_child(_build_card(i, general))
	_col.add_child(_row)
	_prompt = MenuHelpers.prompt("{left_right} look     {accept} take it" if not _portrait
			else "{up_down} look     {accept} take it")
	_prompt.touch_template = "Tap the power you want"
	_col.add_child(_prompt)
	add_child(MenuHelpers.centered(_col))
	_row.sort_children.connect(_on_sorted)
	resized.connect(func() -> void:
		_relaid = _clock > 0.0
		_fit())
	_fit()
	if not cards.is_empty():
		cards[0].grab_focus()
	_rise.call_deferred()


## Seconds the cards take to come in: no pick before that (a press meant for
## the screen before must not choose).
func in_seconds() -> float:
	var u := UiTheme.tuning()
	return u.boon_in_seconds + u.boon_in_stagger * maxi(cards.size() - 1, 0)


func _build_card(i: int, general: StringName) -> Button:
	var u := UiTheme.tuning()
	var ref := offers[i]
	var owner := StringName(ref.get_slice("/", 0))
	var tint := CharacterRegistry.load_def(owner).color
	var b := Button.new()
	b.name = "Card%d" % i
	b.clip_contents = false
	skin_card(b)
	var body := Control.new()
	body.name = "Body"
	body.clip_contents = true
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, int(u.boon_card_padding))
	b.add_child(body)
	# The general's colour glowing behind the fight.
	var glow := StoryCard._image(glow_texture(tint), TextureRect.STRETCH_SCALE)
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.add_child(glow)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 0)
	body.add_child(col)
	var demo := BoonDemo.create(StringName(run.player(slot)["character"]), ref, int(run.player(slot).get("color", -1)))
	demo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(demo)
	demos.append(demo)
	var who := MenuHelpers.label(StoryShopPanel.move_name(ref, false).to_upper(), &"", HORIZONTAL_ALIGNMENT_CENTER)
	who.name = "PowerName"
	who.add_theme_font_override("font", UiTheme.display_font())
	who.add_theme_color_override("font_color", u.color_gold_light)
	col.add_child(who)
	var how: Array = INPUTS.get(StoryBuild.role_of(ref), ["", "", ""])
	var keys := MenuHelpers.prompt(how[0], &"PromptText")
	keys.name = "Input"
	keys.key_template = how[1]
	keys.touch_template = how[2]
	keys.add_theme_font_size_override("normal_font_size", u.boon_input_font)
	keys.size_flags_horizontal = Control.SIZE_FILL
	col.add_child(keys)
	col.add_child(MenuHelpers.spacer(u.boon_card_padding))
	if owner != general:
		# Another general's power: say whose.
		var face := _medallion(owner, u.boon_owner_size)
		face.position = Vector2.ONE * u.boon_card_padding
		body.add_child(face)
	b.pressed.connect(pick.bind(i))
	b.focus_entered.connect(_light.bind(i))
	b.mouse_entered.connect(func() -> void:
		if picked < 0:
			b.grab_focus())
	cards.append(b)
	b.modulate.a = 0.0
	return b


## A card's frames: a dim gold rim, brighter under the cursor, thick and
## glowing with the focus.
static func skin_card(b: Button) -> void:
	var u := UiTheme.tuning()
	b.add_theme_stylebox_override("normal", UiTheme.panel_box(Color(u.color_gold, 0.35), u))
	b.add_theme_stylebox_override("hover", UiTheme.panel_box(u.color_gold, u))
	b.add_theme_stylebox_override("pressed", UiTheme.panel_box(u.color_gold_light, u))
	var rim := UiTheme.panel_box(u.color_gold_light, u)
	rim.bg_color = u.color_panel  # drawn under the content: hides the glow's middle
	rim.inner_line_color = Color.TRANSPARENT
	rim.border_width = u.focus_border_width * u.boon_focus_border
	rim.glow_color = Color(u.color_gold, u.focus_glow_alpha)
	rim.glow_size = u.focus_glow_size * u.boon_focus_glow
	b.add_theme_stylebox_override("focus", rim)


## `tint` glowing behind a card's fight.
static func glow_texture(tint: Color) -> GradientTexture2D:
	var u := UiTheme.tuning()
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(tint, u.boon_glow_alpha), Color(tint, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.45)
	gt.fill_to = Vector2(0.5, 1.0)
	return gt


## `id`'s portrait in a thin gold frame.
static func _medallion(id: StringName, side: float) -> Control:
	var u := UiTheme.tuning()
	var face := Control.new()
	face.name = "Portrait"
	face.clip_contents = true
	face.custom_minimum_size = Vector2.ONE * side
	face.size = face.custom_minimum_size
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := ColorRect.new()
	bg.color = u.color_panel_raised
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic := StoryCard._image(CharacterRegistry.portrait(id), TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	pic.material = UiTheme.pixel_image_material()
	var border := Panel.new()
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	border.add_theme_stylebox_override("panel", StoryCard._frame_box())
	for c: Control in [bg, pic, border]:
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		face.add_child(c)
	return face


## Cards as big as the tuning says, or as the screen leaves room for.
func _fit() -> void:
	if size.x <= 0.0 or cards.is_empty():
		return
	var u := UiTheme.tuning()
	var m := u.settings_margin_portrait if _portrait else u.settings_margin
	var back := MenuHelpers.back_button_rect()
	var top := maxf(back.end.y + u.back_clearance_gap if _portrait else 0.0, m.y)
	var cc := _col.get_parent() as CenterContainer
	cc.offset_left = m.x
	cc.offset_right = -m.x
	cc.offset_top = top
	cc.offset_bottom = -m.y
	var gaps := float(_row.get_theme_constant("separation") * (cards.size() - 1))
	var room := Vector2(size.x - 2.0 * m.x, size.y - top - m.y - _header.get_combined_minimum_size().y
			- _prompt.get_combined_minimum_size().y - 2.0 * _col.get_theme_constant("separation"))
	# Room for the focused card's growth, too.
	room = room / u.boon_focus_scale
	if _portrait:
		room.y = (room.y - gaps) / cards.size()
	else:
		room.x = (room.x - gaps) / cards.size()
	var card := (u.boon_card_size_portrait if _portrait else u.boon_card_size).min(room)
	MenuHelpers.fit_label_width(_title, size.x - 2.0 * m.x - u.boon_portrait_size - u.boon_card_gap, u.font_header,
			u.boon_name_min_font)
	for b in cards:
		b.custom_minimum_size = card
		MenuHelpers.fit_label_width(b.find_child("PowerName", true, false) as Label,
				card.x - 4.0 * u.boon_card_padding, u.boon_name_font, u.boon_name_min_font)


## The cards come up one after the other.
func _rise() -> void:
	if picked >= 0 or not is_inside_tree():
		return
	var u := UiTheme.tuning()
	for i in cards.size():
		var body := cards[i]
		var tw := body.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tweens.append(tw)
		var at := body.position
		body.position = at + Vector2(0, u.boon_in_rise)
		tw.tween_property(body, "position", at, u.boon_in_seconds).set_delay(i * u.boon_in_stagger)
		tw.tween_property(body, "modulate:a", 1.0, u.boon_in_seconds).set_delay(i * u.boon_in_stagger)
	_light(maxi(cards.find(get_viewport().gui_get_focus_owner()), 0))


## A new layout puts every card back in its place and size: finish what was
## moving them.
func _on_sorted() -> void:
	if picked < 0 and not _relaid:
		return
	for t in _tweens:
		t.kill()
	_tweens.clear()
	if picked < 0:
		for c in cards:
			c.modulate.a = 1.0
		_light(maxi(cards.find(get_viewport().gui_get_focus_owner()), 0))
		return
	var b := cards[picked]
	b.pivot_offset = b.size * 0.5
	b.scale = Vector2.ONE * UiTheme.tuning().boon_pick_scale
	b.position = _row.get_global_transform().affine_inverse() * get_global_rect().get_center() - b.size * 0.5


## Card `i` has the focus: it stands out, the others step back.
func _light(i: int) -> void:
	if picked >= 0:
		return
	var u := UiTheme.tuning()
	for k in cards.size():
		var b := cards[k]
		b.pivot_offset = b.size * 0.5
		b.z_index = 1 if k == i else 0
		var tw := b.create_tween().set_parallel()
		_tweens.append(tw)
		tw.tween_property(b, "scale", Vector2.ONE * (u.boon_focus_scale if k == i else 1.0), u.boon_focus_seconds)
		tw.tween_property(b.get_node("Body"), "modulate", Color.WHITE if k == i else u.boon_unfocused_tint,
				u.boon_focus_seconds)


## Take power `i`: into the run at once, then the celebration.
func pick(i: int) -> void:
	if picked >= 0 or _clock < in_seconds() or i < 0 or i >= offers.size():
		return
	if not run.take_boon(slot, offers[i]):
		return
	if persist:
		StorySave.save(run)
	picked = i
	_clock = 0.0
	Sfx.play(SOUND)
	Music.hushed = true  # the song makes room for the choir
	_celebrate()


func _celebrate() -> void:
	var u := UiTheme.tuning()
	var b := cards[picked]
	for t in _tweens:
		t.kill()
	_tweens.clear()
	b.modulate.a = 1.0
	get_viewport().gui_release_focus()
	for c in cards:
		c.focus_mode = Control.FOCUS_NONE
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_theme_stylebox_override("normal", b.get_theme_stylebox("focus"))
	(b.get_node("Body") as Control).modulate = Color.WHITE
	b.z_index = 1
	b.pivot_offset = b.size * 0.5
	demos[picked].celebrate()
	_rays.visible = true
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for c in cards:
		if c != b:
			tw.tween_property(c, "modulate:a", 0.0, u.boon_pick_seconds * 0.5)
			demos[cards.find(c)].set_physics_process(false)
	for c: Control in [_header, _prompt]:
		tw.tween_property(c, "modulate:a", 0.0, u.boon_pick_seconds * 0.5)
	tw.tween_property(_rays, "modulate:a", 1.0, u.boon_pick_seconds)
	# Its own tween: a new layout ends it, the rest goes on.
	var move := b.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tweens.append(move)
	move.tween_property(b, "global_position", get_global_rect().get_center() - b.size * 0.5
			- b.size * (u.boon_pick_scale - 1.0) * 0.5, u.boon_pick_seconds)
	move.tween_property(b, "scale", Vector2.ONE * u.boon_pick_scale, u.boon_pick_seconds).set_trans(Tween.TRANS_BACK)
	_flash()
	_sparks()


func _flash() -> void:
	var u := UiTheme.tuning()
	var f := ColorRect.new()
	f.name = "Flash"
	f.color = u.color_gold_light
	f.modulate.a = u.boon_flash_alpha
	f.z_index = 2
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(f)
	var tw := f.create_tween()
	tw.tween_property(f, "modulate:a", 0.0, u.boon_flash_seconds)
	tw.tween_callback(f.queue_free)


## Gold specks drifting up all around.
func _sparks() -> void:
	var u := UiTheme.tuning()
	var p := CPUParticles2D.new()
	p.name = "Sparks"
	p.amount = u.boon_spark_count
	p.lifetime = u.boon_hold_seconds * 0.5
	p.preprocess = p.lifetime * 0.25
	p.position = Vector2(size.x * 0.5, size.y * 0.6)
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = size * u.boon_spark_area
	p.direction = Vector2.UP
	p.spread = u.boon_spark_spread_deg
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = size.y * u.boon_spark_speed.x
	p.initial_velocity_max = size.y * u.boon_spark_speed.y
	p.scale_amount_min = u.boon_spark_size * 0.4
	p.scale_amount_max = u.boon_spark_size
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	fade.colors = PackedColorArray([Color(u.color_gold_light, 0.0), u.color_gold_light, Color(u.color_gold, 0.0)])
	p.color_ramp = fade
	add_child(p)


func _process(delta: float) -> void:
	_clock += delta
	_relaid = false
	if picked >= 0 and _clock >= UiTheme.tuning().boon_hold_seconds:
		finish()


## The celebration is over: fade out, then `closed`.
func finish() -> void:
	if picked < 0 or _closing:
		return
	_closing = true
	Music.hushed = false
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, UiTheme.tuning().boon_out_seconds)
	tw.tween_callback(closed.emit)


func _exit_tree() -> void:
	if picked >= 0:
		Music.hushed = false


## Any press skips the rest of the celebration (here, not unhandled: the
## screen under it takes the clicks).
func _input(event: InputEvent) -> void:
	if picked < 0 or _closing or _clock < UiTheme.tuning().boon_skip_seconds:
		return
	if event.is_pressed() and not event.is_echo() and (event is InputEventKey or event is InputEventJoypadButton
			or event is InputEventMouseButton or event is InputEventAction):
		get_viewport().set_input_as_handled()
		finish()


func _unhandled_input(event: InputEvent) -> void:
	if picked >= 0:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		left.emit()
	elif get_viewport().gui_get_focus_owner() == null and not cards.is_empty() \
			and (event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right")
			or event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down")
			or event.is_action_pressed("ui_accept")):
		cards[0].grab_focus()
		get_viewport().set_input_as_handled()
