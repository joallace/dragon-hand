class_name WebPadsJs
extends RefCounted
## The browser side of WebGamepads: a navigator.getGamepads wrapper that
## hands the engine every pad in the W3C "standard" layout, whatever the
## browser reported. Evaluated once on web (WebGamepads.install); tests run
## it under node with a fake navigator (tests/web_gamepad_test).
##
## Each pad's layout, first match wins:
##   user     the player's own setup for this pad (PadSetupScreen), keyed by
##            "<id>|<mapping>|<buttons>|<axes>" (set_layouts)
##   firefox  Firefox on Linux's false "standard" for HID pads, corrected
##            (see FIREFOX below)
##   browser  the browser's own "standard": passed through untouched
##   known    KNOWN: guid ("<OS><vendor><product>", the engine's) + browsers
##   android  Chrome on Android: unknown pads come in standard order (it maps
##            Android keycodes) but aren't flagged standard
##   guess    anything else: the standard order (IDENTITY), and the game
##            asks the player to set the pad up
##
## A layout is an SDL-style mapping without guid and name, targets the W3C
## names ("a" bottom face ... "dpright", "guide", "leftx" ... "righty"),
## sources read from the browser's pad:
##   b3      button 3 (its value)
##   a2      axis 2, whole: a stick axis, or a trigger from -1 (rest) to 1
##           (0 until the axis first moves: some browsers start there)
##   a2~     axis 2 inverted
##   +a6     the positive half of axis 6 (-a6 the negative one)
##   h9.1    a hat switch on axis 9, as Chrome and Firefox on Windows/macOS
##           report one (-1 up, then clockwise in steps of 2/7, past 1 =
##           centered), mask 1 up / 2 right / 4 down / 8 left
##   a9=0.33 axis 9 within 0.1 of 0.33 (a hat that doesn't fit the above)
## Buttons other than the triggers leave as exact 0 or 1: the engine counts
## any non-zero value as a press.
##
## window.dragonPads (all strings in and out, for JavaScriptBridge):
##   status()            JSON, per gamepad slot: null or {index, id, mapping,
##                       guid, key, source, layout, buttons, axes, vendor,
##                       product, muted}
##   raw(slot)           JSON {id, index, mapping, buttons: [values], axes}:
##                       what a layout reads (after the Firefox fix), "null"
##   set_layouts(json)   the player's setups, {key: layout}
##   mute(slot, on)      the engine reads the pad as released (a setup runs)
##
## FIREFOX: Firefox on Linux calls every pad "standard" but fills the slots
## from evdev codes, so a plain HID pad (right stick on ABS_Z/RZ, analog
## triggers on GAS/BRAKE, like an 8BitDo Ultimate 2 over Bluetooth) comes out
## with BTN_X/Y on 3/2 and the stick on axes 4/5 (Firefox 132) or, read as
## analog triggers, on buttons 6/7 (Firefox 158), which digital LT/RT also
## write. Xbox-driver pads (fewer than 8 axes) are already right. Analog
## triggers run -1 (rest) to 1 and read 0 until first moved. A fractional
## value on button 6/7 can only be the stick (0.5 at center, 0 until first
## moved), so it tells the two layouts apart. An exact 0 or 1 there is
## ignored until that axis first moves and again after a trigger pull: it's
## the digital trigger writing over the stick (an 8BitDo Ultimate 2 sends its
## digital release before the analog axis rests). A jump straight to 0 or 1
## must also hold for 3 samples: a digital press may land just before its
## analog axis moves, which then cancels the jump.

## 8BitDo Ultimate 2 Wireless over Bluetooth as raw HID (Chrome and Firefox
## on Windows: button = HID usage - 1, axis = usage - 0x30, hat on axis 9;
## its usages from the Linux evdev capture): A 0, B 1, X 3, Y 4, LB 6, RB 7,
## digital LT/RT 8/9, Select 10, Start 11, Home 12, L3 13, R3 14, right stick
## Z/Rz. The standard-order guess read X as Y and RT as Start.
const ULTIMATE_2_HID := "a:b0,b:b1,x:b3,y:b4,leftshoulder:b6,rightshoulder:b7,lefttrigger:b8," \
	+ "righttrigger:b9,back:b10,start:b11,guide:b12,leftstick:b13,rightstick:b14,dpup:h9.1," \
	+ "dpright:h9.2,dpdown:h9.4,dpleft:h9.8,leftx:a0,lefty:a1,rightx:a2,righty:a5"


## The script to evaluate.
static func source() -> String:
	return _SOURCE.replace("@ULTIMATE_2_HID@", ULTIMATE_2_HID)


const _SOURCE := r"""
(function () {
	"use strict";
	const root = typeof window !== "undefined" ? window : globalThis;
	if (typeof navigator === "undefined" || !navigator.getGamepads || root.dragonPads) {
		return;
	}
	const read = navigator.getGamepads.bind(navigator);
	const ua = String(navigator.userAgent || "");
	// The engine's own OS names (GodotInputGamepads.get_guid), so a guid here is the engine's.
	const OS = ua.indexOf("Android") >= 0 ? "Android" : ua.indexOf("Linux") >= 0 ? "Linux"
		: ua.indexOf("iPhone") >= 0 ? "iOS" : ua.indexOf("Macintosh") >= 0 ? "MacOSX"
		: ua.indexOf("Windows") >= 0 ? "Windows" : "Unknown";
	// Chrome and Firefox on iOS are WebKit underneath (CriOS, FxiOS: "safari").
	const BROWSER = /Firefox\//.test(ua) ? "firefox" : /(Chrome|Chromium)\//.test(ua) ? "chrome"
		: /Safari\//.test(ua) ? "safari" : "other";
	const BUTTONS = ["a", "b", "x", "y", "leftshoulder", "rightshoulder", "lefttrigger", "righttrigger",
		"back", "start", "leftstick", "rightstick", "dpup", "dpdown", "dpleft", "dpright", "guide"];
	const AXES = ["leftx", "lefty", "rightx", "righty"];
	const IDENTITY = BUTTONS.map(function (n, i) { return n + ":b" + i; })
		.concat(AXES.map(function (n, i) { return n + ":a" + i; })).join(",");
	// [guid, browsers it holds for ("" any), layout]
	const KNOWN = [
		["Windows2dc86012", "chrome firefox", "@ULTIMATE_2_HID@"],
		["MacOSX2dc86012", "chrome", "@ULTIMATE_2_HID@"],
		// Godot 4.8's web controller database (core/input/godotcontrollerdb.txt),
		// which the engine applies to these guids itself; every pad leaves here
		// standard, so its layouts move here.
		["Linux20d6a713", "", "a:b1,b:b2,y:b3,x:b0,start:b9,back:b8,leftstick:b10,rightstick:b11,leftshoulder:b4,rightshoulder:b5,dpup:-a5,dpleft:-a4,dpdown:+a5,dpright:+a4,leftx:a0,lefty:a1,rightx:a2,righty:a3,lefttrigger:b6,righttrigger:b7"],
		["Linux046dc216", "", "a:b1,b:b2,y:b3,x:b0,start:b9,back:b8,leftstick:b10,rightstick:b11,leftshoulder:b4,rightshoulder:b5,dpup:-a5,dpleft:-a4,dpdown:+a5,dpright:+a4,leftx:a0,lefty:a1,rightx:a2,righty:a3,lefttrigger:b6,righttrigger:b7"],
		["MacOSX045e02d1", "", "a:b11,b:b12,y:b14,x:b13,start:b4,back:b5,leftstick:b6,rightstick:b7,leftshoulder:b8,rightshoulder:b9,dpup:b0,dpleft:b2,dpdown:b1,dpright:b3,leftx:a0,lefty:a1,rightx:a2,righty:a3,lefttrigger:a4,righttrigger:a5"],
		["MacOSX045e028e", "", "a:b11,b:b12,y:b14,x:b13,start:b4,back:b5,leftstick:b6,rightstick:b7,leftshoulder:b8,rightshoulder:b9,dpup:b0,dpleft:b2,dpdown:b1,dpright:b3,leftx:a0,lefty:a1,rightx:a2,righty:a3,lefttrigger:a4,righttrigger:a5"],
		["MacOSX045e0b12", "", "a:b11,b:b12,y:b14,x:b13,start:b4,back:b5,leftstick:b6,rightstick:b7,leftshoulder:b8,rightshoulder:b9,dpup:b0,dpleft:b2,dpdown:b1,dpright:b3,leftx:a0,lefty:a1,rightx:a2,righty:a3,lefttrigger:a4,righttrigger:a5"],
		["MacOSX045e02ea", "", "a:b11,b:b12,y:b14,x:b13,start:b4,back:b5,leftstick:b6,rightstick:b7,leftshoulder:b8,rightshoulder:b9,dpup:b0,dpleft:b2,dpdown:b1,dpright:b3,leftx:a0,lefty:a1,rightx:a2,righty:a3,lefttrigger:a4,righttrigger:a5"],
		["MacOSX24c6581a", "", "a:b11,b:b12,y:b14,x:b13,start:b4,back:b5,leftstick:b6,rightstick:b7,leftshoulder:b8,rightshoulder:b9,dpup:b0,dpleft:b2,dpdown:b1,dpright:b3,leftx:a0,lefty:a1,rightx:a2,righty:a3,lefttrigger:a4,righttrigger:a5"],
		["Linux054c05c4", "", "a:b0,b:b1,y:b2,x:b3,start:b9,back:b8,leftstick:b11,rightstick:b12,leftshoulder:b4,rightshoulder:b5,dpup:-a7,dpleft:-a6,dpdown:+a7,dpright:+a6,leftx:a0,lefty:a1,rightx:a3,righty:a4,lefttrigger:a2,righttrigger:a5"],
		["Linux15320a14", "", "a:b0,b:b1,y:b3,x:b2,start:b7,back:b6,leftstick:b9,rightstick:b10,leftshoulder:b4,rightshoulder:b5,dpup:-a7,dpleft:-a6,dpdown:+a7,dpright:+a6,leftx:a0,lefty:a1,rightx:a3,righty:a4,lefttrigger:a2,righttrigger:a5"],
		["Linux054c0268", "", "a:b0,b:b1,y:b2,x:b3,start:b9,guide:b10,back:b8,leftstick:b11,rightstick:b12,leftshoulder:b4,rightshoulder:b5,dpup:b13,dpleft:b15,dpdown:b14,dpright:b16,leftx:a0,lefty:a1,rightx:a3,righty:a4,lefttrigger:a2,righttrigger:a5"],
		["Linux18d19400", "", "a:b0,b:b1,y:b3,x:b2,start:b7,back:b6,leftstick:b9,rightstick:b10,leftshoulder:b4,rightshoulder:b5,dpup:-a7,dpleft:-a6,dpdown:+a7,dpright:+a6,leftx:a0,lefty:a1,rightx:a2,righty:a3,lefttrigger:a5,righttrigger:a4"],
		["MacOSX0e8f3013", "", "a:b2,b:b1,y:b0,x:b3,start:b9,back:b8,leftshoulder:b6,rightshoulder:b7,dpup:-a4,dpleft:-a3,dpdown:+a4,dpright:+a3"],
		["Linux0e8f3013", "", "a:b2,b:b1,y:b0,x:b3,start:b9,back:b8,leftshoulder:b6,rightshoulder:b7,dpup:-a1,dpleft:-a0,dpdown:+a1,dpright:+a0"],
		["Windows0e8f3013", "", "a:b2,b:b1,y:b0,x:b3,start:b9,back:b8,leftshoulder:b6,rightshoulder:b7,dpup:-a1,dpleft:-a0,dpdown:+a1,dpright:+a0"],
		["Linux05832060", "", "a:b1,b:b0,y:b2,x:b3,start:b7,back:b6,leftshoulder:b4,rightshoulder:b5,dpup:-a1,dpleft:-a0,dpdown:+a1,dpright:+a0"],
		["MacOSX05832060", "", "a:b1,b:b0,y:b2,x:b3,start:b7,back:b6,leftshoulder:b4,rightshoulder:b5,dpup:-a1,dpleft:-a0,dpdown:+a1,dpright:+a0"],
		["Linux044fb315", "", "a:b0,b:b2,y:b3,x:b1,start:b9,back:b8,leftstick:b10,rightstick:b11,leftshoulder:b4,rightshoulder:b6,dpup:-a5,dpleft:-a4,dpdown:+a5,dpright:+a4,leftx:a0,lefty:a1,rightx:a2,righty:a3,lefttrigger:b5,righttrigger:b7"],
		["Linux24c6581a", "", "a:b0,b:b1,y:b3,x:b2,start:b7,guide:b8,back:b6,leftstick:b9,rightstick:b10,leftshoulder:b4,rightshoulder:b5,dpup:-a7,dpleft:-a6,dpdown:+a7,dpright:+a6,leftx:a0,lefty:a1,rightx:a3,righty:a4,lefttrigger:a2,righttrigger:a5"],
		["Linux045e02d1", "", "a:b0,b:b1,y:b3,x:b2,start:b7,guide:b8,back:b6,leftstick:b9,rightstick:b10,leftshoulder:b4,rightshoulder:b5,dpup:-a7,dpleft:-a6,dpdown:+a7,dpright:+a6,leftx:a0,lefty:a1,rightx:a3,righty:a4,lefttrigger:a2,righttrigger:a5"],
		["Linux045e0b12", "", "a:b0,b:b1,y:b3,x:b2,start:b7,guide:b8,back:b6,leftstick:b9,rightstick:b10,leftshoulder:b4,rightshoulder:b5,dpup:-a7,dpleft:-a6,dpdown:+a7,dpright:+a6,leftx:a0,lefty:a1,rightx:a3,righty:a4,lefttrigger:a2,righttrigger:a5"],
		["Linux045e02ea", "", "a:b0,b:b1,y:b3,x:b2,start:b7,guide:b8,back:b6,leftstick:b9,rightstick:b10,leftshoulder:b4,rightshoulder:b5,dpup:-a7,dpleft:-a6,dpdown:+a7,dpright:+a6,leftx:a0,lefty:a1,rightx:a3,righty:a4,lefttrigger:a2,righttrigger:a5"],
		["Linux045e028e", "", "a:b0,b:b1,y:b3,x:b2,start:b7,guide:b8,back:b6,leftstick:b9,rightstick:b10,leftshoulder:b4,rightshoulder:b5,dpup:-a7,dpleft:-a6,dpdown:+a7,dpright:+a6,leftx:a0,lefty:a1,rightx:a3,righty:a4,lefttrigger:a2,righttrigger:a5"],
		["Linux0e6f0301", "", "a:b0,b:b1,y:b3,x:b2,start:b7,guide:b8,back:b6,leftstick:b9,rightstick:b10,leftshoulder:b4,rightshoulder:b5,dpup:-a7,dpleft:-a6,dpdown:+a7,dpright:+a6,leftx:a0,lefty:a1,rightx:a3,righty:a4,lefttrigger:a2,righttrigger:a5"],
		["Linux0e8f0003", "", "a:b2,b:b1,back:b8,dpdown:+a5,dpleft:-a4,dpright:+a4,dpup:-a5,leftshoulder:b4,leftstick:b10,lefttrigger:b6,leftx:a0,lefty:a1,rightshoulder:b5,rightstick:b11,righttrigger:b7,rightx:a2,righty:a3,start:b9,x:b3,y:b0"],
	];
	const HAT_MASKS = [1, 3, 2, 6, 4, 12, 8, 9];

	let user = {};
	let epoch = 0;
	const states = [];
	const muted = {};

	const parse_source = function (s) {
		let m = /^b(\d+)$/.exec(s);
		if (m) {
			return {t: "b", i: +m[1]};
		}
		m = /^([+-]?)a(\d+)(~?)$/.exec(s);
		if (m) {
			return {t: "a", i: +m[2], half: m[1] === "+" ? 1 : m[1] === "-" ? -1 : 0, invert: m[3] === "~"};
		}
		m = /^h(\d+)\.(\d+)$/.exec(s);
		if (m) {
			return {t: "h", i: +m[1], mask: +m[2]};
		}
		m = /^a(\d+)=(-?\d+(?:\.\d+)?)$/.exec(s);
		if (m) {
			return {t: "v", i: +m[1], v: +m[2]};
		}
		return null;
	};
	const parse = function (text) {
		const layout = {buttons: BUTTONS.map(function () { return null; }), axes: AXES.map(function () { return null; })};
		String(text).split(",").forEach(function (part) {
			const kv = part.split(":");
			if (kv.length !== 2) {
				return;
			}
			const src = parse_source(kv[1].trim());
			const b = BUTTONS.indexOf(kv[0].trim());
			const a = AXES.indexOf(kv[0].trim());
			if (src && b >= 0) {
				layout.buttons[b] = src;
			} else if (src && a >= 0) {
				layout.axes[a] = src;
			}
		});
		return layout;
	};
	// The engine's vendor/product parsing: Chrome "(Vendor: 2dc8 Product: 6012)",
	// Firefox and Safari "2dc8-6012-Name" (Safari drops leading zeros).
	const ids = function (id) {
		const m = /vendor: ([0-9a-f]{4}) product: ([0-9a-f]{4})/i.exec(id) || /^([0-9a-f]+)-([0-9a-f]+)-/i.exec(id);
		return m ? [m[1].padStart(4, "0"), m[2].padStart(4, "0")] : null;
	};
	const guid_of = function (pad) {
		if (pad.mapping) {
			return pad.mapping;
		}
		const vp = ids(String(pad.id));
		return vp ? OS + vp[0] + vp[1] : OS + "Unknown";
	};
	const firefox_hid = function (pad) {
		return BROWSER === "firefox" && OS === "Linux" && pad.mapping === "standard"
			&& pad.axes.length >= 8 && pad.buttons.length >= 8;
	};
	const resolve = function (pad, s) {
		if (typeof user[s.key] === "string" && user[s.key] !== "") {
			return ["user", user[s.key]];
		}
		if (pad.mapping === "standard") {
			return [s.fix ? "firefox" : "browser", ""];
		}
		const guid = s.guid.toLowerCase();
		for (let k = 0; k < KNOWN.length; k++) {
			if (KNOWN[k][0].toLowerCase() === guid && (KNOWN[k][1] === "" || KNOWN[k][1].split(" ").indexOf(BROWSER) >= 0)) {
				return ["known", KNOWN[k][2]];
			}
		}
		if (OS === "Android" && BROWSER === "chrome") {
			return ["android", IDENTITY];
		}
		return ["guess", IDENTITY];
	};
	const fix_state = function () {
		return {on_buttons: false, stick: [0, 0], ignore: [true, true], jump: [0, 0]};
	};
	const state_of = function (pad, slot) {
		const key = pad.id + "|" + pad.mapping + "|" + pad.buttons.length + "|" + pad.axes.length;
		let s = states[slot];
		if (!s || s.key !== key) {
			s = states[slot] = {key: key, guid: guid_of(pad), fix: firefox_hid(pad) ? fix_state() : null,
				moved: {}, epoch: -1, base: null};
		}
		if (s.epoch !== epoch) {
			const r = resolve(pad, s);
			s.epoch = epoch;
			s.source = r[0];
			s.text = r[1];
			s.layout = r[1] ? parse(r[1]) : null;
		}
		return s;
	};

	// FIREFOX (see the class doc).
	const trigger = function (digital, axis) {
		const value = Math.max(digital, axis === 0 ? 0 : (axis + 1) / 2);
		return {pressed: value > 0, touched: value > 0, value: value};
	};
	const fractional = function (button) {
		return button.value !== 0 && button.value !== 1;
	};
	const track_stick = function (f, i, value, trigger_axis) {
		const exact = value === 0 || value === 1;
		if (trigger_axis !== 0 && trigger_axis > -1) {
			f.ignore[i] = true;
		} else if (!exact) {
			f.ignore[i] = false;
		}
		const jump = Math.abs(value * 2 - 1 - f.stick[i]) > 0.5;
		f.jump[i] = exact && jump && !f.ignore[i] ? f.jump[i] + 1 : 0;
		if (!exact || (!f.ignore[i] && (!jump || f.jump[i] >= 3))) {
			f.stick[i] = value * 2 - 1;
		}
	};
	const firefox_fix = function (pad, f) {
		const a = pad.axes;
		const b = Array.from(pad.buttons);
		f.on_buttons = f.on_buttons || fractional(b[6]) || fractional(b[7]);
		if (f.on_buttons) {
			track_stick(f, 0, b[6].value, a[7]);
			track_stick(f, 1, b[7].value, a[6]);
		}
		const digital = f.on_buttons ? [0, 0] : [b[6].value, b[7].value];
		const x = b[3];
		b[3] = b[2];
		b[2] = x;
		b[6] = trigger(digital[0], a[7]);
		b[7] = trigger(digital[1], a[6]);
		return {id: pad.id, index: pad.index, mapping: pad.mapping, connected: pad.connected, timestamp: pad.timestamp,
			axes: [a[0], a[1], f.on_buttons ? f.stick[0] : a[4], f.on_buttons ? f.stick[1] : a[5]], buttons: b};
	};

	const hat = function (v) {
		// 0: no report yet (never a hat position); past 1: centered.
		return v === 0 || !(v >= -1.05 && v <= 1.05) ? 0 : HAT_MASKS[Math.round((v + 1) * 3.5) & 7];
	};
	const button_value = function (b) {
		if (b === undefined || b === null) {
			return 0;
		}
		const v = typeof b === "number" ? b : +b.value;
		return isNaN(v) ? 0 : v;
	};
	const read_source = function (src, pad, s) {
		if (!src) {
			return 0;
		}
		if (src.t === "b") {
			return button_value(pad.buttons[src.i]);
		}
		const v = pad.axes[src.i];
		if (typeof v !== "number" || isNaN(v)) {
			return 0;
		}
		if (src.t === "h") {
			return hat(v) & src.mask ? 1 : 0;
		}
		if (src.t === "v") {
			return Math.abs(v - src.v) <= 0.1 ? 1 : 0;
		}
		const x = src.invert ? -v : v;
		if (src.half !== 0) {
			return Math.max(0, x * src.half);
		}
		if (x !== 0) {
			s.moved[src.i] = true;
		}
		return s.moved[src.i] ? (x + 1) / 2 : 0;
	};
	const read_axis = function (src, pad) {
		if (!src || src.t !== "a") {
			return 0;
		}
		const v = pad.axes[src.i];
		if (typeof v !== "number" || isNaN(v)) {
			return 0;
		}
		return src.invert ? -v : v;
	};
	const standard = function (pad, buttons, axes) {
		return {id: pad.id, index: pad.index, mapping: "standard", connected: pad.connected, timestamp: pad.timestamp,
			axes: axes, buttons: buttons.map(function (v) { return {pressed: v >= 0.5, touched: v > 0, value: v}; })};
	};
	const remap = function (pad, s) {
		const buttons = s.layout.buttons.map(function (src, i) {
			const v = Math.min(1, Math.max(0, read_source(src, pad, s)));
			return i === 6 || i === 7 ? v : (v >= 0.5 ? 1 : 0);
		});
		return standard(pad, buttons, s.layout.axes.map(function (src) { return read_axis(src, pad); }));
	};
	const silent = function (pad) {
		return standard(pad, BUTTONS.map(function () { return 0; }), [0, 0, 0, 0]);
	};
	const values = function (pad) {
		return {id: pad.id, index: pad.index, mapping: pad.mapping,
			buttons: Array.from(pad.buttons, button_value), axes: Array.from(pad.axes)};
	};

	navigator.getGamepads = function () {
		const pads = Array.from(read() || []);
		states.length = Math.min(states.length, pads.length);
		for (const slot in muted) {
			if (!pads[slot]) {
				delete muted[slot];  // its pad left: the next one there starts unmuted
			}
		}
		return pads.map(function (pad, slot) {
			if (!pad) {
				states[slot] = undefined;
				return pad;
			}
			const s = state_of(pad, slot);
			const base = s.fix ? (s.base = firefox_fix(pad, s.fix)) : pad;
			if (muted[slot]) {
				return silent(base);
			}
			return s.layout ? remap(base, s) : base;
		});
	};

	root.dragonPads = {
		os: OS,
		browser: BROWSER,
		set_layouts: function (json) {
			let parsed = null;
			try {
				parsed = JSON.parse(json);
			} catch (e) {
				parsed = null;
			}
			user = parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed : {};
			epoch++;
		},
		status: function () {
			return JSON.stringify(Array.from(read() || [], function (pad, slot) {
				if (!pad) {
					return null;
				}
				const s = state_of(pad, slot);
				const vp = ids(String(pad.id));
				return {index: pad.index, id: pad.id, mapping: pad.mapping, guid: s.guid, key: s.key,
					source: s.source, layout: s.text, buttons: pad.buttons.length, axes: pad.axes.length,
					vendor: vp ? vp[0] : "", product: vp ? vp[1] : "", muted: !!muted[slot]};
			}));
		},
		raw: function (slot) {
			const pad = Array.from(read() || [])[slot];
			if (!pad) {
				return "null";
			}
			const s = state_of(pad, slot);
			return JSON.stringify(values(s.fix ? s.base || firefox_fix(pad, fix_state()) : pad));
		},
		mute: function (slot, on) {
			if (on) {
				muted[slot] = true;
			} else {
				delete muted[slot];
			}
		},
	};
})();
"""
