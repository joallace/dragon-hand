class_name TouchControls
extends CanvasLayer
## On-screen controls of the touch screen player (Bindings.Kind.TOUCH), the
## "Arc" scheme (docs/touch_controls.md): a floating stick under the left
## thumb, an arc of buttons under the right one (Light big under the resting
## thumb; Guard, Heavy, Jump one step away; Ki, Special, Throw two), dodges as
## swipes in the open space, chips for Target / Taunt / Pause over the fight.
## The rules are TouchGestures'; this node lays the controls out, feeds it
## the screen's touches, draws, and writes nothing but a TouchPad (the
## TouchInput source reads it). It reads state only: enemies' screen
## positions (the lock tap), the player's ki (Special's ring).
##
## Landscape: the controls over the whole fight. Portrait
## (Bindings.touch_portrait, Settings > Controls): DECK puts the fight in a
## band (ViewLayout.set_view_margins: the HUD's strip on top, the controls'
## panel below, so no thumb covers a fighter); OVERLAY keeps the fight full
## height with the same controls over its lower part. Re-laid out on resize
## (rotation) and when the setting changes.
##
## Built by MatchScene when this machine has a touch player. Inactive (all
## fingers let go, nothing drawn) while the pause menu is open.

const LAYER := 20

## Config slot of the touch player.
var slot := -1
var director: MatchDirector
var views: ViewLayout
var pause_menu: PauseMenu
var pad: TouchPad
var gestures: TouchGestures
## The player's camera mode badge (MatchScene sets it): drawn beside the
## Target chip, off the Light button's corner.
var mode_badge: CameraModeBadge
## Laid out for portrait / with the deck (else overlay) / the fight's rect
## and, in portrait, the controls' panel (canvas units).
var portrait := false
var deck := false
var view_rect := Rect2()
var deck_rect := Rect2()
## Laid out controls: {"id", "bit", "center", "radius", "label", "big",
## "latch", "chip", "ring"} (buttons only; the stick and hint are apart).
var controls: Array[Dictionary] = []

var _canvas: Control
var _font: Font
var _unit := 1.0
## The dodge hint: {"center", "radius"} or {}.
var _hint := {}
var _swipes := 0
## Flash timers (seconds left): "hint", "dash", "lock"; and the lock's slot.
var _flash := {}
var _lock_slot := -1
var _ki_fill := 0.0
var _ki_ready := false
## Heavy would fire a ki blast now (Fighter.heavy_fires_blast): its button
## reads Tuning.touch.heavy_blast_label.
var _blast := false
var _inactive := false


func _init() -> void:
	name = "TouchControls"
	layer = LAYER


func setup(p_director: MatchDirector, p_slot: int, p_views: ViewLayout, hub: MatchEventHub,
		p_pause_menu: PauseMenu = null, p_pad: TouchPad = null) -> void:
	director = p_director
	slot = p_slot
	views = p_views
	pause_menu = p_pause_menu
	pad = p_pad if p_pad != null else TouchPad.shared()
	pad.clear()
	gestures = TouchGestures.new(pad, Tuning.touch)
	gestures.button_pressed.connect(_on_button_pressed)
	gestures.dodged.connect(_on_dodged)
	gestures.dashed.connect(func() -> void: _flash["dash"] = Tuning.touch.flash_seconds)
	gestures.target_locked.connect(_on_target_locked)
	_font = UiTheme.button_font()
	_canvas = Control.new()
	_canvas.name = "Canvas"
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_canvas)
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.draw.connect(_draw_controls)
	_canvas.resized.connect(layout)
	Bindings.touch_changed.connect(layout)
	if hub != null:
		hub.fighter_event.connect(_on_fighter_event)
	layout()


## Back in the tree (the match parked behind the results screen): follow
## the touch settings again.
func _enter_tree() -> void:
	if _canvas != null and not Bindings.touch_changed.is_connected(layout):
		Bindings.touch_changed.connect(layout)
		layout.call_deferred()


func _exit_tree() -> void:
	if Bindings.touch_changed.is_connected(layout):
		Bindings.touch_changed.disconnect(layout)
	if pad != null:
		pad.clear()


# --- Layout ----------------------------------------------------------------------

## Place every control for the screen's size and orientation, and tell the
## views where the fight goes. Lets go of every finger (the buttons moved).
func layout() -> void:
	if _canvas != null:
		layout_for(_canvas.size)


## layout() for a screen of size `s` (canvas units; tests try phone sizes).
func layout_for(s: Vector2) -> void:
	var t := Tuning.touch
	if gestures == null or s.x <= 0.0 or s.y <= 0.0:
		return
	gestures.release_all()
	_unit = minf(s.x, s.y) / 100.0
	gestures.unit = _unit
	portrait = s.y / s.x > t.portrait_aspect
	var main := Rect2(Vector2.ZERO, s)
	var view := main
	deck_rect = Rect2()
	deck = false
	var top_band := 0.0
	if portrait:
		var deck_h := minf(t.portrait_deck_height * _unit, s.y * t.portrait_deck_max_fraction)
		deck_rect = Rect2(0.0, s.y - deck_h, s.x, deck_h)
		deck = Bindings.touch_portrait == Bindings.TouchPortrait.DECK
		var hud := minf(t.portrait_hud_strip, maxf(s.y - deck_h, 0.0))
		view = Rect2(0.0, hud, s.x, maxf(s.y - hud - deck_h, 0.0))
		main = deck_rect
		if views != null:
			if deck:
				views.set_view_margins(hud, deck_h, t.deck_color)
			else:
				views.set_view_margins(0.0, 0.0)
		view_rect = view if deck else Rect2(Vector2.ZERO, s)
	else:
		top_band = s.y * t.landscape_top_band
		if views != null:
			views.set_view_margins(0.0, 0.0)
		view_rect = main

	controls.clear()
	_hint = {}
	var buttons: Array[Dictionary] = []
	# A capped deck (a squat screen, a tablet upright) shrinks what is on it
	# so the layout keeps its shape inside.
	var deck_unit := _unit
	if portrait:
		deck_unit = _unit * minf(1.0, deck_rect.size.y / (t.portrait_deck_height * _unit))
	for item: Dictionary in (t.portrait if portrait else t.landscape):
		var in_view: bool = item.get("box", "") == "view"
		var box := view if in_view else main
		var unit := _unit if in_view else deck_unit
		var center := _place(item, box, unit)
		var r := float(item.get("s", 10.0)) * unit * 0.5
		var id := str(item.get("id", ""))
		match id:
			"STICK":
				gestures.stick_home = center
				gestures.stick_radius = r
				gestures.stick_center = center
			"SWIPE":
				_hint = {"center": center, "radius": r}
			_:
				if not InputFrame.Btn.has(id):
					push_warning("TouchControls: unknown control %s" % id)
					continue
				var c := {"id": id, "bit": InputFrame.Btn[id], "center": center, "radius": r,
					"label": str(item.get("label", id.capitalize())), "big": item.get("big", false) == true,
					"latch": item.get("latch", false) == true, "chip": item.get("chip", false) == true,
					"ring": item.get("ring", false) == true}
				controls.append(c)
				buttons.append(c)
	gestures.buttons = buttons

	# Stick on the left half of the controls' area, open space on the right
	# (and, in portrait, the fight's band above the deck).
	var area := main
	if not portrait:
		area = Rect2(0.0, top_band, s.x, maxf(s.y - top_band, 0.0))
	var half := area.size.x * 0.5
	gestures.stick_zone = Rect2(area.position, Vector2(half, area.size.y))
	var r := gestures.stick_radius
	var left := maxf(area.position.x + r, t.stick_edge_margin * _unit + r)
	gestures.stick_bounds = Rect2(left, area.position.y + r,
			maxf(area.position.x + half - r - left, 0.0), maxf(area.size.y - 2.0 * r, 0.0))
	var swipes: Array[Rect2] = [Rect2(area.position.x + half, area.position.y, half, area.size.y)]
	if portrait:
		swipes.append(view)
	gestures.swipe_zones = swipes
	var target := control("TARGET")
	if mode_badge != null and not target.is_empty():
		mode_badge.screen_center = target["center"] - Vector2(
				target["radius"] + t.mode_badge_gap * _unit + CameraModeBadge.outer_radius(), 0.0)
		mode_badge.queue_redraw()
	_canvas.queue_redraw()


## A layout entry's centre in `box` (see TouchTuning.landscape).
func _place(item: Dictionary, box: Rect2, unit: float) -> Vector2:
	var a := str(item.get("a", "bl"))
	var x := float(item.get("x", 0.0)) * unit
	var y := float(item.get("y", 0.0)) * unit
	var p := Vector2.ZERO
	match a.substr(1, 1):
		"l":
			p.x = box.position.x + x
		"r":
			p.x = box.end.x - x
		_:
			p.x = box.get_center().x + x
	p.y = box.position.y + y if a.begins_with("t") else box.end.y - y
	return p


## The laid out button `id` ({} if none).
func control(id: String) -> Dictionary:
	for c in controls:
		if c["id"] == id:
			return c
	return {}


# --- Input -----------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if gestures == null or _blocked():
		return
	var now := Time.get_ticks_msec() / 1000.0
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		var p := _local(st.position)
		if st.pressed:
			gestures.down(st.index, p, now)
		else:
			gestures.up(st.index, p, now, st.canceled)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		gestures.drag(sd.index, _local(sd.position), now)
	else:
		return
	_canvas.queue_redraw()
	get_viewport().set_input_as_handled()


func _local(p: Vector2) -> Vector2:
	return _canvas.get_global_transform_with_canvas().affine_inverse() * p


## The pause menu is up (offline the tree pauses too, so no input arrives).
func _blocked() -> bool:
	return pause_menu != null and pause_menu.is_open


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			if gestures != null:
				gestures.release_all()
				_canvas.queue_redraw()


func _on_button_pressed(_id: String) -> void:
	_vibrate(Tuning.touch.vibrate_press_ms)


func _on_dodged(_dir: InputFrame.Dodge) -> void:
	_swipes += 1
	_flash["hint"] = Tuning.touch.flash_seconds


func _on_target_locked(target_slot: int) -> void:
	_lock_slot = target_slot
	_flash["lock"] = Tuning.touch.flash_seconds * 2.0


func _on_fighter_event(f: Fighter, kind: StringName, _data: Dictionary) -> void:
	if kind == &"perfect_dodge" and f != null and f.slot == slot:
		_vibrate(Tuning.touch.vibrate_perfect_dodge_ms)


static func _vibrate(ms: int) -> void:
	if ms > 0 and OS.has_feature("web"):
		Input.vibrate_handheld(ms)


# --- Per frame -------------------------------------------------------------------

func _process(delta: float) -> void:
	if gestures == null:
		return
	var blocked := _blocked()
	if blocked != _inactive:
		_inactive = blocked
		gestures.release_all()
	for k: String in _flash.keys():
		_flash[k] = float(_flash[k]) - delta
		if _flash[k] <= 0.0:
			_flash.erase(k)
	_read_state()
	_canvas.queue_redraw()


## Enemies on screen (for the lock tap), the player's ki (Special's ring)
## and whether Heavy would blast (its label).
func _read_state() -> void:
	var foes: Array[Dictionary] = []
	var me := director.fighter_for_slot(slot) if director != null else null
	_blast = me != null and me.heavy_fires_blast()
	if me != null:
		_ki_fill = clampf(me.ki / maxf(me.ki_max(), 0.001), 0.0, 1.0)
		_ki_ready = me.ki_bars_full() >= minf(me.tuning.super1_cost_bars, me.tuning.super2_cost_bars)
		var cam: Camera3D = views.cameras.get(slot) if views != null else null
		var panel: Control = views.panels.get(slot) if views != null else null
		if cam != null and panel != null and cam.get_viewport() is SubViewport:
			var vp_size := Vector2((cam.get_viewport() as SubViewport).size)
			var rect := panel.get_global_rect()
			var to_canvas := _canvas.get_global_transform_with_canvas().affine_inverse()
			for f in director.fighters:
				if f == me or f.team == me.team or not f.is_targetable():
					continue
				var wp := f.global_position + Vector3.UP * Tuning.touch.enemy_tap_height
				if cam.is_position_behind(wp) or vp_size.x <= 0.0 or vp_size.y <= 0.0:
					continue
				var sp := rect.position + cam.unproject_position(wp) * rect.size / vp_size
				foes.append({"slot": f.slot, "pos": to_canvas * sp,
					"radius": Tuning.touch.enemy_tap_radius * _unit})
	gestures.foes = foes


# --- Drawing ---------------------------------------------------------------------

func _draw_controls() -> void:
	if _inactive:
		return
	var t := Tuning.touch
	if portrait and deck:
		_canvas.draw_line(deck_rect.position, Vector2(deck_rect.end.x, deck_rect.position.y),
				t.deck_edge_color, t.border_width * _unit)
	_draw_hint(t)
	_draw_stick(t)
	var held := gestures.held_mask()
	for c in controls:
		_draw_button(c, held & int(c["bit"]) != 0, t)
	if _flash.has("lock"):
		for e in gestures.foes:
			if e["slot"] == _lock_slot:
				_canvas.draw_arc(e["pos"], float(e["radius"]), 0.0, TAU, 48, t.pressed_color,
						t.ring_width * _unit, true)


func _draw_hint(t: TouchTuning) -> void:
	if _hint.is_empty() or _swipes >= t.hint_swipes:
		return
	var c: Vector2 = _hint["center"]
	var r: float = _hint["radius"]
	var col := t.pressed_color if _flash.has("hint") else t.hint_color
	col.a *= 1.0 - float(_swipes) / float(maxi(t.hint_swipes, 1))
	var w := t.border_width * _unit
	var segments := 16
	for i in segments:
		if i % 2 == 0:
			_canvas.draw_arc(c, r, TAU * i / segments, TAU * (i + 1) / segments, 6, col, w, true)
	# Every word inside the ring (outside, they ran into the buttons around):
	# up ducks, sideways sways, down backflips.
	var fs := roundi(r * 2.0 * t.chip_font_scale * t.hint_font_scale)
	var d := r * t.hint_word_reach
	_text("duck", c + Vector2(0.0, -d), fs, col)
	_text("<  sway  >", c, fs, col)
	_text("backflip", c + Vector2(0.0, d), fs, col)


func _draw_stick(t: TouchTuning) -> void:
	var active := gestures.stick_active()
	var c := gestures.stick_center if active else gestures.stick_home
	var r := gestures.stick_radius
	var a := 1.0 if active else t.stick_idle_alpha
	var fill := t.fill_color
	fill.a *= a
	var rim := t.pressed_color if _flash.has("dash") else t.border_color
	rim.a *= a
	_canvas.draw_circle(c, r, fill)
	_canvas.draw_arc(c, r, 0.0, TAU, 48, rim, t.border_width * _unit, true)
	var knob := t.stick_knob_color
	knob.a *= a
	_canvas.draw_circle(c + (gestures.stick_knob if active else Vector2.ZERO), r * 0.44, knob)


func _draw_button(c: Dictionary, on: bool, t: TouchTuning) -> void:
	var p: Vector2 = c["center"]
	var r: float = c["radius"]
	var w := t.border_width * _unit
	if c["ring"]:
		var rr := r + t.ring_width * _unit * 1.4
		_canvas.draw_arc(p, rr, 0.0, TAU, 48, t.ring_empty_color, t.ring_width * _unit, true)
		if _ki_fill > 0.0:
			_canvas.draw_arc(p, rr, -PI * 0.5, -PI * 0.5 + TAU * _ki_fill, 48,
					t.ring_color if _ki_ready else Color(t.ring_color, 0.55), t.ring_width * _unit, true)
	var fill := t.pressed_color if on else (t.chip_fill_color if c["chip"] else t.fill_color)
	_canvas.draw_circle(p, r, fill)
	var rim := t.accent_color if c["big"] or (c["ring"] and _ki_ready) else t.border_color
	_canvas.draw_arc(p, r, 0.0, TAU, 48, rim, w, true)
	if c["latch"]:
		_canvas.draw_arc(p, r - w * 2.2, 0.0, TAU, 48, rim, w * 0.7, true)
	var fs := roundi(r * 2.0 * (t.chip_font_scale if c["chip"] else t.font_scale))
	_text(label_of(c), p, fs, t.pressed_text_color if on else t.text_color)


## What button `c` reads now: Heavy says "Blast" while a press would fire a
## ki blast (out of close range, ki to pay).
func label_of(c: Dictionary) -> String:
	if c["id"] == "HEAVY" and _blast:
		return Tuning.touch.heavy_blast_label
	return c["label"]


func _text(s: String, center: Vector2, font_size: int, color: Color) -> void:
	if _font == null or font_size <= 0:
		return
	var sz := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var pos := center + Vector2(-sz.x * 0.5, _font.get_ascent(font_size) * 0.5 - _font.get_descent(font_size) * 0.35)
	_canvas.draw_string(_font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
