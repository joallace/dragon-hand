extends Node
## How the game reads the gamepads: per pad the engine's view (guid, name,
## pressed buttons, axes) and, on web, how WebGamepads / WebPadsJs picked its
## layout, plus the controller setup's progress while it is open (PadSetup):
## one "PAD_PROBE state {json}" line whenever any of it changes. A scripted
## pad (a uinput clone on Linux) then checks the whole path in a real browser:
##   tools/web_tools.sh tool=pads [seconds=60 setup=1]
##   godot res://tools/pad_probe.tscn -- [seconds=60]          (desktop)
## setup=1 opens the controller setup for the first pad seen (an unrecognized
## pad opens it by itself on its first press). Ends with "PAD_PROBE DONE".

var _seconds := 60.0
var _setup := false
var _left := 0.0
var _last := ""
var _watched: PadSetupScreen


func _ready() -> void:
	for a in ToolArgs.pairs():
		var kv := a.split("=", true, 1)
		if kv.size() != 2:
			continue
		match kv[0]:
			"seconds":
				_seconds = kv[1].to_float()
			"setup":
				_setup = kv[1] == "1"
	_left = _seconds
	print("PAD_PROBE start wrapper=%s browser=%s os=%s page=%s source=%d" % [WebGamepads.active(),
		_js("window.dragonPads ? dragonPads.browser : ''"), _js("window.dragonPads ? dragonPads.os : ''"),
		_js("typeof window.dragonPads"), WebPadsJs.source().length()])
	Input.joy_connection_changed.connect(_on_connection)
	for d in Input.get_connected_joypads():
		_on_connection(d, true)


func _physics_process(delta: float) -> void:
	_left -= delta
	var pads := Input.get_connected_joypads()
	if _setup and _watched == null and not PadSetup.is_open() and not pads.is_empty():
		PadSetup.open(pads[0])
	var s := PadSetup.screen()
	if s != null and s != _watched:
		_watched = s
		print("PAD_PROBE setup open device=%d auto=%s" % [s.device, s.auto])
		s.closed.connect(func(saved: bool) -> void:
			print("PAD_PROBE setup closed saved=%s layouts=%s" % [saved, JSON.stringify(Bindings.pad_layouts)]))
	var line := JSON.stringify(_state())
	if line != _last:
		_last = line
		print("PAD_PROBE state " + line)
	if _left <= 0.0:
		print("PAD_PROBE DONE")
		set_physics_process(false)
		get_tree().quit()


func _state() -> Dictionary:
	var out := []
	var web := WebGamepads.pads()
	for d in Input.get_connected_joypads():
		var pressed := []
		for b in JOY_BUTTON_SDL_MAX:
			if Input.is_joy_button_pressed(d, b as JoyButton):
				pressed.append(b)
		var axes := []
		for a in JOY_AXIS_SDL_MAX:
			axes.append(snappedf(Input.get_joy_axis(d, a as JoyAxis), 0.01))
		var w: Dictionary = web.get(d, {})
		out.append({"device": d, "guid": Input.get_joy_guid(d), "name": Input.get_joy_name(d), "pressed": pressed,
			"axes": axes, "source": WebGamepads.Source.find_key(w.get("source", WebGamepads.Source.NONE)),
			"key": w.get("key", ""), "muted": w.get("muted", false)})
	var st := {"pads": out}
	var s := PadSetup.screen()
	if s != null:
		st["setup"] = {"view": PadSetupScreen.View.find_key(s.view), "device": s.device,
			"step": s.calibration.step if s.calibration != null else -1,
			"target": s.calibration.target() if s.calibration != null else "", "feedback": s._feedback.text}
	return st


func _on_connection(device: int, connected: bool) -> void:
	print("PAD_PROBE %s device=%d guid=%s name=%s" % ["connect" if connected else "disconnect", device,
		Input.get_joy_guid(device), Input.get_joy_name(device)])


func _js(code: String) -> String:
	if not OS.has_feature("web"):
		return ""
	return str(JavaScriptBridge.eval(code, true))
