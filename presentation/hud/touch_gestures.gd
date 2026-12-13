class_name TouchGestures
extends RefCounted
## The touch rules of the "Arc" controls (docs/touch_controls.md), without
## drawing or engine events: fingers in (`down` / `drag` / `up`, by finger
## index, in the overlay's canvas units, with a time in seconds), player
## intent out, into a TouchPad. TouchControls feeds it the real touches and
## the screen geometry; tests feed it scripted ones.
##
##   Press on touch-down: a button acts the moment a finger lands on it and
##     stays held until it lifts.
##   Slide to chord: a finger sliding onto a neighbour presses it. Latch
##     buttons (Guard, Ki) stay held while the same finger slides on (Ki ->
##     Heavy is the special, Guard -> Light the counter stance); the others
##     let go when the finger leaves them.
##   Swipe to dodge: a finger that starts in open space (`swipe_zones`) and
##     travels `swipe_distance` within `swipe_window` fires the dodge as it
##     crosses, without waiting for the lift; it keeps swiping to chain more.
##     Up = forward (duck), down = back (backflip), left / right = sway, as
##     the right stick.
##   A stick that finds the thumb: a finger landing in `stick_zone` centres
##     the stick on itself; pushed past the rim toward the target it dashes
##     once (re-armed back inside the rim).
##   Point at things: a tap (little travel, no swipe) on an enemy (`foes`)
##     locks it through InputFrame.target_request.
## Hit areas are `hit_slop` bigger than drawn.

## What a finger is doing.
enum Kind { BUTTON, STICK, SWIPE, TAP }

## A button: {"id": String, "bit": int, "center": Vector2, "radius": float,
## "latch": bool}. Set by the layout (TouchControls._layout).
var buttons: Array[Dictionary] = []
## Where a finger grabs the stick, and the box its centre stays in.
var stick_zone := Rect2()
var stick_bounds := Rect2()
## The stick's home (drawn there idle) and radius.
var stick_home := Vector2.ZERO
var stick_radius := 1.0
## Open space: where a finger swipes to dodge (and taps an enemy).
var swipe_zones: Array[Rect2] = []
## Enemies on screen this frame: {"slot": int, "pos": Vector2, "radius": float}.
var foes: Array[Dictionary] = []
## Canvas units per u (TouchTuning lengths).
var unit := 1.0

var pad: TouchPad
var tuning: TouchTuning

## The stick as drawn: where it is centred now and the knob's offset.
var stick_center := Vector2.ZERO
var stick_knob := Vector2.ZERO
## Feedback for the overlay (flashes, haptics): Engine-free signals.
signal button_pressed(id: String)
signal dodged(dir: InputFrame.Dodge)
signal dashed
signal target_locked(slot: int)

## finger index -> Dictionary (its Kind in "k").
var _fingers := {}
var _stick_finger := -1
var _rim_armed := true


func _init(p_pad: TouchPad, p_tuning: TouchTuning) -> void:
	pad = p_pad
	tuning = p_tuning


## InputFrame.Btn bits the fingers hold now (the overlay lights them).
func held_mask() -> int:
	var mask := 0
	for f: Dictionary in _fingers.values():
		if f["k"] != Kind.BUTTON:
			continue
		var origin: Dictionary = f["origin"]
		if origin["latch"]:
			mask |= origin["bit"]
		var cur: Variant = f["cur"]
		if cur != null:
			mask |= (cur as Dictionary)["bit"]
	return mask


func stick_active() -> bool:
	return _stick_finger >= 0


func finger_count() -> int:
	return _fingers.size()


func down(index: int, pos: Vector2, t: float) -> void:
	if _fingers.has(index):
		up(index, pos, t, true)
	var b := button_at(pos)
	if not b.is_empty():
		_fingers[index] = {"k": Kind.BUTTON, "origin": b, "cur": b}
		_update_held()
		button_pressed.emit(b["id"])
		return
	var foe := foe_at(pos)
	if stick_zone.has_point(pos):
		if _stick_finger < 0:
			# Still a stick on an enemy (the left thumb lands where it
			# lands), but a quick tap that stays put also locks them.
			_fingers[index] = {"k": Kind.STICK, "start": pos, "t0": t, "foe": foe, "far": false}
			_start_stick(index, pos)
		elif foe >= 0:  # the stick is held: another finger on an enemy taps it
			_fingers[index] = {"k": Kind.TAP, "start": pos, "foe": foe}
		return
	for z in swipe_zones:
		if z.has_point(pos):
			_fingers[index] = {"k": Kind.SWIPE, "o": pos, "t0": t, "start": pos, "fired": false, "foe": foe}
			return
	if foe >= 0:
		_fingers[index] = {"k": Kind.TAP, "start": pos, "foe": foe}


func drag(index: int, pos: Vector2, t: float) -> void:
	if not _fingers.has(index):
		return
	var f: Dictionary = _fingers[index]
	match f["k"]:
		Kind.BUTTON:
			var b := button_at(pos)
			var cur: Variant = f["cur"]
			var new_cur: Variant = null if b.is_empty() else b
			if new_cur != cur:
				f["cur"] = new_cur
				_update_held()
				if new_cur != null:
					button_pressed.emit(b["id"])
		Kind.STICK:
			_update_stick(pos)
			if (pos - (f["start"] as Vector2)).length() >= tuning.tap_travel * unit:
				f["far"] = true
		Kind.SWIPE:
			var d: Vector2 = pos - f["o"]
			var dt: float = t - f["t0"]
			if d.length() >= tuning.swipe_distance * unit:
				if dt <= tuning.swipe_window:
					var dir := direction(d)
					pad.queue_dodge(dir)
					f["fired"] = true
					dodged.emit(dir)
				f["o"] = pos
				f["t0"] = t
			elif dt > tuning.swipe_window:
				# Too slow to be a flick: measure from here.
				f["o"] = pos
				f["t0"] = t


## `canceled`: the touch was taken away (the OS, a pause): no tap.
func up(index: int, pos: Vector2, t: float, canceled := false) -> void:
	if not _fingers.has(index):
		return
	var f: Dictionary = _fingers[index]
	_fingers.erase(index)
	match f["k"]:
		Kind.BUTTON:
			_update_held()
		Kind.STICK:
			_end_stick()
			var foe: int = f["foe"]
			if not canceled and foe >= 0 and not f["far"] \
					and (pos - (f["start"] as Vector2)).length() < tuning.tap_travel * unit \
					and t - float(f["t0"]) <= tuning.stick_tap_seconds:
				pad.request_target(foe)
				target_locked.emit(foe)
		Kind.SWIPE, Kind.TAP:
			var foe: int = f["foe"]
			if not canceled and not f.get("fired", false) and foe >= 0 \
					and (pos - (f["start"] as Vector2)).length() < tuning.tap_travel * unit:
				pad.request_target(foe)
				target_locked.emit(foe)


## Every finger lifted at once (pause, the overlay hidden): nothing held.
func release_all() -> void:
	_fingers.clear()
	if _stick_finger >= 0:
		_end_stick()
	pad.clear()


## The button whose (slop-widened) circle holds `pos`, nearest centre first
## ({} for none).
func button_at(pos: Vector2) -> Dictionary:
	var best := {}
	var best_d := INF
	for b in buttons:
		var r: float = b["radius"]
		var d := pos.distance_to(b["center"]) / maxf(r, 0.001)
		if d <= tuning.hit_slop and d < best_d:
			best = b
			best_d = d
	return best


## Slot of the enemy whose tap circle holds `pos` (-1: none).
func foe_at(pos: Vector2) -> int:
	var best := -1
	var best_d := INF
	for e in foes:
		var d := pos.distance_to(e["pos"])
		if d <= float(e["radius"]) and d < best_d:
			best = e["slot"]
			best_d = d
	return best


## A swipe's dodge (screen up = toward the target, like the stick).
static func direction(d: Vector2) -> InputFrame.Dodge:
	if absf(d.x) > absf(d.y):
		return InputFrame.Dodge.RIGHT if d.x > 0.0 else InputFrame.Dodge.LEFT
	return InputFrame.Dodge.FORWARD if d.y < 0.0 else InputFrame.Dodge.BACK


func _update_held() -> void:
	pad.set_held(held_mask())


func _start_stick(index: int, pos: Vector2) -> void:
	_stick_finger = index
	_rim_armed = true
	var lo := stick_bounds.position
	var hi := stick_bounds.end
	stick_center = Vector2(clampf(pos.x, lo.x, maxf(lo.x, hi.x)), clampf(pos.y, lo.y, maxf(lo.y, hi.y)))
	_update_stick(pos)


func _update_stick(pos: Vector2) -> void:
	var d := pos - stick_center
	var dist := d.length()
	var r := maxf(stick_radius, 0.001)
	stick_knob = d * minf(1.0, r / maxf(dist, 0.001))
	var v := Vector2(stick_knob.x, -stick_knob.y) / r
	var m := v.length()
	var dz := tuning.stick_deadzone
	pad.move = Vector2.ZERO if m < dz else v / m * minf((m - dz) / (1.0 - dz), 1.0)
	if _rim_armed and dist > tuning.rim_dash_reach * r and -d.y / dist > tuning.rim_dash_cone:
		_rim_armed = false
		pad.pulse(InputFrame.Btn.DASH)
		dashed.emit()
	elif dist < r:
		_rim_armed = true


func _end_stick() -> void:
	_stick_finger = -1
	stick_center = stick_home
	stick_knob = Vector2.ZERO
	pad.move = Vector2.ZERO
