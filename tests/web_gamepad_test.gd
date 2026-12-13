extends Node
## WebGamepads + WebPadsJs: every browser pad reaches the engine in the
## standard layout. The engine mapping per guid is checked here; the
## getGamepads wrapper runs under node (skipped without it) with a fake
## navigator, on layouts taken from the browsers' own code and captures:
##  - Chrome / Firefox on Windows hand a raw HID pad over by HID usage (the
##    8BitDo Ultimate 2 over Bluetooth read X as Y and RT as Start through
##    the old standard-order guess): KNOWN layout, hat switch on axis 9
##  - an unknown raw pad guesses the standard order and asks for a setup;
##    the player's own setup beats everything, muting silences a pad
##  - Firefox on Linux's false "standard" (layouts captured from Firefox
##    132 and 158) is corrected as before
## Real pads aren't touched: a high, empty device id.
## Run as a scene:  godot --headless res://tests/web_gamepad_test.tscn

const DEVICE := 7
const UA_FIREFOX_LINUX := "Mozilla/5.0 (X11; Linux x86_64; rv:132.0) Gecko/20100101 Firefox/132.0"
const UA_FIREFOX_ANDROID := "Mozilla/5.0 (Android 14; Mobile; rv:132.0) Gecko/132.0 Firefox/132.0"
const UA_FIREFOX_WINDOWS := "Mozilla/5.0 (Windows NT 10.0; rv:132.0) Gecko/20100101 Firefox/132.0"
const UA_CHROME_LINUX := "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/150.0.0.0 Safari/537.36"
const UA_CHROME_WINDOWS := "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
const UA_EDGE_WINDOWS := UA_CHROME_WINDOWS + " Edg/131.0.0.0"
const UA_CHROME_ANDROID := "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36"
const UA_CHROME_MAC := "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
const UA_SAFARI_MAC := "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
## Chrome's name for a raw HID pad, and Firefox's.
const ID_U2_CHROME := "8BitDo Ultimate 2 Wireless (Vendor: 2dc8 Product: 6012)"
const ID_U2_FIREFOX := "2dc8-6012-8BitDo Ultimate 2 Wireless"
## Chrome normalizes a released HID hat switch (logical 0..7, null 8) past 1.
const HAT_CENTER := 1.2857

var _failures := 0
var _node := false


func _ready() -> void:
	_check_mapping_lines()
	var out: Array = []
	_node = OS.execute("node", ["--version"], out, true) == 0
	if not _node:
		print("SKIP getGamepads wrapper checks: no node")
	else:
		_check_windows_hid()
		_check_guess_and_user()
		_check_sources()
		_check_guid()
		_check_firefox_shim()
	print("WEB GAMEPAD TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check_mapping_lines() -> void:
	var line := WebGamepads.mapping_for("Windows2dc86012", "8BitDo, Ultimate 2", true, false)
	_check(line.begins_with("Windows2dc86012,8BitDo  Ultimate 2,") and line.contains("lefttrigger:+a4")
			and line.contains("righttrigger:+a5") and line.contains("dpright:b15"),
			"wrapped: a raw guid gets the engine's standard mapping, triggers on axes 4/5 (%s)" % line)
	_check(WebGamepads.mapping_for("Linux045e028e", "X-Box 360", true, true).contains("start:b9"),
			"wrapped: a guid the engine's database knows is replaced too (the wrapper already remapped it)")
	_check(WebGamepads.mapping_for("standard", "Xbox", true, true).is_empty()
			and WebGamepads.mapping_for("", "Xbox", true, false).is_empty(), "the engine's own standard guid, or none: nothing")
	_check(WebGamepads.mapping_for("AndroidUnknown", "", true, false).contains(",Web gamepad,"), "a nameless pad gets a name")
	var guess := WebGamepads.mapping_for("AndroidUnknown", "Pro 3", false, false)
	_check(guess.contains("lefttrigger:b6") and guess.contains("dpup:b12"),
			"no wrapper: an unknown pad guesses the standard order, triggers as buttons 6/7")
	_check(WebGamepads.mapping_for("Linux045e028e", "X-Box 360", false, true).is_empty(),
			"no wrapper: a pad the engine knows keeps its mapping")
	# GDScript can't register a fake pad (Input.joy_connection_changed is only a
	# signal there), so apply() is checked on an id with no pad: nothing to map.
	var real_web := PlatformCaps.web
	PlatformCaps.web = true
	_check(not WebGamepads.apply(DEVICE), "no pad on the id: nothing mapped")
	PlatformCaps.web = real_web
	_check(not WebGamepads.active() and WebGamepads.pads().is_empty() and WebGamepads.raw(0).is_empty()
			and not WebGamepads.needs_setup(0), "off the web: no wrapper, every query empty")


## The reported case: 8BitDo Ultimate 2 over Bluetooth on Windows. Chrome and
## Firefox number its HID buttons by usage (A 0, B 1, X 3, Y 4, LB 6, RB 7,
## LT 8, RT 9, Select 10, Start 11, Home 12, L3 13, R3 14) and its axes by
## usage (X 0, Y 1, Z 2, Rz 5, hat 9); Chrome packs the analog triggers into
## the free slots 3/4.
func _check_windows_hid() -> void:
	var rest := _u2([], HAT_CENTER)
	var r := _run(UA_CHROME_WINDOWS, [{"pads": [rest]}, {"pads": [_u2([3])]}, {"pads": [_u2([9])]},
		{"pads": [_u2([4, 11])]}, {"pads": [_u2([], -1.0, [0.0, 0.0, 0.5, 0.0, 0.0, -0.7])]},
		{"pads": [_u2([], -0.714)]}, {"pads": [_u2([], 1.0)]}, {"pads": [_u2([10, 8])]}])
	if not _check(r.size() == 8, "8BitDo scenario: every step ran (%d)" % r.size()):
		return
	var st: Dictionary = r[0]["status"][0]
	_check(st["source"] == "known" and st["guid"] == "Windows2dc86012" and st["vendor"] == "2dc8"
			and st["product"] == "6012", "Chrome/Windows 8BitDo HID: a known layout, guid as the engine's (%s)" % str(st))
	_check(r[0]["pads"][0]["mapping"] == "standard" and r[0]["pads"][0]["buttons"].size() == 17
			and r[0]["pads"][0]["axes"].size() == 4, "leaves standard: 17 buttons, 4 axes")
	_check(_pressed(r[0]) == [], "at rest (hat centered past 1): nothing pressed")
	_check(_pressed(r[1]) == [2], "X (HID 3) reads X, not Y (%s)" % str(_pressed(r[1])))
	_check(_pressed(r[2]) == [7] and r[2]["pads"][0]["buttons"][7] == 1.0, "RT (HID 9) reads RT, not Start (%s)" % str(_pressed(r[2])))
	_check(_pressed(r[3]) == [3, 9], "Y (HID 4) reads Y, Start (HID 11) reads Start (%s)" % str(_pressed(r[3])))
	_check(_pressed(r[4]) == [12] and r[4]["pads"][0]["axes"] == [0.0, 0.0, 0.5, -0.7],
			"hat up reads D-pad up; right stick from axes 2/5 (%s %s)" % [str(_pressed(r[4])), str(r[4]["pads"][0]["axes"])])
	_check(_pressed(r[5]) == [12, 15] and _pressed(r[6]) == [12, 14], "hat diagonals: up-right, up-left (%s %s)"
			% [str(_pressed(r[5])), str(_pressed(r[6]))])
	_check(_pressed(r[7]) == [6, 8], "LT (HID 8) reads LT, Select (HID 10) reads Back (%s)" % str(_pressed(r[7])))
	var ff := _run(UA_FIREFOX_WINDOWS, [{"pads": [_pad(ID_U2_FIREFOX, "", [3], 15, 10, HAT_CENTER)]}])
	_check(ff.size() == 1 and ff[0]["status"][0]["source"] == "known" and _pressed(ff[0]) == [2],
			"Firefox/Windows numbers it the same: known layout too")
	var edge := _run(UA_EDGE_WINDOWS, [{"pads": [_u2([9])]}])
	_check(edge.size() == 1 and _pressed(edge[0]) == [7], "Edge (Chromium) too")
	var mac := _run(UA_CHROME_MAC, [{"pads": [_u2([3])]}])
	_check(mac.size() == 1 and mac[0]["status"][0]["source"] == "known", "Chrome/macOS: same HID numbering, known")
	var safari := _run(UA_SAFARI_MAC, [{"pads": [_pad("2dc8-6012-8BitDo Ultimate 2 Wireless", "", [], 15, 6)]}])
	_check(safari.size() == 1 and safari[0]["status"][0]["source"] == "guess",
			"Safari numbers HID pads its own way: not assumed, asks for a setup")


func _check_guess_and_user() -> void:
	var raw := _pad("Gamepad (Vendor: 1234 Product: 5678)", "", [], 17, 4)
	var key := "Gamepad (Vendor: 1234 Product: 5678)||17|4"
	var buttons := _zeros(17)
	buttons[0] = 0.3  # a light analog press: not a press for the engine
	buttons[6] = 0.4  # an analog trigger: kept
	buttons[13] = 1.0
	var r := _run(UA_CHROME_LINUX, [
		{"pads": [raw]},
		{"pads": [_pad_values("Gamepad (Vendor: 1234 Product: 5678)", "", buttons, [0.1, 0.2, 0.3, 0.4])]},
		{"layouts": {key: "a:b13,leftx:a3~"}},
		{"mute": [0, true]},
		{"mute": [0, false], "layouts": {}},
	])
	if not _check(r.size() == 5, "guess / setup / mute scenario: every step ran (%d)" % r.size()):
		return
	_check(r[0]["status"][0]["source"] == "guess" and r[0]["status"][0]["key"] == key
			and r[0]["status"][0]["guid"] == "Linux12345678", "unknown raw pad: a guess, keyed by id|mapping|buttons|axes")
	var b: Array = r[1]["pads"][0]["buttons"]
	_check(_pressed(r[1]) == [6, 13] and is_equal_approx(b[6], 0.4) and b[0] == 0.0,
			"guess = standard order: triggers analog, other buttons 0 or 1 (%s)" % str(b))
	_check(r[1]["pads"][0]["axes"] == [0.1, 0.2, 0.3, 0.4], "guess: axes in place")
	_check(r[2]["status"][0]["source"] == "user" and _pressed(r[2]) == [0]
			and r[2]["pads"][0]["axes"] == [-0.4, 0.0, 0.0, 0.0], "the player's setup wins: b13 is A, axis 3 inverted is left X (%s)"
			% str(r[2]["pads"][0]))
	_check(r[2]["raw"]["buttons"][13] == 1.0 and r[2]["raw"]["axes"] == [0.1, 0.2, 0.3, 0.4],
			"raw() reads the pad before any layout")
	_check(_pressed(r[3]) == [] and r[3]["pads"][0]["axes"] == [0.0, 0.0, 0.0, 0.0]
			and r[3]["status"][0]["muted"] == true, "muted: the engine reads it released")
	_check(r[4]["status"][0]["source"] == "guess" and _pressed(r[4]) == [6, 13], "setups cleared, unmuted: the guess again")
	var b13 := _pad("Gamepad (Vendor: 1234 Product: 5678)", "", [13], 17, 4)
	var replug := _run(UA_CHROME_LINUX, [{"pads": [b13], "mute": [0, true]}, {"pads": [null]}, {"pads": [b13]}])
	_check(replug.size() == 3 and _pressed(replug[0]) == [] and replug[2]["status"][0]["muted"] == false
			and _pressed(replug[2]) == [13], "a muted pad that leaves its slot: the next one there isn't muted")
	var android := _run(UA_CHROME_ANDROID, [{"pads": [raw]}])
	_check(android.size() == 1 and android[0]["status"][0]["source"] == "android",
			"Chrome on Android: unknown pads already come in standard order, no setup asked")
	var std := _run(UA_CHROME_WINDOWS, [{"pads": [_pad("Xbox 360 Controller (XInput STANDARD GAMEPAD)", "standard", [0], 17, 4)]}])
	_check(std.size() == 1 and std[0]["status"][0]["source"] == "browser" and std[0]["same"][0] == true,
			"a standard pad on Chrome: the browser's own, passed through untouched")
	var bad := _run(UA_CHROME_LINUX, [{"pads": [raw], "layouts_raw": "{not json"}])
	_check(bad.size() == 1 and bad[0]["status"][0]["source"] == "guess", "unreadable setups: ignored")


func _check_sources() -> void:
	var id := "Pad (Vendor: 0001 Product: 0002)"
	var key := id + "||12|10"
	var layout := "lefttrigger:a4,righttrigger:a5~,dpup:-a7,dpdown:+a7,dpleft:a9=0.333,start:b11"
	var ax := func(values: Dictionary) -> Array:
		var a := _zeros(10)
		for i: int in values:
			a[i] = values[i]
		return a
	var b11 := _zeros(12)
	b11[11] = 1.0
	var r := _run(UA_CHROME_LINUX, [
		{"layouts": {key: layout}, "pads": [_pad_values(id, "", _zeros(12), ax.call({}))]},
		{"pads": [_pad_values(id, "", _zeros(12), ax.call({4: -1.0, 5: 1.0}))]},
		{"pads": [_pad_values(id, "", _zeros(12), ax.call({4: 0.0, 5: 0.0, 7: -1.0}))]},
		{"pads": [_pad_values(id, "", b11, ax.call({4: 1.0, 5: -1.0, 7: 0.6, 9: 0.3}))]},
	])
	if not _check(r.size() == 4, "layout syntax scenario: every step ran (%d)" % r.size()):
		return
	var t: Array = r[0]["pads"][0]["buttons"]
	_check(t[6] == 0.0 and t[7] == 0.0, "whole-axis triggers: 0 until the axis first moves, not a half pull (%s)" % str([t[6], t[7]]))
	t = r[1]["pads"][0]["buttons"]
	_check(t[6] == 0.0 and t[7] == 0.0, "resting at -1 (inverted: 1): released")
	t = r[2]["pads"][0]["buttons"]
	_check(is_equal_approx(t[6], 0.5) and is_equal_approx(t[7], 0.5) and _pressed(r[2]) == [6, 7, 12],
			"half pull once moved; -a7 at -1 is D-pad up (%s)" % str(_pressed(r[2])))
	_check(_pressed(r[3]) == [6, 7, 9, 13, 14] and r[3]["pads"][0]["buttons"][7] == 1.0,
			"full pulls (a5~ at -1 too); +a7 is D-pad down; a9=0.333 within 0.1; b11 Start (%s)" % str(_pressed(r[3])))
	# The engine's own web database, moved into the wrapper: an Xbox 360 pad
	# read raw on Linux (Start on b7, triggers on whole axes 2/5, hat on 6/7).
	var x := _run(UA_FIREFOX_LINUX, [{"pads": [_pad("045e-028e-Microsoft X-Box 360 pad", "", [7], 11, 8)]}])
	_check(x.size() == 1 and x[0]["status"][0]["source"] == "known" and _pressed(x[0]) == [9],
			"the engine's database layouts still apply (Xbox 360 raw on Linux: b7 is Start)")
	var hats := _run(UA_CHROME_WINDOWS, [{"pads": [_u2([], 0.0)]}, {"pads": [_u2([], 0.143)]}, {"pads": [_u2([], 0.4286)]},
		{"pads": [_u2([], 0.714)]}, {"pads": [_u2([], 3.2857)]}])
	if hats.size() == 5:
		_check(_pressed(hats[0]) == [] and _pressed(hats[4]) == [], "hat: 0 (no report yet) and past 1 (null state): centered")
		_check(_pressed(hats[1]) == [13] and _pressed(hats[2]) == [13, 14] and _pressed(hats[3]) == [14],
				"hat: down, down-left, left")


## The engine's guid ("<OS><vendor><product>"), so its mapping lines match.
func _check_guid() -> void:
	var cases := [
		[UA_CHROME_WINDOWS, ID_U2_CHROME, "Windows2dc86012"],
		[UA_FIREFOX_LINUX, ID_U2_FIREFOX, "Linux2dc86012"],
		[UA_SAFARI_MAC, "45e-2e0-Xbox Wireless Controller", "MacOSX045e02e0"],
		[UA_CHROME_ANDROID, "Generic pad", "AndroidUnknown"],
		["Mozilla/5.0 (X11; CrOS x86_64 14541.0.0) Chrome/131.0.0.0 Safari/537.36", "Pad", "UnknownUnknown"],
	]
	for c: Array in cases:
		var r := _run(c[0], [{"pads": [_pad(c[1], "", [], 12, 4)]}])
		_check(r.size() == 1 and r[0]["status"][0]["guid"] == c[2], "guid %s (%s)" % [c[2], str(r[0]["status"][0]["guid"]) if r.size() == 1 else "-"])


# --- Firefox on Linux's false "standard" -------------------------------------

## Node harness: a fake navigator, the wrapper, then the pad Godot would sample.
## Arguments: <ua> <axis count> <button count> <analog trigger or "">. Axis i
## reads i / 10 and button i reads i / 100, so the output shows what moved;
## buttons 6/7 stay 0, as digital triggers on Firefox 132's layout.
const NODE_HARNESS := """
const [ua, axes, buttons, trigger] = process.argv.slice(1);
const pad = {id: '2dc8-6012-8BitDo Ultimate 2 Wireless', index: 0, mapping: 'standard', connected: true, timestamp: 1,
	axes: Array.from({length: +axes}, (_, i) => (trigger && i >= 6 ? +trigger : i / 10)),
	buttons: Array.from({length: +buttons}, (_, i) => ({pressed: i > 0, touched: i > 0, value: i == 6 || i == 7 ? 0 : i / 100}))};
const nav = {userAgent: ua, getGamepads: () => [null, pad]};
new Function('navigator', 'window', process.env.SHIM)(nav, {});
const [gap, p] = nav.getGamepads();
console.log(JSON.stringify({gap, same: p === pad, axes: p.axes, buttons: p.buttons.map((b) => b.value), index: p.index, id: p.id}));
"""
const NODE_FRAMES := """
const ua = process.argv[1];
let current = null;
let shrunk = false;
const nav = {userAgent: ua, getGamepads: () => (shrunk ? [] : [current])};
new Function('navigator', 'window', process.env.SHIM)(nav, {});
console.log(JSON.stringify(JSON.parse(process.env.FRAMES).map((f) => {
	const buttons = Array.from({length: 28}, () => ({pressed: false, touched: false, value: 0}));
	buttons[6].value = f.b6;
	buttons[7].value = f.b7;
	shrunk = !!f.shrunk;
	current = f.gone ? null : {id: '2dc8-6012-8BitDo Ultimate 2 Wireless', index: 0, mapping: 'standard', connected: true,
		timestamp: 1, axes: [0, 0, 0, 0, 0, 0, f.rt, f.lt], buttons};
	const p = nav.getGamepads()[0];
	return p ? {rs: [p.axes[2], p.axes[3]], lt: p.buttons[6].value, rt: p.buttons[7].value} : null;
})));
"""


func _check_firefox_shim() -> void:
	var hid := _run_shim(UA_FIREFOX_LINUX, 8, 28)
	_check(hid.get("axes") == [0.0, 0.1, 0.4, 0.5], "HID pad: right stick moves from axes 4/5 to 2/3, four axes left (%s)" % str(hid.get("axes")))
	var b: Array = hid.get("buttons", [])
	_check(b.size() == 28 and is_equal_approx(b[2], 0.03) and is_equal_approx(b[3], 0.02), "HID pad: X and Y swapped back")
	_check(b.size() == 28 and is_equal_approx(b[6], 0.85) and is_equal_approx(b[7], 0.8), "HID pad: LT reads BRAKE (axis 7), RT reads GAS (axis 6), rescaled to 0..1")
	_check(b.size() == 28 and is_equal_approx(b[0], 0.0) and is_equal_approx(b[12], 0.12), "HID pad: the other buttons keep their slot")
	_check(hid.get("gap") == null and hid.get("index") == 0.0 and str(hid.get("id")).begins_with("2dc8-6012-"), "HID pad: empty slots, index and id kept")
	var resting: Array = _run_shim(UA_FIREFOX_LINUX, 8, 28, "-1").get("buttons", [])
	_check(resting.size() == 28 and resting[6] == 0.0 and resting[7] == 0.0, "HID pad: a resting analog trigger (-1) reads 0")
	var unmoved: Array = _run_shim(UA_FIREFOX_LINUX, 8, 28, "0").get("buttons", [])
	_check(unmoved.size() == 28 and unmoved[6] == 0.0 and unmoved[7] == 0.0, "HID pad: a never-moved analog trigger (0) is no half press")
	var half: Array = _run_shim(UA_FIREFOX_LINUX, 8, 28, "-0.5").get("buttons", [])
	_check(half.size() == 28 and is_equal_approx(half[6], 0.25), "HID pad: a quarter pull (-0.5) reads 0.25")
	_check(_run_shim(UA_FIREFOX_LINUX, 8, 4).get("same") == true, "pad with few buttons: untouched, no throw")
	_check(_run_shim(UA_FIREFOX_LINUX, 6, 17).get("same") == true, "Xbox-driver pad (6 axes): already right, untouched")
	_check(_run_shim(UA_CHROME_LINUX, 8, 28).get("same") == true, "Chrome: untouched")
	_check(_run_shim(UA_FIREFOX_ANDROID, 8, 28).get("same") == true, "Firefox on Android: untouched")
	_check(_run_shim(UA_FIREFOX_WINDOWS, 8, 28).get("same") == true, "Firefox on Windows: untouched")
	_check_firefox_stick_on_buttons()
	# A setup on such a pad reads it after the fix (stick on axes 2/3).
	var r := _run(UA_FIREFOX_LINUX, [{"pads": [_pad_values(ID_U2_FIREFOX, "standard", _zeros(28), [0.0, 0.1, 0.2, 0.3, 0.4, 0.5, -1.0, -1.0])]}])
	_check(r.size() == 1 and r[0]["status"][0]["source"] == "firefox" and r[0]["raw"]["axes"] == [0.0, 0.1, 0.4, 0.5],
			"Firefox/Linux HID pad: source firefox, raw() reads the corrected pad")


## Firefox 158: an 8-axis pad's stick sits on buttons 6/7 (0.5 at center, 0
## until first moved), digital LT/RT write those same buttons, and the analog
## triggers stay on axes 6/7 (RT, LT).
func _check_firefox_stick_on_buttons() -> void:
	var f := _frames([_f(-1, -1, 0, 0)])
	_check(f[0]["rs"] == [0.0, 0.0], "158: nothing moved yet: stick centered, not hard left (%s)" % str(f[0]["rs"]))
	f = _frames([_f(-1, -1, 1, 0), _f(-1, -1, 0, 1)])
	_check(f[0]["lt"] == 1.0 and f[1]["rt"] == 1.0, "132: digital triggers on buttons 6/7 still count")

	f = _frames([_f(0, 0, 0, 0), _f(0, 0, 0.75, 0.5), _f(0, 0, 1, 0.5), _f(0, 0, 0.5, 0.75), _f(0, 0, 0.5, 1), _f(0, 0, 0.5, 0.25), _f(0, 0, 0.25, 0.5), _f(0, 0, 0, 0.5)])
	_check(f[1]["rs"] == [0.5, 0.0], "158: stick X comes from button 6 (%s)" % str(f[1]["rs"]))
	_check(f[2]["rs"] == [1.0, 0.0] and f[4]["rs"] == [0.0, 1.0], "158: stick reaches full right and full down")
	_check(f[5]["rs"] == [0.0, -0.5] and f[7]["rs"] == [-1.0, 0.0], "158: stick up and full left")
	_check(f[2]["lt"] == 0.0 and f[4]["rt"] == 0.0, "158: the stick no longer presses LT/RT")

	# The real pad's digital LT can land a sample before its analog axis moves.
	f = _frames([_f(-1, -1, 0.5, 0.5), _f(-1, -1, 1, 0.5), _f(-1, 0.5, 1, 0.5), _f(-1, 1, 1, 0.5), _f(-1, 0.5, 0, 0.5), _f(-1, -1, 0, 0.5)])
	_check(f[1]["rs"] == [0.0, 0.0] and f[2]["rs"] == [0.0, 0.0] and f[5]["rs"] == [0.0, 0.0], "158: digital LT ahead of the analog axis is no flick (%s)" % str(f[1]["rs"]))

	# A flick that lands on the edge between two samples still counts, a moment later.
	f = _frames([_f(-1, -1, 0.5, 0.5), _f(-1, -1, 1, 0.5), _f(-1, -1, 1, 0.5), _f(-1, -1, 1, 0.5)])
	_check(f[1]["rs"] == [0.0, 0.0] and f[3]["rs"] == [1.0, 0.0], "158: a held jump to the edge is accepted (%s)" % str(f[3]["rs"]))

	f = _frames([_f(0, 0, 0.75, 0)])
	_check(f[0]["rs"] == [0.5, 0.0], "158: an axis that never moved stays centered when the other one moves (%s)" % str(f[0]["rs"]))

	# Stick centered, LT pulled: the digital button writes 1 then 0 on the stick's slot.
	f = _frames([_f(0, 0, 0.5, 0.5), _f(0, 0.5, 0.5, 0.5), _f(0, 1, 1, 0.5), _f(0, 0.5, 0, 0.5), _f(0, -1, 0, 0.5), _f(0, -1, 0.5, 0.5)])
	_check(is_equal_approx(f[1]["lt"], 0.75) and f[2]["lt"] == 1.0, "158: LT reads its analog axis (%s)" % str(f[2]))
	_check(f[2]["rs"] == [0.0, 0.0] and f[3]["rs"] == [0.0, 0.0], "158: digital LT press and release don't move the stick")
	_check(f[4]["rs"] == [0.0, 0.0] and f[4]["lt"] == 0.0, "158: trigger released: stick still centered, not stuck left")
	f = _frames([_f(0, 0, 0.5, 0.5), _f(1, 0, 0.5, 1), _f(-1, 0, 0.5, 0), _f(-1, 0, 0.5, 0.5)])
	_check(f[1]["rs"] == [0.0, 0.0] and f[2]["rs"] == [0.0, 0.0] and f[1]["rt"] == 1.0, "158: same for RT on the Y axis")

	# A stick really pushed while a trigger is held still counts.
	f = _frames([_f(0, 0, 0.5, 0.5), _f(0, 0.5, 0.75, 0.5)])
	_check(f[1]["rs"] == [0.5, 0.0] and is_equal_approx(f[1]["lt"], 0.75), "158: stick moves while a trigger is held")

	# Reconnect: no stale state, so an unmoved stick is centered again.
	f = _frames([_f(0, 0, 0.75, 0.5), {"gone": true}, _f(0, 0, 0, 0)])
	_check(f[2]["rs"] == [0.0, 0.0], "158: state cleared when the pad leaves its slot")
	f = _frames([_f(0, 0, 0.75, 0.5), {"shrunk": true}, _f(0, 0, 0, 0)])
	_check(f[2]["rs"] == [0.0, 0.0], "158: state cleared when the gamepad list shrinks (%s)" % str(f[2]["rs"]))


## A sample: RT axis, LT axis, button 6, button 7.
func _f(rt: float, lt: float, b6: float, b7: float) -> Dictionary:
	return {"rt": rt, "lt": lt, "b6": b6, "b7": b7}


## Runs samples through one wrapper instance; each result is the corrected
## right stick and triggers.
func _frames(frames: Array) -> Array:
	OS.set_environment("SHIM", WebPadsJs.source())
	var out: Array = []
	OS.set_environment("FRAMES", JSON.stringify(frames))
	var ok := OS.execute("node", ["-e", NODE_FRAMES, UA_FIREFOX_LINUX], out) == 0
	var parsed: Variant = JSON.parse_string(out[0]) if ok and not out.is_empty() else null
	if parsed is Array and parsed.size() == frames.size():
		return parsed
	_check(false, "node frames ran (%s)" % str(out))
	return frames.map(func(_x: Variant) -> Dictionary: return {"rs": [], "lt": -1.0, "rt": -1.0})


func _run_shim(ua: String, axes: int, buttons: int, trigger_rest := "") -> Dictionary:
	OS.set_environment("SHIM", WebPadsJs.source())
	var out: Array = []
	if OS.execute("node", ["-e", NODE_HARNESS, ua, str(axes), str(buttons), trigger_rest], out) != 0 or out.is_empty():
		_check(false, "node shim ran (%s)" % str(out))
		return {}
	var parsed: Variant = JSON.parse_string(out[0])
	if parsed is Dictionary:
		return parsed
	_check(false, "node shim output parsed (%s)" % str(out))
	return {}


# --- Scenario harness -----------------------------------------------------------

## Each op may set the pads ({id, mapping, buttons: [values], axes}), the
## player's setups ("layouts", or "layouts_raw" text) and mute ([slot, on]),
## then reads: the pads the engine gets, status(), raw(0), and whether each
## pad came back as the same object.
const NODE_SCENARIO := """
const ua = process.argv[1];
let pads = [];
const nav = {userAgent: ua, getGamepads: () => pads};
const win = {};
new Function('navigator', 'window', process.env.SHIM)(nav, win);
const mk = (p) => p && {id: p.id, index: p.index, mapping: p.mapping, connected: true, timestamp: 1,
	buttons: p.buttons.map((v) => ({pressed: v > 0, touched: v > 0, value: v})), axes: p.axes};
console.log(JSON.stringify(JSON.parse(process.env.OPS).map((op) => {
	if (op.pads) pads = op.pads.map(mk);
	if (op.layouts !== undefined) win.dragonPads.set_layouts(JSON.stringify(op.layouts));
	if (op.layouts_raw !== undefined) win.dragonPads.set_layouts(op.layouts_raw);
	if (op.mute) win.dragonPads.mute(op.mute[0], op.mute[1]);
	const got = nav.getGamepads();
	return {pads: got.map((p) => p && {mapping: p.mapping, buttons: p.buttons.map((b) => b.value), axes: p.axes}),
		same: got.map((p, i) => p === pads[i]), status: JSON.parse(win.dragonPads.status()),
		raw: JSON.parse(win.dragonPads.raw(0))};
})));
"""


func _run(ua: String, ops: Array) -> Array:
	OS.set_environment("SHIM", WebPadsJs.source())
	OS.set_environment("OPS", JSON.stringify(ops))
	var out: Array = []
	if OS.execute("node", ["-e", NODE_SCENARIO, ua], out) != 0 or out.is_empty():
		_check(false, "node scenario ran (%s)" % str(out))
		return []
	var parsed: Variant = JSON.parse_string(out[0])
	if parsed is Array:
		return parsed
	_check(false, "node scenario output parsed (%s)" % str(out))
	return []


## A raw pad with `pressed` buttons at 1, axes at 0 except the hat (last).
func _pad(id: String, mapping: String, pressed: Array, buttons: int, axes: int, hat := 0.0) -> Dictionary:
	var b := _zeros(buttons)
	for i: int in pressed:
		b[i] = 1.0
	var a := _zeros(axes)
	if axes == 10:
		a[9] = hat
	return _pad_values(id, mapping, b, a)


func _pad_values(id: String, mapping: String, buttons: Array, axes: Array) -> Dictionary:
	return {"id": id, "index": 0, "mapping": mapping, "buttons": buttons, "axes": axes}


## The 8BitDo Ultimate 2 as Chrome on Windows reads it: 15 buttons, 10 axes.
func _u2(pressed: Array, hat := HAT_CENTER, first_axes: Array = []) -> Dictionary:
	var p := _pad(ID_U2_CHROME, "", pressed, 15, 10, hat)
	for i in first_axes.size():
		p["axes"][i] = first_axes[i]
	return p


func _zeros(n: int) -> Array:
	var a := []
	a.resize(n)
	a.fill(0.0)
	return a


## The standard buttons the engine would read as pressed in a result.
func _pressed(result: Dictionary) -> Array:
	var out := []
	var b: Array = result["pads"][0]["buttons"]
	for i in b.size():
		if b[i] > 0.0:
			out.append(i)
	return out


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond
