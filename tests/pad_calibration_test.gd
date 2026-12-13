extends Node
## PadCalibration: "press each control" from raw browser snapshots, on
## simulated pads shaped like the ones browsers report (WebPadsJs doc):
## the 8BitDo Ultimate 2 as Chrome on Windows reads it (its setup must give
## the built-in layout, briskly and by a careful player), a Linux-style raw
## pad (half-axis hat, whole-axis triggers resting at -1 that read 0 until
## first moved), a combined trigger axis, an inverted stick, a 4-position
## hat; held and stuck buttons, skip (on stick steps too), duplicates, back,
## a press that fits no step, a D-pad slip; slow pushes and squeezes after a
## long idle, inverted triggers, a drifting stick, sticks and triggers held
## as the setup starts, a trigger's first report that never comes back,
## presses held 10 s, a jittery axis.
## Run as a scene:  godot --headless res://tests/pad_calibration_test.tscn

const HAT_CENTER := 1.2857
## Hat grid values (Chrome: -1 up, clockwise in steps of 2/7).
const HAT := {"up": -1.0, "upright": -0.7143, "right": -0.4286, "down": 0.1429, "downright": -0.1429, "left": 0.7143}
## The reported pad on Windows (15 HID buttons, axes by usage: sticks 0/1 and
## 2/5, analog triggers 3/4 resting at -1, hat on 9): its controls in step
## order, and the layout its setup must give.
const U2_AXES := [0.0, 0.0, 0.0, -1.0, -1.0, 0.0, 0.0, 0.0, 0.0, HAT_CENTER]
const U2_PRESSES := [
	{"b0": 1.0}, {"b1": 1.0}, {"b3": 1.0}, {"b4": 1.0},
	{"a9": -1.0}, {"a9": 0.1429}, {"a9": 0.7143}, {"a9": -0.4286},
	{"b6": 1.0}, {"b7": 1.0},
	{"a3": 1.0, "b8": 1.0}, {"a4": 1.0, "b9": 1.0},  # digital and analog together
	{"b11": 1.0}, {"b10": 1.0},
	{"a0": 1.0}, {"a1": -1.0}, {"a2": 1.0}, {"a5": -1.0},
	{"b13": 1.0}, {"b14": 1.0}]
const U2_LAYOUT := "a:b0,b:b1,x:b3,y:b4,dpup:h9.1,dpdown:h9.4,dpleft:h9.8,dpright:h9.2,leftshoulder:b6," \
	+ "rightshoulder:b7,lefttrigger:b8,righttrigger:b9,start:b11,back:b10,leftx:a0,lefty:a1,rightx:a2," \
	+ "righty:a5,leftstick:b13,rightstick:b14"

var _failures := 0


func _ready() -> void:
	_check_ultimate_2()
	_check_linux_raw()
	_check_odd_axes()
	_check_flow()
	_check_skip_sticks()
	_check_slow_moves()
	_check_held_at_start()
	_check_stuck_press()
	_check_jitter()
	_check_real_first_pull()
	_check_fast_hands()
	print("PAD CALIBRATION TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


## The reported pad on Windows (U2_*), pressed briskly, then by a careful
## player: reads each prompt 2.5 s, moves sticks and triggers over half a
## second (a digital trigger clicking on the way), holds a moment.
func _check_ultimate_2() -> void:
	var pad := _pad(15, U2_AXES)
	var cal := PadCalibration.new()
	var events := []
	for press: Dictionary in U2_PRESSES:
		events.append_array(_act(cal, pad, press))
	_check(cal.done() and events.count(PadCalibration.Event.CAPTURED) == 19 and events.back() == PadCalibration.Event.DONE,
			"8BitDo on Windows: 20 controls, one capture each (%s)" % str(events))
	_check(cal.layout() == U2_LAYOUT, "8BitDo on Windows: HID numbering, hat on axis 9, digital triggers preferred (%s)" % cal.layout())
	_check(_same_targets(cal.layout(), WebPadsJs.ULTIMATE_2_HID, ["guide"]),
			"the setup of the reported pad equals its built-in layout (Home aside)")
	pad = _pad(15, U2_AXES)
	cal = PadCalibration.new()
	events = []
	for press: Dictionary in U2_PRESSES:
		events.append_array(_careful(cal, pad, press))
	_check(cal.layout() == U2_LAYOUT and events.count(PadCalibration.Event.CAPTURED) == 19,
			"a careful player: the same layout (%s, %s)" % [cal.layout(), str(events)])


## Raw on Linux (an Xbox 360 pad through joydev): Start b7, hat as half
## axes 6/7, whole-axis triggers 2/5 that read 0 until first moved.
func _check_linux_raw() -> void:
	var pad := _pad(11, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	var cal := PadCalibration.new()
	for press: Dictionary in [{"b0": 1.0}, {"b1": 1.0}, {"b2": 1.0}, {"b3": 1.0},
			{"a7": -1.0}, {"a7": 1.0}, {"a6": -1.0}, {"a6": 1.0}, {"b4": 1.0}, {"b5": 1.0}]:
		_act(cal, pad, press)
	_check(cal.target() == "lefttrigger", "half-axis D-pad captured, at the triggers")
	_act(cal, pad, {"a2": 1.0}, {"a2": -1.0})  # first pull: from 0, rests at -1 after
	_act(cal, pad, {"a5": 1.0}, {"a5": -1.0})
	_check(cal.layout().ends_with("dpup:-a7,dpdown:+a7,dpleft:-a6,dpright:+a6,leftshoulder:b4,rightshoulder:b5,lefttrigger:a2,righttrigger:a5"),
			"half-axis hat; triggers read whole, resting at -1 (%s)" % cal.layout())
	_act(cal, pad, {"b7": 1.0})
	_act(cal, pad, {"b6": 1.0})
	_act(cal, pad, {"a0": -1.0})  # pushed the wrong way round: left
	_act(cal, pad, {"a1": 1.0})   # an inverted Y: up reads +1
	_check(cal.layout().contains("start:b7,back:b6,leftx:a0~,lefty:a1~"), "a stick read the other way round is inverted (%s)" % cal.layout())


func _check_odd_axes() -> void:
	# Combined triggers on one axis (Xbox through DirectInput): LT +, RT -.
	var pad := _pad(10, [0.0, 0.0, 0.0])
	var cal := _at(PadCalibration.new(), "lefttrigger", pad)
	_act(cal, pad, {"a2": 1.0})
	_act(cal, pad, {"a2": -1.0})
	_check(cal.captured.get("lefttrigger") == "+a2" and cal.captured.get("righttrigger") == "-a2",
			"combined trigger axis: one half each (%s)" % str(cal.captured))
	# A 4-position hat (logical 0..3, null 4: -1, -1/3, 1/3, 1, centered
	# 5/3): exact values, not the 8-way grid.
	pad = _pad(10, [0.0, 0.0, 5.0 / 3.0])
	cal = _at(PadCalibration.new(), "dpup", pad)
	for v: float in [-1.0, 1.0 / 3.0, 1.0, -1.0 / 3.0]:
		_act(cal, pad, {"a2": v})
	var lay := cal.layout()
	_check(lay.contains("dpup:a2=-1") and lay.contains("dpdown:a2=0.33") and lay.contains("dpleft:a2=1")
			and lay.contains("dpright:a2=-0.33") and not lay.contains("h2."), "4-position hat: exact values (%s)" % lay)
	# A hat at rest past 1 is never a stick or a trigger.
	pad = _pad(10, [0.0, 0.0, 0.0, 0.0, HAT_CENTER])
	cal = _at(PadCalibration.new(), "leftx", pad)
	_act(cal, pad, {"a4": HAT["right"], "a0": 1.0})
	_check(cal.captured.get("leftx") == "a0", "a stick step ignores a hat moving along (%s)" % str(cal.captured))


func _check_flow() -> void:
	var pad := _pad(16, [0.0, 0.0, 0.0, 0.0])
	var cal := PadCalibration.new()
	# A stuck button (always 1) neither blocks the quiet nor gets captured.
	pad["buttons"][15] = 1.0
	# The press that opened the setup is still held: no capture until it's let go and pressed again.
	pad["buttons"][5] = 1.0
	var ev := _feed_n(cal, pad, 12)
	pad["buttons"][5] = 0.0
	ev.append_array(_feed_n(cal, pad, 12))
	_check(ev.is_empty() and cal.target() == "a", "a button held from before the step isn't a press")
	_act(cal, pad, {"b5": 1.0})
	_check(cal.captured.get("a") == "b5", "with a stuck button, the next press is captured (%s)" % str(cal.captured))
	_act(cal, pad, {"b1": 1.0})
	# Duplicate: the bottom face button's control again on the left face step.
	ev = _act(cal, pad, {"b5": 1.0})
	_check(ev == [PadCalibration.Event.DUPLICATE] and cal.duplicate_of == "a" and cal.target() == "x",
			"a control already used is refused, the step stays (%s)" % str(ev))
	_act(cal, pad, {"b2": 1.0})
	# Skip: the right face button's control on any later step.
	ev = _act(cal, pad, {"b1": 1.0})
	_check(ev == [PadCalibration.Event.SKIPPED] and cal.target() == "dpup" and not cal.captured.has("y"),
			"the right face button again skips (%s)" % str(ev))
	# A press no control of the step fits (a stick on a button step): ignored.
	cal.back()
	_check(cal.target() == "y" and not cal.captured.has("y"), "back: the previous step again")
	ev = _act(cal, pad, {"a0": 1.0})
	_check(ev == [PadCalibration.Event.IGNORED] and cal.target() == "y", "an axis on a button step: ignored (%s)" % str(ev))
	_act(cal, pad, {"b3": 1.0})
	# D-pad on a hat: a one-frame slip onto a diagonal still records the cardinal.
	var hat_pad := _pad(16, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, HAT_CENTER])
	var h := _at(PadCalibration.new(), "dpup", hat_pad)
	_feed_n(h, hat_pad, 8)
	hat_pad["axes"][9] = HAT["upright"]
	_feed_n(h, hat_pad, 1)
	hat_pad["axes"][9] = HAT["up"]
	_feed_n(h, hat_pad, 10)
	hat_pad["axes"][9] = HAT_CENTER
	_feed_n(h, hat_pad, 10)
	_check(h.captured.get("dpup") == "a9=-1.00" and h.layout() == "a:b0,b:b1,x:b2,y:b3,dpup:h9.1",
			"D-pad slip: the direction held longest (%s / %s)" % [str(h.captured.get("dpup")), h.layout()])
	_check(PadCalibration.hat_mask(HAT["downright"]) == 6 and PadCalibration.hat_mask(1.0) == 9
			and PadCalibration.hat_mask(0.0) == 0 and PadCalibration.hat_mask(HAT_CENTER) == 0, "hat grid bits")
	# skip() from the screen (no such control), and the end.
	var s := _at(PadCalibration.new(), "leftstick", pad)
	s.skip()
	s.skip()
	_check(s.done() and s.target() == "" and s.feed({"buttons": [], "axes": []}) == PadCalibration.Event.DONE
			and not s.layout().contains("leftstick"), "skipped to the end: done, nothing for the skipped")


## A pad with no sticks (arcade or SNES style): the right face button skips
## the stick steps too, from the pad alone; any other button there is no stick.
func _check_skip_sticks() -> void:
	var pad := _pad(12, [0.0, 0.0])
	var cal := _at(PadCalibration.new(), "leftx", pad)
	var ev := _act(cal, pad, {"b11": 1.0})
	_check(ev == [PadCalibration.Event.IGNORED] and cal.target() == "leftx", "a button on a stick step: ignored (%s)" % str(ev))
	ev = []
	for i in 4:
		ev.append_array(_act(cal, pad, {"b1": 1.0}))
	_check(ev == [PadCalibration.Event.SKIPPED, PadCalibration.Event.SKIPPED, PadCalibration.Event.SKIPPED, PadCalibration.Event.SKIPPED]
			and cal.target() == "leftstick" and ["leftx", "lefty", "rightx", "righty"].all(func(t: String) -> bool: return not cal.captured.has(t)),
			"the right face button skips each stick step (%s, %s)" % [str(ev), cal.layout()])


## Careful presses, slower a frame than the pad counts as still: still
## presses, read the right way round.
func _check_slow_moves() -> void:
	var pad := _pad(12, [0.0, 0.0, 0.0, 0.0])
	var cal := _at(PadCalibration.new(), "leftx", pad)
	var ev := _slow(cal, pad, "a0", 1.0, 30)
	ev.append_array(_slow(cal, pad, "a1", -1.0, 40))
	_check(ev == [PadCalibration.Event.CAPTURED, PadCalibration.Event.CAPTURED] and cal.captured.get("leftx") == "a0"
			and cal.captured.get("lefty") == "a1", "slow stick pushes (%s, %s)" % [str(ev), str(cal.captured)])
	# Combined triggers on one axis resting at 0: one half each.
	pad = _pad(10, [0.0, 0.0, 0.0])
	cal = _at(PadCalibration.new(), "lefttrigger", pad)
	_slow(cal, pad, "a2", 1.0, 30)
	_slow(cal, pad, "a2", -1.0, 30)
	_check(cal.captured.get("lefttrigger") == "+a2" and cal.captured.get("righttrigger") == "-a2",
			"slow squeezes, combined trigger axis (%s)" % str(cal.captured))
	# Whole-axis triggers resting at -1, one and two seconds to full, after
	# reading the prompt a while.
	pad = _pad(10, [0.0, 0.0, -1.0, -1.0])
	cal = _at(PadCalibration.new(), "lefttrigger", pad)
	_slow(cal, pad, "a2", 1.0, 60, {"idle": 200})
	_slow(cal, pad, "a3", 1.0, 120, {"idle": 200})
	_check(cal.captured.get("lefttrigger") == "a2" and cal.captured.get("righttrigger") == "a3",
			"slow squeezes, whole-axis triggers (%s)" % str(cal.captured))
	# A whole trigger that reads 0 until first moved (raw on Linux), pulled
	# slowly the first time, let go to its real rest.
	pad = _pad(11, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	cal = _at(PadCalibration.new(), "lefttrigger", pad)
	ev = _slow(cal, pad, "a2", 1.0, 30, {"hold": 15, "after": -1.0})
	_check(ev == [PadCalibration.Event.CAPTURED] and cal.captured.get("lefttrigger") == "a2",
			"slow first pull of a trigger reading 0 until moved (%s, %s)" % [str(ev), str(cal.captured)])
	# An analog button (a standard pad's trigger), however slow.
	pad = _pad(10, [0.0, 0.0])
	cal = _at(PadCalibration.new(), "lefttrigger", pad)
	_slow(cal, pad, "b6", 1.0, 30)
	_slow(cal, pad, "b7", 1.0, 300)
	_check(cal.captured.get("lefttrigger") == "b6" and cal.captured.get("righttrigger") == "b7",
			"slow squeezes, analog buttons (%s)" % str(cal.captured))
	# Odd rests that are the axis' own: inverted triggers (reading 0 until
	# first moved, or +1 from the start) and a worn stick off centre.
	pad = _pad(11, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	cal = _at(PadCalibration.new(), "lefttrigger", pad)
	_act(cal, pad, {"a2": -1.0}, {"a2": 1.0})
	_act(cal, pad, {"a5": -1.0}, {"a5": 1.0})
	_act(cal, pad, {"b6": 1.0})
	_check(cal.captured.get("lefttrigger") == "a2~" and cal.captured.get("righttrigger") == "a5~"
			and cal.captured.get("start") == "b6", "inverted triggers reading 0 until moved (%s)" % str(cal.captured))
	pad = _pad(11, [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0])
	cal = _at(PadCalibration.new(), "lefttrigger", pad)
	_act(cal, pad, {"a2": -1.0})
	_act(cal, pad, {"a5": -1.0})
	_act(cal, pad, {"b6": 1.0})
	_check(cal.captured.get("lefttrigger") == "a2~" and cal.captured.get("righttrigger") == "a5~"
			and cal.captured.get("start") == "b6", "inverted triggers resting at +1 (%s)" % str(cal.captured))
	pad = _pad(12, [0.0, 0.3, 0.0, 0.0])
	cal = _at(PadCalibration.new(), "leftx", pad)
	_act(cal, pad, {"a0": 1.0})
	_slow(cal, pad, "a1", -1.0, 1, {"hold": 30})
	_act(cal, pad, {"a2": 1.0})
	_check(cal.captured.get("leftx") == "a0" and cal.captured.get("lefty") == "a1" and cal.captured.get("rightx") == "a2",
			"a worn stick resting at 0.3 (%s)" % str(cal.captured))


## A control held when the setup starts takes no rest from it: let go, it's
## no press, and the first step still captures its button.
func _check_held_at_start() -> void:
	for held: Array in [["a0", 0.6], ["a0", -1.0], ["a1", 1.0], ["a1", -0.8]]:
		var pad := _pad(12, [0.0, 0.0, -1.0])
		var k: String = held[0]
		_put(pad, k, held[1])
		var cal := PadCalibration.new()
		var ev := _feed_n(cal, pad, 12)
		_put(pad, k, 0.0)
		ev.append_array(_feed_n(cal, pad, 12))
		ev.append_array(_act(cal, pad, {"b0": 1.0}))
		_check(not ev.is_empty() and ev.back() == PadCalibration.Event.CAPTURED and cal.captured.get("a") == "b0"
				and ev.count(PadCalibration.Event.CAPTURED) == 1,
				"stick %s held at %s as the setup starts, then let go (%s)" % [k, held[1], str(ev)])
	# The trigger that opened the setup (whole axis and its button) still in.
	var pad := _pad(12, [0.0, 0.0, 1.0])
	pad["buttons"][9] = 1.0
	var cal := PadCalibration.new()
	var ev := _feed_n(cal, pad, 12)
	pad["axes"][2] = -1.0
	pad["buttons"][9] = 0.0
	ev.append_array(_feed_n(cal, pad, 12))
	ev.append_array(_act(cal, pad, {"b0": 1.0}))
	_check(ev == [PadCalibration.Event.CAPTURED] and cal.captured.get("a") == "b0", "trigger held in as the setup starts (%s)" % str(ev))
	_at(cal, "lefttrigger", pad)
	_act(cal, pad, {"a2": 1.0})
	_check(cal.captured.get("lefttrigger") == "a2", "...and later read whole, from its real rest (%s)" % str(cal.captured))
	# Held all the way up through the first steps (its rest taken at -1, as
	# a trigger's), let go on a stick step: not a push; the push after is.
	pad = _pad(12, [0.0, -1.0])
	cal = _at(PadCalibration.new(), "leftx", pad)
	pad["axes"][1] = 0.0
	ev = _feed_n(cal, pad, 20)
	ev.append_array(_act(cal, pad, {"a0": 1.0}))
	_check(ev.back() == PadCalibration.Event.CAPTURED and ev.count(PadCalibration.Event.CAPTURED) == 1
			and cal.captured.get("leftx") == "a0", "a held stick let go on a stick step (%s, %s)" % [str(ev), str(cal.captured)])


## A control that never comes back (a trigger's first report: 0 until first
## moved, then -1): alongside a D-pad press on axes, the D-pad that came back
## is the press; alone, it waits for the press that comes back (the trigger
## pull, or the skip on a stick step). A press held a long while still
## counts once let go.
func _check_stuck_press() -> void:
	var pad := _pad(11, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	var cal := _at(PadCalibration.new(), "dpup", pad)
	var ev := _act(cal, pad, {"a2": -1.0, "a7": -1.0}, {"a2": -1.0})
	_check(ev == [PadCalibration.Event.CAPTURED] and cal.captured.get("dpup") == "-a7",
			"a trigger's first report with a D-pad press: the D-pad is taken (%s, %s)" % [str(ev), str(cal.captured)])
	pad = _pad(11, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	cal = _at(PadCalibration.new(), "lefttrigger", pad)
	ev = _act(cal, pad, {"a5": -1.0}, {"a5": -1.0})
	ev.append_array(_feed_n(cal, pad, 600))
	ev.append_array(_act(cal, pad, {"a2": 1.0}, {"a2": -1.0}))
	_check(ev == [PadCalibration.Event.CAPTURED] and cal.captured.get("lefttrigger") == "a2",
			"a lone first report on a trigger step: the next pull is taken (%s, %s)" % [str(ev), str(cal.captured)])
	ev = _act(cal, pad, {"a5": 1.0}, {"a5": -1.0})
	_check(ev == [PadCalibration.Event.CAPTURED] and cal.captured.get("righttrigger") == "a5",
			"...and that trigger, pulled next, reads whole from its real rest (%s, %s)" % [str(ev), str(cal.captured)])
	pad = _pad(11, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	cal = _at(PadCalibration.new(), "leftx", pad)
	ev = _act(cal, pad, {"a5": -1.0}, {"a5": -1.0})
	ev.append_array(_act(cal, pad, {"b1": 1.0}))
	_check(ev == [PadCalibration.Event.SKIPPED] and cal.target() == "lefty" and not cal.captured.has("leftx"),
			"a lone first report on a stick step: the skip still skips (%s, %s)" % [str(ev), str(cal.captured)])
	pad = _pad(12, [0.0, 0.0])
	cal = _at(PadCalibration.new(), "leftx", pad)
	ev = _feed_n(cal, pad, 8)
	pad["axes"][0] = 1.0
	ev.append_array(_feed_n(cal, pad, 600))
	var waiting := cal.pressing()
	pad["axes"][0] = 0.0
	ev.append_array(_feed_n(cal, pad, 10))
	_check(waiting and ev == [PadCalibration.Event.CAPTURED] and cal.captured.get("leftx") == "a0",
			"a push held 10 s waits for its let go, then counts (%s)" % str(ev))


## A control that never keeps still (a jittery axis, a motion sensor) holds
## nothing up: the steps listen and the presses around it end.
func _check_jitter() -> void:
	var pad := _pad(12, [0.0, 0.0, 0.0, 0.0])
	var cal := PadCalibration.new()
	var ev := []
	var f := 0
	for part: Array in [[70, {}], [10, {"b0": 1.0}], [12, {}], [10, {"b1": 1.0}], [12, {}]]:
		for k: String in ["b0", "b1"]:
			_put(pad, k, part[1].get(k, 0.0))
		for i: int in part[0]:
			pad["axes"][3] = 0.04 if f % 2 == 0 else -0.04
			f += 1
			ev.append_array(_feed_n(cal, pad, 1))
	_check(ev == [PadCalibration.Event.CAPTURED, PadCalibration.Event.CAPTURED] and cal.captured.get("a") == "b0"
			and cal.captured.get("b") == "b1", "a jittery axis: buttons still captured (%s, %s)" % [str(ev), str(cal.captured)])
	# The stick pushed is the noisy one: its press still ends once it's back.
	pad = _pad(12, [0.0, 0.0])
	cal = _at(PadCalibration.new(), "leftx", pad)
	ev = []
	for part: Array in [[70, 0.0], [12, 1.0], [40, 0.0]]:
		for i: int in part[0]:
			pad["axes"][0] = part[1] + (0.05 if f % 2 == 0 else -0.05)
			f += 1
			ev.append_array(_feed_n(cal, pad, 1))
	_check(ev == [PadCalibration.Event.CAPTURED] and cal.captured.get("leftx") == "a0",
			"a noisy stick pushed and let go (%s, %s)" % [str(ev), str(cal.captured)])


## A trigger that reads 0 until first moved, first reported somewhere along
## its real travel (from -1, or from +1 for an inverted one) as it's pulled
## over 2 to 10 frames: read whole, from its real rest.
func _check_real_first_pull() -> void:
	var bad := []
	for frames: int in [2, 3, 5, 10]:
		for phase: float in [0.1, 0.5, 0.9]:
			for inverted: bool in [false, true]:
				var pad := _pad(11, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
				var cal := _at(PadCalibration.new(), "lefttrigger", pad)
				var from := 1.0 if inverted else -1.0
				var ev := _feed_n(cal, pad, 8)
				var j := 0
				while true:
					var t := minf((j + phase) / frames, 1.0)
					pad["axes"][2] = lerpf(from, -from, t)
					ev.append_array(_feed_n(cal, pad, 1))
					j += 1
					if t >= 1.0:
						break
				ev.append_array(_feed_n(cal, pad, 15))
				pad["axes"][2] = from
				ev.append_array(_feed_n(cal, pad, 12))
				var want := "a2~" if inverted else "a2"
				if ev != [PadCalibration.Event.CAPTURED] or cal.captured.get("lefttrigger") != want:
					bad.append("%d/%.1f%s: %s %s" % [frames, phase, "~" if inverted else "", str(ev), cal.captured.get("lefttrigger")])
	_check(bad.is_empty(), "first pull reported along the real travel: whole, the right way round (%s)" % str(bad))


## Fast hands: the next control pressed before the step's press has ended is
## the next step's press, never this one's.
func _check_fast_hands() -> void:
	var CAP := PadCalibration.Event.CAPTURED
	# Start, then Back three frames after Start's let go (HID numbering: 11, 10).
	var pad := _pad(15, [0.0, 0.0])
	var cal := _at(PadCalibration.new(), "start", pad)
	var ev := _seq(cal, pad, [[8, {}], [6, {"b11": 1.0}], [3, {"b11": 0.0}], [8, {"b10": 1.0}], [12, {"b10": 0.0}]])
	_check(ev == [CAP, CAP] and cal.captured.get("start") == "b11" and cal.captured.get("back") == "b10",
			"Back pressed just after Start's let go (%s, %s)" % [str(ev), str(cal.captured)])
	# ...and pressed while Start is still held (rolled from one to the next).
	cal = _at(PadCalibration.new(), "start", pad)
	ev = _seq(cal, pad, [[8, {}], [8, {"b11": 1.0}], [3, {"b10": 1.0}], [3, {"b11": 0.0}], [12, {"b10": 0.0}]])
	_check(ev == [CAP, CAP] and cal.captured.get("start") == "b11" and cal.captured.get("back") == "b10",
			"Back rolled in while Start is held (%s, %s)" % [str(ev), str(cal.captured)])
	# A stick: right, then up three frames after the let go.
	pad = _pad(12, [0.0, 0.0])
	cal = _at(PadCalibration.new(), "leftx", pad)
	ev = _seq(cal, pad, [[8, {}], [10, {"a0": 0.8}], [3, {"a0": 0.0}], [4, {"a1": -1.0}], [12, {"a1": 0.0}]])
	_check(ev == [CAP, CAP] and cal.captured.get("leftx") == "a0" and cal.captured.get("lefty") == "a1",
			"up pushed just after right's let go (%s, %s)" % [str(ev), str(cal.captured)])
	# Triggers on axes resting at -1 (no buttons): the right shoulder, then the
	# left trigger pulled three frames after its let go and held a while.
	pad = _pad(11, [0.0, 0.0, -1.0, 0.0, 0.0, -1.0, 0.0, 0.0])
	cal = _at(PadCalibration.new(), "rightshoulder", pad)
	ev = _seq(cal, pad, [[8, {}], [8, {"b5": 1.0}], [3, {"b5": 0.0}], [1, {"a2": 0.0}], [20, {"a2": 1.0}], [12, {"a2": -1.0}]])
	_check(ev == [CAP, CAP] and cal.captured.get("rightshoulder") == "b5" and cal.captured.get("lefttrigger") == "a2",
			"left trigger pulled just after the shoulder's let go (%s, %s)" % [str(ev), str(cal.captured)])
	ev = _seq(cal, pad, [[3, {}], [1, {"a5": 0.0}], [20, {"a5": 1.0}], [12, {"a5": -1.0}]])
	_check(ev == [CAP] and cal.captured.get("righttrigger") == "a5",
			"right trigger pulled just after the left one's let go (%s, %s)" % [str(ev), str(cal.captured)])
	# Both triggers on one axis (DirectInput): the left one pulled as the
	# shoulder's press ends, then the right one.
	pad = _pad(10, [0.0, 0.0, 0.0])
	cal = _at(PadCalibration.new(), "rightshoulder", pad)
	ev = _seq(cal, pad, [[8, {}], [8, {"b5": 1.0}], [3, {"b5": 0.0}], [20, {"a2": 1.0}], [12, {"a2": 0.0}], [8, {"a2": -1.0}], [12, {"a2": 0.0}]])
	_check(ev == [CAP, CAP, CAP] and cal.captured.get("lefttrigger") == "+a2" and cal.captured.get("righttrigger") == "-a2",
			"combined trigger axis pulled just after the shoulder's let go (%s, %s)" % [str(ev), str(cal.captured)])
	# The same axis squeezed very slowly (4 s to full): a press, not a new rest.
	pad = _pad(10, [0.0, 0.0, 0.0])
	cal = _at(PadCalibration.new(), "lefttrigger", pad)
	ev = _slow(cal, pad, "a2", 1.0, 240)
	ev.append_array(_act(cal, pad, {"a2": -1.0}))
	_check(ev == [CAP, CAP] and cal.captured.get("lefttrigger") == "+a2" and cal.captured.get("righttrigger") == "-a2",
			"combined trigger axis squeezed over 4 s (%s, %s)" % [str(ev), str(cal.captured)])


# --- Simulation -----------------------------------------------------------------

func _pad(buttons: int, axes: Array) -> Dictionary:
	var b := []
	b.resize(buttons)
	b.fill(0.0)
	return {"buttons": b, "axes": axes.duplicate()}


## A calibration already at step `t`, the steps before it captured from
## buttons 0, 1, 2... (as many as the pad has, then skipped).
func _at(cal: PadCalibration, t: String, pad: Dictionary) -> PadCalibration:
	var next := 0
	while cal.target() != t and not cal.done():
		if cal.kind() == PadCalibration.Kind.BUTTON and next < pad["buttons"].size():
			var before: int = cal.step
			_act(cal, pad, {"b%d" % next: 1.0})
			next += 1
			if cal.step == before:
				cal.skip()
		else:
			cal.skip()
	return cal


## Rest, then `press` (control -> value: "b3", "a9") held, then back to rest
## or to `after`: the events feed() returned.
func _act(cal: PadCalibration, pad: Dictionary, press: Dictionary, after := {}) -> Array:
	var events := _feed_n(cal, pad, 8)
	var saved := {}
	for k: String in press:
		saved[k] = _control(pad, k)
		_put(pad, k, press[k])
	events.append_array(_feed_n(cal, pad, 10))
	for k: String in press:
		_put(pad, k, after.get(k, saved[k]))
	events.append_array(_feed_n(cal, pad, 10))
	return events


## Rest ("idle" frames, 8), then `k` moved to `to` over `frames` frames,
## held ("hold", 10), then let go at once (back, or to "after"): the events
## feed() returned.
func _slow(cal: PadCalibration, pad: Dictionary, k: String, to: float, frames: int, opts := {}) -> Array:
	var events := _feed_n(cal, pad, opts.get("idle", 8))
	var from := _control(pad, k)
	for i in frames:
		_put(pad, k, lerpf(from, to, (i + 1.0) / frames))
		events.append_array(_feed_n(cal, pad, 1))
	events.append_array(_feed_n(cal, pad, opts.get("hold", 10)))
	_put(pad, k, opts.get("after", from))
	events.append_array(_feed_n(cal, pad, 12))
	return events


## A careful press: 150 frames reading the prompt, every control of `press`
## moved there over 30 frames (a hat jumps: it has no in between), held 15,
## let go at once.
func _careful(cal: PadCalibration, pad: Dictionary, press: Dictionary) -> Array:
	var events := _feed_n(cal, pad, 150)
	var from := {}
	for k: String in press:
		from[k] = _control(pad, k)
	for f in 30:
		for k: String in press:
			var hat: bool = absf(from[k]) > PadCalibration.HAT_LIMIT
			_put(pad, k, press[k] if hat else lerpf(from[k], press[k], (f + 1.0) / 30))
		events.append_array(_feed_n(cal, pad, 1))
	events.append_array(_feed_n(cal, pad, 15))
	for k: String in press:
		_put(pad, k, from[k])
	events.append_array(_feed_n(cal, pad, 12))
	return events


## Parts of [frames, {control: value}]: each sets its controls (they keep
## their values after), then feeds that many frames. The events feed() returned.
func _seq(cal: PadCalibration, pad: Dictionary, parts: Array) -> Array:
	var events := []
	for part: Array in parts:
		for k: String in part[1]:
			_put(pad, k, part[1][k])
		events.append_array(_feed_n(cal, pad, part[0]))
	return events


func _feed_n(cal: PadCalibration, pad: Dictionary, n: int) -> Array:
	var events := []
	for i in n:
		var e := cal.feed({"buttons": pad["buttons"].duplicate(), "axes": pad["axes"].duplicate()})
		if e != PadCalibration.Event.NONE:
			events.append(e)
	return events


func _control(pad: Dictionary, k: String) -> float:
	return pad["buttons" if k.begins_with("b") else "axes"][k.substr(1).to_int()]


func _put(pad: Dictionary, k: String, v: float) -> void:
	pad["buttons" if k.begins_with("b") else "axes"][k.substr(1).to_int()] = v


## Two layouts give every target the same source, `except` aside.
func _same_targets(a: String, b: String, except: Array) -> bool:
	var da := _targets(a)
	var db := _targets(b)
	for t: String in except:
		da.erase(t)
		db.erase(t)
	return da == db


func _targets(layout: String) -> Dictionary:
	var d := {}
	for part in layout.split(",", false):
		var kv := part.split(":")
		if kv.size() == 2:
			d[kv[0]] = kv[1]
	return d


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond
