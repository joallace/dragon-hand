class_name TouchPad
extends RefCounted
## The touch screen's player intent, between the on-screen controls that
## write it (TouchControls, through TouchGestures) and the TouchInput source
## that turns it into one InputFrame per tick. Never read by the sim.
##
## Touches arrive between ticks, so short ones are latched: a button pressed
## and let go before the next poll still counts as held for that one tick
## (`set_held` / `pulse`), and a dodge swipe or an enemy tap waits for the
## next poll (`queue_dodge` / `request_target`). `take` hands them over once.
##
## One touch player per machine: `shared()` is the pad the match overlay
## writes and a TouchInput reads unless given another one (tests).

static var _shared: TouchPad

## Floating stick, already dead-zoned, in fighter space (+Y = toward the
## target, like the left stick).
var move := Vector2.ZERO
## InputFrame.Btn bits the fingers hold now.
var held := 0
## Bits that went down since the last `take` (kept even if already let go).
var _latched := 0
var _dodge: InputFrame.Dodge = InputFrame.Dodge.NONE
var _target := -1


static func shared() -> TouchPad:
	if _shared == null:
		_shared = TouchPad.new()
	return _shared


## The buttons the fingers hold now (the gesture layer recomputes the whole
## mask on every touch event). Newly held bits are latched for the next tick.
func set_held(mask: int) -> void:
	_latched |= mask & ~held
	held = mask


## Bits held for exactly the next tick (the stick's rim dash).
func pulse(bits: int) -> void:
	_latched |= bits


## A swipe: the next tick's dodge flick (the first one wins if two land
## between two ticks).
func queue_dodge(d: InputFrame.Dodge) -> void:
	if _dodge == InputFrame.Dodge.NONE:
		_dodge = d


## A tap on an enemy: lock that fighter on the next tick (InputFrame.target_request).
func request_target(slot: int) -> void:
	_target = slot


## Fill `f` with this tick's intent and consume the latched events.
func take(f: InputFrame) -> void:
	f.set_move(move)
	f.held = held | _latched
	f.dodge = _dodge
	f.target_request = _target
	_latched = 0
	_dodge = InputFrame.Dodge.NONE
	_target = -1


## Nothing held, nothing pending (pause, the overlay going away).
func clear() -> void:
	move = Vector2.ZERO
	held = 0
	_latched = 0
	_dodge = InputFrame.Dodge.NONE
	_target = -1
