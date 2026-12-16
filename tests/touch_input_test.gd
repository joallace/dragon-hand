extends Node
## Headless test of the touch screen player: TouchPad latching, the Arc's
## gesture rules (TouchGestures: press on touch-down, slide chords with the
## Guard / Ki latches, swipe dodges and chains, the floating stick and its
## rim dash, the enemy lock tap) checked against the InputFrames TouchInput
## makes of them; the TouchControls overlay's layouts (landscape, portrait
## deck / overlay on phone-sized screens, ViewLayout's band) and its touch
## events; the TOUCH device kind through PlayerSlotConfig and the saved
## portrait preference.

const T0 := 10.0
## Ticks for a pressed Heavy to come out as a ki blast (its startup).
const BLAST_WAIT_TICKS := 60

var _fails := 0


func _ready() -> void:
	_test_pad_latch()
	_test_buttons()
	_test_swipes()
	_test_stick()
	_test_enemy_tap()
	_test_touch_input_frames()
	_test_slot_config()
	_test_portrait_pref_saved()
	await _test_overlay_layouts()
	await _test_overlay_events()
	await _test_blast_label()
	print("TOUCH INPUT %s (%d failures)" % ["OK" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func check(cond: bool, what: String) -> void:
	print("%s: %s" % ["PASS" if cond else "FAIL", what])
	if not cond:
		_fails += 1


func _frame(pad: TouchPad) -> InputFrame:
	var f := InputFrame.new()
	pad.take(f)
	return f


## A gesture layer on a 1152 x 648 landscape screen (u = 6.48) with four
## buttons, the stick on the left half, open space on the right.
func _gestures() -> TouchGestures:
	var g := TouchGestures.new(TouchPad.new(), Tuning.touch)
	g.unit = 6.48
	g.buttons = [
		_btn("LIGHT", Vector2(1000, 540), 70.0, false),
		_btn("GUARD", Vector2(860, 560), 55.0, true),
		_btn("HEAVY", Vector2(900, 420), 55.0, false),
		_btn("CHARGE", Vector2(760, 440), 48.0, true),
	]
	g.stick_zone = Rect2(0, 110, 576, 538)
	g.stick_radius = 97.0
	g.stick_bounds = Rect2(116, 207, 363, 344)
	g.stick_home = Vector2(155, 480)
	g.swipe_zones = [Rect2(576, 110, 576, 538)]
	return g


func _btn(id: String, c: Vector2, r: float, latch: bool) -> Dictionary:
	return {"id": id, "bit": InputFrame.Btn[id], "center": c, "radius": r, "latch": latch}


func _test_pad_latch() -> void:
	var pad := TouchPad.new()
	pad.set_held(InputFrame.Btn.LIGHT)
	pad.set_held(0)
	var f := _frame(pad)
	check(f.held == InputFrame.Btn.LIGHT, "a tap shorter than a tick still holds its button for that tick")
	check(_frame(pad).held == 0, "...and only for that tick")
	pad.set_held(InputFrame.Btn.GUARD)
	check(_frame(pad).held == InputFrame.Btn.GUARD and _frame(pad).held == InputFrame.Btn.GUARD,
			"a held button stays held tick after tick")
	pad.pulse(InputFrame.Btn.DASH)
	check(_frame(pad).held == InputFrame.Btn.GUARD | InputFrame.Btn.DASH and _frame(pad).held == InputFrame.Btn.GUARD,
			"a pulse (rim dash) holds DASH for one tick")
	pad.queue_dodge(InputFrame.Dodge.LEFT)
	pad.queue_dodge(InputFrame.Dodge.RIGHT)
	var d := _frame(pad)
	check(d.dodge == InputFrame.Dodge.LEFT and _frame(pad).dodge == InputFrame.Dodge.NONE,
			"a queued dodge fires once (the first of two between ticks)")
	pad.request_target(3)
	check(_frame(pad).target_request == 3 and _frame(pad).target_request == -1, "an enemy tap asks for one tick")
	pad.move = Vector2(0.0, 1.0)
	check(_frame(pad).move_y == InputFrame.MOVE_SCALE, "the stick's move reaches the frame")
	pad.clear()
	check(_frame(pad).held == 0 and pad.move == Vector2.ZERO, "clear lets go of everything")


func _test_buttons() -> void:
	var g := _gestures()
	var pad := g.pad
	var pressed: Array[String] = []
	g.button_pressed.connect(func(id: String) -> void: pressed.append(id))
	# Press on touch-down, inside the slop ring too.
	g.down(0, Vector2(1000, 540) + Vector2(70.0 * 1.05, 0), T0)
	check(pad.held == InputFrame.Btn.LIGHT and pressed == ["LIGHT"], "a touch just outside the drawn circle still presses (hit slop)")
	g.up(0, Vector2(1000, 540), T0 + 0.05)
	check(pad.held == 0, "lifting lets go")
	# Light slid onto Heavy: Light, then Heavy, never both.
	g.down(1, Vector2(1000, 540), T0)
	g.drag(1, Vector2(900, 420), T0 + 0.05)
	check(pad.held == InputFrame.Btn.HEAVY, "Light slid onto Heavy: only Heavy is held (Light isn't a latch)")
	g.drag(1, Vector2(700, 250), T0 + 0.1)
	check(pad.held == 0, "slid off every button: nothing held")
	g.up(1, Vector2(700, 250), T0 + 0.15)
	# Guard latch slid onto Light: the counter stance chord.
	g.down(2, Vector2(860, 560), T0)
	g.drag(2, Vector2(1000, 540), T0 + 0.05)
	check(pad.held == InputFrame.Btn.GUARD | InputFrame.Btn.LIGHT, "Guard slid onto Light holds both (Guard latches)")
	g.up(2, Vector2(1000, 540), T0 + 0.1)
	# Ki latch slid onto Heavy: the special.
	g.down(3, Vector2(760, 440), T0)
	g.drag(3, Vector2(900, 420), T0 + 0.05)
	check(pad.held == InputFrame.Btn.CHARGE | InputFrame.Btn.HEAVY, "Ki slid onto Heavy holds both: the special")
	# A second thumb adds its own button.
	g.down(4, Vector2(1000, 540), T0 + 0.06)
	check(pad.held == InputFrame.Btn.CHARGE | InputFrame.Btn.HEAVY | InputFrame.Btn.LIGHT, "two fingers hold their buttons together")
	g.up(3, Vector2(900, 420), T0 + 0.1)
	check(pad.held == InputFrame.Btn.LIGHT, "the first finger lifts: its latch and button go, the other stays")
	g.release_all()
	check(pad.held == 0 and g.finger_count() == 0, "release_all lets go of every finger")


func _test_swipes() -> void:
	var g := _gestures()
	var pad := g.pad
	var unit := g.unit
	var dist := Tuning.touch.swipe_distance * unit
	var fired: Array = []
	g.dodged.connect(func(d: InputFrame.Dodge) -> void: fired.append(d))
	var p := Vector2(900, 250)
	g.down(0, p, T0)
	g.drag(0, p + Vector2(0, -dist * 0.5), T0 + 0.05)
	check(fired.is_empty(), "half a swipe fires nothing yet")
	g.drag(0, p + Vector2(0, -dist * 1.1), T0 + 0.1)
	check(fired == [InputFrame.Dodge.FORWARD] and _frame(pad).dodge == InputFrame.Dodge.FORWARD,
			"swipe up fires the forward dodge (duck) as it crosses, before the lift")
	var q := p + Vector2(dist * 1.2, -dist * 1.1)
	g.drag(0, q, T0 + 0.2)
	check(fired.size() == 2 and fired[1] == InputFrame.Dodge.RIGHT and _frame(pad).dodge == InputFrame.Dodge.RIGHT,
			"keep swiping without lifting: the next dodge chains (right = sway right)")
	g.up(0, q, T0 + 0.3)
	# Down = back (backflip), left = sway left.
	g.down(1, p, T0 + 1.0)
	g.drag(1, p + Vector2(0, dist * 1.2), T0 + 1.1)
	check(_frame(pad).dodge == InputFrame.Dodge.BACK, "swipe down fires the back dodge (backflip)")
	g.up(1, p, T0 + 1.2)
	g.down(2, p, T0 + 2.0)
	g.drag(2, p + Vector2(-dist * 1.2, 5), T0 + 2.1)
	check(_frame(pad).dodge == InputFrame.Dodge.LEFT, "swipe left fires the left dodge")
	g.up(2, p, T0 + 2.2)
	# Slow drags are not flicks.
	fired.clear()
	g.down(3, p, T0 + 3.0)
	for i in 10:
		g.drag(3, p + Vector2(0, -dist * 0.3 * (i + 1)), T0 + 3.0 + Tuning.touch.swipe_window * 1.2 * (i + 1))
	check(fired.is_empty() and _frame(pad).dodge == InputFrame.Dodge.NONE, "a slow drag never dodges")
	g.up(3, p, T0 + 6.0)
	# Swipes only start in open space: not on the stick's half.
	g.down(4, Vector2(300, 300), T0 + 7.0)
	g.drag(4, Vector2(300, 300 - dist * 2.0), T0 + 7.05)
	check(fired.is_empty(), "a flick on the stick's half moves the stick, it doesn't dodge")
	g.release_all()


func _test_stick() -> void:
	var g := _gestures()
	var pad := g.pad
	var r := g.stick_radius
	var dashes := [0]
	g.dashed.connect(func() -> void: dashes[0] += 1)
	var c := Vector2(300, 400)
	g.down(0, c, T0)
	check(g.stick_active() and g.stick_center == c and pad.move == Vector2.ZERO, "the stick centres where the thumb lands")
	g.drag(0, c + Vector2(0, -r), T0 + 0.05)
	check(is_equal_approx(pad.move.y, 1.0) and is_zero_approx(pad.move.x), "thumb up a full radius: full forward (+Y)")
	g.drag(0, c + Vector2(r * 0.1, 0), T0 + 0.1)
	check(pad.move == Vector2.ZERO, "inside the dead zone: no move")
	g.drag(0, c + Vector2(r * 0.6, 0), T0 + 0.15)
	check(pad.move.x > 0.4 and pad.move.x < 0.6, "half right: a partial strafe (rescaled past the dead zone)")
	g.drag(0, c + Vector2(0, -r * (Tuning.touch.rim_dash_reach + 0.1)), T0 + 0.2)
	check(dashes[0] == 1 and _frame(pad).is_held(InputFrame.Btn.DASH), "pushed past the rim toward the target: a dash")
	g.drag(0, c + Vector2(0, -r * (Tuning.touch.rim_dash_reach + 0.4)), T0 + 0.25)
	check(dashes[0] == 1 and not _frame(pad).is_held(InputFrame.Btn.DASH), "staying out there doesn't dash again")
	g.drag(0, c + Vector2(0, -r * 0.5), T0 + 0.3)
	g.drag(0, c + Vector2(0, -r * (Tuning.touch.rim_dash_reach + 0.1)), T0 + 0.35)
	check(dashes[0] == 2, "back inside the rim re-arms it")
	g.drag(0, c + Vector2(r * (Tuning.touch.rim_dash_reach + 0.5), 0), T0 + 0.4)
	check(dashes[0] == 2, "past the rim sideways: no dash")
	g.up(0, c, T0 + 0.5)
	check(not g.stick_active() and pad.move == Vector2.ZERO and g.stick_center == g.stick_home,
			"lifting returns the stick home and stops")
	g.down(1, Vector2(2, 640), T0 + 1.0)
	check(g.stick_bounds.has_point(g.stick_center) or g.stick_center == g.stick_bounds.end \
			or g.stick_center.x == g.stick_bounds.position.x, "a thumb at the very edge: the stick stays on screen")
	g.release_all()


func _test_enemy_tap() -> void:
	var g := _gestures()
	var pad := g.pad
	var locked: Array = []
	g.target_locked.connect(func(s: int) -> void: locked.append(s))
	g.foes = [{"slot": 1, "pos": Vector2(900, 250), "radius": 60.0}, {"slot": 2, "pos": Vector2(1050, 250), "radius": 60.0}]
	g.down(0, Vector2(1040, 255), T0)
	g.up(0, Vector2(1042, 256), T0 + 0.1)
	check(locked == [2] and _frame(pad).target_request == 2, "a tap on an enemy locks it (target_request)")
	g.down(1, Vector2(905, 250), T0 + 1.0)
	g.drag(1, Vector2(905, 250 - Tuning.touch.swipe_distance * g.unit * 1.2), T0 + 1.05)
	g.up(1, Vector2(905, 200), T0 + 1.1)
	var f := _frame(pad)
	check(locked.size() == 1 and f.target_request == -1 and f.dodge == InputFrame.Dodge.FORWARD,
			"a swipe that starts on an enemy dodges, it doesn't lock")
	g.foes[0]["pos"] = Vector2(900, 40)  # in the top band (HUD): no swipe zone there
	g.down(2, Vector2(900, 40), T0 + 2.0)
	g.up(2, Vector2(900, 40), T0 + 2.1, true)
	check(locked.size() == 1, "a canceled touch doesn't lock")
	g.down(3, Vector2(900, 40), T0 + 3.0)
	g.up(3, Vector2(901, 41), T0 + 3.1)
	check(locked.size() == 2 and locked[1] == 1, "an enemy tap outside the open space still locks")
	# An enemy on the stick's side (it used to be untappable there).
	g.foes[0]["pos"] = Vector2(300, 400)
	var quick := Tuning.touch.stick_tap_seconds * 0.5
	g.down(4, Vector2(302, 401), T0 + 4.0)
	check(g.stick_active(), "a thumb on an enemy on the left half is still the stick")
	g.up(4, Vector2(303, 402), T0 + 4.0 + quick)
	check(locked.size() == 3 and locked[2] == 1 and _frame(pad).target_request == 1,
			"...and a quick tap there that stays put locks them")
	g.down(5, Vector2(302, 401), T0 + 5.0)
	g.up(5, Vector2(302, 401), T0 + 5.0 + Tuning.touch.stick_tap_seconds * 2.0)
	check(locked.size() == 3, "a held stick on an enemy doesn't lock when it lifts")
	g.down(6, Vector2(302, 401), T0 + 6.0)
	g.drag(6, Vector2(302, 401 - Tuning.touch.tap_travel * g.unit * 3.0), T0 + 6.05)
	g.drag(6, Vector2(302, 401), T0 + 6.08)
	g.up(6, Vector2(302, 401), T0 + 6.1)
	check(locked.size() == 3, "a stick push that comes back doesn't lock")
	g.down(7, Vector2(155, 480), T0 + 7.0)
	g.down(8, Vector2(301, 400), T0 + 7.1)
	g.up(8, Vector2(301, 400), T0 + 7.2)
	check(locked.size() == 4 and g.stick_active(), "with the stick held, another finger on the enemy locks them")
	g.up(7, Vector2(155, 480), T0 + 7.3)


func _test_touch_input_frames() -> void:
	var pad := TouchPad.new()
	var src := TouchInput.new(0, pad)
	check(src.kind == Bindings.Kind.TOUCH and src.pad == pad, "TouchInput is a TOUCH device on its pad")
	pad.set_held(InputFrame.Btn.LIGHT)
	var f1 := src.poll(1)
	check(f1.just_pressed(InputFrame.Btn.LIGHT), "poll: a touch press is a pressed edge")
	pad.set_held(0)
	var f2 := src.poll(2)
	check(f2.just_released(InputFrame.Btn.LIGHT), "poll: the lift is a released edge")
	# Forward twice on the stick dashes, like a pad's stick.
	var t := Tuning.input
	pad.move = Vector2(0, 1)
	src.poll(10)
	pad.move = Vector2.ZERO
	src.poll(11)
	pad.move = Vector2(0, 1)
	var f3 := src.poll(10 + mini(t.dash_tap_window_frames, 3))
	check(f3.is_held(InputFrame.Btn.DASH), "forward twice on the floating stick still dashes")
	pad.move = Vector2.ZERO
	src.poll(40)
	pad.queue_dodge(InputFrame.Dodge.BACK)
	check(src.poll(41).dodge == InputFrame.Dodge.BACK and src.poll(42).dodge == InputFrame.Dodge.NONE,
			"a swipe reaches exactly one frame")
	var arr := src.poll(43).to_array()
	check(InputFrame.from_array(arr).equals(src._previous), "touch frames round-trip the wire format")


func _test_slot_config() -> void:
	var p := PlayerSlotConfig.new()
	p.device_kind = Bindings.Kind.TOUCH
	check(p.create_input_source() is TouchInput, "a TOUCH slot plays through TouchInput")
	check(PlayerSlotConfig.local_source(0, Bindings.Kind.PAD, 0) is LocalDeviceInput
			and not PlayerSlotConfig.local_source(0, Bindings.Kind.PAD, 0) is TouchInput, "pads keep LocalDeviceInput")
	var back := PlayerSlotConfig.from_dict(p.to_dict())
	check(back != null and back.device_kind == Bindings.Kind.TOUCH, "TOUCH survives the wire / replay dict")
	check(Bindings.get_binding(0, Bindings.Kind.TOUCH, "PAUSE").is_empty(), "the touch screen has no binding map")
	var kinds := [Bindings.Kind.TOUCH, Bindings.Kind.PAD]
	check(Bindings.profile_for(kinds, 0) == 0 and Bindings.profile_for(kinds, 1) == 1, "profiles by player number")


func _test_portrait_pref_saved() -> void:
	var path := "user://touch_input_test_controls.cfg"
	var before := Bindings.touch_portrait
	Bindings.set_touch_portrait(Bindings.TouchPortrait.OVERLAY)
	Bindings.save_to_disk(path)
	Bindings.set_touch_portrait(Bindings.TouchPortrait.DECK)
	Bindings.load_from_disk(path)
	check(Bindings.touch_portrait == Bindings.TouchPortrait.OVERLAY, "the portrait layout is saved in controls.cfg")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Bindings.set_touch_portrait(before)


func _overlay() -> Array:
	var views := ViewLayout.new()
	add_child(views)
	views.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pad := TouchPad.new()
	var tc := TouchControls.new()
	add_child(tc)
	tc.setup(null, 0, views, null, null, pad)
	return [tc, views, pad]


## Every button inside the screen, hit circles apart, Light under the
## right thumb, the stick on the left.
func _check_layout(tc: TouchControls, s: Vector2, what: String) -> void:
	var screen := Rect2(Vector2.ZERO, s)
	var inside := true
	var apart := true
	for i in tc.controls.size():
		var a: Dictionary = tc.controls[i]
		var ra: float = a["radius"]
		var ca: Vector2 = a["center"]
		if not screen.grow(-ra * 0.5).has_point(ca):
			inside = false
			print("  outside: %s at %s" % [a["id"], ca])
		for j in range(i + 1, tc.controls.size()):
			var b: Dictionary = tc.controls[j]
			if ca.distance_to(b["center"]) < (ra + float(b["radius"])) * Tuning.touch.hit_slop:
				apart = false
				print("  overlap: %s / %s" % [a["id"], b["id"]])
	check(inside, "%s: every control on screen" % what)
	check(apart, "%s: no two hit circles overlap" % what)
	var light: Vector2 = tc.control("LIGHT")["center"]
	check(light.x > s.x * 0.75 and light.y > s.y * 0.6, "%s: Light under the right thumb" % what)
	check(tc.gestures.stick_home.x < s.x * 0.5 and tc.gestures.stick_zone.has_point(tc.gestures.stick_home),
			"%s: the stick on the left" % what)
	check(tc.control("PAUSE")["center"].x == s.x * 0.5, "%s: Pause centred, away from both thumbs" % what)
	var light_d := float(tc.control("LIGHT")["radius"]) * 2.0
	check(light_d >= minf(s.x, s.y) * 0.19, "%s: Light about a thumb wide (%.0f)" % [what, light_d])


## The camera mode badge beside the Target chip: on screen, clear of every
## control (its corner spot is under Light).
func _check_badge(tc: TouchControls, badge: CameraModeBadge, s: Vector2, what: String) -> void:
	var c := badge.screen_center
	var r := CameraModeBadge.outer_radius()
	var clear := true
	for b: Dictionary in tc.controls:
		if c.distance_to(b["center"]) < r + float(b["radius"]):
			clear = false
			print("  badge on %s" % b["id"])
	check(c.is_finite() and Rect2(Vector2.ZERO, s).grow(-r).has_point(c) and clear,
			"%s: the mode badge beside Target, clear of the controls (%s)" % [what, c])


func _test_overlay_layouts() -> void:
	var parts := _overlay()
	var tc: TouchControls = parts[0]
	var views: ViewLayout = parts[1]
	var badge := CameraModeBadge.new()
	tc.mode_badge = badge
	await get_tree().process_frame
	var before := Bindings.touch_portrait
	# A 19.5:9 phone held sideways, in canvas units (1152 x 648 base, expand).
	var land := Vector2(1404, 648)
	tc.layout_for(land)
	check(not tc.portrait and tc.view_rect == Rect2(Vector2.ZERO, land), "landscape: the fight keeps the whole screen")
	_check_layout(tc, land, "landscape")
	_check_badge(tc, badge, land, "landscape")
	Bindings.set_touch_portrait(Bindings.TouchPortrait.DECK)
	tc.layout_for(Vector2(1152, 2496))
	_check_badge(tc, badge, Vector2(1152, 2496), "portrait")
	# Split screen: the badge draws in its own view (clipped), so a Target
	# chip over the other player's view leaves it in its corner.
	tc.layout_for(land)
	add_child(badge)
	badge.position = Vector2.ZERO
	badge.size = Vector2(land.x * 0.5, land.y)  # the touch player's view, left
	var corner := badge.size - Vector2.ONE * (Tuning.hud.mode_badge_margin + CameraModeBadge.outer_radius())
	check(badge.draw_center() == corner, "split screen, left view: the badge stays in its own corner")
	badge.position = Vector2(land.x * 0.5, 0.0)  # the right view
	check(badge.draw_center() == badge.screen_center - badge.position, "split screen, right view: beside Target")
	remove_child(badge)
	badge.free()
	tc.mode_badge = null
	tc.layout_for(land)
	check(views.view_rect().size.y == views.size.y, "landscape: no deck margins")
	# The same phone upright.
	var port := Vector2(1152, 2496)
	Bindings.set_touch_portrait(Bindings.TouchPortrait.DECK)
	tc.layout_for(port)
	check(tc.portrait and tc.deck, "portrait: the deck by default")
	_check_layout(tc, port, "portrait deck")
	var deck_h := tc.deck_rect.size.y
	check(deck_h > 0.0 and tc.deck_rect.end.y == port.y, "portrait deck: the controls' panel at the bottom")
	check(is_equal_approx(views._margin_top, Tuning.touch.portrait_hud_strip) and is_equal_approx(views._margin_bottom, deck_h),
			"portrait deck: the views sit between the HUD strip and the deck")
	check(tc.view_rect.size.x / tc.view_rect.size.y > 0.75, "portrait deck: the fight gets a near-square band (%.2f)" % (tc.view_rect.size.x / tc.view_rect.size.y))
	for id: String in ["LIGHT", "GUARD", "HEAVY", "JUMP", "CHARGE", "SPECIAL", "THROW"]:
		check(tc.deck_rect.has_point(tc.control(id)["center"]), "portrait deck: %s on the deck" % id)
	for id: String in ["TARGET", "TAUNT", "PAUSE"]:
		check(tc.view_rect.has_point(tc.control(id)["center"]), "portrait deck: %s chip over the fight" % id)
	check(tc.gestures.swipe_zones.size() == 2 and tc.gestures.swipe_zones[1] == tc.view_rect,
			"portrait: swipes work on the fight's band too")
	# The toggle: overlay keeps the fight full height, the controls stay put.
	var light_deck: Vector2 = tc.control("LIGHT")["center"]
	Bindings.set_touch_portrait(Bindings.TouchPortrait.OVERLAY)
	check(not tc.deck and views._margin_top == 0.0 and views._margin_bottom == 0.0,
			"portrait overlay (the toggle, live): the fight full height")
	tc.layout_for(port)
	check(tc.control("LIGHT")["center"] == light_deck, "portrait overlay: the controls in the same places")
	_check_layout(tc, port, "portrait overlay")
	# A tablet upright: the deck never takes more than its share.
	var tab := Vector2(1152, 1536)
	Bindings.set_touch_portrait(Bindings.TouchPortrait.DECK)
	tc.layout_for(tab)
	check(tc.deck_rect.size.y <= tab.y * Tuning.touch.portrait_deck_max_fraction + 0.5, "tablet portrait: the deck capped")
	# ...and what is on it shrinks to fit (it used to spill into the fight).
	for s: Vector2 in [tab, Vector2(1152, 1821)]:
		tc.layout_for(s)
		var on_deck := true
		for c: Dictionary in tc.controls:
			if c["id"] in ["TARGET", "TAUNT", "PAUSE"]:
				continue
			if not tc.deck_rect.grow(-float(c["radius"]) * 0.5).has_point(c["center"]):
				on_deck = false
				print("  off the deck: %s at %s" % [c["id"], c["center"]])
		var stick_r := tc.gestures.stick_radius
		check(on_deck and tc.deck_rect.grow(-stick_r * 0.5).has_point(tc.gestures.stick_home),
				"capped deck %s: every control and the stick on the deck" % s)
		var apart := true
		for i in tc.controls.size():
			for j in range(i + 1, tc.controls.size()):
				var a: Dictionary = tc.controls[i]
				var b: Dictionary = tc.controls[j]
				if a["center"].distance_to(b["center"]) < (float(a["radius"]) + float(b["radius"])) * Tuning.touch.hit_slop:
					apart = false
		check(apart, "capped deck %s: no two hit circles overlap" % s)
	Bindings.set_touch_portrait(before)
	tc.queue_free()
	views.queue_free()
	await get_tree().process_frame


func _touch(index: int, pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	return e


func _drag(index: int, pos: Vector2) -> InputEventScreenDrag:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	return e


func _test_overlay_events() -> void:
	var parts := _overlay()
	var tc: TouchControls = parts[0]
	var pad: TouchPad = parts[2]
	await get_tree().process_frame
	tc.layout()
	var light: Vector2 = tc.control("LIGHT")["center"]
	tc._input(_touch(0, light, true))
	check(pad.held & InputFrame.Btn.LIGHT != 0, "overlay: a real touch on Light presses it")
	var guard: Vector2 = tc.control("GUARD")["center"]
	tc._input(_touch(1, guard, true))
	tc._input(_drag(1, tc.control("HEAVY")["center"]))
	check(pad.held == InputFrame.Btn.LIGHT | InputFrame.Btn.GUARD | InputFrame.Btn.HEAVY,
			"overlay: Guard slid onto Heavy while Light is held")
	tc._input(_touch(0, light, false))
	tc._input(_touch(1, guard, false))
	check(pad.held == 0, "overlay: lifting both lets go")
	tc._notification(Node.NOTIFICATION_PAUSED)
	tc._input(_touch(2, guard, true))
	tc._notification(Node.NOTIFICATION_PAUSED)
	check(pad.held == 0 and tc.gestures.finger_count() == 0, "overlay: a pause lets go of every finger")
	tc.queue_free()
	(parts[1] as Node).queue_free()
	await get_tree().process_frame


## Heavy reads "Blast" while a press would fire a ki blast (out of close
## range, with the ki to pay), and "Heavy" up close or short of ki; the
## label follows the same rule the fighter acts on (a real press blasts).
func _test_blast_label() -> void:
	var cfg := MatchConfig.from_defaults()
	cfg.round_time_seconds = 0
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	d.setup(cfg)
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	var parts := _overlay()
	var tc: TouchControls = parts[0]
	tc.director = d
	await get_tree().process_frame
	var me := d.fighters[0]
	var t := me.tuning
	var place := func(dist: float, ki: float) -> void:
		for i in 2:
			var pos := Vector3(0, 0, dist * 0.5 if i == 0 else -dist * 0.5)
			d.fighters[i].reset_for_round(Transform3D(Basis.looking_at(-pos.normalized()), pos))
		me.ki = ki
		tc._read_state()
	var heavy := tc.control("HEAVY")
	place.call(t.close_combat_range * 3.0, t.ki_blast_cost)
	check(me.target != null and tc.label_of(heavy) == Tuning.touch.heavy_blast_label,
			"Heavy reads Blast out of close range with the ki for a blast")
	place.call(t.close_combat_range * 0.5, me.ki_max())
	check(tc.label_of(heavy) == "Heavy", "...Heavy up close, whatever the ki")
	place.call(t.close_combat_range * 3.0, t.ki_blast_cost * 0.5)
	check(tc.label_of(heavy) == "Heavy", "...and Heavy without the ki to pay")
	# The rule is the fighter's own: a Heavy pressed while it reads Blast
	# spends the blast's ki on one.
	place.call(t.close_combat_range * 3.0, t.ki_blast_cost)
	var fired := [false]
	me.event.connect(func(kind: StringName, _data: Dictionary) -> void:
		fired[0] = fired[0] or kind == &"ki_blast")
	for i in 2:
		var src := ScriptedInput.new()
		src.start_tick = d.tick + 1
		d.sources[i] = src
	(d.sources[0] as ScriptedInput).press(0, InputFrame.Btn.HEAVY)
	for k in BLAST_WAIT_TICKS:
		d.step()
	check(fired[0], "...and a Heavy pressed then fires a ki blast")
	tc.queue_free()
	(parts[1] as Node).queue_free()
	d.queue_free()
	await get_tree().process_frame
