extends Node
## Autoload "Bindings": rebindable controls per player slot, persisted to
## user://controls.cfg. The controls settings screen edits these;
## LocalDeviceInput reads them every tick (so changes apply immediately).
##
## A binding is a small Dictionary so it serializes trivially:
##   {"t": "btn",  "i": JOY_BUTTON_X}
##   {"t": "axis", "i": JOY_AXIS_TRIGGER_RIGHT, "s": 1}   # sign of the axis
##   {"t": "key",  "i": KEY_J}                            # physical keycode
##
## Sticks on gamepads are fixed (left = move, right = dodge); the d-pad also
## moves. On keyboard, move and dodge directions are rebindable actions.
##
## Defaults follow Budokai Tenkaichi: GUARD also teleports/vanishes when timed,
## CHARGE + HEAVY is the special, HEAVY at range is a ki blast (see Fighter).
## BLAST / SPECIAL / TELEPORT / DASH are optional dedicated shortcuts, unbound
## ({}) by default; forward tapped twice dashes (LocalDeviceInput). THROW (RB) grabs through guard; TAUNT (RT) taunts for ki;
## TARGET (LB) tapped cycles / locks the target among several enemies (in free
## roam: turns around); held toggles free roam (God Hand controls and camera,
## see Fighter).
##
## The touch screen (Kind.TOUCH) has no map: its on-screen controls send
## the actions directly (TouchInput). Its one preference, `touch_portrait`
## (Deck / Overlay upright), is saved under [touch].

signal changed(slot: int)
## The button-prompt preferences changed (prompt_device / pad_style).
signal prompts_changed
## A controller setup was saved or removed (pad_layouts).
signal pad_layouts_changed
## The touch screen preferences changed (touch_portrait).
signal touch_changed

const SAVE_PATH := "user://controls.cfg"
## Bump when the defaults change incompatibly; older saves are discarded.
const SAVE_VERSION := 3
## Oldest save still loaded; saves older than SAVE_VERSION drop the actions
## in DROPPED_SINCE whose default changed after they were written.
const MIN_SAVE_VERSION := 2
## Version -> actions whose saved binding is ignored in older saves.
const DROPPED_SINCE := {3: ["DASH"]}
const SLOT_COUNT := 2

## TOUCH: the on-screen controls (TouchInput); fixed, nothing to rebind, so
## it has no binding map (get_binding returns {} for it). One per machine.
enum Kind { PAD, KEYBOARD, TOUCH }
## How the touch screen plays in portrait: DECK = the fight in a band on
## top, the controls on a panel below (no thumb over a fighter); OVERLAY =
## the fight full height, the controls over its lower part.
enum TouchPortrait { DECK, OVERLAY }
## Which device the shared button legends show (Prompts autoload): AUTO
## follows the last device used.
enum PromptDevice { AUTO, KEYBOARD, PAD }
## Glyph style for gamepad buttons: AUTO detects it per controller.
enum PadStyle { AUTO, XBOX, PLAYSTATION, NINTENDO }

## Button actions (names match InputFrame.Btn keys).
const BUTTON_ACTIONS: Array[String] = [
	"LIGHT", "HEAVY", "BLAST", "JUMP", "GUARD", "CHARGE", "SPECIAL", "TELEPORT", "DASH", "PAUSE",
	"THROW", "TAUNT", "TARGET",
]
## Keyboard-only directional actions.
const KEYBOARD_DIR_ACTIONS: Array[String] = [
	"MOVE_FORWARD", "MOVE_BACK", "MOVE_LEFT", "MOVE_RIGHT",
	"DODGE_FORWARD", "DODGE_BACK", "DODGE_LEFT", "DODGE_RIGHT",
]

const DEFAULT_PAD := {
	"LIGHT": {"t": "btn", "i": JOY_BUTTON_X},
	"HEAVY": {"t": "btn", "i": JOY_BUTTON_Y},
	"BLAST": {},
	"JUMP": {"t": "btn", "i": JOY_BUTTON_A},
	"GUARD": {"t": "btn", "i": JOY_BUTTON_B},
	"CHARGE": {"t": "axis", "i": JOY_AXIS_TRIGGER_LEFT, "s": 1},
	"SPECIAL": {},
	"TELEPORT": {},
	"DASH": {},
	"PAUSE": {"t": "btn", "i": JOY_BUTTON_START},
	"THROW": {"t": "btn", "i": JOY_BUTTON_RIGHT_SHOULDER},
	"TAUNT": {"t": "axis", "i": JOY_AXIS_TRIGGER_RIGHT, "s": 1},
	"TARGET": {"t": "btn", "i": JOY_BUTTON_LEFT_SHOULDER},
}

const DEFAULT_KEYBOARD: Array[Dictionary] = [
	{ # Slot 0 / layout A: WASD + IJKL dodge + left-hand cluster
		"MOVE_FORWARD": {"t": "key", "i": KEY_W}, "MOVE_BACK": {"t": "key", "i": KEY_S},
		"MOVE_LEFT": {"t": "key", "i": KEY_A}, "MOVE_RIGHT": {"t": "key", "i": KEY_D},
		"DODGE_FORWARD": {"t": "key", "i": KEY_T}, "DODGE_BACK": {"t": "key", "i": KEY_G},
		"DODGE_LEFT": {"t": "key", "i": KEY_F}, "DODGE_RIGHT": {"t": "key", "i": KEY_H},
		"LIGHT": {"t": "key", "i": KEY_J}, "HEAVY": {"t": "key", "i": KEY_I},
		"BLAST": {}, "JUMP": {"t": "key", "i": KEY_K},
		"GUARD": {"t": "key", "i": KEY_L}, "CHARGE": {"t": "key", "i": KEY_U},
		"SPECIAL": {}, "TELEPORT": {},
		"DASH": {}, "PAUSE": {"t": "key", "i": KEY_ESCAPE},
		"THROW": {"t": "key", "i": KEY_O}, "TAUNT": {"t": "key", "i": KEY_Y},
		"TARGET": {"t": "key", "i": KEY_Q},
	},
	{ # Slot 1 / layout B: arrows + numpad
		"MOVE_FORWARD": {"t": "key", "i": KEY_UP}, "MOVE_BACK": {"t": "key", "i": KEY_DOWN},
		"MOVE_LEFT": {"t": "key", "i": KEY_LEFT}, "MOVE_RIGHT": {"t": "key", "i": KEY_RIGHT},
		"DODGE_FORWARD": {"t": "key", "i": KEY_KP_8}, "DODGE_BACK": {"t": "key", "i": KEY_KP_5},
		"DODGE_LEFT": {"t": "key", "i": KEY_KP_4}, "DODGE_RIGHT": {"t": "key", "i": KEY_KP_6},
		"LIGHT": {"t": "key", "i": KEY_KP_1}, "HEAVY": {"t": "key", "i": KEY_KP_2},
		"BLAST": {}, "JUMP": {"t": "key", "i": KEY_KP_0},
		"GUARD": {"t": "key", "i": KEY_KP_3}, "CHARGE": {"t": "key", "i": KEY_KP_7},
		"SPECIAL": {}, "TELEPORT": {},
		"DASH": {}, "PAUSE": {"t": "key", "i": KEY_BACKSPACE},
		"THROW": {"t": "key", "i": KEY_KP_9}, "TAUNT": {"t": "key", "i": KEY_KP_ADD},
		"TARGET": {"t": "key", "i": KEY_KP_SUBTRACT},
	},
]

## Gamepad buttons added to the built-in ui_* actions (Godot's defaults leave
## ui_accept / ui_cancel keyboard-only), so every menu works with any pad.
const UI_PAD_BUTTONS := {
	&"ui_accept": [JOY_BUTTON_A],
	&"ui_cancel": [JOY_BUTTON_B],
}

## _maps[slot][Kind] -> Dictionary(action -> binding)
var _maps: Array = []
## Button-prompt preferences (presentation only; saved with the bindings,
## untouched by reset_defaults). Set through set_prompt_prefs().
var prompt_device: PromptDevice = PromptDevice.AUTO
var pad_style: PadStyle = PadStyle.AUTO
## A second keyboard player (layout B) may join on this machine. Off by
## default: one keyboard player only, always on layout A, so a stray ENTER
## readies them instead of joining another player. Saved with the bindings,
## untouched by reset_defaults; set through set_second_keyboard().
var second_keyboard := false
## Portrait layout of the touch controls (TouchPortrait). Saved with the
## bindings, untouched by reset_defaults; set through set_touch_portrait().
var touch_portrait: TouchPortrait = TouchPortrait.DECK
## Web: the player's own layout of each pad model the browser reads wrong
## (PadSetupScreen), WebPadsJs pad key ("id|mapping|buttons|axes") ->
## WebPadsJs layout text. Kept per browser (user:// is the site's storage),
## saved with the bindings only when there are any, untouched by
## reset_defaults; set through set_pad_layout().
var pad_layouts: Dictionary = {}


func _ready() -> void:
	_add_ui_pad_buttons()
	if PlatformCaps.web:
		WebGamepads.install()
	for slot in SLOT_COUNT:
		_maps.append([DEFAULT_PAD.duplicate(true), DEFAULT_KEYBOARD[slot].duplicate(true)])
	load_from_disk()


static func _add_ui_pad_buttons() -> void:
	for action: StringName in UI_PAD_BUTTONS:
		for button: int in UI_PAD_BUTTONS[action]:
			var e := InputEventJoypadButton.new()
			e.device = -1  # any device
			e.button_index = button as JoyButton
			if not InputMap.action_has_event(action, e):
				InputMap.action_add_event(action, e)


func actions_for(kind: Kind) -> Array[String]:
	if kind == Kind.PAD:
		return BUTTON_ACTIONS.duplicate()
	var a: Array[String] = KEYBOARD_DIR_ACTIONS.duplicate()
	a.append_array(BUTTON_ACTIONS)
	return a


## Bindings profile of a machine's local player `i`, given every local
## player's device kind in player order: their player number while there is
## a profile for it (P1, P2), else pads the last profile and keyboard players
## the first keyboard layout no earlier keyboard player uses (the lobby lets
## no more than `keyboard_layouts` keyboard players join; pass
## Bindings.keyboard_layouts(): with 1 every keyboard player is layout A).
static func profile_for(kinds: Array, i: int, keyboard_layouts: int = SLOT_COUNT) -> int:
	if kinds[i] != Kind.KEYBOARD:
		return mini(i, SLOT_COUNT - 1)
	if keyboard_layouts <= 1:
		return 0
	var used: Array[int] = []
	for j in i:
		if kinds[j] == Kind.KEYBOARD:
			used.append(profile_for(kinds, j, keyboard_layouts))
	if i < SLOT_COUNT and not i in used:
		return i
	for p in SLOT_COUNT:
		if not p in used:
			return p
	return SLOT_COUNT - 1


func get_binding(slot: int, kind: Kind, action: String) -> Dictionary:
	if not _has_map(kind):
		return {}
	return _maps[slot][kind].get(action, {})


func set_binding(slot: int, kind: Kind, action: String, binding: Dictionary) -> void:
	if not _has_map(kind):
		return
	_maps[slot][kind][action] = binding
	changed.emit(slot)


func set_prompt_prefs(device: PromptDevice, style: PadStyle) -> void:
	if device == prompt_device and style == pad_style:
		return
	prompt_device = device
	pad_style = style
	prompts_changed.emit()


## How many keyboard players may join on this machine (each its own layout).
func keyboard_layouts() -> int:
	return SLOT_COUNT if second_keyboard else 1


func set_second_keyboard(on: bool) -> void:
	second_keyboard = on


func set_touch_portrait(p: TouchPortrait) -> void:
	if p == touch_portrait:
		return
	touch_portrait = p
	touch_changed.emit()


## Pads and keyboards have rebindable maps; the touch screen doesn't.
static func _has_map(kind: int) -> bool:
	return kind == Kind.PAD or kind == Kind.KEYBOARD


## Save `layout` as the pad model `key`'s own ("" removes it: back to what
## the browser and the built-in layouts make of it). Live at once.
func set_pad_layout(key: String, layout: String) -> void:
	if key.is_empty() or pad_layouts.get(key, "") == layout:
		return
	if layout.is_empty():
		pad_layouts.erase(key)
	else:
		pad_layouts[key] = layout
	WebGamepads.set_layouts(pad_layouts)
	pad_layouts_changed.emit()


func reset_defaults(slot: int) -> void:
	_maps[slot] = [DEFAULT_PAD.duplicate(true), DEFAULT_KEYBOARD[slot].duplicate(true)]
	changed.emit(slot)


## `path`: SAVE_PATH but in tests, which must leave the player's file alone.
func save_to_disk(path: String = SAVE_PATH) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", SAVE_VERSION)
	for slot in SLOT_COUNT:
		for kind in [Kind.PAD, Kind.KEYBOARD]:
			var section := "slot%d_%s" % [slot, Kind.find_key(kind)]
			for action in _maps[slot][kind]:
				cfg.set_value(section, action, _maps[slot][kind][action])
	cfg.set_value("prompts", "device", PromptDevice.find_key(prompt_device))
	cfg.set_value("prompts", "pad_style", PadStyle.find_key(pad_style))
	cfg.set_value("keyboard", "second_player", second_keyboard)
	cfg.set_value("touch", "portrait", TouchPortrait.find_key(touch_portrait))
	if not pad_layouts.is_empty():
		cfg.set_value("pads", "layouts", pad_layouts)
	cfg.save(path)


func load_from_disk(path: String = SAVE_PATH) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	# Prompt preferences don't depend on the bindings' version. Saved by
	# name, so reordering the enums can't misread them.
	set_prompt_prefs(PromptDevice.get(str(cfg.get_value("prompts", "device", "")), PromptDevice.AUTO),
			PadStyle.get(str(cfg.get_value("prompts", "pad_style", "")), PadStyle.AUTO))
	set_second_keyboard(cfg.get_value("keyboard", "second_player", false) == true)
	set_touch_portrait(TouchPortrait.get(str(cfg.get_value("touch", "portrait", "")), TouchPortrait.DECK))
	# Controller setups describe the pads, not the bindings: no version gate.
	var layouts: Variant = cfg.get_value("pads", "layouts", {})
	var loaded := {}
	if layouts is Dictionary:
		for k: Variant in layouts:
			var v: Variant = layouts[k]
			if k is String and v is String and not (k as String).is_empty() and not (v as String).is_empty():
				loaded[k] = v
	if loaded != pad_layouts:
		pad_layouts = loaded
		WebGamepads.set_layouts(pad_layouts)
		pad_layouts_changed.emit()
	var version: int = cfg.get_value("meta", "version", 1)
	if version < MIN_SAVE_VERSION:
		return  # saved against old defaults; start fresh
	var dropped: Array = []
	for v: int in DROPPED_SINCE:
		if version < v:
			dropped.append_array(DROPPED_SINCE[v])
	# Saved keys overlay the defaults, so actions added after the file was
	# written (e.g. TARGET) keep their default binding.
	for slot in SLOT_COUNT:
		for kind in [Kind.PAD, Kind.KEYBOARD]:
			var section := "slot%d_%s" % [slot, Kind.find_key(kind)]
			if not cfg.has_section(section):
				continue
			for action in cfg.get_section_keys(section):
				if action in dropped:
					continue
				var b = cfg.get_value(section, action)
				if b is Dictionary:
					_maps[slot][kind][action] = b


# --- Reading bindings -------------------------------------------------------

## Is this binding active for the given joypad device (ignored for keys)?
static func is_binding_active(b: Dictionary, device: int, trigger_threshold: float) -> bool:
	match b.get("t", ""):
		"btn":
			return Input.is_joy_button_pressed(device, b["i"])
		"axis":
			return Input.get_joy_axis(device, b["i"]) * b.get("s", 1) > trigger_threshold
		"key":
			return Input.is_physical_key_pressed(b["i"])
	return false


## Convert a raw input event (from the rebinding screen) into a binding for
## `kind`, or {} if the event doesn't fit that kind.
static func binding_from_event(event: InputEvent, kind: Kind, axis_threshold: float = 0.6) -> Dictionary:
	if kind == Kind.KEYBOARD and event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		return {"t": "key", "i": code}
	if kind == Kind.PAD:
		if event is InputEventJoypadButton and event.pressed:
			return {"t": "btn", "i": event.button_index}
		# Only triggers are bindable as axes; sticks are reserved for move/dodge.
		if event is InputEventJoypadMotion and absf(event.axis_value) > axis_threshold \
				and event.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
			return {"t": "axis", "i": event.axis, "s": signi(roundi(event.axis_value))}
	return {}


static func binding_label(b: Dictionary) -> String:
	match b.get("t", ""):
		"key":
			return OS.get_keycode_string(b["i"])
		"btn":
			return _PAD_BUTTON_NAMES.get(b["i"], "Button %d" % b["i"])
		"axis":
			return _PAD_AXIS_NAMES.get(b["i"], "Axis %d" % b["i"])
	return "—"


const _PAD_BUTTON_NAMES := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_START: "Start", JOY_BUTTON_BACK: "Back", JOY_BUTTON_GUIDE: "Guide",
	JOY_BUTTON_DPAD_UP: "D-Up", JOY_BUTTON_DPAD_DOWN: "D-Down",
	JOY_BUTTON_DPAD_LEFT: "D-Left", JOY_BUTTON_DPAD_RIGHT: "D-Right",
}
const _PAD_AXIS_NAMES := {JOY_AXIS_TRIGGER_LEFT: "LT", JOY_AXIS_TRIGGER_RIGHT: "RT"}
