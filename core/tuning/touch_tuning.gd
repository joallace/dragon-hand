class_name TouchTuning
extends Resource
## On-screen touch controls (TouchControls overlay, TouchGestures): the
## "Arc" layout, the gesture thresholds and the look. Presentation and
## device input only; the sim never reads it.
##
## Lengths are in u: 1/100 of the screen's shorter side (landscape: its
## height, portrait: its width), so a button keeps a thumb's size on any
## screen and in either orientation.

@export_group("Gestures")
## A button's hit circle is this much bigger than the one drawn.
@export_range(1.0, 2.0) var hit_slop: float = 1.1
## Floating stick dead zone, as a fraction of its radius.
@export_range(0.0, 0.9) var stick_deadzone: float = 0.15
## The stick's centre keeps this far (u) from the screen's left edge: the
## phone's own edge swipe (iPhone back gesture) lives there.
@export_range(0.0, 20.0) var stick_edge_margin: float = 3.0
## Rim dash: the thumb pushed this many radii from the stick's centre...
@export_range(1.0, 3.0) var rim_dash_reach: float = 1.45
## ...within this cosine of straight up (toward the target) dashes once;
## coming back inside the rim re-arms it.
@export_range(0.0, 1.0) var rim_dash_cone: float = 0.77
## A swipe in open space fires a dodge the moment it travels this far (u)...
@export_range(1.0, 30.0) var swipe_distance: float = 6.0
## ...within this many seconds. Keep moving to chain the next one.
@export_range(0.05, 1.0) var swipe_window: float = 0.25
## A tap moves less than this (u) between down and up (enemy lock; menu
## rows step on a tap, a longer slide is a scroll).
@export_range(0.5, 20.0) var tap_travel: float = 3.0
## On the stick's side a touch on an enemy is the stick; lifted within
## this many seconds without travelling it is a lock tap too.
@export_range(0.05, 1.0) var stick_tap_seconds: float = 0.25
## Hit radius (u) around an enemy's chest on screen for the lock tap.
@export_range(1.0, 40.0) var enemy_tap_radius: float = 12.0
## Height (m) above an enemy's feet that the lock tap aims at.
@export_range(0.0, 3.0) var enemy_tap_height: float = 1.0
## Landscape: the top band (fraction of the height, the HUD) starts no
## stick and no swipe; enemy taps and the chips still work there.
@export_range(0.0, 0.5) var landscape_top_band: float = 0.17

@export_group("Portrait")
## The screen counts as portrait when height / width is above this.
@export_range(0.5, 2.0) var portrait_aspect: float = 1.0
## Deck: the HUD's strip on top, the fight's band under it. Canvas units,
## not u: the match HUD keeps its own size (its bars end about here).
@export_range(0.0, 400.0) var portrait_hud_strip: float = 112.0
## The controls' panel at the bottom (u; the deck in Deck mode, the
## transparent area the controls sit in in Overlay mode)...
@export_range(40.0, 140.0) var portrait_deck_height: float = 90.0
## ...never taller than this fraction of the screen.
@export_range(0.2, 0.8) var portrait_deck_max_fraction: float = 0.45

@export_group("Layout")
## One entry per control: "id" (an InputFrame.Btn name, "STICK" or "SWIPE":
## the dodge hint), "a" anchor ("bl", "br", "tl", "tr", "tc", "bc": the
## sides x / y count from), "x" / "y" (u from those sides to the centre;
## "c" anchors centre horizontally), "s" diameter (u), "label", and flags:
## "big" (the resting thumb's button), "latch" (stays held while the same
## thumb slides on: Guard, Ki), "chip" (small, over the fight), "ring" (its
## ring is the ki gauge). Landscape: placed on the whole screen.
@export var landscape: Array[Dictionary] = [
	{"id": "STICK", "a": "bl", "x": 24.0, "y": 26.0, "s": 30.0},
	{"id": "SWIPE", "a": "br", "x": 22.0, "y": 66.0, "s": 22.0},
	{"id": "LIGHT", "a": "br", "x": 17.0, "y": 19.0, "s": 22.0, "label": "Light", "big": true},
	{"id": "GUARD", "a": "br", "x": 40.0, "y": 15.0, "s": 17.0, "label": "Guard", "latch": true},
	{"id": "HEAVY", "a": "br", "x": 34.0, "y": 37.0, "s": 17.0, "label": "Heavy"},
	{"id": "JUMP", "a": "br", "x": 15.0, "y": 42.0, "s": 14.0, "label": "Jump"},
	{"id": "CHARGE", "a": "br", "x": 53.0, "y": 33.0, "s": 15.0, "label": "Ki", "latch": true},
	{"id": "SPECIAL", "a": "br", "x": 41.0, "y": 56.0, "s": 16.0, "label": "Special", "ring": true},
	{"id": "THROW", "a": "br", "x": 61.0, "y": 13.0, "s": 13.0, "label": "Throw"},
	{"id": "TARGET", "a": "tr", "x": 8.0, "y": 22.0, "s": 12.0, "label": "Target", "chip": true},
	{"id": "TAUNT", "a": "tr", "x": 36.0, "y": 22.0, "s": 11.0, "label": "Taunt", "chip": true},
	{"id": "PAUSE", "a": "tc", "x": 0.0, "y": 19.0, "s": 9.0, "label": "II", "chip": true},
]
## Portrait: like landscape, placed on the deck (the panel at the bottom),
## or with "box": "view" on the fight's band above it.
@export var portrait: Array[Dictionary] = [
	{"id": "STICK", "a": "bl", "x": 24.0, "y": 30.0, "s": 30.0},
	{"id": "SWIPE", "a": "br", "x": 20.0, "y": 20.0, "s": 18.0, "box": "view"},
	{"id": "LIGHT", "a": "br", "x": 17.0, "y": 20.0, "s": 20.0, "label": "Light", "big": true},
	{"id": "GUARD", "a": "br", "x": 38.0, "y": 16.0, "s": 15.0, "label": "Guard", "latch": true},
	{"id": "HEAVY", "a": "br", "x": 33.0, "y": 38.0, "s": 16.0, "label": "Heavy"},
	{"id": "JUMP", "a": "br", "x": 12.0, "y": 44.0, "s": 13.0, "label": "Jump"},
	{"id": "CHARGE", "a": "br", "x": 40.0, "y": 60.0, "s": 14.0, "label": "Ki", "latch": true},
	{"id": "SPECIAL", "a": "br", "x": 20.0, "y": 66.0, "s": 15.0, "label": "Special", "ring": true},
	{"id": "THROW", "a": "br", "x": 12.0, "y": 84.0, "s": 12.0, "label": "Throw"},
	{"id": "TARGET", "a": "tr", "x": 8.0, "y": 8.0, "s": 11.0, "label": "Target", "chip": true, "box": "view"},
	{"id": "TAUNT", "a": "bl", "x": 8.0, "y": 8.0, "s": 11.0, "label": "Taunt", "chip": true, "box": "view"},
	{"id": "PAUSE", "a": "tc", "x": 0.0, "y": 6.0, "s": 9.0, "label": "II", "chip": true, "box": "view"},
]

## Heavy's label while a press would fire a ki blast instead of striking
## (Fighter.heavy_fires_blast: out of close range, ki to pay).
@export var heavy_blast_label: String = "Blast"

@export_group("Look")
@export var fill_color: Color = Color(0.043, 0.078, 0.071, 0.52)
@export var chip_fill_color: Color = Color(0.043, 0.078, 0.071, 0.72)
@export var border_color: Color = Color(0.929, 0.902, 0.839, 0.62)
## The big button's and the latches' rims.
@export var accent_color: Color = Color(0.961, 0.847, 0.541, 0.9)
@export var pressed_color: Color = Color(0.914, 0.725, 0.286, 1.0)
@export var text_color: Color = Color(0.929, 0.902, 0.839, 1.0)
@export var pressed_text_color: Color = Color(0.043, 0.078, 0.071, 1.0)
## The ki ring of Special: filled part, empty part.
@export var ring_color: Color = Color(0.914, 0.725, 0.286, 1.0)
@export var ring_empty_color: Color = Color(0.929, 0.902, 0.839, 0.16)
@export var stick_knob_color: Color = Color(0.929, 0.902, 0.839, 0.88)
@export var hint_color: Color = Color(1.0, 1.0, 1.0, 0.55)
## Deck mode: the controls' panel and the HUD's strip.
@export var deck_color: Color = Color(0.067, 0.133, 0.11, 1.0)
@export var deck_edge_color: Color = Color(0.02, 0.039, 0.035, 1.0)
## Rim width (u), the ring's width (u), label size (fraction of a
## button's diameter, chips use chip_font_scale).
@export_range(0.1, 3.0) var border_width: float = 0.55
@export_range(0.1, 4.0) var ring_width: float = 1.2
@export_range(0.05, 0.5) var font_scale: float = 0.2
@export_range(0.05, 0.5) var chip_font_scale: float = 0.22
## The idle floating stick is drawn this faint at its home.
@export_range(0.0, 1.0) var stick_idle_alpha: float = 0.6
## Seconds the dodge hint / a rim dash / an enemy lock stay lit.
@export_range(0.0, 2.0) var flash_seconds: float = 0.25
## The dodge hint fades out after this many swipes (0: never shown).
@export_range(0, 100) var hint_swipes: int = 12
## Its words: size (x chip_font_scale of the ring's diameter) and how far
## up / down "duck" and "backflip" sit (fraction of the ring's radius).
@export_range(0.1, 1.0) var hint_font_scale: float = 0.5
@export_range(0.2, 1.0) var hint_word_reach: float = 0.64
## The camera mode badge (lock-on / free roam) sits this far (u) left of
## the Target chip.
@export_range(0.0, 10.0) var mode_badge_gap: float = 1.5

@export_group("Menus")
## TouchUi's Back button (canvas units): its corner gap and least size (a
## thumb's target).
@export var back_margin: Vector2 = Vector2(14.0, 12.0)
@export var back_min_size: Vector2 = Vector2(128.0, 60.0)
@export_range(8, 64) var back_font_size: int = 26

@export_group("Haptics")
## Vibration (ms; 0 = off) on a button press and on a perfect dodge
## (Android browsers; iPhone Safari has none).
@export_range(0, 200) var vibrate_press_ms: int = 10
@export_range(0, 400) var vibrate_perfect_dodge_ms: int = 40
