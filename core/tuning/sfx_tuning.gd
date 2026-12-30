class_name SfxTuning
extends Resource
## Sound effects mix (presentation only). Edit data/tuning/sfx.tres.
## Sounds themselves are sfxr files: data/sfx/*.sfs -> assets/sfx/*.wav via
## tools/generate_sfx.gd (the ringside crowd: generate_crowd_sfx.gd). Volumes in dB, times in seconds.

@export_group("Mix")
@export var enabled: bool = true
## Bus for gameplay sounds; menu sounds (ui_sounds) go to ui_bus. Both feed
## Master. The player's volumes per bus live in user://audio.cfg
## (AudioSettings); the buses are in res://default_bus_layout.tres.
@export var bus: StringName = &"SFX"
@export var ui_bus: StringName = &"UI"
## Sounds routed to ui_bus: names starting with ui_sound_prefix plus these.
@export var ui_sound_prefix: String = "ui_"
@export var ui_sounds: Array[StringName] = [&"pause"]
@export var master_volume_db: float = -6.0
## Per-sound offset added to master_volume_db (sound name -> dB). Unlisted
## sounds play at 0 dB offset.
@export var volume_db: Dictionary[StringName, float] = {
	&"hit_light": 0.0,
	&"hit_heavy": 1.0,
	&"hit_block": -3.0,
	&"ki_guard": -3.0,
	&"push_off": -2.0,
	&"throw": -2.0,
	&"taunt": -5.0,
	&"taunt_done": -4.0,
	&"ground_bounce": 0.0,
	&"swing_light": -9.0,
	&"swing_heavy": -7.0,
	&"dodge": -6.0,
	&"dash": -8.0,
	&"jump": -8.0,
	&"ki_charge_loop": -10.0,
	&"ki_charge_start": -4.0,
	&"beam_fire": -2.0,
	&"ko": 2.0,
	# Results stings: filtered saws, ~6 dB under match_win's RMS at the same
	# peak; a little up to sit over the menu music.
	&"results_victory": 3.0,
	&"results_defeat": 2.0,
	&"timer_tick": -6.0,
	&"ui_move": -8.0,
	&"ui_confirm": -4.0,
	&"ui_back": -5.0,
	&"ui_start": -2.0,
	# The choir when a general's power is taken: over everything.
	&"ui_power_chosen": 4.0,
	&"step_stone": -14.0,
	&"step_sand": -13.0,
	&"step_wood": -13.0,
	&"land_stone": -7.0,
	&"land_sand": -6.0,
	&"land_wood": -6.0,
	&"body_fall": -2.0,
	&"wakeup": -8.0,
	# The ringside crowd stays behind the fight.
	&"crowd_cheer": -9.0,
	&"crowd_groan": -10.0,
	&"crowd_roar": -5.0,
	&"crowd_applause": -5.0,
	&"crowd_mumble": -18.0,
	&"crowd_cough": -18.0,
	&"crowd_clap": -16.0,
}
## Simultaneous one-shot voices, centred and panned (Sfx.play_panned) each;
## the oldest is cut when all are busy.
@export var voices: int = 16

@export_group("Player volume")
## Settings > Audio sliders: default and step, in percent (0 = muted).
@export var default_volume_percent: int = 100
@export var volume_step_percent: int = 5

@export_group("Variation")
## Random +- pitch scale on gameplay one-shots so repeats don't sound robotic.
@export var pitch_jitter: float = 0.05
## Hit pitch rises this much per combo hit, up to combo_pitch_max.
@export var combo_pitch_step: float = 0.015
@export var combo_pitch_max: float = 0.25

@export_group("Position")
## Fighters' sounds come from where they stand, for a screen with a single
## view (split screen hears everything centred). Pan of a sound straight to
## the camera's side, 0 = always centred .. 1 = one ear only.
@export_range(0.0, 1.0) var pan_max: float = 0.6
## Meters from the camera: full volume up to pos_near_distance (past where
## the camera ever sits from its own fighter), pos_far_db from
## pos_far_distance on.
@export var pos_near_distance: float = 10.0
@export var pos_far_distance: float = 30.0
@export var pos_far_db: float = -6.0

@export_group("Footsteps")
## The floor each stage (ArenaCatalog id) sounds like: walk footsteps play
## step_<surface>, landing on the feet land_<surface>. Unlisted stages use
## default_surface. Every surface needs both sounds in data/sfx/.
@export var arena_surfaces: Dictionary[StringName, StringName] = {
	&"default": &"stone",
	&"beach_bar": &"sand",
	&"times_square": &"stone",
	&"great_wall": &"stone",
	&"eiffel_tower": &"wood",
	&"cristo_redentor": &"stone",
	&"taj_mahal": &"stone",
	&"giza": &"sand",
	&"dragon_hq": &"stone",
}
@export var default_surface: StringName = &"stone"
## How heavy each character (CharacterDef.id) sounds on its feet: footsteps,
## landings and body falls shift by Vector2(semitones, dB). Unlisted = 0.
@export var footstep_weight: Dictionary[StringName, Vector2] = {
	&"brawler": Vector2(0.0, 0.0),
	&"titan": Vector2(-2.5, 1.5),
	&"bulk": Vector2(-3.5, 2.0),
	&"sprite": Vector2(3.0, -3.0),
}
## Footstep budget, all fighters together (a token bucket): on average at
## most footstep_max_per_second, footstep_burst at once (two fighters
## stepping together both sound; a 1v1 never runs out). A full co-op field
## walking would otherwise play dozens a second, and each Sfx.play costs
## ~1 ms on web (docs/web_performance.md). Steps over budget are dropped.
@export var footstep_max_per_second: float = 16.0
@export var footstep_burst: float = 3.0

@export_group("Loops")
@export var loop_fade_out: float = 0.12

@export_group("Crowd")
## Seconds before the ringside crowd (CrowdSfx) makes the same sound again:
## two reactions at once may share one (Tuning.anim.spectator_react_gap paces
## the reactions themselves).
@export var crowd_react_gap: float = 1.0
## Seconds of quiet (range) before somebody waiting mumbles, coughs or claps.
@export var crowd_idle_gap: Vector2 = Vector2(4.0, 9.0)

@export_group("Timer")
## Tick each second while the round timer is at or below this (0 = never).
@export var timer_warning_seconds: int = 5
