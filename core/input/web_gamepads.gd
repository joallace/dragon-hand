class_name WebGamepads
extends RefCounted
## Browser gamepads, every one handed to the engine in the W3C "standard"
## layout (Bindings installs this on web). Input mapping only: the sim never
## sees it.
##
## The engine's web build trusts the browser: a pad flagged "standard" is
## read as the W3C layout, any other through its controller database by
## "<OS><vendor><product>" (or "<OS>Unknown"), which holds two dozen pads,
## so most unflagged pads came out raw (raw index n = JoyButton n). A browser
## flags a pad standard only when it knows it; otherwise its indices are
## whatever the browser's HID backend makes of the pad. Chrome and Firefox
## on Windows/macOS: button = HID usage - 1, axis = usage - 0x30, the D-pad's
## hat switch one axis (9). So an 8BitDo pad that read fine on Linux read X
## as Y and RT as Start on Windows through the standard-order guess, and no
## fixed guess fits every pad: an unknown pad needs the player to show where
## its buttons are (PadSetupScreen), kept per browser (Bindings.pad_layouts).
##
## WebPadsJs wraps navigator.getGamepads so each pad leaves the browser in
## the standard layout, picked per pad (its doc: the player's setup, the
## browser's own standard, known layouts, else a guess that asks for a
## setup); the engine then reads every pad with its "standard" mapping
## (apply()). Without the wrapper (it failed to load) an unknown pad guesses
## the standard order, as before.

## How a pad's layout was picked (WebPadsJs `source`).
enum Source { NONE, BROWSER, FIREFOX, USER, KNOWN, ANDROID, GUESS }
const SOURCES := {
	"browser": Source.BROWSER, "firefox": Source.FIREFOX, "user": Source.USER,
	"known": Source.KNOWN, "android": Source.ANDROID, "guess": Source.GUESS,
}

## The guid the engine gives a pad the browser flags standard.
const STANDARD_GUID := "standard"
## The engine's own mapping for a standard pad (its web controller
## database): triggers on axes 4/5, where it puts a standard pad's buttons
## 6/7. Every other guid gets it too, since WebPadsJs hands over nothing else.
const STANDARD_MAPPING := "a:b0,b:b1,x:b2,y:b3,leftshoulder:b4,rightshoulder:b5,lefttrigger:+a4," \
	+ "righttrigger:+a5,back:b8,start:b9,leftstick:b10,rightstick:b11,dpup:b12,dpdown:b13," \
	+ "dpleft:b14,dpright:b15,guide:b16,leftx:a0,lefty:a1,rightx:a2,righty:a3,"
## Without WebPadsJs: the standard order for a raw pad (the engine leaves its
## buttons 6/7 as buttons).
const RAW_GUESS := "a:b0,b:b1,x:b2,y:b3,leftshoulder:b4,rightshoulder:b5,lefttrigger:b6," \
	+ "righttrigger:b7,back:b8,start:b9,leftstick:b10,rightstick:b11,dpup:b12,dpdown:b13," \
	+ "dpleft:b14,dpright:b15,leftx:a0,lefty:a1,rightx:a2,righty:a3,"

## WebPadsJs is running (only in a browser, once install() loaded it).
static var _active := false


## Load WebPadsJs and map every connected pad now and each one that connects.
static func install() -> void:
	if WebPage.is_browser():
		JavaScriptBridge.eval(WebPadsJs.source(), true)
		# A string: the engine hands JS booleans back as ints (1), never == true.
		_active = str(JavaScriptBridge.eval("typeof window.dragonPads", true)) == "object"
		if not _active:
			push_warning("WebGamepads: the pad wrapper didn't load; unknown pads guess the standard order")
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)
	for device in Input.get_connected_joypads():
		apply(device)


## WebPadsJs is running: pads() and the rest answer.
static func active() -> bool:
	return _active


## Give `device` the mapping its guid needs (web only). True when one was added.
static func apply(device: int) -> bool:
	if not PlatformCaps.web or not device in Input.get_connected_joypads():
		return false
	var line := mapping_for(Input.get_joy_guid(device), Input.get_joy_name(device), _active,
			Input.is_joy_known(device))
	if line.is_empty():
		return false
	Input.add_joy_mapping(line, true)
	return true


## The mapping line `guid` needs, or "" for none. Through WebPadsJs every pad
## is standard, so each guid but the engine's "standard" gets the standard
## mapping, replacing a raw one the engine's database has; without it only an
## unknown pad gets one, the standard-order guess. Commas would split the name.
static func mapping_for(guid: String, joy_name: String, wrapped: bool, known: bool) -> String:
	if guid.is_empty() or guid == STANDARD_GUID or (not wrapped and known):
		return ""
	var n := joy_name.replace(",", " ").strip_edges()
	return "%s,%s,%s" % [guid, n if not n.is_empty() else "Web gamepad", STANDARD_MAPPING if wrapped else RAW_GUESS]


## Every connected pad, by device id: {"id" (the browser's name), "source"
## (Source), "key" (what a setup is saved under), "guid", "layout" (WebPadsJs
## text, "" for the browser's own), "vendor" / "product" (hex), "buttons" /
## "axes" (counts), "muted"}. Empty off the web.
static func pads() -> Dictionary:
	var out := {}
	var parsed: Variant = _eval_json("window.dragonPads.status()")
	if not parsed is Array:
		return out
	for e: Variant in parsed:
		if e is Dictionary:
			var d: Dictionary = e
			d["source"] = SOURCES.get(str(d.get("source", "")), Source.NONE)
			out[int(d.get("index", -1))] = d
	return out


## One pad of pads() ({} when unknown or off the web).
static func info(device: int) -> Dictionary:
	return pads().get(device, {})


## The browser didn't recognize `device` and nothing else knew its layout.
static func needs_setup(device: int) -> bool:
	return info(device).get("source", Source.NONE) == Source.GUESS


## What a setup reads from `device`, before any layout: {"buttons": [values],
## "axes": [values]} ({} when there is no such pad or off the web).
static func raw(device: int) -> Dictionary:
	var parsed: Variant = _eval_json("window.dragonPads.raw(%d)" % device)
	return parsed if parsed is Dictionary else {}


## While muted the engine reads `device` as released (a setup is reading it).
static func mute(device: int, on: bool) -> void:
	if _active:
		JavaScriptBridge.eval("window.dragonPads.mute(%d, %s)" % [device, "true" if on else "false"], true)


## The player's own setups, pad key -> layout (Bindings.pad_layouts).
static func set_layouts(layouts: Dictionary) -> void:
	if _active:
		JavaScriptBridge.eval("window.dragonPads.set_layouts(%s)" % JSON.stringify(JSON.stringify(layouts)), true)


## The pad's own name: the engine names a pad after its mapping ("Standard
## Gamepad Mapping" for every standard one on web).
static func joy_name(device: int) -> String:
	var n := str(info(device).get("id", ""))
	return n if not n.is_empty() else Input.get_joy_name(device)


## USB vendor id parsed from the browser's name for the pad (0: none).
static func vendor_id(device: int) -> int:
	return str(info(device).get("vendor", "")).hex_to_int()


## A WebPadsJs call returning JSON text, parsed (null: no wrapper, or no text).
static func _eval_json(code: String) -> Variant:
	if not _active:
		return null
	var text: Variant = JavaScriptBridge.eval(code, true)
	if not text is String:
		return null
	var json := JSON.new()
	return json.data if json.parse(text) == OK else null


static func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if connected:
		apply(device)
