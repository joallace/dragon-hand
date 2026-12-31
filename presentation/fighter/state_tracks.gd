class_name StateTracks
extends RefCounted
## Keyframed non-attack states (presentation only): like MoveTracks, but on
## the state's own frame count. A track is keyed by the fighter's
## current_pose() (dodge kinds) or state name, runs over `frames` state
## frames (a FighterTuning property name, an AnimTuning one for the
## presentation-only tracks, or an int), and its keys are
## [t, pose, ease] with t = 0..1 of that length (MoveTracks.sample, so
## the same ease conventions; poses from FighterVisual.POSES / KEY_POSES).
## Past t = 1 the last key holds (loops like the charge stay on it).
## States without a track use FighterVisual.pose_id_for as before.
## A state may also have one track per character, "<state>_<character id>"
## (the taunts); characters without one play the plain "<state>" track.
## Optional "sfx": sound cues [t, Sfx name] or [t, name, pitch] (t < 1, in
## order) that a preview playing the track reports as it passes them
## (FighterVisual.preview_cue; the results screen plays them). In a match
## MatchSfx owns the sounds: the cues are ignored there.

const E_IN := MoveTracks.EASE_IN
const E_OUT := MoveTracks.EASE_OUT
const E_IN_OUT := MoveTracks.EASE_IN_OUT
const LIN := MoveTracks.LINEAR
## A push off the floor: speeding up, but gentler than E_IN, so the hips
## leave the floor at about the backflip arc's own rising speed (DodgeFlight)
## instead of popping up in the push's last frame.
const E_PUSH := 1.4

## States with per-character tracks (key_for only builds "<state>_<id>" for
## these: no per-frame string work for the others). VICTORY / DEFEAT are not
## fighter states: the results screen plays them on preview visuals
## (result_key, FighterVisual.preview_play_track).
const PER_CHARACTER: Array[StringName] = [&"taunt", &"victory", &"defeat"]
const VICTORY := &"victory"
const DEFEAT := &"defeat"
## The air tech's track: lasts until the fighter lands, so the visual plays
## it by the share of the fall done (FighterVisual._state_track_pose).
const AIR_FLIP := &"air_flip"

const TRACKS := {
	# Sways (GH: a low lunge +2..+10, rising +12..+20): drop under the blow
	# into the lunge at once, ride it low through the travel (the sim's
	# sway_move_frames: "flight" eases the drawn body into the stop instead
	# of the sim's dead one), rise back into stance.
	&"sway_l": {"frames": &"sway_total_frames", "flight": DodgeFlight.SWAY_L, "keys": [
		[0.0, &"idle", LIN], [0.08, &"sway_l_dip", E_OUT], [0.38, &"sway_l_dip", LIN],
		[0.6, &"sway_l", E_IN_OUT], [0.75, &"sway_l", LIN], [1.0, &"idle", E_IN_OUT],
	]},
	&"sway_r": {"frames": &"sway_total_frames", "flight": DodgeFlight.SWAY_R, "keys": [
		[0.0, &"idle", LIN], [0.08, &"sway_r_dip", E_OUT], [0.38, &"sway_r_dip", LIN],
		[0.6, &"sway_r", E_IN_OUT], [0.75, &"sway_r", LIN], [1.0, &"idle", E_IN_OUT],
	]},
	# Backflip (GH's back-sway beats over its 36 frames: crouch +2..+6, arms
	# up +8, touchdown +26 = backflip_move_frames, landing crouch +28..+30,
	# upright +34..+36): sinks into the crouch and holds it, pushes up onto
	# the toes with the arms thrown up (speeding up into the takeoff), snaps
	# into the tuck and holds it upside down, opens for the floor and touches
	# down on it, sinks deep taking the fall (slowing to the bottom), rises.
	# "flight": DodgeFlight's turn, lift and travel (takeoff and touchdown
	# in Tuning.anim "Dodges" / FighterTuning: keep the launch key on
	# backflip_takeoff_frame and the open key on touchdown; the test checks).
	&"backflip": {"frames": &"backflip_total_frames", "flight": DodgeFlight.BACKFLIP, "keys": [
		[0.0, &"idle", LIN], [0.07, &"backflip_load", E_OUT], [0.1, &"backflip_load", LIN],
		[0.194, &"backflip_launch", E_PUSH], [0.33, &"backflip", E_OUT], [0.54, &"backflip", LIN],
		[0.722, &"backflip_open", E_IN_OUT], [0.835, &"backflip_land", E_OUT], [0.875, &"backflip_land", LIN],
		[1.0, &"idle", E_IN_OUT],
	]},
	# Air tech (a dodge flicked in the air, knocked down): the backflip from
	# the fall instead of the floor: off its back into the tuck, held upside
	# down, opened for the landing. Its length here is the flight's nominal
	# one: in a match it is stretched over the real fall (AIR_FLIP).
	AIR_FLIP: {"frames": &"backflip_move_frames", "flight": DodgeFlight.AIR_FLIP, "keys": [
		[0.0, &"launched", LIN], [0.25, &"backflip", E_OUT], [0.6, &"backflip", LIN],
		[1.0, &"backflip_open", E_IN_OUT],
	]},
	# Ki deflect, one per arm: the ball is met on the first frame (the
	# hitstop holds the catch), slapped away at once, the arm left out on the
	# follow-through, then back behind the guard.
	&"deflect_l": {"frames": &"guard_deflect_frames", "keys": [
		[0.0, &"deflect_catch_l", LIN], [0.2, &"deflect_swat_l", E_OUT], [0.5, &"deflect_swat_l", LIN],
		[1.0, &"guard", E_IN_OUT],
	]},
	&"deflect_r": {"frames": &"guard_deflect_frames", "keys": [
		[0.0, &"deflect_catch_r", LIN], [0.2, &"deflect_swat_r", E_OUT], [0.5, &"deflect_swat_r", LIN],
		[1.0, &"guard", E_IN_OUT],
	]},
	# Ki charge: gather in over the wind-up, then burst into the power-up.
	&"charge": {"frames": &"charge_windup_frames", "keys": [
		[0.0, &"charge_gather", E_OUT], [0.6, &"charge_gather", LIN], [1.0, &"charge", E_IN],
	]},
	# Taunts, one per character, over the taunt's length (~1.7 s). Readable at
	# full speed: every change takes >= 6 frames and each pose holds; strikes
	# (slaps, pounds, the knuckle push, the slit) arrive accelerating (E_IN)
	# and hold on the hit, so they land with weight. The ki is paid on the last
	# frame: each ends held on its flourish, then the springs ease to stance.
	# Brawler, and any character without its own: "come on" twice, a knuckle
	# crack, a neck roll.
	&"taunt": {"frames": &"taunt_frames", "keys": [
		[0.0, &"idle", LIN], [0.1, &"taunt", E_OUT], [0.16, &"taunt", LIN],
		[0.24, &"taunt_beckon", E_IN_OUT], [0.28, &"taunt_beckon", LIN],
		[0.35, &"taunt", E_IN_OUT], [0.38, &"taunt", LIN],
		[0.46, &"taunt_beckon", E_IN_OUT], [0.5, &"taunt_beckon", LIN], [0.57, &"taunt", E_IN_OUT],
		[0.66, &"taunt_crack", E_IN_OUT], [0.71, &"taunt_crack", LIN],
		[0.75, &"taunt_crack_push", E_IN], [0.8, &"taunt_crack_push", LIN], [0.86, &"taunt_crack", E_OUT],
		[0.94, &"taunt_neck_roll", E_IN_OUT], [1.0, &"taunt_neck_roll", LIN],
	]},
	# Titan: slow and heavy. Arms folded, looking down at the opponent; a
	# scoff away, then a thumb drawn across the throat.
	&"taunt_titan": {"frames": &"taunt_frames", "keys": [
		[0.0, &"idle", LIN], [0.16, &"taunt_titan_cross", E_IN_OUT], [0.34, &"taunt_titan_cross", LIN],
		[0.44, &"taunt_titan_scoff", E_IN_OUT], [0.58, &"taunt_titan_scoff", LIN],
		[0.7, &"taunt_titan_slit_load", E_IN_OUT], [0.76, &"taunt_titan_slit_load", LIN],
		[0.81, &"taunt_titan_slit", E_IN], [1.0, &"taunt_titan_slit", LIN],
	]},
	# Bulk: two belly slaps, four chest pounds, a double-biceps roar.
	&"taunt_bulk": {"frames": &"taunt_frames", "keys": [
		[0.0, &"idle", LIN], [0.08, &"taunt_bulk_wide", E_OUT], [0.12, &"taunt_bulk_wide", LIN],
		[0.17, &"taunt_bulk_slap", E_IN], [0.21, &"taunt_bulk_slap", LIN],
		[0.28, &"taunt_bulk_wide", E_OUT], [0.31, &"taunt_bulk_wide", LIN],
		[0.36, &"taunt_bulk_slap", E_IN], [0.4, &"taunt_bulk_slap", LIN], [0.47, &"taunt_bulk_wide", E_OUT],
		[0.53, &"taunt_bulk_pound_l", E_IN], [0.57, &"taunt_bulk_pound_l", LIN],
		[0.62, &"taunt_bulk_pound_r", E_IN], [0.66, &"taunt_bulk_pound_r", LIN],
		[0.71, &"taunt_bulk_pound_l", E_IN], [0.74, &"taunt_bulk_pound_l", LIN],
		[0.79, &"taunt_bulk_pound_r", E_IN], [0.82, &"taunt_bulk_pound_r", LIN],
		[0.89, &"taunt_bulk_roar", E_OUT], [1.0, &"taunt_bulk_roar", LIN],
	]},
	# Sprite: two bunny hops, a hands-behind-the-head sway, a point.
	&"taunt_sprite": {"frames": &"taunt_frames", "keys": [
		[0.0, &"idle", LIN], [0.06, &"taunt_sprite_load", E_OUT], [0.09, &"taunt_sprite_load", LIN],
		[0.15, &"taunt_sprite_hop", E_OUT], [0.21, &"taunt_sprite_load", E_IN], [0.25, &"taunt_sprite_load", LIN],
		[0.31, &"taunt_sprite_hop", E_OUT], [0.37, &"taunt_sprite_load", E_IN], [0.41, &"taunt_sprite_load", LIN],
		[0.5, &"taunt_sprite_lounge_l", E_IN_OUT], [0.57, &"taunt_sprite_lounge_l", LIN],
		[0.66, &"taunt_sprite_lounge_r", E_IN_OUT], [0.72, &"taunt_sprite_lounge_r", LIN],
		[0.8, &"taunt_sprite_lounge_l", E_IN_OUT], [0.83, &"taunt_sprite_lounge_l", LIN],
		[0.88, &"taunt_sprite_point", E_OUT], [1.0, &"taunt_sprite_point", LIN],
	]},
	# The story generals (also played, squeezed, on their entrance). Grappler:
	# an ear to the crowd, two slaps on the belt, arms thrown wide.
	&"taunt_dragon_grappler": {"frames": &"taunt_frames", "keys": [
		[0.0, &"idle", LIN], [0.12, &"taunt_grappler_ear", E_OUT], [0.32, &"taunt_grappler_ear", LIN],
		[0.4, &"taunt_grappler_belt_open", E_IN_OUT], [0.44, &"taunt_grappler_belt_open", LIN],
		[0.5, &"taunt_grappler_belt", E_IN], [0.55, &"taunt_grappler_belt", LIN],
		[0.62, &"taunt_grappler_belt_open", E_OUT],
		[0.68, &"taunt_grappler_belt", E_IN], [0.74, &"taunt_grappler_belt", LIN],
		[0.86, &"taunt_grappler_wide", E_OUT], [1.0, &"taunt_grappler_wide", LIN],
	]},
	# Zoner: a long breath in, huffed out; ash flicked off the shoulder twice;
	# hands clasped behind its back.
	&"taunt_dragon_zoner": {"frames": &"taunt_frames", "keys": [
		[0.0, &"idle", LIN], [0.16, &"taunt_zoner_inhale", E_IN_OUT], [0.23, &"taunt_zoner_inhale", LIN],
		[0.29, &"taunt_zoner_huff", E_IN], [0.39, &"taunt_zoner_huff", LIN],
		[0.5, &"taunt_zoner_dust", E_IN_OUT], [0.54, &"taunt_zoner_dust", LIN],
		[0.6, &"taunt_zoner_dust_flick", E_IN], [0.66, &"taunt_zoner_dust", E_IN_OUT],
		[0.72, &"taunt_zoner_dust_flick", E_IN], [0.76, &"taunt_zoner_dust_flick", LIN],
		[0.88, &"taunt_zoner_proud", E_IN_OUT], [1.0, &"taunt_zoner_proud", LIN],
	]},
	# Clawer: quick. Down into a prowl, talons honed on each other twice, the
	# head cocked, a claw levelled at the prey.
	&"taunt_dragon_clawer": {"frames": &"taunt_frames", "keys": [
		[0.0, &"idle", LIN], [0.09, &"taunt_clawer_prowl", E_OUT], [0.16, &"taunt_clawer_prowl", LIN],
		[0.23, &"taunt_clawer_hone_in", E_IN_OUT], [0.29, &"taunt_clawer_hone_out", E_IN],
		[0.33, &"taunt_clawer_hone_out", LIN],
		[0.4, &"taunt_clawer_hone_in", E_IN_OUT], [0.46, &"taunt_clawer_hone_out", E_IN],
		[0.5, &"taunt_clawer_hone_out", LIN],
		[0.58, &"taunt_clawer_cock", E_OUT], [0.74, &"taunt_clawer_cock", LIN],
		[0.81, &"taunt_clawer_point", E_IN], [1.0, &"taunt_clawer_point", LIN],
	]},
	# Warden: unhurried. A prayer bow, two knocks on the shield, a palm held
	# out: come no further.
	&"taunt_dragon_warden": {"frames": &"taunt_frames", "keys": [
		[0.0, &"idle", LIN], [0.16, &"taunt_warden_pray", E_IN_OUT], [0.34, &"taunt_warden_pray", LIN],
		[0.45, &"taunt_warden_knock_load", E_IN_OUT],
		[0.51, &"taunt_warden_knock", E_IN], [0.55, &"taunt_warden_knock", LIN],
		[0.62, &"taunt_warden_knock_load", E_OUT],
		[0.68, &"taunt_warden_knock", E_IN], [0.74, &"taunt_warden_knock", LIN],
		[0.86, &"taunt_warden_halt", E_IN_OUT], [1.0, &"taunt_warden_halt", LIN],
	]},
	# Phantom: hidden behind its arms, thrown open, a stage bow, hush.
	&"taunt_dragon_phantom": {"frames": &"taunt_frames", "keys": [
		[0.0, &"idle", LIN], [0.1, &"taunt_phantom_hide", E_IN_OUT], [0.2, &"taunt_phantom_hide", LIN],
		[0.27, &"taunt_phantom_reveal", E_OUT], [0.36, &"taunt_phantom_reveal", LIN],
		[0.48, &"taunt_phantom_bow", E_IN_OUT], [0.64, &"taunt_phantom_bow", LIN],
		[0.8, &"taunt_phantom_hush", E_IN_OUT], [1.0, &"taunt_phantom_hush", LIN],
	]},
	# Bulwark: heavy. A stomp, a fist thumped twice on the breastplate, a knuckle rapped
	# twice on the helm: hit me here.
	&"taunt_dragon_bulwark": {"frames": &"taunt_frames", "keys": [
		[0.0, &"idle", LIN], [0.12, &"taunt_bulwark_lift", E_IN_OUT], [0.18, &"taunt_bulwark_lift", LIN],
		[0.24, &"taunt_bulwark_stomp", E_IN], [0.32, &"taunt_bulwark_stomp", LIN],
		[0.41, &"taunt_bulwark_thump_load", E_IN_OUT],
		[0.47, &"taunt_bulwark_thump", E_IN], [0.51, &"taunt_bulwark_thump", LIN],
		[0.57, &"taunt_bulwark_thump_load", E_OUT],
		[0.63, &"taunt_bulwark_thump", E_IN], [0.68, &"taunt_bulwark_thump", LIN],
		[0.77, &"taunt_bulwark_helm_load", E_IN_OUT], [0.83, &"taunt_bulwark_helm", E_IN],
		[0.89, &"taunt_bulwark_helm_load", E_OUT], [0.95, &"taunt_bulwark_helm", E_IN],
		[1.0, &"taunt_bulwark_helm", LIN],
	]},
	# The final boss, a taunt per form. Greatsword: in no hurry. The rings on
	# his hand admired, turned to the light, you waved off with the back of it;
	# the greatsword lowered on you in one hand.
	&"taunt_dragon_emperor": {"frames": &"taunt_frames", "keys": [
		[0.0, &"idle", LIN], [0.13, &"taunt_emperor_rings", E_IN_OUT], [0.2, &"taunt_emperor_rings", LIN],
		[0.29, &"taunt_emperor_rings_turn", E_IN_OUT], [0.36, &"taunt_emperor_rings_turn", LIN],
		[0.43, &"taunt_emperor_flick_load", E_IN_OUT],
		[0.49, &"taunt_emperor_flick", E_IN], [0.6, &"taunt_emperor_flick", LIN],
		[0.7, &"taunt_emperor_level_load", E_IN_OUT], [0.74, &"taunt_emperor_level_load", LIN],
		[0.84, &"taunt_emperor_level", E_IN], [1.0, &"taunt_emperor_level", LIN],
	]},
	# Dragon Hand: his crown set straight, a hand put behind his back, two
	# beckons with the other.
	&"taunt_dragon_emperor_hand": {"frames": &"taunt_frames", "keys": [
		[0.0, &"idle", LIN], [0.13, &"taunt_emperor_crown", E_IN_OUT], [0.19, &"taunt_emperor_crown", LIN],
		[0.26, &"taunt_emperor_crown_set", E_IN_OUT], [0.36, &"taunt_emperor_crown_set", LIN],
		[0.51, &"taunt_emperor_offer", E_IN_OUT], [0.6, &"taunt_emperor_offer", LIN],
		[0.67, &"taunt_emperor_beckon", E_IN_OUT], [0.71, &"taunt_emperor_beckon", LIN],
		[0.78, &"taunt_emperor_offer", E_IN_OUT], [0.81, &"taunt_emperor_offer", LIN],
		[0.88, &"taunt_emperor_beckon", E_IN_OUT], [1.0, &"taunt_emperor_beckon", LIN],
	]},
	# Golden Emperor: huge. Arms spread, a belly laugh in three heaves, then
	# down over you, scooping you to the maw in his chest.
	&"taunt_dragon_emperor_gold": {"frames": &"taunt_frames", "keys": [
		[0.0, &"idle", LIN], [0.13, &"taunt_golden_laugh", E_OUT], [0.18, &"taunt_golden_laugh", LIN],
		[0.24, &"taunt_golden_laugh_dip", E_IN_OUT], [0.3, &"taunt_golden_laugh", E_OUT],
		[0.36, &"taunt_golden_laugh_dip", E_IN_OUT], [0.42, &"taunt_golden_laugh", E_OUT],
		[0.48, &"taunt_golden_laugh_dip", E_IN_OUT], [0.54, &"taunt_golden_laugh", E_OUT],
		[0.6, &"taunt_golden_laugh", LIN],
		[0.71, &"taunt_golden_loom", E_IN], [0.79, &"taunt_golden_loom", LIN],
		[0.89, &"taunt_golden_scoop", E_IN_OUT], [1.0, &"taunt_golden_scoop", LIN],
	]},
	# Results screen (not fighter states: preview visuals play them once,
	# then hold the last key, breathing). Victory, one per character like the
	# taunts; each ends on a pose it can hold. Brawler, and any character
	# without its own: head down gathering, a fist thrust at the sky, two fist
	# pumps, held up.
	&"victory": {"frames": &"victory_frames", "keys": [
		[0.0, &"idle", LIN], [0.12, &"victory_gather", E_IN_OUT], [0.3, &"victory_gather", LIN],
		[0.38, &"victory_fist", E_OUT], [0.55, &"victory_fist", LIN],
		[0.63, &"victory_pump", E_IN], [0.7, &"victory_fist", E_OUT],
		[0.78, &"victory_pump", E_IN], [0.85, &"victory_fist", E_OUT], [1.0, &"victory_fist", LIN],
	], "sfx": [[0.3, &"swing_heavy"], [0.55, &"swing_light"], [0.7, &"swing_light"]]},
	# Titan: lifts a fist before its face, squeezes it, folds its arms.
	&"victory_titan": {"frames": &"victory_frames", "keys": [
		[0.0, &"idle", LIN], [0.22, &"victory_titan_fist", E_IN_OUT], [0.36, &"victory_titan_fist", LIN],
		[0.44, &"victory_titan_clench", E_IN], [0.56, &"victory_titan_clench", LIN],
		[0.76, &"taunt_titan_cross", E_IN_OUT], [1.0, &"taunt_titan_cross", LIN],
	], "sfx": [[0.06, &"swing_heavy", 0.8], [0.44, &"throw", 0.8], [0.6, &"swing_light", 0.85]]},
	# Bulk: wide stance, both fists thrown up and shaken, the double-biceps roar.
	&"victory_bulk": {"frames": &"victory_frames", "keys": [
		[0.0, &"idle", LIN], [0.1, &"taunt_bulk_wide", E_OUT], [0.18, &"taunt_bulk_wide", LIN],
		[0.3, &"victory_bulk_raise", E_OUT], [0.38, &"victory_bulk_raise", LIN],
		[0.44, &"victory_bulk_shake", E_IN_OUT], [0.5, &"victory_bulk_raise", E_IN_OUT],
		[0.56, &"victory_bulk_shake", E_IN_OUT], [0.62, &"victory_bulk_raise", E_IN_OUT],
		[0.68, &"victory_bulk_raise", LIN], [0.84, &"taunt_bulk_roar", E_IN_OUT], [1.0, &"taunt_bulk_roar", LIN],
	], "sfx": [[0.1, &"ground_bounce", 1.2], [0.18, &"swing_heavy"], [0.68, &"swing_heavy", 0.75]]},
	# Sprite: a hop with a pirouette, then a cheer, waving.
	&"victory_sprite": {"frames": &"victory_frames", "keys": [
		[0.0, &"idle", LIN], [0.07, &"taunt_sprite_load", E_OUT], [0.11, &"taunt_sprite_load", LIN],
		[0.2, &"victory_sprite_spin_hop", E_OUT], [0.3, &"victory_sprite_land", E_IN],
		[0.36, &"victory_sprite_land", LIN], [0.46, &"victory_sprite_cheer", E_OUT],
		[0.54, &"victory_sprite_wave", E_IN_OUT], [0.62, &"victory_sprite_cheer", E_IN_OUT],
		[0.7, &"victory_sprite_wave", E_IN_OUT], [0.78, &"victory_sprite_cheer", E_IN_OUT],
		[1.0, &"victory_sprite_cheer", LIN],
	], "sfx": [[0.11, &"jump"], [0.3, &"ground_bounce", 1.6], [0.36, &"swing_light", 1.15]]},
	# Defeat (everyone; a draw too): rocked back, the knees give (onto the
	# toes, then the floor), falls forward onto the hands, one fist pounds the
	# floor; held head down.
	&"defeat": {"frames": &"defeat_frames", "keys": [
		[0.0, &"idle", LIN], [0.1, &"defeat_reel", E_OUT], [0.24, &"defeat_reel", LIN],
		[0.3, &"defeat_buckle", E_IN], [0.36, &"defeat_knees", LIN], [0.48, &"defeat_knees", LIN],
		[0.58, &"defeat_orz", E_IN], [0.66, &"defeat_orz", LIN],
		[0.76, &"defeat_pound_load", E_OUT], [0.84, &"defeat_orz", E_IN], [1.0, &"defeat_orz", LIN],
	], "sfx": [[0.36, &"knockdown"], [0.58, &"ground_bounce", 1.35], [0.84, &"hit_heavy", 0.8]]},
	# A story fighter outside the ring (CrowdPoses, StorySpectators): seated
	# and standing versions, each back to its stance at the end.
	&"crowd_sit_watch": {"frames": &"crowd_watch_frames", "keys": [
		[0.0, &"crowd_sit", LIN], [0.12, &"crowd_sit_lean", E_IN_OUT], [0.86, &"crowd_sit_lean", LIN],
		[1.0, &"crowd_sit", E_IN_OUT],
	]},
	&"crowd_sit_clap": {"frames": &"crowd_clap_frames", "keys": [
		[0.0, &"crowd_sit", LIN], [0.120, &"crowd_sit_clap_open", E_OUT], [0.189, &"crowd_sit_clap_shut", E_IN],
		[0.258, &"crowd_sit_clap_open", E_OUT], [0.327, &"crowd_sit_clap_shut", E_IN],
		[0.396, &"crowd_sit_clap_open", E_OUT], [0.465, &"crowd_sit_clap_shut", E_IN],
		[0.535, &"crowd_sit_clap_open", E_OUT], [0.604, &"crowd_sit_clap_shut", E_IN],
		[0.673, &"crowd_sit_clap_open", E_OUT], [0.742, &"crowd_sit_clap_shut", E_IN],
		[0.811, &"crowd_sit_clap_open", E_OUT], [0.880, &"crowd_sit_clap_shut", E_IN],
		[1.0, &"crowd_sit", E_IN_OUT],
	]},
	&"crowd_sit_cheer": {"frames": &"crowd_cheer_frames", "keys": [
		[0.0, &"crowd_sit", LIN], [0.14, &"crowd_sit_pump_load", E_OUT], [0.24, &"crowd_sit_pump", E_OUT],
		[0.38, &"crowd_sit_pump_load", E_IN_OUT], [0.48, &"crowd_sit_pump", E_OUT],
		[0.62, &"crowd_sit_pump_load", E_IN_OUT], [0.72, &"crowd_sit_pump", E_OUT], [0.82, &"crowd_sit_pump", LIN],
		[1.0, &"crowd_sit", E_IN_OUT],
	]},
	&"crowd_sit_roar": {"frames": &"crowd_roar_frames", "keys": [
		[0.0, &"crowd_sit", LIN], [0.06, &"crowd_sit_lean", E_OUT], [0.14, &"crowd_up_low", E_IN_OUT],
		[0.2, &"crowd_up_hop", E_OUT], [0.27, &"crowd_up_low", E_IN], [0.34, &"crowd_up_hop", E_OUT],
		[0.41, &"crowd_up_low", E_IN], [0.48, &"crowd_up_hop", E_OUT], [0.55, &"crowd_up", E_IN],
		[0.76, &"crowd_up", LIN], [0.88, &"crowd_sit_lean", E_IN_OUT], [1.0, &"crowd_sit", E_IN_OUT],
	]},
	&"crowd_sit_groan": {"frames": &"crowd_groan_frames", "keys": [
		[0.0, &"crowd_sit", LIN], [0.14, &"crowd_sit_groan", E_OUT], [0.5, &"crowd_sit_groan", LIN],
		[0.66, &"crowd_sit_slump", E_IN_OUT], [0.84, &"crowd_sit_slump", LIN], [1.0, &"crowd_sit", E_IN_OUT],
	]},
	&"crowd_stand_clap": {"frames": &"crowd_clap_frames", "keys": [
		[0.0, &"crowd_stand", LIN], [0.120, &"crowd_stand_clap_open", E_OUT],
		[0.189, &"crowd_stand_clap_shut", E_IN], [0.258, &"crowd_stand_clap_open", E_OUT],
		[0.327, &"crowd_stand_clap_shut", E_IN], [0.396, &"crowd_stand_clap_open", E_OUT],
		[0.465, &"crowd_stand_clap_shut", E_IN], [0.535, &"crowd_stand_clap_open", E_OUT],
		[0.604, &"crowd_stand_clap_shut", E_IN], [0.673, &"crowd_stand_clap_open", E_OUT],
		[0.742, &"crowd_stand_clap_shut", E_IN], [0.811, &"crowd_stand_clap_open", E_OUT],
		[0.880, &"crowd_stand_clap_shut", E_IN], [1.0, &"crowd_stand", E_IN_OUT],
	]},
	&"crowd_stand_cheer": {"frames": &"crowd_cheer_frames", "keys": [
		[0.0, &"crowd_stand", LIN], [0.16, &"crowd_stand_low", E_OUT], [0.28, &"crowd_stand_up", E_OUT],
		[0.42, &"crowd_stand_low", E_IN_OUT], [0.54, &"crowd_stand_up", E_OUT], [0.8, &"crowd_stand_up", LIN],
		[1.0, &"crowd_stand", E_IN_OUT],
	]},
	&"crowd_stand_roar": {"frames": &"crowd_roar_frames", "keys": [
		[0.0, &"crowd_stand", LIN], [0.12, &"crowd_stand_low", E_OUT],
		[0.18, &"crowd_stand_hop", E_OUT], [0.25, &"crowd_stand_low", E_IN], [0.32, &"crowd_stand_hop", E_OUT],
		[0.39, &"crowd_stand_low", E_IN], [0.46, &"crowd_stand_hop", E_OUT], [0.53, &"crowd_stand_up", E_IN],
		[0.82, &"crowd_stand_up", LIN], [1.0, &"crowd_stand", E_IN_OUT],
	]},
	&"crowd_stand_groan": {"frames": &"crowd_groan_frames", "keys": [
		[0.0, &"crowd_stand", LIN], [0.14, &"crowd_stand_groan", E_OUT], [0.5, &"crowd_stand_groan", LIN],
		[0.66, &"crowd_stand_slump", E_IN_OUT], [0.84, &"crowd_stand_slump", LIN], [1.0, &"crowd_stand", E_IN_OUT],
	]},
	# The general's: never uncrosses its arms, looks away from a lost wave.
	&"crowd_general_scoff": {"frames": &"crowd_groan_frames", "keys": [
		[0.0, &"taunt_titan_cross", LIN], [0.2, &"taunt_titan_scoff", E_OUT], [0.75, &"taunt_titan_scoff", LIN],
		[1.0, &"taunt_titan_cross", E_IN_OUT],
	]},
}


## The track key for a fighter's current state, or &"" when it has none.
## A get-up roll plays the standing dodges' tracks; an air tech, which starts
## in the air and lasts until it lands, its own (AIR_FLIP).
## `character` (CharacterDef.id) plays its own "<state>_<id>" track if any.
static func key_for(state_name: StringName, pose: StringName,
		dodge_kind: Fighter.DodgeKind = Fighter.DodgeKind.DODGE, character: StringName = &"") -> StringName:
	if state_name == &"dodge":
		if dodge_kind == Fighter.DodgeKind.AIR_TECH:
			return AIR_FLIP
		return pose if TRACKS.has(pose) else &""
	if state_name == &"deflect":
		return pose  # deflect_l / deflect_r
	if character != &"" and state_name in PER_CHARACTER:
		var own := StringName("%s_%s" % [state_name, character])
		if TRACKS.has(own):
			return own
	if TRACKS.has(state_name):
		return state_name
	return &""


## The results-screen track for a fighter of `character` that won (VICTORY)
## or lost / drew (DEFEAT): its own "<state>_<id>" if any, else the plain one.
static func result_key(won: bool, character: StringName = &"") -> StringName:
	var state := VICTORY if won else DEFEAT
	return key_for(state, state, Fighter.DodgeKind.DODGE, character)


## Every track of a PER_CHARACTER state: the plain one and each character's own.
static func tracks_of(state: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	var prefix := String(state) + "_"
	for key: StringName in TRACKS:
		if key == state or String(key).begins_with(prefix):
			out.append(key)
	return out


## Every taunt track: the plain one and each character's own.
static func taunt_tracks() -> Array[StringName]:
	return tracks_of(&"taunt")


## Every results-screen track (victories, then defeats).
static func result_tracks() -> Array[StringName]:
	var out := tracks_of(VICTORY)
	out.append_array(tracks_of(DEFEAT))
	return out


## Poses keyed by the taunt tracks (idle aside); `grounded_only` leaves out
## FighterVisual.TAUNT_AIRBORNE (floor tests).
static func taunt_poses(grounded_only := false) -> Array[StringName]:
	return _poses_of(taunt_tracks(), FighterVisual.TAUNT_AIRBORNE if grounded_only else [])


## Poses keyed by the results-screen tracks (idle aside); `grounded_only`
## leaves out FighterVisual.RESULT_AIRBORNE (floor tests).
static func result_poses(grounded_only := false) -> Array[StringName]:
	return _poses_of(result_tracks(), FighterVisual.RESULT_AIRBORNE if grounded_only else [])


## Every pose `tracks` key, once each, idle and `skip` (pose names) aside.
static func _poses_of(tracks: Array[StringName], skip: Array) -> Array[StringName]:
	var out: Array[StringName] = []
	for key in tracks:
		for k: Array in TRACKS[key]["keys"]:
			var p: StringName = k[1]
			if p == &"idle" or p in out or p in skip:
				continue
			out.append(p)
	return out


## Length in frames of `key`'s track for `tuning` (a property it doesn't
## have is read from Tuning.anim: the results screen's tracks).
static func frames_of(key: StringName, tuning: FighterTuning) -> int:
	var f: Variant = TRACKS[key]["frames"]
	if f is int:
		return maxi(f, 1)
	var v: Variant = tuning.get(f) if tuning != null else null  # null: not a property
	if v == null:
		v = Tuning.anim.get(f)
	return maxi(int(v) if v != null else 1, 1)


## `key`'s body motion over its poses: its "flight" (a DodgeFlight kind),
## &"" without one.
static func flight_of(key: StringName) -> StringName:
	return TRACKS[key].get("flight", &"") if TRACKS.has(key) else &""


## `key`'s flight at state frame `frame` (DodgeFlight.sample: x = turn over
## the hips, deg; y = hips' lift, m before body scale; z = share of the
## distance travelled); zero for a track without one.
static func flight(key: StringName, frame: float, tuning: FighterTuning) -> Vector3:
	var kind := flight_of(key)
	if kind == &"":
		return Vector3.ZERO
	return DodgeFlight.sample(kind, frame, tuning if tuning != null else Tuning.fighter)


## `key`'s sound cues ([t, name] or [t, name, pitch]; empty without any).
static func cues_of(key: StringName) -> Array:
	return TRACKS[key].get("sfx", [])


## Pose dictionary of `key` at state frame `frame` (fractional ok).
static func sample(key: StringName, frame: float, tuning: FighterTuning, base: Dictionary) -> Dictionary:
	var t := clampf(frame / frames_of(key, tuning), 0.0, 1.0)
	return MoveTracks.sample_keys(TRACKS[key]["keys"], t, base)
