class_name LoadingTuning
extends Resource
## The loading curtain between the menus and a match
## (scenes/menus/loading_curtain.gd): timing of the warm-up under it, its
## look, and its text. Presentation only.

@export_group("Timing")
## Shortest time the curtain stays up (s), so a fast load doesn't just flash.
@export var min_visible_sec: float = 0.9
## Exit: the curtain slides up and fades out over this long (s).
@export var exit_sec: float = 0.35
## How far it slides up while leaving (share of the screen height).
@export var exit_lift: float = 0.25
## An offline Restart / Rematch / Retry restarts the match in place, no
## curtain (Game.restart_match): it comes back from black over this long (s).
@export var restart_fade_sec: float = 0.4
## Frames drawn under the curtain once the match is built: shaders and
## pipelines compile on first draw (synchronously on the web renderer).
@export var warmup_min_frames: int = 8
## A frame shorter than this (ms) counts as settled...
@export var warmup_settled_msec: float = 40.0
## ...and this many settled frames in a row end the warm-up.
@export var warmup_settled_frames: int = 4
## Lift the curtain after this many warm-up frames even if they never settle.
@export var warmup_max_frames: int = 240
## Staged first draw (before the settling frames): the match's 3D comes
## back one shader group per frame, more while frames stay under
## warmup_settled_msec (the group count doubles each such frame, up to
## this many), so groups that compile nothing new pass quickly.
@export var staged_max_groups: int = 16
## Share of the SHADERS row's gauge the staged first draw fills (the rest:
## the settling frames).
@export var staged_gauge_share: float = 0.8
## Share of the STAGE row's gauge loading the match scene fills (the rest:
## building the stage, a part per frame).
@export var stage_scene_share: float = 0.3
## Seconds each controls tip stays up.
@export var tip_interval_sec: float = 4.5
## The ki gauge's shown fill chases the real progress at this rate (1/s).
@export var gauge_follow_rate: float = 10.0

@export_group("Look")
## CanvasLayer: above the match HUD (10), pause menu (50) and net overlay (60).
@export var layer: int = 100
@export var matchup_font_size: int = 46
@export var vs_font_size: int = 30
@export var tag_font_size: int = 16
## The matchup line shrinks to fit this share of the screen width.
@export var matchup_max_width: float = 0.92
@export var matchup_separation: int = 22
## A fighter's name stays this dim until its model is loaded.
@export var unlit_alpha: float = 0.25
@export var emblem_size: float = 120.0
## Emblem ring spin (rad/s) at 0% and at 100%: it winds up like a ki charge.
@export var emblem_spin: Vector2 = Vector2(0.4, 7.0)
@export var list_width: float = 640.0
@export var row_separation: int = 4
@export var row_kind_width: float = 120.0
@export var row_mark_size: float = 12.0
## Pulses per second of the row being loaded.
@export var pulse_hz: float = 2.5
@export var gauge_size: Vector2 = Vector2(600, 20)
@export var gauge_segments: int = 7
@export var gauge_gap: float = 5.0
@export var gauge_glow_width: float = 18.0
@export var gauge_glow_alpha: float = 0.35
## Between the "CHARGING KI" label and the gauge (px).
@export var gauge_label_gap: int = 2
## The shown fill jumps to the real one once this close.
@export var gauge_snap: float = 0.002
## Outline width of row marks and gauge cells (px).
@export var line_width: float = 1.5
## Rows not reached yet.
@export var row_pending_alpha: float = 0.4
## Distance of the tip line from the bottom edge (px).
@export var tip_margin: float = 24.0

@export_group("Text")
@export var text_vs: String = "VS"
@export var text_horde: String = "THE HORDE"
@export var text_horde_tag: String = "CPU"
## Between teammates in the matchup line.
@export var text_and: String = "&"
@export var text_tip: String = "TIP"
@export var text_full: String = "FULL POWER!"
@export var text_charging: String = "CHARGING KI"
@export var text_kind_fighter: String = "FIGHTER"
@export var text_kind_horde: String = "HORDE"
@export var text_kind_stage: String = "STAGE"
@export var text_kind_effects: String = "EFFECTS"
@export var text_kind_build: String = "RING"
@export var text_kind_warmup: String = "SHADERS"
@export var text_name_horde: String = "Enemy roster"
@export var text_name_effects: String = "Ki, beams & sparks"
@export var text_name_build: String = "Cameras & HUD"
@export var text_name_warmup: String = "First frames"
## One line per row, picked at random (presentation RNG).
@export var flavor_fighter: PackedStringArray = PackedStringArray([
	"taping fists", "cracking knuckles", "stretching hamstrings",
	"rehearsing the stare-down", "tying the belt twice", "shadowboxing",
	"skipping leg day", "bowing to nobody",
])
@export var flavor_horde: PackedStringArray = PackedStringArray([
	"rounding up the horde", "handing out bandanas", "teaching them to queue",
	"counting heads", "sharpening the grudges",
])
@export var flavor_stage: PackedStringArray = PackedStringArray([
	"sweeping the ring", "chasing off the pigeons", "chalking the circle",
	"tuning the crowd noise", "checking the floor is a floor",
])
@export var flavor_effects: PackedStringArray = PackedStringArray([
	"bottling ki", "aiming the beams", "sharpening the sparks",
	"polishing the auras",
])
@export var flavor_build: PackedStringArray = PackedStringArray([
	"bringing in the fighters", "hanging the health bars", "setting up the cameras",
])
@export var flavor_warmup: PackedStringArray = PackedStringArray([
	"lighting the lanterns", "inking the outlines", "warming up the graphics card",
])
