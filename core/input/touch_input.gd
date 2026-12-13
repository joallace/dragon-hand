class_name TouchInput
extends LocalDeviceInput
## The touch screen player (Bindings.Kind.TOUCH): reads the TouchPad the
## on-screen controls write (presentation/hud/TouchControls) once per tick.
## Online play, replays and rollback see an ordinary player: the frame has
## the same fields a pad fills. Forward tapped twice on the floating stick
## still dashes (LocalDeviceInput's double tap), next to the stick's rim dash.

var pad: TouchPad


func _init(p_slot: int, p_pad: TouchPad = null) -> void:
	super(p_slot, Bindings.Kind.TOUCH, -1)
	pad = p_pad if p_pad != null else TouchPad.shared()


func _sample(tick: int) -> InputFrame:
	var f := InputFrame.new()
	pad.take(f)
	if _forward_double_tap(f, tick, Tuning.input):
		f.held |= InputFrame.Btn.DASH
	return f
