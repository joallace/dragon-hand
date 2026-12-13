class_name PadCalibration
extends RefCounted
## "Press each control" capture of a gamepad's layout (PadSetupScreen), from
## the browser's raw snapshots (WebGamepads.raw: {"buttons": [values],
## "axes": [values]}), one per frame through feed(). layout() is a WebPadsJs
## layout ("a:b0,...,dpup:h9.1,...,lefty:a1"). Input mapping only: the sim
## never sees it.
##
## A control is still when it spread no more than STILL_DELTA over the last
## QUIET_FRAMES frames (a slow push isn't). A step takes its rest once the
## whole pad is still (or after QUIET_LIMIT frames: a jittery control holds
## nothing up): a held or stuck button is no press, and whatever an axis sits
## at (an inverted trigger's +1, a worn stick's drift) is its rest. While it
## listens, an axis still near a rest (centred, an end, a hat's null state)
## rests there, and a button's rest only ever drops (let go of).
## The first button that rises or axis that moves PRESS_DELTA from rest
## starts a press; COLLECT_FRAMES more frames catch the rest of it, then the
## step's kind picks the source: BUTTON the first button to rise, TRIGGER and
## DPAD a button over an axis, STICK an axis (never a hat; for STICK and DPAD
## never one that ended up centred: a stick let go of, not pushed). While an
## axis picked is held, other controls still join: on a trigger step a
## digital click after its analog axis is taken instead, and if the axis
## stays moved while another that fits came back, that one was the press (a
## trigger's first report alongside it). The press ends once the control
## picked is back (a button near rest; an axis at least half way back from
## its peak, on a trigger step at a rest) and its
## controls are still (one back may settle within SETTLE_DELTA: a noisy
## stick), or at once if the next control is already pressed (not on a
## trigger step: its axis must settle first). A press nothing fits ends with
## everything back (ignored), or held still LET_GO_FRAMES at a new rest (a let
## go: silent). An axis' peak is the farthest it went from rest; the other way
## only past a side it never held still (a trigger reading 0 until first
## moved reports its real rest on the way), so a let go is never the peak.
## After a press the rest is where the pad is, except a control pressed less
## than LET_GO_FRAMES: that one is the next step's press.
## The axis' rest says how it reads: a hat switch rests past 1 (Chrome and
## Firefox on Windows/macOS), a whole trigger axis at -1, a half axis at 0. A
## hat's four directions become h<axis>.<bit> (diagonals included) when they
## sit on the 8-position grid the usual way round, else exact values (a
## 4-position hat).
## Pressing the right face button's control again skips a step (after that
## step itself), stick steps included; any other control already captured
## is refused.

enum Kind { BUTTON, TRIGGER, DPAD, STICK }
enum Event { NONE, CAPTURED, SKIPPED, DUPLICATE, IGNORED, DONE }
enum _Phase { QUIET, LISTEN, PRESS, RELEASE }

## [target (WebPadsJs name), kind, direction]: a D-pad step's hat bit (1 up,
## 2 right, 4 down, 8 left); a stick step's sign in the standard layout for
## the push asked for (+1 right, -1 up).
const STEPS := [
	["a", Kind.BUTTON, 0], ["b", Kind.BUTTON, 0], ["x", Kind.BUTTON, 0], ["y", Kind.BUTTON, 0],
	["dpup", Kind.DPAD, 1], ["dpdown", Kind.DPAD, 4], ["dpleft", Kind.DPAD, 8], ["dpright", Kind.DPAD, 2],
	["leftshoulder", Kind.BUTTON, 0], ["rightshoulder", Kind.BUTTON, 0],
	["lefttrigger", Kind.TRIGGER, 0], ["righttrigger", Kind.TRIGGER, 0],
	["start", Kind.BUTTON, 0], ["back", Kind.BUTTON, 0],
	["leftx", Kind.STICK, 1], ["lefty", Kind.STICK, -1], ["rightx", Kind.STICK, 1], ["righty", Kind.STICK, -1],
	["leftstick", Kind.BUTTON, 0], ["rightstick", Kind.BUTTON, 0],
]
## Its control, pressed again on a later step, skips that step.
const SKIP_TARGET := "b"
## A button counts as pressed this far above its rest value.
const PRESS_DELTA := 0.5
## A pressed button is let go once back within this of its rest value; an
## axis once back this share of its way from the peak.
const RELEASE_DELTA := 0.25
const RELEASE_SHARE := 0.5
## Still: spread no more than this...
const STILL_DELTA := 0.05
## ...over this many frames.
const QUIET_FRAMES := 6
## An axis back from a press has settled within this spread (a noisy stick).
const SETTLE_DELTA := 0.125
## A step waits this many frames at most for the whole pad to be still.
const QUIET_LIMIT := 60
## Frames a press keeps collecting after its first control moved.
const COLLECT_FRAMES := 6
## A control still this many frames is where it rests: a press nothing fits
## held there ends silently (a let go), and one still pressed when a press
## ends is no new press.
const LET_GO_FRAMES := 30
## An axis resting past this is a hat switch in its null state.
const HAT_LIMIT := 1.05
## A value this close to -1, 0 or 1 is that rest.
const REST_NEAR := 0.25
## A value this close to a step of the 8-position hat grid is on it.
const HAT_GRID := 0.05
## Two exact-value sources this close are the same control.
const VALUE_MATCH := 0.1
## The 8-position hat grid from -1 (up) clockwise: the direction bits.
const HAT_MASKS := [1, 3, 2, 6, 4, 12, 8, 9]
## The grid step of each D-pad direction bit.
const HAT_STEP_OF := {1: 0, 2: 2, 4: 4, 8: 6}

var step := 0
## target -> source text, as captured (D-pad hats as exact values until
## layout()).
var captured: Dictionary = {}
## After a DUPLICATE: the target already using that control.
var duplicate_of := ""

var _phase := _Phase.QUIET
## Frames this step has waited for the pad to be still.
var _waited := 0
## The last QUIET_FRAMES + 1 snapshots, buttons then axes.
var _window: Array = []
## Per control, buttons then axes: frames in a row it was still.
var _still_for := PackedInt32Array()
var _rest_buttons: Array = []
var _rest_axes: Array = []
## The press: button -> peak value, its buttons in the order they rose, axis
## -> value farthest from rest, axis -> {value in hundredths -> frames}.
var _press_buttons: Dictionary = {}
var _press_order: Array = []
var _press_axes: Dictionary = {}
var _press_hist: Dictionary = {}
## Axes held still on their peak's side (axis -> true).
var _peak_held: Dictionary = {}
var _press_frames := 0
## Frames in a row the press' controls were still.
var _held := 0
var _choice: Dictionary = {}


func done() -> bool:
	return step >= STEPS.size()


## The target being asked for ("" when done).
func target() -> String:
	return "" if done() else String(STEPS[step][0])


func kind() -> Kind:
	return Kind.BUTTON if done() else STEPS[step][1]


## A press is under way (the screen can show it was seen).
func pressing() -> bool:
	return _phase == _Phase.PRESS or _phase == _Phase.RELEASE


## Feed the next frame's snapshot.
func feed(snap: Dictionary) -> Event:
	if done():
		return Event.DONE
	var buttons := _floats(snap.get("buttons", []))
	var axes := _floats(snap.get("axes", []))
	var spread := _spread(buttons + axes)
	var nb := buttons.size()
	match _phase:
		_Phase.QUIET:
			_waited += 1
			if spread.all(func(s: float) -> bool: return s <= STILL_DELTA) or _waited >= QUIET_LIMIT:
				_take_rest(buttons, axes)
				_phase = _Phase.LISTEN
		_Phase.LISTEN:
			for i in mini(nb, _rest_buttons.size()):
				_rest_buttons[i] = minf(_rest_buttons[i], buttons[i])
			if _gather(buttons, axes, true):
				_phase = _Phase.PRESS
				_press_frames = 1
			else:
				for i in mini(axes.size(), _rest_axes.size()):
					if spread[nb + i] <= STILL_DELTA and _rest_like(axes[i]):
						_rest_axes[i] = axes[i]
		_Phase.PRESS:
			_gather(buttons, axes, true)
			_press_frames += 1
			if _press_frames >= COLLECT_FRAMES:
				_choice = _choose(_press_axes.keys())
				_phase = _Phase.RELEASE
		_Phase.RELEASE:
			var open := _choice.is_empty() or _choice.has("a") and not _choice_back(buttons, axes)
			_gather(buttons, axes, open)
			_held = _held + 1 if _settled(spread, nb, axes) else 0
			var next := kind() != Kind.TRIGGER and not _choice.is_empty() \
				and _choice_back(buttons, axes) and _next_pressed(buttons, axes)
			if next or _held > 0 and _released(buttons, axes):
				var ev := _finish(axes)
				_rest_after(buttons, axes)
				_clear_press()
				_phase = _Phase.LISTEN
				if _gather(buttons, axes, true):
					_phase = _Phase.PRESS
					_press_frames = 1
				return ev
	return Event.NONE


## Leave the current step out (the pad has no such control).
func skip() -> void:
	if not done():
		step += 1
	_restart_step()


## Back to the previous step, forgetting what it captured.
func back() -> void:
	if step > 0:
		step -= 1
		captured.erase(target())
	_restart_step()


## The WebPadsJs layout of everything captured, in step order.
func layout() -> String:
	var hats := _hat_axes()
	var parts: PackedStringArray = []
	for s: Array in STEPS:
		var t: String = s[0]
		if not captured.has(t):
			continue
		var src: String = captured[t]
		var hv := _parse_value(src)
		if s[1] == Kind.DPAD and not hv.is_empty() and hats.has(hv["i"]):
			src = "h%d.%d" % [hv["i"], s[2]]
		parts.append("%s:%s" % [t, src])
	return ",".join(parts)


## The hat directions of a value on the 8-position grid (0 off the grid,
## centered, or 0 itself: no report yet).
static func hat_mask(v: float) -> int:
	if v == 0.0 or absf(v) > HAT_LIMIT:
		return 0
	return HAT_MASKS[roundi((v + 1.0) * 3.5) & 7]


static func _on_hat_grid(v: float) -> bool:
	var s := roundi((v + 1.0) * 3.5)
	return absf(v) <= HAT_LIMIT and absf(v - (-1.0 + s * 2.0 / 7.0)) <= HAT_GRID


## Centred, at an end, or a hat's null state.
static func _rest_like(v: float) -> bool:
	return absf(v) > HAT_LIMIT or absf(v) < REST_NEAR or absf(absf(v) - 1.0) < REST_NEAR


func _restart_step() -> void:
	_clear_press()
	_waited = 0
	_phase = _Phase.QUIET


func _clear_press() -> void:
	_press_buttons.clear()
	_press_order.clear()
	_press_axes.clear()
	_press_hist.clear()
	_peak_held.clear()
	_press_frames = 0
	_held = 0
	_choice = {}


func _take_rest(buttons: Array, axes: Array) -> void:
	_rest_buttons = buttons.duplicate()
	_rest_axes = axes.duplicate()


## The rest after a press: where the pad is, except a control pressed (not
## one the press let go of) for less than LET_GO_FRAMES: the next step sees
## that press.
func _rest_after(buttons: Array, axes: Array) -> void:
	var nb := buttons.size()
	var rb := buttons.duplicate()
	for i in rb.size():
		if buttons[i] - _rest_b(i) >= PRESS_DELTA and _still_for[i] < LET_GO_FRAMES:
			rb[i] = _rest_b(i)
	var ra := axes.duplicate()
	for i in ra.size():
		if _press_axes.has(i) and _back(i, axes):
			continue
		if _axis_pressed(i, axes[i]) and _still_for[nb + i] < LET_GO_FRAMES and i < _rest_axes.size():
			ra[i] = _rest_axes[i]
	_rest_buttons = rb
	_rest_axes = ra


## Note this frame's values; for each, its spread over the last
## QUIET_FRAMES frames (INF while the window fills, or after the pad's shape
## changed), counting the frames each has been still.
func _spread(values: Array) -> Array[float]:
	_window.append(values)
	if _window.size() > QUIET_FRAMES + 1:
		_window.pop_front()
	var full := _window.size() > QUIET_FRAMES
	for s: Array in _window:
		full = full and s.size() == values.size()
	if _still_for.size() != values.size():
		_still_for = PackedInt32Array()
		_still_for.resize(values.size())
	var out: Array[float] = []
	for i in values.size():
		var lo: float = values[i]
		var hi: float = values[i]
		if full:
			for s: Array in _window:
				lo = minf(lo, s[i])
				hi = maxf(hi, s[i])
		var sp := hi - lo if full else INF
		out.append(sp)
		_still_for[i] = _still_for[i] + 1 if sp <= STILL_DELTA else 0
	return out


## The press' controls are still (an axis back from it within SETTLE_DELTA).
func _settled(spread: Array[float], nb: int, axes: Array) -> bool:
	for i: int in _press_buttons:
		if i < nb and spread[i] > STILL_DELTA:
			return false
	for i: int in _press_axes:
		if nb + i < spread.size() and spread[nb + i] > (SETTLE_DELTA if _back(i, axes) else STILL_DELTA):
			return false
	return true


## Axis `i` at `v` is away from its rest by a press (a hat off its null state
## by any amount).
func _axis_pressed(i: int, v: float) -> bool:
	var rest := _rest_a(i)
	return absf(v) <= HAT_LIMIT and (absf(rest) > HAT_LIMIT or absf(v - rest) >= PRESS_DELTA)


## Note the controls away from rest (new ones only while `open`); true when
## the press has any.
func _gather(buttons: Array, axes: Array, open: bool) -> bool:
	for i in buttons.size():
		if buttons[i] - _rest_b(i) < PRESS_DELTA or not (open or _press_buttons.has(i)):
			continue
		if not _press_buttons.has(i):
			_press_order.append(i)
		_press_buttons[i] = maxf(buttons[i], _press_buttons.get(i, 0.0))
	for i in axes.size():
		if absf(axes[i]) > HAT_LIMIT and _phase == _Phase.LISTEN and i < _rest_axes.size():
			_rest_axes[i] = axes[i]  # a hat back in (or first reporting) its null state
		if not _axis_pressed(i, axes[i]) or not (open or _press_axes.has(i)):
			continue
		# The peak: farthest from rest; the other way only past a side never
		# held (a trigger's first report on its way), never a let go.
		var rest := _rest_a(i)
		var d: float = axes[i] - rest
		if not _press_axes.has(i):
			_press_axes[i] = axes[i]
		else:
			var p: float = _press_axes[i] - rest
			if absf(d) > absf(p) and (signf(d) == signf(p) or not _peak_held.has(i)):
				_press_axes[i] = axes[i]
		if _still_for[buttons.size() + i] > 0 and signf(d) == signf(_press_axes[i] - rest):
			_peak_held[i] = true
		var h: Dictionary = _press_hist.get_or_add(i, {})
		var k := roundi(axes[i] * 100.0)
		h[k] = h.get(k, 0) + 1
	return not _press_buttons.is_empty() or not _press_axes.is_empty()


## A control not in the press is pressed: the next step's press began.
func _next_pressed(buttons: Array, axes: Array) -> bool:
	for i in buttons.size():
		if not _press_buttons.has(i) and buttons[i] - _rest_b(i) >= PRESS_DELTA:
			return true
	for i in axes.size():
		if not _press_axes.has(i) and _axis_pressed(i, axes[i]):
			return true
	return false


## The control the step's kind takes from the press: of its buttons and
## `axes` (moved in it), {} when none fits.
func _choose(axes: Array) -> Dictionary:
	var k := kind()
	var b: int = _press_order[0] if not _press_order.is_empty() else -1
	var a := _best_axis(axes, k)
	if k == Kind.BUTTON:
		return {"b": b} if b >= 0 else {}
	if k == Kind.STICK:
		if a >= 0:
			return {"a": a}
		# No stick pushed: a button here only ever skips (the right face button's).
		return {"b": b} if b >= 0 and b == _skip_button() else {}
	if b >= 0:
		return {"b": b}
	return {"a": a} if a >= 0 else {}


## Of `axes`, the one that moved farthest from rest among those a step of
## kind `k` can take (-1 if none).
func _best_axis(axes: Array, k: Kind) -> int:
	var a := -1
	var best := 0.0
	for i: int in axes:
		if not _fits(i, k):
			continue
		var d := absf(_press_axes[i] - _rest_a(i))
		if a < 0 or d > best or (d == best and i < a):
			a = i
			best = d
	return a


## Axis `i`, as moved in this press, can be what a step of kind `k` asks for.
func _fits(i: int, k: Kind) -> bool:
	if k == Kind.BUTTON:
		return false
	if absf(_rest_a(i)) > HAT_LIMIT:
		return k == Kind.DPAD  # a hat in its null state: only ever a D-pad
	# Ended up centred: a stick let go of (held when its rest was taken), not pushed.
	return not ((k == Kind.STICK or k == Kind.DPAD) and absf(_press_axes[i]) < REST_NEAR)


## The press (its controls still) can end. See the class doc.
func _released(buttons: Array, axes: Array) -> bool:
	if _choice.is_empty():
		_choice = _choose(_press_axes.keys())  # the press that fits may have followed a let go
	elif _choice.has("a") and kind() == Kind.TRIGGER and not _press_order.is_empty():
		_choice = {"b": _press_order[0]}  # its digital click came after the analog axis moved
	if _choice.is_empty():
		for i: int in _press_buttons:
			if not _button_back(i, buttons):
				return false
		for i: int in _press_axes:
			if not _back(i, axes):
				return _held >= LET_GO_FRAMES and _let_go(axes)
		return true
	if _choice_back(buttons, axes):
		return true
	if not _choice.has("a"):
		return false
	# The axis picked stays moved: the press was what came back with it.
	var back := []
	for i: int in _press_axes:
		if i != _choice["a"] and _back(i, axes):
			back.append(i)
	var other := _choose(back)
	if other.is_empty() or other.has("b") and not _button_back(other["b"], buttons):
		return false
	_choice = other
	return true


## The control picked is let go.
func _choice_back(buttons: Array, axes: Array) -> bool:
	return _button_back(_choice["b"], buttons) if _choice.has("b") else _back(_choice["a"], axes)


func _button_back(i: int, buttons: Array) -> bool:
	return i >= buttons.size() or buttons[i] - _rest_b(i) <= RELEASE_DELTA


## Axis `i` is back at least half way from its peak (on a trigger step at a
## rest: a slow let go isn't over half way).
func _back(i: int, axes: Array) -> bool:
	if i >= axes.size():
		return true
	var peak: float = _press_axes[i]
	if absf(axes[i] - peak) < absf(peak - _rest_a(i)) * RELEASE_SHARE:
		return false
	return kind() != Kind.TRIGGER or _rest_like(axes[i]) or absf(axes[i] - _rest_a(i)) < REST_NEAR


## The press only let controls go to a new rest (held when their rest was
## taken): no buttons, and every axis it moved sits centred, at an end or in
## a hat's null state, away from where it started.
func _let_go(axes: Array) -> bool:
	if not _press_buttons.is_empty():
		return false
	for i: int in _press_axes:
		var v: float = axes[i] if i < axes.size() else _rest_a(i)
		if not _rest_like(v) or absf(v - _rest_a(i)) < PRESS_DELTA:
			return false
	return true


## The button captured for SKIP_TARGET (-1 if none).
func _skip_button() -> int:
	var p := _parse(str(captured.get(SKIP_TARGET, "")))
	return int(p["i"]) if p.get("t", "") == "b" else -1


func _finish(rest_after: Array) -> Event:
	var src := _source_text(rest_after)
	if src.is_empty():
		return Event.NONE if _let_go(rest_after) else Event.IGNORED
	var owner := _owner_of(src)
	if not owner.is_empty():
		if owner == SKIP_TARGET and target() != SKIP_TARGET:
			step += 1
			return Event.DONE if done() else Event.SKIPPED
		duplicate_of = owner
		return Event.DUPLICATE
	captured[target()] = src
	step += 1
	return Event.DONE if done() else Event.CAPTURED


func _source_text(rest_after: Array) -> String:
	if _choice.has("b"):
		return "b%d" % _choice["b"]
	if not _choice.has("a"):
		return ""
	var i: int = _choice["a"]
	var peak: float = _press_axes[i]
	var before := _rest_a(i)
	var after: float = rest_after[i] if i < rest_after.size() else before
	match kind():
		Kind.STICK:
			return "a%d" % i if signf(peak - before) == signf(STEPS[step][2]) else "a%d~" % i
		Kind.DPAD:
			if absf(after) > HAT_LIMIT or absf(before) > HAT_LIMIT:
				return "a%d=%s" % [i, _num(_held_value(i))]
			if absf(after) < REST_NEAR:
				return "+a%d" % i if peak > 0.0 else "-a%d" % i
			return "a%d=%s" % [i, _num(_held_value(i))]
		Kind.TRIGGER:
			if absf(after + 1.0) < REST_NEAR:
				return "a%d" % i
			if absf(after - 1.0) < REST_NEAR:
				return "a%d~" % i
			return "+a%d" % i if peak > after else "-a%d" % i
	return ""


## The value an axis held longest during the press (a hat slipping onto a
## diagonal for a frame doesn't count).
func _held_value(i: int) -> float:
	var h: Dictionary = _press_hist.get(i, {})
	var best := 0
	var best_frames := -1
	for k: int in h:
		if h[k] > best_frames:
			best = k
			best_frames = h[k]
	return best / 100.0


## Axes whose captured D-pad values all sit on the hat grid where the usual
## orientation puts them (up -1, then clockwise): read as hats.
func _hat_axes() -> Dictionary:
	var ok := {}
	for s: Array in STEPS:
		if s[1] != Kind.DPAD or not captured.has(s[0]):
			continue
		var hv := _parse_value(captured[s[0]])
		if hv.is_empty():
			continue
		var v: float = hv["v"]
		var fits: bool = _on_hat_grid(v) and roundi((v + 1.0) * 3.5) % 8 == HAT_STEP_OF[s[2]]
		ok[hv["i"]] = ok.get(hv["i"], true) and fits
	for i: int in ok.keys():
		if not ok[i]:
			ok.erase(i)
	return ok


## The target already reading the control `src` names ("" if none).
func _owner_of(src: String) -> String:
	for t: String in captured:
		if _conflict(src, captured[t]):
			return t
	return ""


## Two sources read the same control: the same button, or one axis read two
## ways that can't both hold (a whole axis with anything, the same half, two
## values within VALUE_MATCH, halves mixed with values).
static func _conflict(s1: String, s2: String) -> bool:
	if s1 == s2:
		return true
	var a := _parse(s1)
	var b := _parse(s2)
	if a.is_empty() or b.is_empty() or a["t"] != b["t"] and (a["t"] == "b" or b["t"] == "b"):
		return false
	if a["i"] != b["i"]:
		return false
	if a["t"] == "b":
		return true
	if a["k"] == "whole" or b["k"] == "whole" or a["k"] != b["k"]:
		return true
	if a["k"] == "half":
		return a["sign"] == b["sign"]
	return absf(a["v"] - b["v"]) < VALUE_MATCH


static func _parse(src: String) -> Dictionary:
	var m := RegEx.create_from_string("^b(\\d+)$").search(src)
	if m:
		return {"t": "b", "i": m.get_string(1).to_int()}
	m = RegEx.create_from_string("^([+-])a(\\d+)$").search(src)
	if m:
		return {"t": "a", "i": m.get_string(2).to_int(), "k": "half", "sign": m.get_string(1)}
	m = RegEx.create_from_string("^a(\\d+)~?$").search(src)
	if m:
		return {"t": "a", "i": m.get_string(1).to_int(), "k": "whole"}
	var hv := _parse_value(src)
	if not hv.is_empty():
		return {"t": "a", "i": hv["i"], "k": "value", "v": hv["v"]}
	return {}


static func _parse_value(src: String) -> Dictionary:
	var m := RegEx.create_from_string("^a(\\d+)=(-?\\d+(?:\\.\\d+)?)$").search(src)
	return {"i": m.get_string(1).to_int(), "v": m.get_string(2).to_float()} if m else {}


## Two decimals, always ("-1.00"): String.num's trimming differs by version.
static func _num(v: float) -> String:
	return "%.2f" % v


static func _floats(values: Variant) -> Array:
	var out := []
	if values is Array:
		for v: Variant in values:
			out.append(float(v) if (v is float or v is int) else 0.0)
	return out


func _rest_b(i: int) -> float:
	return _rest_buttons[i] if i < _rest_buttons.size() else 0.0


func _rest_a(i: int) -> float:
	return _rest_axes[i] if i < _rest_axes.size() else 0.0
