extends SceneTree
## SOURCE OF TRUTH for character movesets. Writes data/moves/<id>.tres and
## data/characters/<id>.tres (always overwrites). Edit numbers here, rerun:
##   godot --headless --script res://tools/generate_moves.gd
##
## Units: frames (60/s), meters, m/s. Vectors in fighter space
## (x = right, y = up, z = forward / away from the attacker).

const MoveDataScript := preload("res://gameplay/combat/move_data.gd")
const CharacterDefScript := preload("res://gameplay/characters/character_def.gd")
const MOVES_DIR := "res://data/moves/"
const CHAR_DIR := "res://data/characters/"

const LIGHT := 1   # InputFrame.Btn.LIGHT
const HEAVY := 2   # InputFrame.Btn.HEAVY
const BLAST := 4   # InputFrame.Btn.BLAST
const THROW := 1024  # InputFrame.Btn.THROW
const HIGH := 1    # MoveData.Height.HIGH
const LOW := 2     # MoveData.Height.LOW
# MoveData.GuardResult, listed per guard pose [mid, high, low].
const PLAIN := 0
const KI := 1
const PUSH := 2
const STOP := 3
const UNBL := 4
# Lights bounce off any pose. Heavies: the matching pose repels (push-off),
# a neighbouring pose pays ki, the opposite extreme doesn't block at all.
const G_LIGHT := [PLAIN, PLAIN, PLAIN]
const G_HEAVY_MID := [PUSH, KI, KI]
const G_HEAVY_HIGH := [KI, PUSH, UNBL]
const G_HEAVY_LOW := [KI, UNBL, PUSH]
# String finishers: the matching pose push-stops (freezes both).
const G_FIN_MID := [STOP, KI, KI]
const G_FIN_HIGH := [KI, STOP, UNBL]
const G_FIN_LOW := [KI, UNBL, STOP]
# Smashes / supers / beams always cost ki to block; launchers and slams
# still go through the opposite pose.
const G_KI := [KI, KI, KI]
const G_KI_HIGH := [KI, KI, UNBL]
const G_KI_LOW := [KI, UNBL, KI]
const G_PUSH := [PUSH, PUSH, PUSH]
# Jump attacks are overheads: a low guard doesn't stop them.
const G_OVERHEAD := [PLAIN, PLAIN, UNBL]
# `ki_gain` of a move that earns no ki by landing: cancels
# FighterTuning.ki_gain_on_hit_dealt (ki blasts: they must cost what they cost).
const NO_HIT_KI := -4.0
# Ki clash weight (MoveData.ki_power): a bigger ki move swallows a smaller one.
const KI_POWER_BLAST := 1
const KI_POWER_CHARGED := 2
const KI_POWER_BEAM := 3
const KI_POWER_ULTIMATE := 4
# Roster variants (_profiles) are derived from this character's moves.
const BASE_PREFIX := "brawler_"
# Frame numbers scaled together, so cancels and spawns stay in step.
# BT3: charged smashes / finishers knock down from this charge ratio.
const CHARGE_KNOCKDOWN := 0.3
# Every "damage" below is written on the old scale (a jab = 3% of 1000 health)
# and multiplied by this in _mk: BT3 measured a jab at 0.75% of health and a
# full rush string at ~5% (roadmap stage 1), so rounds last ~4x longer.
const DAMAGE_SCALE := 0.25
# BT3 approach speed (rush step 1: 700, later steps 400, walking 440) as a
# ratio of FighterTuning.walk_speed (6 m/s): the attacker drives into each
# hit and stops at contact (Fighter._lunge_arrived).
const APPROACH_FIRST := 9.5
const APPROACH_NEXT := 5.5
# BT3 smashes shrug off rush hits while under way (measured: the jab lands,
# the smash still comes out): light hits absorbed by a charge strike.
const SMASH_ARMOR := 4
# BT3 ki guard (measured ~half a bar, more with the charge): base price and
# the multiplier a full charge reaches.
const KI_GUARD_COST := 45.0
const SMASH_KI_GUARD_COST := 40.0
const SMASH_KI_GUARD_MULT := 1.4
# Roster `frames` scales a move's startup (how telegraphed it is) fully, but
# its recovery only this share of the way (0 = the Brawler's recovery). Hitstun,
# guard stun and the guard crash don't scale, so full scaling left Titan's
# finishers -35 on guard (Brawler -24, Sprite -16) and its strings ~1 frame
# from dropping: strong CPUs punished everything it did, weak ones nothing.
# Matchup sim (runs=50), spread of mean win % across L2/L4/L6/L7: full
# scaling 42/14/20/52, 0 -> 53/32/9/51, 0.5 -> 38/28/8/49.
const RECOVERY_SCALE_SHARE := 0.5
## A profile with "claws" (the dragon generals) slashes instead of punching:
## its hand strikes on these poses play CLAW_PREFIX + the pose (MoveTracks
## CLAW_SWINGS, kept in step by tests/move_tracks_test: every move's pose has
## a track; MoveTracks itself isn't loadable from this script), except the
## CLAW_KEEP_POSE Brawler moves (keys without BASE_PREFIX), which start in
## the air and keep their air tracks (MoveTracks.track_for).
const CLAW_PREFIX := "claw_"
const CLAW_POSES: Array[StringName] = [&"jab", &"jab2", &"hook", &"heavy", &"finisher", &"hammer",
	&"smash_right", &"smash_left", &"uppercut", &"dash_punch"]
const CLAW_KEEP_POSE: Array[String] = ["air_smash", "rush"]
const FRAME_PROPS: Array[String] = ["startup", "recovery", "cancel_start", "cancel_end", "spawn_frame",
	"charge_frame", "lunge_start"]
# MoveData's typed array properties (Array[StringName] / Array[int]).
const ID_LIST_PROPS: Array[String] = ["cancel_into", "short_cancel_into", "smash_variants"]
const GUARD_PROPS: Array[String] = ["guard_results", "short_guard_results"]


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(MOVES_DIR)
	DirAccess.make_dir_recursive_absolute(CHAR_DIR)
	var brawler: Resource = _brawler()
	_save_char(brawler)
	for p: Dictionary in _profiles():
		_save_char(_derive(brawler, p))
	quit()


func _brawler() -> Resource:
	var moves: Array = []
	# --- X (LIGHT) string, BT3 rush: jab, jab, hook, kick, ender ----------------
	# Plain hits never knock down. The ender (5th) staggers the victim back.
	# Holding LIGHT charges a smash (see below).
	# Y (HEAVY) mid-string, BT3 rush finishers: the string position picks the
	# finisher (neutral stick); stick forward = upper hook (launcher, God Hand
	# juggle), back = sweep, at any position (Fighter picks by MoveData.height).
	# Only the finisher after the ender blows the victim away; the others
	# stagger. Holding Y charges the finisher (it waits for the hold: hold_gate)
	# and a charge >= 30% blows the victim away.
	var dirs: Array = [&"brawler_upper_hook", &"brawler_sweep"]
	# BT3 rush timing (Goku's table, bt3_sauce.md §3): first hit on frame 8,
	# the next step from frame 10-20, hits 9-19 frames apart in a chain (each
	# inside the previous hit's stun, so a chained string is a true combo).
	# Light hits barely push: the pair stays glued and the string reads as one
	# burst; no hitstop (FighterTuning.hitstop_light).
	var light_common := {
		"button": LIGHT, "guard_results": G_LIGHT, "guard_stun": 10, "guard_ki_cost": 4.0, "hitbox_radius": 0.45,
		"special_cancelable": true, "lunge_speed": APPROACH_NEXT, "lunge_frames": 6,
		"charge_move": &"brawler_charge_punch",
	}
	moves.append(_mk(light_common, {
		"id": &"brawler_jab1", "pose": &"jab", "startup": 7, "active": 3, "recovery": 12,
		"damage": 30.0, "hitstun": 20, "knockback": Vector3(0, 0, 1.0), "lunge_speed": APPROACH_FIRST,
		"hitbox_offset": Vector3(-0.15, 1.45, 0.85),
		"cancel_start": 11, "cancel_end": 21, "cancel_into": [&"brawler_jab2", &"brawler_finisher_1"] + dirs,
	}))
	moves.append(_mk(light_common, {
		"id": &"brawler_jab2", "pose": &"jab2", "startup": 4, "active": 3, "recovery": 15,
		"damage": 30.0, "hitstun": 20, "knockback": Vector3(0, 0, 1.0),
		"hitbox_offset": Vector3(0.15, 1.45, 0.85),
		"cancel_start": 10, "cancel_end": 21, "cancel_into": [&"brawler_hook", &"brawler_finisher_2"] + dirs,
	}))
	moves.append(_mk(light_common, {
		"id": &"brawler_hook", "pose": &"hook", "startup": 8, "active": 3, "recovery": 13,
		"damage": 40.0, "hitstun": 22, "knockback": Vector3(-0.3, 0, 1.2),
		"hitbox_offset": Vector3(0.1, 1.4, 0.85), "hitbox_radius": 0.5,
		"cancel_start": 11, "cancel_end": 23, "cancel_into": [&"brawler_kick", &"brawler_finisher_3"] + dirs,
	}))
	moves.append(_mk(light_common, {
		"id": &"brawler_kick", "pose": &"kick", "startup": 13, "active": 4, "recovery": 9,
		"damage": 45.0, "hitstun": 26, "knockback": Vector3(0, 0, 1.5), "guard_ki_cost": 8.0,
		"hitbox_offset": Vector3(0.1, 1.0, 0.95), "hitbox_radius": 0.5,
		"cancel_start": 20, "cancel_end": 25, "cancel_into": [&"brawler_ender", &"brawler_finisher_4"] + dirs,
	}))
	# Ender: heavy stagger and a real push back (BT3: 6-9x a jab's push), a
	# BT3-long recovery (rush 5: 110 frames) that only a hit cancels.
	moves.append(_mk(light_common, {
		"id": &"brawler_ender", "pose": &"finisher", "startup": 12, "active": 4, "recovery": 70,
		"damage": 55.0, "hitstun": 28, "stagger_frames": 34, "loop_group": &"ender", "hitstop": 0, "shake": 0.32,
		"knockback": Vector3(0, 0, 7.0), "guard_ki_cost": 10.0, "guard_stun": 14, "is_heavy": true,
		"hitbox_offset": Vector3(0, 1.3, 0.9), "hitbox_radius": 0.55, "lunge_frames": 8,
		"cancel_start": 13, "cancel_end": 40, "cancel_requires_hit": true,
		"cancel_into": [&"brawler_finisher"] + dirs,
	}))
	# Finishers: after a landed one the string is over; follow-ups (a new
	# string, upper hook, sweep, smash via a held jab, teleport) only on hit.
	# Finishers and smashes are what a timed GUARD vanishes through (BT3
	# Z-counter); their recovery is long, cancelled only by a hit.
	var finisher := {
		"button": HEAVY, "guard_results": G_FIN_MID, "active": 4, "hitstun": 30, "is_heavy": true,
		"guard_stun": 18, "guard_ki_cost": KI_GUARD_COST, "hitbox_radius": 0.55, "hold_gate": true,
		"lunge_speed": 6.0, "lunge_frames": 8, "special_cancelable": true, "z_counterable": true,
		"cancel_start": 12, "cancel_end": 30, "cancel_requires_hit": true,
		"cancel_into": [&"brawler_jab1"] + dirs,
	}
	# By position: gut punch (doubles them over), spin kick (pushes back),
	# back-fist (spins them round), double axe (crumples), blow-away kick.
	var by_position: Array[Dictionary] = [
		{"id": &"brawler_finisher_1", "pose": &"heavy", "startup": 9, "recovery": 38, "damage": 50.0,
			"stagger_frames": 30, "loop_group": &"heavy_stagger", "knockback": Vector3(0, 0, 1.0),
			"hitbox_offset": Vector3(0.1, 1.2, 0.85)},
		{"id": &"brawler_finisher_2", "pose": &"kick_mid", "startup": 10, "recovery": 40, "damage": 60.0,
			"stagger_frames": 28, "loop_group": &"push_back", "knockback": Vector3(0, 0, 5.5),
			"hitbox_offset": Vector3(0.1, 1.15, 0.9)},
		{"id": &"brawler_finisher_3", "pose": &"smash_right", "startup": 10, "recovery": 40, "damage": 65.0,
			"stagger_frames": 36, "loop_group": &"spin_stagger", "knockback": Vector3(2.0, 0, 1.5),
			"hitbox_offset": Vector3(0.25, 1.35, 0.85)},
		{"id": &"brawler_finisher_4", "pose": &"hammer", "startup": 11, "recovery": 42, "damage": 70.0,
			"stagger_frames": 42, "loop_group": &"crumple", "knockback": Vector3(0, 0, 1.0),
			"hitbox_offset": Vector3(0.1, 1.2, 0.9), "hitbox_radius": 0.6},
		# After the full string: the only tapped finisher that knocks down.
		{"id": &"brawler_finisher", "pose": &"charge_kick", "startup": 10, "recovery": 44, "damage": 85.0,
			"knockdown": true, "loop_group": &"blow_away", "knockback": Vector3(0, 6.0, 9.0),
			"hitbox_offset": Vector3(0.1, 1.15, 0.9)},
	]
	for p: Dictionary in by_position:
		var charged_id := StringName(String(p["id"]) + "_charged")
		moves.append(_mk(finisher, _over(p, {"charge_move": charged_id})))
		moves.append(_mk(finisher, _charged(p, charged_id, Vector3(0, 5.0, 12.0))))
	# Y + forward: upper hook (God Hand), launches for a floaty juggle; a jab
	# out of it on hit starts the juggle. Whiffs over a duck.
	var upper := {
		"id": &"brawler_upper_hook", "pose": &"uppercut", "height": HIGH, "guard_results": G_HEAVY_HIGH,
		"startup": 12, "recovery": 40, "damage": 65.0, "knockdown": true, "loop_group": &"launch",
		"lunge_frames": 10, "guard_ki_cost": KI_GUARD_COST,
		"knockback": Vector3(0, 8.5, 0.6), "hitbox_offset": Vector3(0.1, 1.65, 0.85), "hitbox_radius": 0.45,
		"cancel_start": 13, "cancel_end": 36, "cancel_into": [&"brawler_jab1"],
	}
	moves.append(_mk(finisher, _over(upper, {"charge_move": &"brawler_upper_hook_charged"})))
	moves.append(_mk(finisher, _over(_charged(upper, &"brawler_upper_hook_charged", Vector3(0, 10.5, 0.6)),
		{"charge_knockdown_ratio": 0.0, "guard_results": G_KI_HIGH})))
	# Y + back: sweep, trips them.
	var sweep := {
		"id": &"brawler_sweep", "pose": &"kick_low", "height": LOW, "guard_results": G_HEAVY_LOW,
		"startup": 13, "recovery": 42, "damage": 60.0, "knockdown": true, "loop_group": &"trip",
		"knockback": Vector3(0, 3.0, 1.5), "hitbox_offset": Vector3(0.1, 0.35, 0.95), "hitbox_radius": 0.5,
		"guard_ki_cost": KI_GUARD_COST, "cancel_start": 14, "cancel_end": 32,
		"cancel_into": [&"brawler_jab1", &"brawler_upper_hook"],
	}
	moves.append(_mk(finisher, _over(sweep, {"charge_move": &"brawler_sweep_charged"})))
	moves.append(_mk(finisher, _over(_charged(sweep, &"brawler_sweep_charged", Vector3(0, 4.0, 3.0)),
		{"charge_knockdown_ratio": 0.0, "guard_results": G_KI_LOW})))
	# --- Y from neutral, close: body blow (God Hand style guard crusher, heavy
	# stagger, no fall); forward / back = the upper hook / sweep above. Out of
	# close range Y is a ki blast. Holding charges the kick (blows away >= 30%).
	moves.append(_mk({}, {
		"id": &"brawler_kick_mid", "button": HEAVY, "pose": &"kick_mid", "guard_results": G_HEAVY_MID,
		"active": 4, "is_heavy": true, "special_cancelable": true, "hold_gate": true, "z_counterable": true,
		"charge_move": &"brawler_charge_kick",
		"startup": 14, "recovery": 34, "damage": 75.0, "hitstun": 30, "stagger_frames": 36,
		"loop_group": &"body_blow", "knockback": Vector3(0, 0, 2.5), "guard_stun": 20, "guard_ki_cost": KI_GUARD_COST,
		"hitbox_offset": Vector3(0.1, 1.15, 0.95), "hitbox_radius": 0.55,
		"lunge_speed": 4.0, "lunge_frames": 12, "cancel_start": 16, "cancel_end": 34, "cancel_requires_hit": true,
		"cancel_into": [&"brawler_jab1"] + dirs,
	}))
	# --- Charge strikes: hold at charge_frame, release early or at full -------
	# BT3: a smash charged >= 30% blows away (launch / bounce / knock away by
	# direction); below that it only hits.
	var charged := {
		"guard_results": G_KI, "active": 4, "is_heavy": true, "hitbox_radius": 0.55, "special_cancelable": true,
		"cancel_requires_hit": true, "charge_knockdown_ratio": CHARGE_KNOCKDOWN, "z_counterable": true,
		"armor_hits": SMASH_ARMOR,
	}
	# LIGHT charge = charged smash (BT3): released with the stick held it
	# swaps to a directional variant sharing the same timing.
	# BT3: a smash is stuck ~100 frames unless it lands; it blows the victim
	# 10-20x as far as a jab pushes.
	# Timing measured in BT3: charging from ~16 frames after the press
	# (charge_hold_frames + charge_frame), the hit ~8 after the release: quick
	# enough to land inside the stun of the held X's own jab, Titan's too.
	# Short charge (under CHARGE_KNOCKDOWN): a light stun in reach, cancelled
	# on hit into X or Y. Any guard blocks it for free and leaves the attacker
	# in the full recovery, so it is a bet. Each direction is its own reaction
	# (loop_group_weak): repeating one in a combo pushes out.
	var smash := {
		"startup": 12, "recovery": 44, "charge_frame": 5, "charge_max_frames": 45,
		"charge_damage_mult": 2.2, "charge_guard_mult": SMASH_KI_GUARD_MULT, "damage": 55.0, "hitstun": 26,
		"guard_stun": 16, "guard_ki_cost": SMASH_KI_GUARD_COST, "hitbox_offset": Vector3(0.1, 1.4, 0.9),
		"lunge_speed": 6.5, "lunge_start": 5, "lunge_frames": 7, "cancel_start": 15, "cancel_end": 40,
		"stagger_frames": 30, "short_knockback": Vector3(0, 0, 1.5), "short_guard_results": G_LIGHT,
		"short_cancel_into": [&"brawler_jab1", &"brawler_finisher_3"] + dirs, "loop_group_weak": &"short_charge",
	}
	moves.append(_mk(charged, _over(smash, {
		"id": &"brawler_charge_punch", "pose": &"heavy", "knockback": Vector3(0, 4.0, 13.0),
		"knockdown": true, "loop_group": &"blow_away",
		"smash_variants": [&"brawler_smash_up", &"brawler_smash_down", &"brawler_smash_left", &"brawler_smash_right"],
	})))
	# Forward: uppercut launcher.
	moves.append(_mk(charged, _over(smash, {
		"id": &"brawler_smash_up", "pose": &"uppercut", "height": HIGH, "guard_results": G_KI_HIGH,
		"knockback": Vector3(0, 9.5, 1.5), "knockdown": true, "loop_group": &"launch",
		"loop_group_weak": &"short_charge_up", "hitbox_offset": Vector3(0.1, 1.5, 0.85),
	})))
	# Back: hammer blow, slams the victim into a ground bounce.
	moves.append(_mk(charged, _over(smash, {
		"id": &"brawler_smash_down", "pose": &"hammer", "height": LOW, "guard_results": G_KI_LOW,
		"knockback": Vector3(0, -4.0, 3.0), "knockdown": true, "ground_bounce": true, "loop_group": &"bounce",
		"loop_group_weak": &"short_charge_down", "short_knockback": Vector3(0, -4.0, 1.5),
		"hitbox_offset": Vector3(0.1, 0.95, 0.9), "hitbox_radius": 0.6,
	})))
	# Sides: back-fist knocking the victim away to that side.
	moves.append(_mk(charged, _over(smash, {
		"id": &"brawler_smash_left", "pose": &"smash_left", "loop_group": &"knock_away",
		"loop_group_weak": &"short_charge_side", "short_cancel_into": [&"brawler_jab1", &"brawler_finisher_4"] + dirs,
		"knockback": Vector3(-13.0, 2.5, 3.0), "knockdown": true, "hitbox_offset": Vector3(-0.25, 1.35, 0.85),
	})))
	moves.append(_mk(charged, _over(smash, {
		"id": &"brawler_smash_right", "pose": &"smash_right", "loop_group": &"knock_away",
		"loop_group_weak": &"short_charge_side", "short_cancel_into": [&"brawler_jab1", &"brawler_finisher_4"] + dirs,
		"knockback": Vector3(13.0, 2.5, 3.0), "knockdown": true, "hitbox_offset": Vector3(0.25, 1.35, 0.85),
	})))
	# Held Y body blow: no fall (not a smash); God Hand's converter instead,
	# from FighterTuning.charge_stun_ratio it stuns (dizzy) for a follow-up.
	moves.append(_mk(charged, {
		"id": &"brawler_charge_kick", "pose": &"charge_kick", "startup": 20, "recovery": 46,
		"charge_frame": 12, "charge_max_frames": 60, "charge_damage_mult": 2.0, "charge_guard_mult": SMASH_KI_GUARD_MULT,
		"damage": 70.0, "hitstun": 28, "stagger_frames": 36, "knockback": Vector3(0, 0, 6.0),
		"loop_group": &"body_blow",
		"guard_stun": 20, "guard_ki_cost": SMASH_KI_GUARD_COST, "hitbox_offset": Vector3(0.1, 1.15, 0.95),
		"lunge_speed": 7.0, "lunge_start": 12, "lunge_frames": 8, "cancel_start": 24, "cancel_end": 44,
		"cancel_into": [&"brawler_jab1"] + dirs,  # the stun converter: follow up on hit
	}))
	# --- Air / dash -------------------------------------------------------------
	# Jump attacks end on landing. LIGHT: quick overhead kick.
	moves.append(_mk({}, {
		"id": &"brawler_jump_kick", "button": LIGHT, "pose": &"jump_kick", "guard_results": G_OVERHEAD,
		"startup": 6, "active": 8, "recovery": 10, "damage": 50.0, "hitstun": 24,
		"knockback": Vector3(0, 0, 3.0), "guard_stun": 12, "guard_ki_cost": 10.0,
		"hitbox_offset": Vector3(0.1, 0.7, 0.8), "hitbox_radius": 0.55, "land_cancel": true,
	}))
	# HEAVY (close range): diving kick, the lunge angles down onto the target.
	moves.append(_mk({}, {
		"id": &"brawler_dive_kick", "button": HEAVY, "pose": &"dive_kick", "guard_results": G_KI_HIGH,
		"startup": 8, "active": 12, "recovery": 12, "damage": 65.0, "hitstun": 28,
		"knockback": Vector3(0, 3.0, 4.0), "knockdown": true, "is_heavy": true,
		"guard_stun": 16, "guard_ki_cost": KI_GUARD_COST, "hitbox_offset": Vector3(0.1, 0.45, 0.75),
		"hitbox_radius": 0.55, "lunge_speed": 9.0, "lunge_start": 6, "lunge_frames": 14, "land_cancel": true,
	}))
	# Back + HEAVY at an airborne target (Fighter._try_air_smash): teleport
	# onto their back (FighterTuning.air_smash_*), hang through a double axe
	# handle (MoveTracks air_hammer) and slam them into a ground bounce; the
	# attacker drops after it. The hitbox sits just over the feet, ahead:
	# the head and shoulders right below.
	moves.append(_mk({}, {
		"id": &"brawler_air_smash", "button": HEAVY, "pose": &"hammer", "guard_results": G_KI,
		"startup": 10, "active": 5, "recovery": 24, "damage": 80.0, "hitstun": 30,
		"knockback": Vector3(0, -12.0, 1.5), "knockdown": true, "ground_bounce": true, "loop_group": &"slam",
		"is_heavy": true, "shake": 0.45, "z_counterable": true, "guard_stun": 16, "guard_ki_cost": KI_GUARD_COST,
		"hitbox_offset": Vector3(0.05, 0.2, 0.4), "hitbox_radius": 0.6,
		"air_hang_frames": 15, "land_cancel": true,
	}))
	# --- Duck kick: HEAVY during a duck, God Hand style low kick that stays
	# under highs. Trips like the low kick; supers can follow a hit.
	moves.append(_mk({}, {
		"id": &"brawler_duck_kick", "button": HEAVY, "pose": &"duck_kick", "height": LOW,
		"guard_results": G_HEAVY_LOW, "low_profile": true, "is_heavy": true,
		"startup": 6, "active": 4, "recovery": 18, "damage": 55.0, "hitstun": 26,
		"knockback": Vector3(0, 2.5, 1.5), "knockdown": true, "guard_stun": 12, "guard_ki_cost": KI_GUARD_COST,
		"hitbox_offset": Vector3(0.1, 0.3, 0.95), "hitbox_radius": 0.5, "lunge_speed": 3.0, "lunge_frames": 6,
		"special_cancelable": true, "cancel_requires_hit": true, "cancel_start": 8, "cancel_end": 26,
	}))
	# --- Get-up strike: LIGHT while lying. Capoeira-style spin on the hands,
	# legs sweeping a full circle low around the body (hits on every side,
	# pushing each victim away). Invulnerable through the spin
	# (FighterTuning.getup_attack_invuln_frames); a blocked one is punishable.
	moves.append(_mk({}, {
		"id": &"brawler_getup_kick", "button": LIGHT, "pose": &"getup_kick", "height": LOW, "track_frames": 0,
		"guard_results": G_HEAVY_LOW, "low_profile": true, "is_heavy": true, "radial": true,
		"startup": 6, "active": 10, "recovery": 20, "damage": 45.0, "hitstun": 26,
		"knockback": Vector3(0, 3.0, 4.0), "knockdown": true, "guard_stun": 12, "guard_ki_cost": KI_GUARD_COST,
		"hitbox_offset": Vector3(0, 0.4, 0), "hitbox_radius": 1.25,
	}))
	moves.append(_mk({}, {
		"id": &"brawler_dash_punch", "button": LIGHT, "pose": &"dash_punch", "guard_results": G_KI, "z_counterable": true,
		"startup": 6, "active": 5, "recovery": 18, "damage": 60.0, "hitstun": 26,
		"knockback": Vector3(0, 3.0, 6.0), "knockdown": true, "is_heavy": true,
		"guard_stun": 14, "guard_ki_cost": KI_GUARD_COST, "hitbox_offset": Vector3(0, 1.3, 0.9),
		"hitbox_radius": 0.55, "lunge_speed": 10.0, "lunge_frames": 10,
	}))
	# --- Throw (THROW button): grab through guard, broken by a timed GUARD -----
	# Damage / knockback land when it executes; a whiff is long to punish.
	moves.append(_mk({}, {
		"id": &"brawler_throw", "button": THROW, "pose": &"throw", "is_throw": true,
		"startup": 5, "active": 3, "recovery": 28, "damage": 90.0, "hitstun": 30,
		"knockback": Vector3(0, 5.0, 5.5), "knockdown": true, "is_heavy": true,
		"hitbox_offset": Vector3(0, 1.1, 0.7), "hitbox_radius": 0.45, "track_frames": 3,
	}))
	# --- Counter guard follow-up: forced launcher out of a caught hit ----------
	moves.append(_mk({}, {
		"id": &"brawler_counter", "pose": &"finisher", "guard_results": G_HEAVY_MID,
		"startup": 3, "active": 4, "recovery": 22, "damage": 70.0, "hitstun": 30,
		"knockback": Vector3(0, 7.0, 3.0), "knockdown": true, "is_heavy": true,
		"guard_stun": 16, "guard_ki_cost": KI_GUARD_COST, "hitbox_offset": Vector3(0, 1.35, 0.9),
		"hitbox_radius": 0.55, "lunge_speed": 3.0, "lunge_frames": 6,
		"special_cancelable": true, "cancel_requires_hit": true, "cancel_start": 8, "cancel_end": 30,
	}))
	# --- Ki blast ---------------------------------------------------------------
	var blast_hit := _mk({}, {
		"id": &"brawler_ki_blast_shot", "pose": &"", "active": 1, "damage": 25.0, "hitstun": 16,
		"knockback": Vector3(0, 0, 2.0), "guard_stun": 8, "guard_ki_cost": 6.0, "hitstop": 3,
		"hitbox_offset": Vector3(0.2, 1.35, 0.8), "hitbox_radius": 0.3,
		"travel_speed": 22.0, "lifetime_frames": 70, "ki_gain": NO_HIT_KI, "ki_power": KI_POWER_BLAST,
	})
	_save_move(blast_hit)
	moves.append(_mk({}, {
		"id": &"brawler_ki_blast", "button": BLAST, "pose": &"ki_blast",
		"startup": 8, "active": 0, "recovery": 16, "damage": 0.0,
		"spawn_kind": &"ki_blast", "spawn_frame": 8, "spawn_move": blast_hit,
		"air_hang_frames": 14,  # fired while jumping: brief air stall
		"hold_gate": true, "charge_move": &"brawler_ki_blast_charged",
	}))
	# Held (BLAST, or Y out of close range): BT3 charged ki blast, a bigger,
	# slower ball that blows the victim away. Costs extra ki
	# (FighterTuning.ki_blast_charge_extra_cost); the charge only times it.
	var charged_hit := _mk({}, {
		"id": &"brawler_ki_blast_charged_shot", "pose": &"", "active": 1, "damage": 60.0, "hitstun": 24,
		"knockback": Vector3(0, 4.0, 6.0), "knockdown": true, "is_heavy": true, "guard_results": G_KI,
		"guard_stun": 14, "guard_ki_cost": KI_GUARD_COST, "hitbox_offset": Vector3(0.2, 1.35, 0.8), "hitbox_radius": 0.5,
		"travel_speed": 18.0, "lifetime_frames": 80, "ki_gain": NO_HIT_KI, "ki_power": KI_POWER_CHARGED,
	})
	_save_move(charged_hit)
	moves.append(_mk({}, {
		"id": &"brawler_ki_blast_charged", "button": BLAST, "pose": &"ki_blast",
		"startup": 10, "active": 0, "recovery": 20, "damage": 0.0, "charge_frame": 3, "charge_max_frames": 30,
		"spawn_kind": &"ki_blast", "spawn_frame": 10, "spawn_move": charged_hit, "air_hang_frames": 20,
	}))
	# --- Super 1: rush (auto combo when the first hit lands) -------------------
	var rush := {"single_target": true, "grants_hit_ki": false, "guard_stun": 12, "guard_ki_cost": 15.0, "hitbox_radius": 0.55,
		"hitstop": 3, "special_cancelable": false, "guard_results": G_KI}
	moves.append(_mk(rush, {
		"id": &"brawler_rush", "pose": &"dash_punch", "startup": 8, "active": 6, "recovery": 30,
		"damage": 40.0, "hitstun": 40, "knockback": Vector3(0, 0, 0.5),
		"hitbox_offset": Vector3(0, 1.3, 0.9), "lunge_speed": 14.0, "lunge_frames": 14,
		"track_frames": 14, "auto_next_on_hit": &"brawler_rush_2",
		"guard_ki_cost": 100.0,  # BT3: a guarded rush super costs the defender a bar
	}))
	var chain := [[&"brawler_rush_2", &"jab", &"brawler_rush_3"], [&"brawler_rush_3", &"hook", &"brawler_rush_4"],
		[&"brawler_rush_4", &"kick", &"brawler_rush_finish"]]
	for c: Array in chain:
		moves.append(_mk(rush, {
			"id": c[0], "pose": c[1], "startup": 3, "active": 2, "recovery": 6,
			"damage": 35.0, "hitstun": 30, "knockback": Vector3(0, 0, 0.5),
			"hitbox_offset": Vector3(0, 1.3, 0.85), "lunge_speed": 2.0, "lunge_frames": 4,
			"auto_next_on_hit": c[2],
		}))
	moves.append(_mk(rush, {
		"id": &"brawler_rush_finish", "pose": &"finisher", "startup": 6, "active": 3, "recovery": 28,
		"damage": 120.0, "hitstun": 40, "knockback": Vector3(0, 8.0, 9.0), "knockdown": true,
		"is_heavy": true, "hitstop": 14, "hitbox_offset": Vector3(0, 1.3, 0.85),
	}))
	# --- Super 2: beam (neutral SPECIAL) ------------------------------------------
	var beam_hit := _mk({}, {
		# Head grows out at 25 m/s (full 18 m in ~43 f, mid range in ~20 f),
		# bending up to 1.5 deg/f toward the target until 4 m from it; 72 f
		# active = travel + ~29 f at full length (caster recovery is 80).
		"id": &"brawler_beam_shot", "active": 72, "damage": 18.0, "hitstun": 18, "ki_power": KI_POWER_BEAM,
		"travel_speed": 25.0, "beam_homing_deg": 1.5, "beam_homing_stop_distance": 4.0,
		"knockback": Vector3(0, 0, 1.0), "guard_stun": 12, "guard_ki_cost": 12.0, "hitstop": 1,
		"multi_hit_interval": 6, "grants_hit_ki": false, "is_heavy": true, "guard_results": G_KI,
		"hitbox_offset": Vector3(0, 1.35, 0.6), "hitbox_radius": 0.7, "hitbox_length": 18.0,
	})
	_save_move(beam_hit)
	moves.append(_mk({}, {
		"id": &"brawler_beam", "pose": &"beam", "startup": 18, "active": 0, "recovery": 80,
		"damage": 0.0, "spawn_kind": &"beam", "spawn_frame": 18, "spawn_move": beam_hit,
		"air_hang_frames": -1,  # fired while jumping: hangs until the beam ends
	}))
	# --- Ultimate: bigger beam (back + SPECIAL, full gauge) -----------------
	# (Every character's: is_unblockable on whatever hits, only a dodge beats
	# it; is_ultimate on each move its user goes through, tanking weak ki.)
	var ult_hit := _mk({}, {
		# Slower, fatter, homes less: 20 m/s (full 22 m in ~66 f), 1 deg/f
		# until 5 m out; 110 f active (caster recovery is 120).
		"id": &"brawler_ultimate_shot", "active": 110, "damage": 22.0, "hitstun": 18, "ki_power": KI_POWER_ULTIMATE,
		"travel_speed": 20.0, "beam_homing_deg": 1.0, "beam_homing_stop_distance": 5.0,
		"knockback": Vector3(0, 0, 1.0), "hitstop": 1,
		"multi_hit_interval": 5, "grants_hit_ki": false, "is_heavy": true, "is_unblockable": true,
		"hitbox_offset": Vector3(0, 1.3, 0.6), "hitbox_radius": 1.4, "hitbox_length": 22.0,
	})
	_save_move(ult_hit)
	moves.append(_mk({}, {
		"id": &"brawler_ultimate", "pose": &"beam", "startup": 30, "active": 0, "recovery": 120,
		"damage": 0.0, "spawn_kind": &"beam", "spawn_frame": 30, "spawn_move": ult_hit,
		"air_hang_frames": -1, "is_ultimate": true,
	}))

	for m: Resource in moves:
		_save_move(m)

	var d := CharacterDefScript.new()
	d.id = &"brawler"
	d.display_name = "Brawler"
	d.health_bars = 3
	d.color = Color(0.85, 0.35, 0.15)
	d.tagline = "All-rounder"
	d.difficulty = 1
	d.traits = PackedStringArray(["Balanced: the place to start", "No stand-out strength"])
	var typed: Array[MoveData] = []
	for m: Resource in moves:
		typed.append(load(m.resource_path))
	d.moves = typed
	d.light_string.assign([&"brawler_jab1", &"brawler_jab2", &"brawler_hook", &"brawler_kick", &"brawler_ender"])
	d.heavy = &"brawler_kick_mid"
	d.heavy_high = &"brawler_upper_hook"
	d.heavy_low = &"brawler_sweep"
	d.finisher = &"brawler_finisher"
	d.jump_attack = &"brawler_jump_kick"
	d.jump_heavy = &"brawler_dive_kick"
	d.air_smash = &"brawler_air_smash"
	d.duck_heavy = &"brawler_duck_kick"
	d.getup_attack = &"brawler_getup_kick"
	d.dash_attack = &"brawler_dash_punch"
	d.ki_blast = &"brawler_ki_blast"
	d.throw = &"brawler_throw"
	d.counter = &"brawler_counter"
	d.super1 = &"brawler_rush"
	d.super2 = &"brawler_beam"
	d.ultimate = &"brawler_ultimate"
	return d


## Roster variants of the base moveset, so they follow every Brawler change.
## damage / guard_ki scale hits, frames scales startup + recovery (and the
## frames that depend on them), reach scales the hitbox's z and radius,
## height its y (keep highs reaching short fighters and over a duck: see
## tests/characters_test). armor_heavies = MoveData.armor_hits on heavies.
## `moves` overrides single moves after scaling, keyed by the id without
## "brawler_"; `drops` leaves out the ones a kit of its own replaces
## (docs/roster_kits.md). Balance: tools/matchup_sim.tscn.
func _profiles() -> Array[Dictionary]:
	var roster: Array[Dictionary] = [
		{  # Tall striker (Sagat, God Hand's big enemies): out-ranges and hits
			# hardest, but its heavies and steps are slow and it's a big target.
			"id": &"titan", "name": "Titan", "color": Color(0.55, 0.3, 0.75),
			"tagline": "Long-reach striker", "difficulty": 2,
			"traits": ["Longest reach, hardest hits", "Quick jab, slow heavies, a big target"],
			"body_scale": Vector3(1.12, 1.25, 1.12),
			"model": "res://assets/models/fighter_titan.glb", "health_bars": 3,
			"damage": 1.12, "frames": 1.12, "reach": 1.22, "height": 1.1, "guard_ki": 1.15,
			"stats": {
				"max_health": 1050.0, "walk_speed": 5.4, "dash_speed": 13.5, "jump_velocity": 6.8,
				"body_height": 2.25, "body_radius": 0.5, "duck_height": 1.1, "lying_height": 0.5,
				"sway_distance": 1.6, "backflip_distance": 2.6, "attack_track_turn_deg": 360.0,
				"knockback_taken_mult": 0.9,
			},
			# Long, slow, heavy strides: knees bent, the body dropping hard on
			# each footfall, heavy arms swinging low.
			"gait": {
				"step_legs": 0.84, "side_step_legs": 0.78, "duty": 0.47, "slow_duty": 0.62,
				"side_duty": 0.28, "lift": 0.16, "heel_strike_deg": 20.0, "toe_off_deg": 22.0,
				"crouch": 0.12, "side_crouch": 0.13, "bounce": 0.035, "bounce_sharpness": 2.5,
				"bounce_low_at": 0.35, "sway": 0.025, "roll_deg": 3.0, "hip_yaw_deg": 12.0,
				"twist_deg": 11.0, "lean_deg": 6.0, "arm_swing_deg": 9.0, "elbow_pump_deg": 4.0,
				"arm_drop_deg": 15.0, "stance_width": 0.36,
			},
			"hit_fx": &"slash",
			"drops": ["rush", "rush_2", "rush_3", "rush_4", "rush_finish", "beam", "ultimate"],
			"moves": {
				# His opener keeps the Brawler's speed: any slower and it lands
				# after a strong CPU's reaction time, so every string is answered.
				"jab1": {"startup": 7, "cancel_start": 11},
				# Lance: thin, fast and long, thrown after a slower wind-up.
				"ki_blast": {"pose": &"lance", "startup": 15, "spawn_frame": 15, "recovery": 22},
				"ki_blast_shot": {"damage": 40.0 * DAMAGE_SCALE, "hitstun": 20, "knockback": Vector3(0, 0, 3.0),
					"guard_ki_cost": 10.0, "hitbox_offset": Vector3(0.2, 1.5, 1.0), "hitbox_radius": 0.14,
					"hitbox_length": 1.5, "travel_speed": 38.0, "lifetime_frames": 44},
				"ki_blast_charged": {"pose": &"lance"},
				"ki_blast_charged_shot": {"damage": 80.0 * DAMAGE_SCALE, "hitbox_offset": Vector3(0.2, 1.5, 1.0),
					"hitbox_radius": 0.22, "hitbox_length": 2.4, "travel_speed": 40.0, "lifetime_frames": 44},
			},
		},
		{  # Fat bruiser (God Hand): most health, shrugs off launches and jabs
			# through its heavies, but the slowest and widest target. Throws and
			# heavies beat the armor.
			"id": &"bulk", "name": "Bulk", "color": Color(0.3, 0.6, 0.35),
			"tagline": "Armoured bruiser", "difficulty": 2,
			"traits": ["Heavies take a hit and keep going", "Slowest mover, widest target"],
			"body_scale": Vector3(1.45, 1.02, 1.4), "belly_radius": 0.3,
			"model": "res://assets/models/fighter_bulk.glb", "health_bars": 4,
			"damage": 1.0, "frames": 1.18, "reach": 1.05, "height": 1.0, "guard_ki": 1.1,
			"armor_heavies": 1, "hit_fx": &"shock",
			"drops": ["rush", "rush_2", "rush_3", "rush_4", "rush_finish", "beam", "ultimate"],
			"stats": {
				"max_health": 1170.0, "walk_speed": 4.2, "dash_speed": 12.0, "jump_velocity": 6.2,
				"body_height": 1.85, "body_radius": 0.6, "duck_height": 1.2, "lying_height": 0.5,
				"sway_distance": 1.2, "backflip_distance": 2.0, "knockback_taken_mult": 0.65,
			},
			# Short, wide waddle: toes out, low feet, rolling from foot to foot
			# with the arms held out.
			"gait": {
				# Feet about under the hips, toes barely out (the knees bend over
				# the toes): the waddle is the hips and torso rolling over each
				# foot, not a squat on wide-splayed legs. Kept small (sway and
				# roll scale with his wide body): more reads as swinging side to
				# side walking forward and back.
				"step_legs": 0.64, "back_step_scale": 0.85, "side_step_legs": 0.8, "duty": 0.56,
				"back_duty": 0.58, "side_duty": 0.45, "slow_duty": 0.65, "stance_width": 0.3,
				"side_stance_width": 0.2, "toe_out_deg": 7.0, "lift": 0.08, "heel_strike_deg": 8.0,
				"toe_off_deg": 14.0, "crouch": 0.02, "side_crouch": 0.03, "bounce": 0.02,
				"bounce_sharpness": 1.6, "bounce_low_at": 0.5, "sway": 0.03, "roll_deg": 3.5, "hip_yaw_deg": 4.0,
				"twist_deg": 5.0, "lean_deg": 3.0, "arm_swing_deg": 8.0, "elbow_pump_deg": 4.0,
				"arm_out_deg": 28.0,
			},
			"moves": {
				"dash_punch": {"pose": &"belly_bump", "hitbox_radius": 0.75, "knockback": Vector3(0, 3.5, 8.0)},
				"throw": {"damage": 130.0 * DAMAGE_SCALE},
				# Belly burst: a fat, slow ball bounced off the gut, short-lived;
				# it swallows ordinary blasts (held: charged ones too).
				"ki_blast_shot": {"damage": 34.0 * DAMAGE_SCALE, "hitstun": 20, "knockback": Vector3(0, 0, 3.5),
					"guard_ki_cost": 10.0, "hitbox_offset": Vector3(0, 1.05, 1.0), "hitbox_radius": 0.55,
					"travel_speed": 11.0, "lifetime_frames": 42, "ki_power": KI_POWER_CHARGED},
				"ki_blast": {"pose": &"belly_burst", "startup": 12, "spawn_frame": 12, "recovery": 18},
				"ki_blast_charged_shot": {"damage": 72.0 * DAMAGE_SCALE, "hitbox_offset": Vector3(0, 1.05, 1.0),
					"hitbox_radius": 0.8, "travel_speed": 12.0, "lifetime_frames": 48, "ki_power": KI_POWER_BEAM},
				"ki_blast_charged": {"pose": &"belly_burst"},
			},
		},
		{  # Small speedster: fastest hands and feet, cheap teleports, fast ki,
			# but short reach, weak hits, little health and flies far when hit.
			"id": &"sprite", "name": "Sprite", "color": Color(0.9, 0.75, 0.2),
			"tagline": "Fast but fragile", "difficulty": 3,
			"traits": ["Cheap teleports, quick ki", "Short reach, flies far when hit"],
			"body_scale": Vector3(0.78, 0.8, 0.78),
			"model": "res://assets/models/fighter_sprite.glb", "health_bars": 2,
			"damage": 0.84, "frames": 0.8, "reach": 0.9, "height": 0.92, "guard_ki": 0.85,
			"stats": {
				"max_health": 850.0, "walk_speed": 7.6, "dash_speed": 19.0, "jump_velocity": 8.6,
				"body_height": 1.45, "body_radius": 0.36, "duck_height": 0.75, "lying_height": 0.4,
				"sway_distance": 1.9, "backflip_distance": 3.3, "knockback_taken_mult": 1.2,
				"teleport_cost_bars": 0.75, "teleport_max_per_combo": 3, "charge_hold_frames": 10,
				"ki_charge_per_frame": 100.0 / 62.0,
			},
			# Quick, springy, light: long bounding steps for its size, high
			# knees, arms pumping; a quick shuffle sideways (short legs).
			"gait": {
				"step_legs": 1.25, "side_step_legs": 1.0, "duty": 0.3, "back_duty": 0.38,
				"side_duty": 0.18, "slow_duty": 0.55, "stance_width": 0.3, "lift": 0.2,
				"heel_strike_deg": 12.0, "toe_off_deg": 34.0, "crouch": 0.07, "bounce": 0.045,
				"bounce_sharpness": 0.8, "sway": 0.01, "roll_deg": 1.0, "lean_deg": 12.0,
				"back_lean_deg": 2.0, "arm_swing_deg": 32.0, "elbow_pump_deg": 22.0,
			},
			"hit_fx": &"star",
			"drops": ["rush", "rush_2", "rush_3", "rush_4", "rush_finish", "beam", "ultimate"],
			"moves": {
				# Twin darts: two weak, quick shots thrown wide that curve in.
				"ki_blast": {"spawn_count": 2, "spawn_spread_deg": 30.0},
				"ki_blast_shot": {"damage": 13.0 * DAMAGE_SCALE, "hitstun": 14, "knockback": Vector3(0, 0, 1.2),
					"hitbox_offset": Vector3(0, 1.1, 0.7), "hitbox_radius": 0.2, "travel_speed": 24.0,
					"lifetime_frames": 56, "homing_deg": 80.0},
				"ki_blast_charged": {"spawn_count": 2, "spawn_spread_deg": 30.0},
				"ki_blast_charged_shot": {"damage": 30.0 * DAMAGE_SCALE, "hitbox_offset": Vector3(0, 1.1, 0.7),
					"hitbox_radius": 0.32, "travel_speed": 20.0, "lifetime_frames": 64, "homing_deg": 120.0,
					"guard_ki_cost": 20.0},
			},
		},
	]
	roster.append_array(_generals())
	return roster


## Story mode's dragon generals (docs/SPEC_story.md §10.2): CPU-only bosses
## on the dragon-folk body (build_fighter.py char=dragon), one clear play
## style each, ids by style (saves and shop refs use them; display names are
## placeholders until the story names them). Not in the lobby roster:
## CharacterRegistry.GENERAL_IDS. Their CPU side is Tuning.cpu.boss_profiles.
## Every general: 5 HUD bars, super armour on its heavies (armor_heavies >= 1),
## a big hurtbox and short knockback. Numbers are starting picks for
## `coop_sim story=` to tune.
func _generals() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: Dictionary in [
		{  # Grappler ("the clinch", docs/story_generals_kits.md §4.1): high/low grabs,
			# grab armour, mashable holds, can't be thrown, Heel turn grab chains & Belt lasso.
			"id": &"dragon_grappler", "name": "Grip General", "color": Color(0.7, 0.45, 0.2),
			"skills": [&"iron_grip"],
			# Bronze scales, cream plates, a red wrestler's belt and wraps.
			"palette": {"skin": Color(0.93, 0.83, 0.6), "cloth": Color(0.5, 0.09, 0.07),
				"trim": Color(0.93, 0.88, 0.74), "hair": Color(0.22, 0.11, 0.05)},
			"tagline": "Iron-grip grappler", "traits": ["High/low grabs & holds", "Can't be thrown; Heel turn chains"],
			"scale": 1.25, "damage": 1.1, "frames": 1.12, "reach": 1.12, "height": 1.1, "guard_ki": 1.1,
			"stats": {"max_health": 1450.0, "walk_speed": 5.0, "dash_speed": 13.5, "knockback_taken_mult": 0.7},
			"moves": {},
		},
		{  # Zoner ("the furnace", docs/story_generals_kits.md §4.2): heat + vent,
			# burning ground patches, fireballs that eat ki, fire breath, sweeping furnace.
			"id": &"dragon_zoner", "name": "Flame General", "color": Color(0.85, 0.2, 0.1),
			# Breathes its beams (the breath and the super) from the mouth.
			"ki_fx": &"fire_breath",
			"skills": [&"furnace", &"retreating_breath"],
			# Red scales, ember-orange plates, a charcoal coat.
			"palette": {"skin": Color(1.0, 0.66, 0.22), "cloth": Color(0.13, 0.1, 0.1),
				"trim": Color(0.96, 0.9, 0.78), "hair": Color(0.17, 0.05, 0.04)},
			"tagline": "Fire-breathing zoner", "traits": ["Furnace heat & burning ground", "Fire breath & firestorm"],
			"scale": 1.18, "damage": 1.15, "frames": 1.0, "reach": 1.05, "height": 1.05, "guard_ki": 1.0,
			"stats": {"max_health": 1500.0, "walk_speed": 5.6, "dash_speed": 15.0, "knockback_taken_mult": 0.8,
				"ki_charge_per_frame": 100.0 / 50.0, "ki_blast_cost": 7.0},
			"moves": {
				# Fire breath (super2): 7 m cone, wide, fast, homes hard, ki guard drains ki.
				"beam_shot": {"hitbox_length": 7.0, "hitbox_radius": 1.1, "travel_speed": 30.0,
					"beam_homing_deg": 3.0, "beam_homing_stop_distance": 2.0, "active": 50,
					"damage": 20.0 * DAMAGE_SCALE, "guard_results": G_KI, "guard_ki_cost": 10.0},
				"beam": {"startup": 12, "spawn_frame": 12, "recovery": 52, "heat_gain": 26, "exclusive": true},
				# Ember (ki_blast): quick, cheap fireball that swallows ki blasts; held = Lobbed fireball.
				"ki_blast_shot": {"ki_power": KI_POWER_BEAM, "hitbox_radius": 0.32, "travel_speed": 24.0,
					"damage": 30.0 * DAMAGE_SCALE},
				"ki_blast": {"startup": 6, "spawn_frame": 6, "recovery": 12, "heat_gain": 10,
					"charge_move": &"dragon_zoner_lobbed_fireball", "exclusive": true},
				# Short 2-hit light string up close (jab1 -> jab2, no further chain).
				"jab2": {"cancel_into": []},
			},
		},
		{  # Clawer ("the raider", docs/story_generals_kits.md §4.3): claws shred
			# guard ki, frenzy per hit landed (faster startups, longer strings),
			# feints, pounce, cross-ups; thin skin; Feral turn.
			"id": &"dragon_clawer", "name": "Claw General", "color": Color(0.2, 0.55, 0.3),
			"skills": [&"rend"],
			# Green scales, lime plates, short brown leather pants.
			"palette": {"skin": Color(0.78, 0.86, 0.48), "cloth": Color(0.32, 0.2, 0.12),
				"trim": Color(0.96, 0.95, 0.86), "hair": Color(0.05, 0.16, 0.08)},
			"tagline": "Frenzied raider", "traits": ["Claws shred your guard: dodge",
				"Frenzy grows with every hit it lands"],
			"scale": 1.1, "damage": 1.25, "frames": 0.85, "reach": 1.03, "height": 1.0, "guard_ki": 0.95,
			# Thin skin: full knockback, the only general that juggles like you.
			"stats": {"max_health": 1650.0, "walk_speed": 6.8, "dash_speed": 18.0, "jump_velocity": 8.0,
				"knockback_taken_mult": 1.0},
			"moves": {},
		},
		{  # Warden ("the wall", docs/story_generals_kits.md §4.4): a shield that
			# guards every height and sends ki back until it cracks, counters, a
			# thrown shield, an absorbing ward, Judgement; frost on every hit; Unbound.
			"id": &"dragon_warden", "name": "Ward General", "color": Color(0.25, 0.4, 0.8),
			"skills": [&"aegis", &"frost"], "ki_fx": &"ice",
			# Blue scales, pale plates, saffron monk's cloth, a white sage's beard.
			"palette": {"skin": Color(0.8, 0.86, 0.95), "cloth": Color(0.9, 0.55, 0.15),
				"trim": Color(0.95, 0.95, 0.98), "hair": Color(0.92, 0.92, 0.95)},
			"tagline": "Frozen wall", "traits": ["Shield stops strikes and returns ki: flank or crack it",
				"Its chill builds up until you freeze"],
			"scale": 1.2, "damage": 1.1, "frames": 1.05, "reach": 1.08, "height": 1.05, "guard_ki": 1.15,
			"stats": {"max_health": 1450.0, "walk_speed": 5.2, "dash_speed": 14.0, "knockback_taken_mult": 0.75,
				"counter_guard_window_frames": 4},
			"moves": {},
		},
		{  # Phantom ("the shell game", docs/story_generals_kits.md §4.5): veils out
			# of hits for ki, blinks behind you, illusions; Unmasked turn.
			"id": &"dragon_phantom", "name": "Phantom General", "color": Color(0.5, 0.25, 0.65),
			# Violet scales, lavender plates, a near-black hood and cape.
			"palette": {"skin": Color(0.76, 0.66, 0.86), "cloth": Color(0.09, 0.07, 0.13),
				"trim": Color(0.86, 0.83, 0.96), "hair": Color(0.16, 0.1, 0.22)},
			"skills": [&"veil"],
			"tagline": "The shell game", "traits": ["Spends ki to vanish out of hits",
				"Illusions cast no shadow"],
			"scale": 1.12, "damage": 0.8, "frames": 0.95, "reach": 1.0, "height": 1.0, "guard_ki": 0.95,
			"stats": {"max_health": 1150.0, "walk_speed": 6.2, "dash_speed": 17.0, "knockback_taken_mult": 0.9,
				"teleport_frames": 12,
				"teleport_cost_bars": 0.75, "teleport_max_per_combo": 3, "vanish_escape_cost_bars": 1.25},
			"moves": {},
		},
		{  # Bulwark ("the fortress", docs/story_generals_kits.md §4.6): helm /
			# breastplate / greaves worn and broken by hit height, unthrowable while
			# plated, shockwave rings, a floor crack and a crushing leap; Stripped turn.
			"id": &"dragon_bulwark", "name": "Bulwark General", "color": Color(0.55, 0.55, 0.6),
			"skills": [&"plates"],
			# Grey scales under dark iron armour, oxblood cloth.
			"palette": {"skin": Color(0.8, 0.78, 0.7), "cloth": Color(0.38, 0.12, 0.1),
				"trim": Color(0.3, 0.31, 0.36), "hair": Color(0.12, 0.12, 0.14)},
			"tagline": "Armoured fortress", "traits": ["Plates by hit height, broken piece by piece",
				"Shockwave rings: jump them"],
			"scale": 1.32, "damage": 1.3, "frames": 1.22, "reach": 1.15, "height": 1.12, "guard_ki": 1.2,
			"armor_heavies": 2,
			"stats": {"max_health": 1700.0, "walk_speed": 4.4, "dash_speed": 12.5, "jump_velocity": 6.4,
				"knockback_taken_mult": 0.55},
			"moves": {},
		},
	]:
		out.append(_general(p))
	out.append_array(_emperor())
	return out


## The final boss, the Dragon Emperor (docs/SPEC_story.md §10.3): one fighter,
## a character per form (CharacterDef.phase_defs), so his body and stats are
## shared and only his skill, moves and CPU profile change.
## CharacterRegistry.BOSS_IDS, not a general.
func _emperor() -> Array[Dictionary]:
	var body := {
		"name": "Dragon Emperor", "color": Color(0.95, 0.95, 0.97),
		"model": "res://assets/models/fighter_dragon_emperor.glb",
		# White scales, ivory plates, crimson cloth, sapphire soles.
		"palette": {"primary_dark": Color(0.68, 0.71, 0.8), "skin": Color(0.93, 0.86, 0.72),
			"cloth": Color(0.62, 0.03, 0.09), "trim": Color(0.96, 0.92, 0.82),
			"hair": Color(0.1, 0.08, 0.11), "sole": Color(0.07, 0.25, 0.85)},
		"scale": 1.5, "damage": 1.15, "reach": 1.2, "height": 1.15, "guard_ki": 1.15, "moves": {},
	}
	var stats := {"max_health": 2200.0, "jump_velocity": 6.4, "knockback_taken_mult": 0.5}
	return [
		# 1: the greatsword. Wide and slow; blind up close; a missed heavy
		# sticks in the floor (Weight of gold).
		_general(_over(body, {
			"id": &"dragon_emperor", "skills": [&"heavy_blade"], "frames": 1.2, "armor_heavies": 2,
			"tagline": "The greatsword", "traits": ["No guard stops the blade: duck or flip a swing, sway a chop", "Blind up close; a missed heavy sticks in the floor"],
			"weapon": "res://assets/models/greatsword.glb", "stance": &"blade_idle",
			"phase_defs": [&"dragon_emperor_hand", &"dragon_emperor_gold"],
			"stats": _over(stats, {"walk_speed": 4.2, "dash_speed": 12.0}),
			"drops": ["jab1", "jab2", "hook", "kick", "ender", "finisher_1", "finisher_2", "finisher_3", "finisher_4",
				"finisher", "finisher_1_charged", "finisher_2_charged", "finisher_3_charged", "finisher_4_charged",
				"finisher_charged", "upper_hook", "upper_hook_charged", "sweep", "sweep_charged", "kick_mid",
				"charge_punch", "smash_up", "smash_down", "smash_left", "smash_right", "charge_kick", "dash_punch",
				"counter", "ki_blast", "ki_blast_charged", "rush", "rush_2", "rush_3", "rush_4", "rush_finish",
				"beam", "ultimate"],
		})),
		# 2: the Dragon Hand. Fast hands, no armour; slips light hits (Slip).
		_general(_over(body, {
			"id": &"dragon_emperor_hand", "skills": [&"slip"], "frames": 0.95,
			"tagline": "The Dragon Hand", "traits": ["Slips light hits, three at a time", "Winded once they are spent"],
			"stats": _over(stats, {"walk_speed": 6.0, "dash_speed": 16.0}),
			"claws": false,
			"moves": {
				"kick": {"pose": &"claw_smash_right", "hitbox_offset": Vector3(0.15, 1.5, 1.05), "hitbox_radius": 0.62},
				"ender": {"pose": &"uppercut", "hitbox_offset": Vector3(0.1, 1.6, 1.0)},
			},
		})),
		# 3: the Golden Emperor, out of the hoard: about 4 m of molten gold
		# with a maw in the chest and a health bar of its own (Gilded).
		_general(_over(body, {
			"id": &"dragon_emperor_gold", "name": "Golden Emperor", "color": Color(0.98, 0.72, 0.16),
			"model": "res://assets/models/fighter_dragon_emperor_gold.glb",
			"palette": {"primary_dark": Color(0.78, 0.46, 0.07), "skin": Color(1.0, 0.86, 0.42),
				"cloth": Color(0.95, 0.2, 0.04), "trim": Color(1.0, 0.9, 0.6),
				"hair": Color(0.12, 0.03, 0.02), "sole": Color(1.0, 0.45, 0.05)},
			"scale": 2.2, "skills": [&"gilded"], "frames": 1.2, "fresh_health": true,
			"weapon": "res://assets/models/greatsword.glb",
			"tagline": "The hoard itself", "traits": ["Nothing makes him flinch", "Beat him down to one knee"],
			"stats": _over(stats, {"max_health": 1500.0, "walk_speed": 3.2, "dash_speed": 11.0}),
			"claws": false,
			"gait": {"lift": 0.16, "bounce": 0.045},
			"drops": ["jab1", "jab2", "hook", "kick", "ender", "finisher_1", "finisher_2", "finisher_3", "finisher_4",
				"finisher", "finisher_1_charged", "finisher_2_charged", "finisher_3_charged", "finisher_4_charged",
				"finisher_charged", "upper_hook", "upper_hook_charged", "sweep", "sweep_charged", "kick_mid",
				"charge_punch", "smash_up", "smash_down", "smash_left", "smash_right", "charge_kick", "dash_punch",
				"counter", "ki_blast", "ki_blast_charged", "rush", "rush_2", "rush_3", "rush_4", "rush_finish",
				"beam", "ultimate", "throw"],
		})),
	]


## A general's profile: `p` plus what every general shares (the dragon body
## at a uniform `scale`, hurtbox and dodge distances to match, 5 bars,
## armour on heavies, hard to pick up).
func _general(p: Dictionary) -> Dictionary:
	var s: float = p["scale"]
	var g := p.duplicate(true)
	g.erase("scale")
	g["body_scale"] = Vector3(s, s, s)
	# Its own body (build_fighter.py char=<id>: horns, armour, clothes, claws
	# by style) and flames for ki.
	g["model"] = p.get("model", "res://assets/models/fighter_%s.glb" % p["id"])
	g["ki_fx"] = p.get("ki_fx", &"fire")
	g["metallic_gold"] = true
	g["claws"] = p.get("claws", true)
	g["health_bars"] = 5
	g["difficulty"] = 3
	g["armor_heavies"] = maxi(int(p.get("armor_heavies", 1)), 1)
	# A heavy, knees-bent prowl: shorter steps than the Brawler's stride,
	# which overreaches the dragon body's legs at a general's walk speed
	# (tests/walk_gait_test: ankles on their footfalls).
	var gait := {
		"step_legs": 0.8, "side_step_legs": 0.75, "duty": 0.5, "lift": 0.13, "crouch": 0.1, "side_crouch": 0.1,
		"bounce": 0.03, "lean_deg": 7.0, "arm_swing_deg": 12.0, "stance_width": 0.34,
	}
	gait.merge(p.get("gait", {}), true)
	g["gait"] = gait
	var stats := {
		"body_height": 1.8 * s, "body_radius": 0.45 * s * 1.1, "duck_height": 0.9 * s, "lying_height": 0.45 * s,
		"sway_distance": 1.6 / s * 1.1, "backflip_distance": 2.8 / s * 1.1,
	}
	stats.merge(p["stats"], true)
	g["stats"] = stats
	return g


## A character built from `base`'s moves scaled by profile `p`.
func _derive(base: Resource, p: Dictionary) -> Resource:
	var prefix := String(p["id"]) + "_"
	var moves: Array[MoveData] = []
	var overrides: Dictionary = p["moves"].duplicate()
	for src: Resource in base.moves:
		if String(src.id).trim_prefix(BASE_PREFIX) in p.get("drops", []):
			continue
		var m: Resource = _variant_move(src, p, prefix, overrides, false)
		_save_move(m)
		moves.append(load(m.resource_path))
	assert(overrides.is_empty(), "unknown move overrides: %s" % overrides)
	var d: Resource = base.duplicate()
	_rename_refs(d, prefix)
	d.id = p["id"]
	d.display_name = p["name"]
	d.color = p["color"]
	d.tagline = p.get("tagline", "")
	d.difficulty = p.get("difficulty", 1)
	d.traits = PackedStringArray(p.get("traits", []))
	d.body_scale = p["body_scale"]
	d.belly_radius = p.get("belly_radius", 0.0)
	d.model_path = p.get("model", "")
	d.health_bars = p.get("health_bars", 0)
	d.gait = p.get("gait", {}).duplicate()
	d.palette = p.get("palette", {}).duplicate()
	d.ki_fx = p.get("ki_fx", &"")
	d.hit_fx = p.get("hit_fx", &"")
	d.metallic_gold = bool(p.get("metallic_gold", false))
	d.weapon_path = p.get("weapon", "")
	d.stance = p.get("stance", &"")
	d.phase_defs.assign(p.get("phase_defs", []))
	d.fresh_health = p.get("fresh_health", false)
	var skill_list: Array[StringName] = []
	for sk: StringName in p.get("skills", []):
		skill_list.append(sk)
	d.skills = skill_list
	d.moves = moves
	if d.id == &"titan":
		_apply_titan_kit(d)
	elif d.id == &"bulk":
		_apply_bulk_kit(d)
	elif d.id == &"sprite":
		_apply_sprite_kit(d)
	elif d.id == &"dragon_zoner":
		_apply_zoner_kit(d)
	elif d.id == &"dragon_grappler":
		_apply_grappler_kit(d)
	elif d.id == &"dragon_bulwark":
		_apply_bulwark_kit(d)
	elif d.id == &"dragon_clawer":
		_apply_clawer_kit(d)
	elif d.id == &"dragon_warden":
		_apply_warden_kit(d)
	elif d.id == &"dragon_phantom":
		_apply_phantom_kit(d)
	elif d.id == &"dragon_emperor":
		_apply_emperor_kit(d)
	elif d.id == &"dragon_emperor_hand":
		_apply_emperor_hand_kit(d)
	elif d.id == &"dragon_emperor_gold":
		_apply_emperor_gold_kit(d)
	# The get-up strike stays invulnerable through its scaled spin.
	var getup: Resource = d.move(d.getup_attack)
	d.stat_overrides = p["stats"].duplicate()
	d.stat_overrides["getup_attack_invuln_frames"] = getup.startup + getup.active
	return d


## Adds `moves` (saved) to `d`, all kept out of the shop.
func _add_exclusive(d: Resource, moves: Array) -> void:
	for m: Resource in moves:
		m.exclusive = true
		_save_move(m)
		d.moves.append(load(m.resource_path))


## Dragon Emperor, form 1: the greatsword (docs/SPEC_story.md §10.3). Every
## cut starts past arm's length (hitbox_offset.z), so hugging him is safe but
## for the pommel. Heavies miss into the floor (whiff_punish, the
## `heavy_blade` skill). No guard, counter or vanish stops the blade; only the
## right dodge does (dodge_answers), and its line says which: a level swing is
## ducked or flipped away from, one coming straight down or straight at you is
## swayed. Only a throw or an ultimate stops him while he swings
## (super_armor); a miss leaves him open. The cue to dodge (&"blade_tell") comes
## BossTuning.blade_tell_lead_frames before it lands, and he has stopped
## turning by then or about then (track_frames).
func _apply_emperor_kit(d: Resource) -> void:
	for m: Resource in d.moves:
		m.exclusive = true
		_save_move(m)
	# (offset.z - radius must stay past the widest player's back at touching
	# distance, Bulk's: 1.95; emperor_kit_test hugs him with every body.)
	var blade := {"hitbox_radius": 0.4, "hitbox_length": 1.75, "exclusive": true, "is_heavy": true,
		"is_unblockable": true, "guard_results": [UNBL, UNBL, UNBL], "super_armor": true}
	# Level swings pass over the tallest duck (Bulk's 1.2 m), not over Sprite (1.45 m).
	var swing := {"dodge_answers": MoveData.DODGE_DUCK | MoveData.DODGE_BACKFLIP, "height": HIGH,
		"hitbox_offset": Vector3(0, 1.6, 2.45), "hitbox_radius": 0.35}
	var straight := {"dodge_answers": MoveData.DODGE_SWAY, "hitbox_offset": Vector3(0, 1.0, 2.5)}
	# Light string: two wide cuts, then a chop straight down that comes late.
	var cut := _over(blade, {"button": LIGHT, "is_heavy": false, "active": 5, "hitstun": 22, "lunge_speed": 3.5,
		"lunge_frames": 10, "loop_group": &"blade", "shake": 0.25})
	var cut1 := _mk(_over(cut, swing), {"id": &"dragon_emperor_cut1", "pose": &"blade_cut_right", "startup": 24, "recovery": 26,
		"damage": 75.0, "knockback": Vector3(-1.5, 0, 2.0), "swing_deg": Vector2(75, -70), "track_frames": 10,
		"cancel_start": 31, "cancel_end": 49, "cancel_into": [&"dragon_emperor_cut2"]})
	var cut2 := _mk(_over(cut, swing), {"id": &"dragon_emperor_cut2", "pose": &"blade_cut_left", "startup": 22, "recovery": 28,
		"damage": 80.0, "knockback": Vector3(1.5, 0, 2.0), "swing_deg": Vector2(-75, 70), "track_frames": 8,
		"cancel_start": 29, "cancel_end": 50, "cancel_into": [&"dragon_emperor_cut3"]})
	var cut3 := _mk(_over(cut, straight), {"id": &"dragon_emperor_cut3", "pose": &"blade_chop", "startup": 32, "active": 4,
		"recovery": 40, "is_heavy": true, "damage": 130.0, "knockback": Vector3(0, 4.0, 9.0), "track_frames": 18,
		"knockdown": true, "loop_group": &"blow_away", "shake": 0.45})
	# Up close: the pommel. Little damage, a shove back out to where it cuts
	# (the hilt, not the blade, and quick: it can be guarded), then a cut
	# follows by itself. That one has no blind spot: back in under it is no answer.
	var shove_cut := _mk(_over(cut, swing), {"id": &"dragon_emperor_shove_cut", "pose": &"blade_cut_right", "startup": 26,
		"recovery": 30, "damage": 90.0, "knockback": Vector3(-1.5, 0, 6.0), "swing_deg": Vector2(75, -70), "track_frames": 12,
		"hitbox_offset": Vector3(0, 1.6, 0.6), "hitbox_length": 3.6})
	var pommel := _mk({}, {"id": &"dragon_emperor_pommel", "button": LIGHT, "pose": &"blade_pommel", "is_heavy": true, "super_armor": true,
		"startup": 11, "active": 4, "recovery": 12, "chain_next": &"dragon_emperor_shove_cut", "damage": 35.0, "hitstun": 24, "stagger_frames": 26,
		"loop_group": &"push_back", "knockback": Vector3(0, 0, 15.0), "guard_results": G_FIN_MID, "guard_stun": 14,
		"guard_ki_cost": 12.0, "hitbox_offset": Vector3(0, 1.35, 0.95), "hitbox_radius": 0.6, "strike_range": 2.0,
		"shake": 0.3})
	# Cleave: overhead, a long wind-up; its crack runs on after a backflip.
	var crack := _mk({}, {"id": &"dragon_emperor_cleave_crack", "pose": &"", "height": LOW, "active": 1, "damage": 80.0,
		"hitstun": 22, "hitstop": 6, "knockback": Vector3(0, 4.0, 3.0), "knockdown": true, "loop_group": &"trip",
		"guard_results": [UNBL, UNBL, UNBL], "is_unblockable": true, "dodge_answers": MoveData.DODGE_SWAY,
		"grants_hit_ki": false, "shake": 0.3, "exclusive": true})
	_save_move(crack)
	var heavy := _over(blade, {"button": HEAVY, "strike_range": 4.8, "whiff_punish": true,
		"knockdown": true, "lunge_speed": 3.0, "lunge_frames": 12})
	var cleave := _mk(_over(heavy, straight), {"id": &"dragon_emperor_cleave", "pose": &"blade_cleave", "startup": 32, "active": 4,
		"recovery": 34, "damage": 190.0, "hitstun": 34, "knockback": Vector3(0, -4.0, 4.0), "ground_bounce": true,
		"loop_group": &"bounce", "track_frames": 18, "spawn_kind": &"hazard_crack", "spawn_frame": 32,
		"spawn_move": load(crack.resource_path), "hitstop": 12, "shake": 0.7})
	# Level: all the way round, so nowhere beside or behind him is safe.
	var level := _mk(_over(heavy, swing), {"id": &"dragon_emperor_level", "pose": &"blade_level", "startup": 28,
		"active": 9, "recovery": 36, "damage": 140.0, "hitstun": 30, "knockback": Vector3(-4.0, 4.0, 8.0),
		"loop_group": &"blow_away", "track_frames": 14, "swing_deg": Vector2(100, -260), "shake": 0.5})
	# Reap: a backhand from his left, stepping in.
	var reap := _mk(_over(heavy, swing), {"id": &"dragon_emperor_reap", "pose": &"blade_reap", "startup": 26, "active": 6,
		"recovery": 34, "damage": 115.0, "hitstun": 28, "knockback": Vector3(2.0, 4.0, 3.0), "loop_group": &"trip",
		"track_frames": 12, "swing_deg": Vector2(-80, 80), "shake": 0.4})
	# Thrust (dash attack): point first across the ring. Sway: he overruns.
	var thrust := _mk(_over(heavy, straight), {"id": &"dragon_emperor_thrust", "button": LIGHT, "pose": &"blade_thrust", "startup": 28,
		"active": 18, "recovery": 42, "damage": 150.0, "hitstun": 30, "knockback": Vector3(0, 4.0, 13.0),
		"loop_group": &"blow_away", "strike_range": 0.0, "whiff_punish": false,
		"hitbox_offset": Vector3(0.1, 1.0, 1.4), "hitbox_length": 2.4, "lunge_speed": 17.0, "lunge_start": 26,
		"lunge_frames": 20, "track_frames": 14, "shake": 0.55})
	# From afar: a short straight breath of fire (ki_blast).
	var breath_hit := _mk({}, {"id": &"dragon_emperor_breath_shot", "pose": &"", "active": 34, "damage": 28.0, "hitstun": 18,
		"knockback": Vector3(0, 0, 2.5), "guard_results": G_KI, "guard_stun": 10, "guard_ki_cost": 8.0, "is_heavy": true,
		"multi_hit_interval": 9, "hitstop": 1, "grants_hit_ki": false, "ki_power": KI_POWER_BEAM, "travel_speed": 22.0,
		"hitbox_offset": Vector3(0, 1.7, 0.8), "hitbox_radius": 0.5, "hitbox_length": 10.0, "exclusive": true})
	_save_move(breath_hit)
	var breath := _mk({}, {"id": &"dragon_emperor_breath", "button": BLAST, "pose": &"blade_breath", "startup": 26, "active": 0,
		"recovery": 50, "damage": 0.0, "spawn_kind": &"beam", "spawn_frame": 26, "spawn_move": load(breath_hit.resource_path),
		"grants_hit_ki": false})
	# Super 1, Triumph: level, reap, cleave, advancing: duck, duck, sway.
	var triumph := _over(blade, {"grants_hit_ki": false, "knockdown": true, "lunge_speed": 5.0,
		"lunge_frames": 14, "hitstun": 34})
	var triumph1 := _mk(_over(triumph, swing), {"id": &"dragon_emperor_triumph", "pose": &"blade_level", "startup": 28,
		"active": 8, "recovery": 8, "damage": 140.0, "knockback": Vector3(-3.0, 4.0, 5.0), "loop_group": &"blow_away",
		"track_frames": 14, "swing_deg": Vector2(100, -260), "chain_next": &"dragon_emperor_triumph_2", "shake": 0.5})
	var triumph2 := _mk(_over(triumph, swing), {"id": &"dragon_emperor_triumph_2", "pose": &"blade_reap", "startup": 24,
		"active": 6, "recovery": 8, "damage": 140.0, "knockback": Vector3(2.0, 5.0, 3.0), "loop_group": &"trip",
		"track_frames": 10, "swing_deg": Vector2(-80, 80), "chain_next": &"dragon_emperor_triumph_3", "shake": 0.5})
	var triumph3 := _mk(_over(triumph, straight), {"id": &"dragon_emperor_triumph_3", "pose": &"blade_cleave", "startup": 30, "active": 4,
		"recovery": 44, "damage": 170.0, "knockback": Vector3(0, 7.0, 7.0), "loop_group": &"launch", "track_frames": 16,
		"whiff_punish": true, "hitstop": 14, "shake": 0.8})
	# Super 2, Sunfire: the breath swept across the front, high: duck it.
	var sunfire_hit := _mk({}, {"id": &"dragon_emperor_sunfire_shot", "pose": &"", "active": 50, "damage": 250.0, "hitstun": 34,
		"knockback": Vector3(0, 5.0, 8.0), "knockdown": true, "is_heavy": true, "loop_group": &"blow_away",
		"guard_results": G_KI, "guard_stun": 18, "guard_ki_cost": 60.0, "hitbox_offset": Vector3(0, 1.72, 0.8),
		"hitbox_radius": 0.45, "hitbox_length": 10.0, "travel_speed": 50.0, "beam_sweep_deg": 140.0, "sweep_high_only": true,
		"hitstop": 10, "shake": 0.5, "grants_hit_ki": false, "ki_power": KI_POWER_BEAM, "exclusive": true})
	_save_move(sunfire_hit)
	var sunfire := _mk({}, {"id": &"dragon_emperor_sunfire", "pose": &"blade_breath", "startup": 30, "active": 0, "recovery": 66,
		"damage": 0.0, "spawn_kind": &"beam", "spawn_frame": 30, "spawn_move": load(sunfire_hit.resource_path),
		"grants_hit_ki": false, "air_hang_frames": -1})
	# Ultimate, Heaven's fall: the sword raised, a leap onto where you stood,
	# a ring out of the landing; the blade stays stuck a good while.
	var fall_ring := _mk({}, {"id": &"dragon_emperor_fall_ring", "pose": &"", "height": LOW, "active": 1, "damage": 90.0,
		"hitstun": 22, "hitstop": 6, "knockback": Vector3(0, 4.5, 5.0), "knockdown": true, "loop_group": &"trip",
		"is_heavy": true, "is_unblockable": true, "grants_hit_ki": false, "shake": 0.4, "exclusive": true})
	_save_move(fall_ring)
	var fall := _mk({}, {"id": &"dragon_emperor_heavens_fall", "pose": &"blade_fall", "is_heavy": true, "radial": true,
		"startup": 70, "active": 5, "recovery": 84, "damage": 360.0, "hitstun": 40, "knockback": Vector3(0, 6.0, 8.0),
		"knockdown": true, "loop_group": &"blow_away", "is_unblockable": true, "is_ultimate": true, "dodge_answers": MoveData.DODGE_SWAY, "armor_hits": 3,
		"hitbox_offset": Vector3(0, 0.7, 0), "hitbox_radius": 2.3, "lunge_start": 34, "lunge_frames": 36, "leap_height": 5.0,
		"track_frames": 33, "spawn_kind": &"hazard_ring", "spawn_frame": 70, "spawn_move": load(fall_ring.resource_path),
		"grants_hit_ki": false, "hitstop": 14, "shake": 0.9})
	_add_exclusive(d, [cut1, cut2, cut3, pommel, shove_cut, cleave, level, reap, thrust, breath,
		triumph1, triumph2, triumph3, sunfire, fall])
	d.light_string.assign([cut1.id, cut2.id, cut3.id])
	d.close_light = pommel.id
	d.heavy = cleave.id
	d.heavy_high = level.id
	d.heavy_low = reap.id
	d.finisher = &""
	d.dash_attack = thrust.id
	d.ki_blast = breath.id
	d.counter = &""
	d.super1 = triumph1.id
	d.super2 = sunfire.id
	d.ultimate = fall.id


## Dragon Emperor, form 2: the Dragon Hand. Boxing on the Brawler's own frames
## (the string's ender splits into the upper hook or the sweep), no armour
## anywhere: his defence is Slip.
func _apply_emperor_hand_kit(d: Resource) -> void:
	for m: Resource in d.moves:
		m.exclusive = true
		m.armor_hits = 0
		_save_move(m)
	# Heavies: a straight that staggers, a claw from overhead; the low is the sweep.
	var straight := _mk({}, {"id": &"dragon_emperor_hand_straight", "button": HEAVY, "pose": &"heavy", "is_heavy": true,
		"z_counterable": true, "startup": 15, "active": 4, "recovery": 32, "damage": 95.0, "hitstun": 30,
		"stagger_frames": 38, "loop_group": &"heavy_stagger", "knockback": Vector3(0, 0, 3.0), "guard_results": G_HEAVY_MID,
		"guard_stun": 18, "guard_ki_cost": 40.0, "hitbox_offset": Vector3(0.1, 1.5, 1.1), "hitbox_radius": 0.62,
		"lunge_speed": 7.0, "lunge_frames": 10, "cancel_start": 17, "cancel_end": 36, "cancel_requires_hit": true,
		"cancel_into": [&"dragon_emperor_hand_jab1"], "special_cancelable": true, "shake": 0.4})
	var talon := _mk({}, {"id": &"dragon_emperor_hand_talon", "button": HEAVY, "pose": &"claw_hammer", "height": HIGH,
		"is_heavy": true, "z_counterable": true, "startup": 20, "active": 4, "recovery": 34, "damage": 115.0, "hitstun": 30,
		"knockback": Vector3(0, -4.0, 3.0), "knockdown": true, "ground_bounce": true, "loop_group": &"bounce",
		"guard_results": G_KI_HIGH, "guard_stun": 18, "guard_ki_cost": 40.0, "hitbox_offset": Vector3(0.1, 1.65, 1.1),
		"hitbox_radius": 0.6, "lunge_speed": 6.0, "lunge_frames": 14, "shake": 0.5})
	# Dash attack: in under your punch, a hook to the liver.
	var liver := _mk({}, {"id": &"dragon_emperor_hand_liver", "button": LIGHT, "pose": &"hook", "low_profile": true,
		"is_heavy": true, "z_counterable": true, "startup": 13, "active": 4, "recovery": 28, "damage": 90.0, "hitstun": 30,
		"stagger_frames": 40, "loop_group": &"crumple", "knockback": Vector3(-1.0, 0, 1.0), "guard_results": G_KI,
		"guard_stun": 14, "guard_ki_cost": 24.0, "hitbox_offset": Vector3(0.1, 1.2, 1.0), "hitbox_radius": 0.62,
		"lunge_speed": 13.0, "lunge_frames": 13, "track_frames": 9, "shake": 0.45})
	# Super 1, Hundred hands: a long rush that launches at the end.
	var rush := {"single_target": true, "grants_hit_ki": false, "guard_results": G_KI, "guard_stun": 12, "guard_ki_cost": 14.0,
		"hitbox_offset": Vector3(0, 1.45, 1.0), "hitbox_radius": 0.65, "hitstop": 2}
	var hands: Array = [_mk(rush, {"id": &"dragon_emperor_hand_hundred", "pose": &"dash_punch", "startup": 14, "active": 6,
		"recovery": 34, "damage": 40.0, "hitstun": 40, "knockback": Vector3(0, 0, 0.5), "lunge_speed": 15.0,
		"lunge_frames": 18, "guard_ki_cost": 90.0, "auto_next_on_hit": &"dragon_emperor_hand_hundred_1"})]
	var poses: Array[StringName] = [&"jab", &"jab2", &"jab", &"jab2", &"hook", &"smash_left"]
	for i in poses.size():
		hands.append(_mk(rush, {"id": StringName("dragon_emperor_hand_hundred_%d" % (i + 1)), "pose": poses[i],
			"startup": 3, "active": 2, "recovery": 5, "damage": 24.0, "hitstun": 30, "knockback": Vector3(0, 0, 0.5),
			"lunge_speed": 2.0, "lunge_frames": 4, "auto_next_on_hit":
				StringName("dragon_emperor_hand_hundred_%d" % (i + 2)) if i < poses.size() - 1 else &"dragon_emperor_hand_hundred_end"}))
	hands.append(_mk(rush, {"id": &"dragon_emperor_hand_hundred_end", "pose": &"uppercut", "is_heavy": true, "startup": 8,
		"active": 3, "recovery": 32, "damage": 115.0, "hitstun": 40, "knockback": Vector3(0, 10.0, 3.0), "knockdown": true,
		"loop_group": &"launch", "hitstop": 14, "shake": 0.7}))
	# Super 2, Twin talons: a claw dash past you, then back through.
	var talons := {"pose": &"claw_dash_punch", "is_heavy": true, "radial": true, "active": 12, "hitstun": 32,
		"guard_results": G_KI, "guard_stun": 14, "guard_ki_cost": 40.0, "hitbox_offset": Vector3(0, 1.2, 0),
		"hitbox_radius": 1.15, "dash_through": 3.0, "leap_range": 10.0, "lunge_frames": 12, "grants_hit_ki": false, "shake": 0.45}
	var twin1 := _mk(talons, {"id": &"dragon_emperor_hand_talons", "startup": 24, "lunge_start": 24, "track_frames": 23,
		"recovery": 6, "damage": 100.0, "knockback": Vector3(0, 0, 2.0), "chain_next": &"dragon_emperor_hand_talons_2"})
	var twin2 := _mk(talons, {"id": &"dragon_emperor_hand_talons_2", "startup": 18, "lunge_start": 18, "track_frames": 17,
		"recovery": 40, "damage": 150.0, "knockdown": true, "knockback": Vector3(0, 5.0, 7.0), "loop_group": &"blow_away"})
	# Ultimate, Dragon Hand: one straight no guard holds. Sway it.
	var fist := _mk({}, {"id": &"dragon_emperor_hand_fist", "pose": &"heavy", "is_heavy": true, "is_ultimate": true,
		"is_unblockable": true, "startup": 52, "active": 10, "recovery": 60, "damage": 400.0, "hitstun": 44,
		"knockback": Vector3(0, 6.0, 18.0), "knockdown": true, "loop_group": &"blow_away", "track_frames": 40,
		"hitbox_offset": Vector3(0.1, 1.45, 1.1), "hitbox_radius": 0.75, "lunge_speed": 22.0, "lunge_start": 46,
		"lunge_frames": 16, "grants_hit_ki": false, "hitstop": 20, "shake": 1.0})
	_add_exclusive(d, [straight, talon, liver, twin1, twin2, fist] + hands)
	d.heavy = straight.id
	d.heavy_high = talon.id
	d.dash_attack = liver.id
	d.super1 = hands[0].id
	d.super2 = twin1.id
	d.ultimate = fist.id


## Golden Emperor, form 3 (God Hand's Demon Form Elvis): slow, huge, never
## flinching (the `gilded` skill), so every blow has a long tell and one
## clean answer. Hitboxes sit at the player's height, not his own: he strikes
## down at you. Touching distance is ~1.55 m.
func _apply_emperor_gold_kit(d: Resource) -> void:
	for m: Resource in d.moves:
		m.exclusive = true
		_save_move(m)
	# Light: three walking punches, left, right, left.
	var punch := {"button": LIGHT, "is_heavy": true, "active": 5, "guard_results": G_KI, "guard_stun": 16,
		"guard_ki_cost": 18.0, "hitstun": 28, "hitbox_offset": Vector3(0, 1.2, 1.9), "hitbox_radius": 0.8,
		"lunge_speed": 4.5, "lunge_frames": 18, "shake": 0.4}
	var fist1 := _mk(punch, {"id": &"dragon_emperor_gold_fist1", "pose": &"gold_punch_l", "startup": 24, "recovery": 28,
		"damage": 95.0, "knockback": Vector3(0, 0, 2.5), "cancel_start": 32, "cancel_end": 50,
		"cancel_into": [&"dragon_emperor_gold_fist2"]})
	var fist2 := _mk(punch, {"id": &"dragon_emperor_gold_fist2", "pose": &"gold_punch_r", "startup": 18, "recovery": 30,
		"damage": 95.0, "knockback": Vector3(0, 0, 2.5), "cancel_start": 26, "cancel_end": 46,
		"cancel_into": [&"dragon_emperor_gold_fist3"]})
	var fist3 := _mk(punch, {"id": &"dragon_emperor_gold_fist3", "pose": &"gold_punch_l", "startup": 22, "recovery": 40,
		"damage": 140.0, "knockback": Vector3(0, 4.0, 9.0), "knockdown": true, "loop_group": &"blow_away",
		"guard_ki_cost": 34.0, "shake": 0.55})
	# Heavy: one enormous right. Sway it.
	var heavy := {"button": HEAVY, "is_heavy": true, "z_counterable": true, "knockdown": true, "strike_range": 4.5,
		"guard_stun": 20, "hitstun": 34}
	var right := _mk(heavy, {"id": &"dragon_emperor_gold_right", "pose": &"gold_straight", "startup": 40, "active": 5,
		"recovery": 44, "damage": 240.0, "knockback": Vector3(0, 5.0, 15.0), "loop_group": &"blow_away",
		"guard_results": G_KI, "crushes_guard": true, "guard_ki_cost": 50.0, "hitbox_offset": Vector3(0.1, 1.2, 2.0),
		"hitbox_radius": 0.85, "lunge_speed": 9.0, "lunge_start": 32, "lunge_frames": 12, "track_frames": 30,
		"hitstop": 14, "shake": 0.8})
	# Low: a stomp, its ring running out. Jump it or guard low.
	var ring := _mk({}, {"id": &"dragon_emperor_gold_ring", "pose": &"", "height": LOW, "active": 1, "damage": 80.0,
		"hitstun": 22, "hitstop": 6, "knockback": Vector3(0, 4.5, 5.0), "knockdown": true, "loop_group": &"trip",
		"guard_results": [UNBL, UNBL, KI], "guard_stun": 14, "guard_ki_cost": 24.0, "grants_hit_ki": false, "is_heavy": true,
		"shake": 0.4, "exclusive": true})
	_save_move(ring)
	var ring_res: Resource = load(ring.resource_path)
	var stomp := _mk(heavy, {"id": &"dragon_emperor_gold_stomp", "pose": &"quake_rise", "height": LOW, "radial": true,
		"startup": 30, "active": 4, "recovery": 36, "damage": 120.0, "knockback": Vector3(0, 5.0, 5.0),
		"loop_group": &"trip", "guard_results": [UNBL, UNBL, KI], "guard_ki_cost": 30.0,
		"hitbox_offset": Vector3(0, 0.3, 0), "hitbox_radius": 2.0, "spawn_kind": &"hazard_ring", "spawn_frame": 30,
		"spawn_move": ring_res, "hitstop": 8, "shake": 0.6})
	# High: both fists into the floor right in front of him. Backflip.
	var pound := _mk(heavy, {"id": &"dragon_emperor_gold_pound", "pose": &"hammer_fist", "height": HIGH, "startup": 36,
		"active": 5, "recovery": 46, "damage": 200.0, "knockback": Vector3(0, -4.0, 4.0), "ground_bounce": true,
		"loop_group": &"bounce", "guard_results": G_KI_HIGH, "crushes_guard": true, "guard_ki_cost": 44.0,
		"hitbox_offset": Vector3(0, 1.3, 1.9), "hitbox_radius": 1.05, "track_frames": 24, "hitstop": 12, "shake": 0.8})
	# Ram (dash attack): on one leg, the horns down, then across the ring.
	var ram := {"button": LIGHT, "pose": &"gold_ram", "is_heavy": true, "z_counterable": true, "active": 26,
		"hitstun": 32, "knockback": Vector3(0, 5.0, 13.0), "knockdown": true, "loop_group": &"blow_away",
		"guard_results": G_KI, "guard_stun": 18, "guard_ki_cost": 40.0, "hitbox_offset": Vector3(0, 1.1, 1.3),
		"hitbox_radius": 0.95, "lunge_speed": 17.0, "lunge_frames": 28, "shake": 0.7}
	var charge := _mk(ram, {"id": &"dragon_emperor_gold_ram", "startup": 34, "lunge_start": 32, "track_frames": 28,
		"recovery": 50, "damage": 180.0})
	# From afar: a gob of molten gold, burning where it lands.
	var pool := _mk({}, {"id": &"dragon_emperor_gold_pool", "pose": &"", "height": LOW, "active": 1, "damage": 10.0,
		"hitstun": 14, "hitstop": 2, "knockback": Vector3(0, 0, 1.0), "guard_results": G_KI, "guard_stun": 8,
		"guard_ki_cost": 6.0, "grants_hit_ki": false, "exclusive": true})
	_save_move(pool)
	var gob := {"pose": &"", "active": 1, "hitstun": 26, "knockdown": true, "is_heavy": true, "guard_results": G_KI,
		"guard_stun": 14, "guard_ki_cost": 28.0, "hitbox_offset": Vector3(0, 2.5, 1.0), "hitbox_radius": 0.6,
		"travel_speed": 15.0, "lifetime_frames": 100, "grants_hit_ki": false, "ki_power": KI_POWER_BEAM,
		"projectile_gravity": 20.0, "spawns_hazard": true, "spawn_move": load(pool.resource_path), "exclusive": true}
	var spit_shot := _mk(gob, {"id": &"dragon_emperor_gold_spit_shot", "damage": 90.0, "knockback": Vector3(0, 3.5, 4.5)})
	_save_move(spit_shot)
	var spit := _mk({}, {"id": &"dragon_emperor_gold_spit", "button": BLAST, "pose": &"gold_spew", "startup": 28,
		"active": 0, "recovery": 40, "damage": 0.0, "spawn_kind": &"ki_blast", "spawn_frame": 28,
		"spawn_move": load(spit_shot.resource_path), "grants_hit_ki": false})
	# Chest bite (throw): the maw lunges, and lunges again if it missed. Held,
	# mash to get out early.
	var bite := {"button": THROW, "pose": &"gold_bite", "is_throw": true, "is_heavy": true, "active": 6,
		"hitstun": 30, "knockback": Vector3(0, 5.0, 8.0), "knockdown": true, "hold_unbreakable": true, "hold_kind": &"bite",
		"hold_frames": 84, "hold_tick_interval": 14, "hold_tick_damage": 26.0 * DAMAGE_SCALE, "hold_mash_frames": 7,
		"hitbox_offset": Vector3(0, 1.3, 1.7), "hitbox_radius": 0.8, "lunge_speed": 9.0, "lunge_frames": 12, "shake": 0.5}
	var bite1 := _mk(bite, {"id": &"dragon_emperor_gold_bite", "startup": 28, "lunge_start": 20, "track_frames": 20,
		"recovery": 10, "damage": 90.0, "chain_next": &"dragon_emperor_gold_bite_2"})
	var bite2 := _mk(bite, {"id": &"dragon_emperor_gold_bite_2", "startup": 20, "lunge_start": 12, "track_frames": 12,
		"recovery": 54, "damage": 90.0})
	# Super 1, Landslide: a leap onto where you stood, and a ring out of it.
	var slide_ring := _mk({}, {"id": &"dragon_emperor_gold_slide_ring", "pose": &"", "height": LOW, "active": 1,
		"damage": 110.0, "hitstun": 22, "hitstop": 6, "knockback": Vector3(0, 4.5, 5.0), "knockdown": true,
		"loop_group": &"trip", "guard_results": [UNBL, UNBL, KI], "guard_stun": 14, "guard_ki_cost": 34.0,
		"grants_hit_ki": false, "is_heavy": true, "shake": 0.5, "exclusive": true})
	_save_move(slide_ring)
	var slide := _mk({}, {"id": &"dragon_emperor_gold_landslide", "pose": &"fortress_fall", "is_heavy": true, "radial": true,
		"startup": 56, "active": 5, "recovery": 56, "damage": 250.0, "hitstun": 40, "knockback": Vector3(0, 6.0, 8.0),
		"knockdown": true, "loop_group": &"blow_away", "guard_results": G_KI, "guard_stun": 20, "guard_ki_cost": 60.0,
		"hitbox_offset": Vector3(0, 0.7, 0), "hitbox_radius": 2.4, "lunge_start": 18, "lunge_frames": 38, "leap_height": 4.5,
		"track_frames": 17, "spawn_kind": &"hazard_ring", "spawn_frame": 56, "spawn_move": load(slide_ring.resource_path),
		"grants_hit_ki": false, "hitstop": 14, "shake": 0.9})
	# Super 2, Molten spew: a fan of gobs, the floor burning under them.
	var spew_shot := _mk(gob, {"id": &"dragon_emperor_gold_spew_shot", "damage": 130.0, "knockback": Vector3(0, 6.0, 6.0),
		"guard_ki_cost": 40.0, "hitbox_radius": 0.65})
	_save_move(spew_shot)
	var spew := _mk({}, {"id": &"dragon_emperor_gold_spew", "pose": &"gold_spew", "startup": 36, "active": 0,
		"recovery": 60, "damage": 0.0, "spawn_kind": &"ki_blast", "spawn_frame": 36, "spawn_count": 3,
		"spawn_spread_deg": 32.0, "spawn_move": load(spew_shot.resource_path), "grants_hit_ki": false})
	# Ultimate, Gold rush: three rams, each aimed anew, then the maw. All of it
	# dodged, he is spent.
	var rush := _over(ram, {"button": 0, "grants_hit_ki": false, "z_counterable": false, "guard_ki_cost": 60.0,
		"lunge_speed": 20.0, "damage": 200.0, "recovery": 4})
	var rush1 := _mk(rush, {"id": &"dragon_emperor_gold_rush", "is_ultimate": true, "startup": 50, "lunge_start": 48,
		"track_frames": 44, "chain_next": &"dragon_emperor_gold_rush_2"})
	var rush2 := _mk(rush, {"id": &"dragon_emperor_gold_rush_2", "is_ultimate": true, "startup": 28, "lunge_start": 26,
		"track_frames": 23, "chain_next": &"dragon_emperor_gold_rush_3"})
	var rush3 := _mk(rush, {"id": &"dragon_emperor_gold_rush_3", "is_ultimate": true, "startup": 28, "lunge_start": 26,
		"track_frames": 23, "chain_next": &"dragon_emperor_gold_rush_bite"})
	var rush_bite := _mk(bite, {"id": &"dragon_emperor_gold_rush_bite", "button": 0, "is_ultimate": true, "startup": 26,
		"lunge_start": 18, "track_frames": 18, "recovery": 130, "damage": 220.0, "grants_hit_ki": false})
	_add_exclusive(d, [fist1, fist2, fist3, right, stomp, pound, charge, spit, bite1, bite2, slide, spew,
		rush1, rush2, rush3, rush_bite])
	d.light_string.assign([fist1.id, fist2.id, fist3.id])
	d.heavy = right.id
	d.heavy_high = pound.id
	d.heavy_low = stomp.id
	d.finisher = &""
	d.dash_attack = charge.id
	d.ki_blast = spit.id
	d.throw = bite1.id
	d.counter = &""
	d.super1 = slide.id
	d.super2 = spew.id
	d.ultimate = rush1.id


## Titan kit ("owns the distance", docs/roster_kits.md): Lance (ki_blast, in
## his profile's `moves`), Rising colossus (super1), Skyline (super2) and
## Eclipse (ultimate, his own: never in the shop), in place of the Brawler's
## rush, beam and big beam (his profile's `drops`).
func _apply_titan_kit(d: Resource) -> void:
	# Super 1: Rising colossus - a flying knee from mid range; landed, he goes
	# up over the target and hammers it into the floor. Guarded, he is open.
	var knee := _mk({}, {
		"id": &"titan_rising_colossus", "pose": &"flying_knee", "is_heavy": true,
		"startup": 15, "active": 9, "recovery": 36, "damage": 130.0, "hitstun": 44,
		"knockback": Vector3(0, 0, 1.0), "guard_results": G_KI, "guard_stun": 16, "guard_ki_cost": 100.0,
		"hitbox_offset": Vector3(0, 1.3, 0.85), "hitbox_radius": 0.6,
		"lunge_speed": 17.0, "lunge_start": 9, "lunge_frames": 15, "track_frames": 12,
		"hitstop": 8, "shake": 0.4, "grants_hit_ki": false,
		"auto_next_on_hit": &"titan_rising_colossus_hammer",
	})
	var hammer := _mk({}, {
		"id": &"titan_rising_colossus_hammer", "pose": &"colossus_hammer", "is_heavy": true, "radial": true,
		"startup": 28, "active": 4, "recovery": 36, "damage": 210.0, "hitstun": 40,
		"knockback": Vector3(0, -11.0, 3.0), "knockdown": true, "ground_bounce": true, "loop_group": &"slam",
		"guard_results": G_KI, "guard_stun": 18, "guard_ki_cost": 60.0,
		"hitbox_offset": Vector3(0, 0.9, 0), "hitbox_radius": 1.4,
		"lunge_start": 6, "lunge_frames": 22, "leap_height": 1.9, "leap_range": 5.0, "track_frames": 5,
		"hitstop": 14, "shake": 0.8, "grants_hit_ki": false,
	})
	# Super 2: Skyline - one high beam swept across the front, over any duck
	# (its height: Tuning.boss.furnace_high_y). Too wide to step out of, but
	# for running round him up close, toward the side it starts from.
	var skyline_shot := _mk({}, {
		"id": &"titan_skyline_shot", "pose": &"", "active": 34, "damage": 210.0, "hitstun": 34,
		"knockback": Vector3(0, 5.0, 9.0), "knockdown": true, "is_heavy": true, "loop_group": &"blow_away",
		"guard_results": G_KI, "guard_stun": 18, "guard_ki_cost": 60.0,
		"hitbox_offset": Vector3(0, 1.72, 0.9), "hitbox_radius": 0.45, "hitbox_length": 12.0,
		"travel_speed": 60.0, "beam_sweep_deg": 100.0, "sweep_high_only": true,
		"hitstop": 10, "shake": 0.5, "grants_hit_ki": false, "ki_power": KI_POWER_BEAM,
	})
	_save_move(skyline_shot)
	var skyline := _mk({}, {
		"id": &"titan_skyline", "pose": &"skyline", "startup": 24, "active": 0, "recovery": 62,
		"damage": 0.0, "spawn_kind": &"beam", "spawn_frame": 24, "spawn_move": load(skyline_shot.resource_path),
		"grants_hit_ki": false, "air_hang_frames": -1,
	})
	# Ultimate: Eclipse - a giant ball lobbed onto the target's spot, that
	# bursts in a ring over the floor: leave the spot, then jump the ring.
	var eclipse_ring := _mk({}, {
		"id": &"titan_eclipse_ring", "pose": &"", "height": LOW, "active": 1, "damage": 150.0, "hitstun": 24,
		"knockback": Vector3(0, 5.0, 5.0), "knockdown": true, "loop_group": &"trip", "is_heavy": true,
		"is_unblockable": true, "hitstop": 6, "shake": 0.4, "grants_hit_ki": false, "exclusive": true,
	})
	_save_move(eclipse_ring)
	var eclipse_ball := _mk({}, {
		"id": &"titan_eclipse_ball", "pose": &"", "active": 1, "damage": 440.0, "hitstun": 40,
		"knockback": Vector3(0, 9.0, 9.0), "knockdown": true, "is_heavy": true, "loop_group": &"blow_away",
		"is_unblockable": true,
		"hitbox_offset": Vector3(0, 3.6, 0.4), "hitbox_radius": 1.1, "travel_speed": 9.0, "projectile_gravity": 26.0,
		"lifetime_frames": 90, "hitstop": 14, "shake": 0.9, "grants_hit_ki": false, "ki_power": KI_POWER_ULTIMATE,
		"burst_ring_scale": 1.0, "spawn_move": load(eclipse_ring.resource_path), "exclusive": true,
	})
	_save_move(eclipse_ball)
	var eclipse := _mk({}, {
		"id": &"titan_eclipse", "pose": &"eclipse", "startup": 36, "active": 0, "recovery": 50,
		"damage": 0.0, "spawn_kind": &"ki_blast", "spawn_frame": 36, "spawn_move": load(eclipse_ball.resource_path),
		"is_ultimate": true, "grants_hit_ki": false, "air_hang_frames": -1, "exclusive": true,
	})
	for m: Resource in [knee, hammer, skyline, eclipse]:
		_save_move(m)
		d.moves.append(load(m.resource_path))
	d.super1 = knee.id
	d.super2 = skyline.id
	d.ultimate = eclipse.id


## Bulk kit ("can't be stopped", docs/roster_kits.md): Belly burst (ki_blast,
## in his profile's `moves`), Steamroller (super1), Quake drop (super2) and
## Thunderclap (ultimate, his own: never in the shop), in place of the
## Brawler's rush, beam and big beam (his profile's `drops`).
func _apply_bulk_kit(d: Resource) -> void:
	# Super 1: Steamroller - belly first across the arena, two light hits don't
	# stop it. Once rolling it can't turn: sway it.
	var steamroller := _mk({}, {
		"id": &"bulk_steamroller", "pose": &"steamroller", "is_heavy": true, "armor_hits": 2,
		"startup": 18, "active": 34, "recovery": 38, "damage": 220.0, "hitstun": 34,
		"knockback": Vector3(0, 6.0, 13.0), "knockdown": true, "loop_group": &"blow_away",
		"guard_results": G_KI, "guard_stun": 18, "guard_ki_cost": 100.0,
		"hitbox_offset": Vector3(0, 1.0, 0.95), "hitbox_radius": 0.75,
		"lunge_speed": 14.0, "lunge_start": 16, "lunge_frames": 36, "track_frames": 16,
		"hitstop": 12, "shake": 0.6, "grants_hit_ki": false,
	})
	# Super 2: Quake drop - leaps onto the target's spot, belly first; a short
	# ring runs out of the landing (only the low guard holds it: jump it).
	var quake_ring := _mk({}, {
		"id": &"bulk_quake_ring", "pose": &"", "height": LOW,
		"active": 1, "damage": 60.0, "hitstun": 20, "hitstop": 4,
		"knockback": Vector3(0, 3.5, 4.0), "knockdown": true, "loop_group": &"trip",
		"guard_results": [UNBL, UNBL, KI], "guard_stun": 12, "guard_ki_cost": 20.0,
		"grants_hit_ki": false, "shake": 0.3,
	})
	_save_move(quake_ring)
	var quake_drop := _mk({}, {
		"id": &"bulk_quake_drop", "pose": &"quake_drop", "is_heavy": true, "radial": true, "armor_hits": 1,
		"startup": 40, "active": 4, "recovery": 46, "damage": 170.0, "hitstun": 30,
		"knockback": Vector3(0, 5.0, 6.0), "knockdown": true, "loop_group": &"blow_away",
		"guard_results": G_KI, "guard_stun": 18, "guard_ki_cost": 45.0,
		"hitbox_offset": Vector3(0, 0.6, 0), "hitbox_radius": 1.5,
		"lunge_start": 12, "lunge_frames": 28, "leap_height": 2.6, "leap_range": 7.0, "track_frames": 11,
		"spawn_kind": &"hazard_ring", "spawn_frame": 40, "spawn_move": load(quake_ring.resource_path),
		"ring_scale": 0.6, "hitstop": 10, "shake": 0.7, "grants_hit_ki": false,
	})
	# Ultimate: Thunderclap - eight sumo slaps on the march, then both palms
	# together: a burst all round. No guard holds any of it: sway or backflip
	# the slaps, then stay out of the clap's short reach.
	var slaps := _mk({}, {
		"id": &"bulk_thunderclap", "pose": &"sumo_slaps", "is_heavy": true, "armor_hits": 2,
		"startup": 16, "active": 48, "recovery": 1, "multi_hit_interval": 6, "damage": 26.0, "hitstun": 28,
		"knockback": Vector3(0, 0, 0.5), "is_unblockable": true, "is_ultimate": true,
		"hitbox_offset": Vector3(0, 1.3, 0.95), "hitbox_radius": 0.7,
		"lunge_speed": 3.4, "lunge_start": 8, "lunge_frames": 56,
		"hitstop": 2, "shake": 0.2, "grants_hit_ki": false, "chain_next": &"bulk_thunderclap_clap",
		"exclusive": true,
	})
	var clap := _mk({}, {
		"id": &"bulk_thunderclap_clap", "pose": &"thunderclap", "is_heavy": true, "radial": true,
		"armor_hits": 1, "crushes_guard": true,  # (for its &"clap" event)
		"startup": 16, "active": 4, "recovery": 50, "damage": 230.0, "hitstun": 40,
		"knockback": Vector3(0, 8.0, 11.0), "knockdown": true, "loop_group": &"blow_away",
		"is_unblockable": true, "is_ultimate": true,
		"hitbox_offset": Vector3(0, 1.1, 0), "hitbox_radius": 2.1,
		"hitstop": 14, "shake": 0.9, "grants_hit_ki": false, "exclusive": true,
	})
	for m: Resource in [steamroller, quake_drop, slaps, clap]:
		_save_move(m)
		d.moves.append(load(m.resource_path))
	d.super1 = steamroller.id
	d.super2 = quake_drop.id
	d.ultimate = slaps.id


## Sprite kit ("everywhere at once", docs/roster_kits.md): Twin darts
## (ki_blast, in its profile's `moves`), Pinball (super1), Fireflies (super2)
## and Blink barrage (ultimate, its own: never in the shop), in place of the
## Brawler's rush, beam and big beam (its profile's `drops`).
func _apply_sprite_kit(d: Resource) -> void:
	# Super 1: Pinball - headfirst through the target and back, three times.
	# Each pass only comes if the last one hit: guard one and it is open.
	var pass_through := {"pose": &"pinball", "is_heavy": true, "radial": true, "active": 10, "recovery": 28,
		"hitstun": 36, "knockback": Vector3(0, 0, 1.0), "guard_results": G_KI, "guard_stun": 14,
		# (Wide enough for a run bent past a foe at the ring's edge: _past_target.)
		"guard_ki_cost": 60.0, "hitbox_offset": Vector3(0, 0.9, 0), "hitbox_radius": 1.05,
		"dash_through": 1.8, "leap_range": 8.0, "lunge_frames": 10, "hitstop": 4, "shake": 0.3,
		"grants_hit_ki": false}
	var pinballs: Array[Resource] = [
		_mk(pass_through, {"id": &"sprite_pinball", "startup": 11, "lunge_start": 11, "track_frames": 10,
			"damage": 45.0, "auto_next_on_hit": &"sprite_pinball_2"}),
		_mk(pass_through, {"id": &"sprite_pinball_2", "startup": 8, "lunge_start": 8, "track_frames": 7,
			"damage": 45.0, "auto_next_on_hit": &"sprite_pinball_3"}),
		_mk(pass_through, {"id": &"sprite_pinball_3", "startup": 8, "lunge_start": 8, "track_frames": 7,
			"damage": 100.0, "knockback": Vector3(0, 7.0, 7.0), "knockdown": true, "loop_group": &"blow_away",
			"hitstop": 10, "shake": 0.5}),
	]
	# Super 2: Fireflies - five slow orbs let go in a wide fan, all homing in.
	# Each is as weak as a plain blast: shoot them down, or keep moving.
	var firefly := _mk({}, {
		"id": &"sprite_firefly", "pose": &"", "active": 1, "damage": 38.0, "hitstun": 22,
		"knockback": Vector3(0, 0, 1.5), "guard_results": G_KI, "guard_stun": 10, "guard_ki_cost": 12.0,
		"hitbox_offset": Vector3(0, 1.1, 0.6), "hitbox_radius": 0.3, "travel_speed": 4.8, "homing_deg": 240.0,
		"lifetime_frames": 230, "grants_hit_ki": false, "ki_power": KI_POWER_BLAST,
	})
	_save_move(firefly)
	var fireflies := _mk({}, {
		"id": &"sprite_fireflies", "pose": &"firestorm", "startup": 14, "active": 0, "recovery": 16,
		"damage": 0.0, "spawn_kind": &"ki_blast", "spawn_frame": 14, "spawn_count": 5, "spawn_spread_deg": 38.0,
		"spawn_move": load(firefly.resource_path), "grants_hit_ki": false, "air_hang_frames": 14,
	})
	# Ultimate: Blink barrage - gone, back behind the target with a strike,
	# four times over, then a drop kick from above. Stopped at the first strike
	# (dodge it: no guard holds it) nothing follows.
	var strike := {"is_heavy": true, "active": 3, "recovery": 34, "damage": 42.0, "hitstun": 36,
		"knockback": Vector3(0, 0, 0.5), "is_unblockable": true, "is_ultimate": true,
		"hitbox_offset": Vector3(0, 1.1, 0.8), "hitbox_radius": 0.6, "blink": true, "blink_through": 1.1,
		"leap_range": 8.0, "hitstop": 4, "shake": 0.35, "grants_hit_ki": false, "exclusive": true}
	var barrage: Array[Resource] = []
	var strike_poses: Array[StringName] = [&"jab", &"hook", &"kick", &"uppercut"]
	for i in strike_poses.size():
		var first := i == 0
		barrage.append(_mk(strike, {
			"id": &"sprite_blink_barrage" if first else StringName("sprite_blink_barrage_%d" % (i + 1)),
			"pose": strike_poses[i], "startup": 24 if first else 13, "lunge_start": 8 if first else 2,
			"lunge_frames": 9 if first else 6, "track_frames": 22 if first else 11,
			"auto_next_on_hit": StringName("sprite_blink_barrage_%d" % (i + 2)) if i < strike_poses.size() - 1 \
				else &"sprite_blink_barrage_drop",
		}))
	barrage.append(_mk({}, {
		"id": &"sprite_blink_barrage_drop", "pose": &"drop_kick", "is_heavy": true, "radial": true,
		"startup": 24, "active": 4, "recovery": 34, "damage": 160.0, "hitstun": 40,
		"knockback": Vector3(0, -10.0, 3.0), "knockdown": true, "ground_bounce": true, "loop_group": &"slam",
		"is_unblockable": true, "is_ultimate": true,
		"hitbox_offset": Vector3(0, 0.7, 0), "hitbox_radius": 1.1,
		"lunge_start": 4, "lunge_frames": 20, "leap_height": 2.4, "leap_range": 6.0, "track_frames": 3,
		"hitstop": 14, "shake": 0.7, "grants_hit_ki": false, "exclusive": true,
	}))
	var kit: Array[Resource] = []
	kit.append_array(pinballs)
	kit.append(fireflies)
	kit.append_array(barrage)
	for m: Resource in kit:
		_save_move(m)
		d.moves.append(load(m.resource_path))
	d.super1 = pinballs[0].id
	d.super2 = fireflies.id
	d.ultimate = barrage[0].id


## Zoner kit ("the furnace", docs/story_generals_kits.md §4.2):
## - Shop teaches ONLY Flame burst (heavy) and Ground breath (heavy_low).
## - Short 2-hit light string, no counter; signature Firestorm, Fire breath,
##   Lobbed fireball, Dragon's furnace (180 deg high/low sweeping breath).
func _apply_zoner_kit(d: Resource) -> void:
	# Mark every inherited role move exclusive; only Flame burst and Ground breath
	# join the shop once the Zoner is beaten.
	for m: Resource in d.moves:
		m.exclusive = true
		_save_move(m)
	# Short 2-hit close string, no counter stance.
	d.light_string = [&"dragon_zoner_jab1", &"dragon_zoner_jab2"] as Array[StringName]
	d.counter = &""
	# Shared burning ground hazard payload (used by Lobbed fireball, Ground breath,
	# low Dragon's furnace sweep, and Stoked Embers).
	var fire_patch := _mk({}, {
		"id": &"dragon_zoner_fire_patch", "pose": &"", "height": LOW,
		"active": 1, "damage": 20.0, "hitstun": 10, "hitstop": 0,
		"knockback": Vector3(0, 0, 1.0), "guard_results": G_KI_LOW, "guard_stun": 6,
		"guard_ki_cost": 6.0, "grants_hit_ki": false, "shake": 0.08, "exclusive": true,
	})
	_save_move(fire_patch)
	var fire_patch_res: Resource = load(fire_patch.resource_path)
	# Wire Ember's shot to fire_patch so phase 1 (Stoked) Embers leave small patches.
	var ember: Resource = d.move(&"dragon_zoner_ki_blast")
	if ember != null and ember.spawn_move != null:
		ember.spawn_move.spawn_move = fire_patch_res
		_save_move(ember.spawn_move)
	# Lobbed fireball (held ki_blast): ballistic arc to target's spot + fire patch.
	var lob_shot := _mk({}, {
		"id": &"dragon_zoner_lobbed_fireball_shot", "pose": &"", "active": 1,
		"damage": 56.0, "hitstun": 22, "knockback": Vector3(0, 3.5, 4.5), "knockdown": true,
		"is_heavy": true, "guard_results": G_KI, "guard_stun": 14, "guard_ki_cost": 28.0,
		"hitbox_offset": Vector3(0.15, 1.5, 0.7), "hitbox_radius": 0.45,
		"travel_speed": 14.0, "lifetime_frames": 90, "ki_gain": NO_HIT_KI,
		"ki_power": KI_POWER_BEAM, "projectile_gravity": 22.0, "spawns_hazard": true,
		"spawn_move": fire_patch_res, "exclusive": true,
	})
	_save_move(lob_shot)
	var lob := _mk({}, {
		"id": &"dragon_zoner_lobbed_fireball", "button": BLAST, "pose": &"lobbed_fireball",
		"startup": 12, "active": 0, "recovery": 22, "damage": 0.0,
		"charge_frame": 4, "charge_max_frames": 24,
		"spawn_kind": &"ki_blast", "spawn_frame": 12, "spawn_move": load(lob_shot.resource_path),
		"air_hang_frames": 18, "heat_gain": 16, "exclusive": true,
	})
	_save_move(lob)
	# Flame burst (heavy, shop-taught): radial fire ring, push-off on guard, long recovery.
	var flame_burst := _mk({}, {
		"id": &"dragon_zoner_flame_burst", "button": HEAVY, "pose": &"flame_burst",
		"guard_results": G_PUSH, "radial": true, "z_counterable": true, "is_heavy": true, "armor_hits": 1,
		"startup": 13, "active": 6, "recovery": 34, "damage": 75.0, "hitstun": 28,
		"knockback": Vector3(0, 3.0, 10.0), "knockdown": true, "loop_group": &"blow_away",
		"guard_stun": 16, "guard_ki_cost": 20.0, "hitbox_offset": Vector3(0, 1.0, 0),
		"hitbox_radius": 2.3, "shake": 0.4, "heat_gain": 16, "exclusive": false,
	})
	_save_move(flame_burst)
	# Ground breath (heavy_low, shop-taught): floor breath laying a strip of fire patches.
	var ground_breath := _mk({}, {
		"id": &"dragon_zoner_ground_breath", "button": HEAVY, "pose": &"ground_breath",
		"height": LOW, "is_heavy": true, "armor_hits": 1,
		"startup": 14, "active": 0, "recovery": 24, "damage": 0.0,
		"spawn_kind": &"hazard_line", "spawn_frame": 14, "spawn_move": fire_patch_res,
		"heat_gain": 18, "exclusive": false,
	})
	_save_move(ground_breath)
	# Super 1: Firestorm — three fanned fireballs, each swallowing player ki blasts.
	var storm_shot := _mk({}, {
		"id": &"dragon_zoner_firestorm_shot", "pose": &"", "active": 1,
		"damage": 60.0, "hitstun": 20, "knockback": Vector3(0, 2.0, 4.0),
		"is_heavy": true, "guard_results": G_KI, "guard_stun": 12, "guard_ki_cost": 18.0,
		"hitbox_offset": Vector3(0.0, 1.4, 0.8), "hitbox_radius": 0.42,
		"travel_speed": 21.0, "lifetime_frames": 75, "homing_deg": 60.0, "grants_hit_ki": false,
		"ki_power": KI_POWER_BEAM, "exclusive": true,
	})
	_save_move(storm_shot)
	var firestorm := _mk({}, {
		"id": &"dragon_zoner_firestorm", "pose": &"firestorm",
		"startup": 12, "active": 0, "recovery": 26, "damage": 0.0,
		"spawn_kind": &"ki_blast", "spawn_frame": 12, "spawn_count": 3, "spawn_spread_deg": 16.0,
		"spawn_move": load(storm_shot.resource_path), "grants_hit_ki": false,
		"air_hang_frames": 20, "heat_gain": 24, "exclusive": true,
	})
	_save_move(firestorm)
	# Ultimate: Dragon's furnace — 180-deg sweeping breath at HIGH (duck) or LOW (jump + fire).
	var furnace_shot := _mk({}, {
		"id": &"dragon_zoner_furnace_shot", "pose": &"", "active": 66,
		"damage": 380.0, "hitstun": 40, "knockback": Vector3(0, 7.0, 9.0), "knockdown": true, "loop_group": &"blow_away",
		"is_heavy": true, "is_unblockable": true,
		"hitbox_offset": Vector3(0, 1.72, 0.8), "hitbox_radius": 0.45, "hitbox_length": 9.0,
		"travel_speed": 50.0, "hitstop": 14, "shake": 0.8,
		"grants_hit_ki": false, "ki_power": KI_POWER_ULTIMATE,
		"beam_sweep_deg": 180.0, "spawns_hazard": true, "spawn_move": fire_patch_res,
		"exclusive": true,
	})
	_save_move(furnace_shot)
	var furnace := _mk({}, {
		"id": &"dragon_zoner_furnace", "pose": &"furnace",
		"startup": 32, "active": 0, "recovery": 74, "damage": 0.0,
		"spawn_kind": &"beam", "spawn_frame": 32, "spawn_move": load(furnace_shot.resource_path),
		"is_ultimate": true, "grants_hit_ki": false, "air_hang_frames": -1, "heat_gain": 35, "exclusive": true,
	})
	_save_move(furnace)
	for extra: Resource in [lob, flame_burst, ground_breath, firestorm, furnace]:
		d.moves.append(load(extra.resource_path))
	d.heavy = &"dragon_zoner_flame_burst"
	d.heavy_low = &"dragon_zoner_ground_breath"
	d.super1 = &"dragon_zoner_firestorm"
	d.ultimate = &"dragon_zoner_furnace"


## Grappler kit ("the clinch", docs/story_generals_kits.md §4.1):
## - Shop teaches ONLY Leg pick (heavy_low) and Spear (dash_attack).
## - Exclusive: Clinch (high throw), Bull catch (anti-air grab), Reversal
##   (counter arm-lock hold), Belt lasso (Heel turn ranged grab), Mountain
##   carry (super1), Giant swing (super2), Title match (ultimate).
func _apply_grappler_kit(d: Resource) -> void:
	# Mark every inherited role move exclusive; only Leg pick and Spear join the
	# shop once the Grappler is beaten.
	for m: Resource in d.moves:
		m.exclusive = true
		_save_move(m)
	# Clinch (throw, exclusive): high grab with arms raised (whiffs over ducks), grab armour 1,
	# long whiff recovery, chains in Heel turn.
	var clinch := _mk({}, {
		"id": &"dragon_grappler_clinch", "button": THROW, "pose": &"clinch",
		"height": HIGH, "is_throw": true, "is_heavy": true, "armor_hits": 1,
		"can_chain_throw": true, "startup": 8, "active": 4, "recovery": 32,
		"damage": 125.0, "hitstun": 30, "knockback": Vector3(0, 5.0, 5.5),
		"knockdown": true, "guard_ki_cost": 5.5,
		"hitbox_offset": Vector3(0, 1.55, 1.05), "hitbox_radius": 0.65,
		"track_frames": 3, "shake": 0.45, "exclusive": true,
	})
	_save_move(clinch)
	# Leg pick (heavy_low, shop-taught): low grab that catches duckers, misses backflip/sway.
	var leg_pick := _mk({}, {
		"id": &"dragon_grappler_leg_pick", "button": HEAVY, "pose": &"leg_pick",
		"height": LOW, "is_throw": true, "is_heavy": true, "armor_hits": 1,
		"low_profile": true, "can_chain_throw": true,
		"startup": 10, "active": 5, "recovery": 32, "damage": 90.0,
		"hitstun": 24, "knockback": Vector3(0, 4.5, 6.0), "knockdown": true,
		"hitbox_offset": Vector3(0, 0.45, 1.05), "hitbox_radius": 0.62,
		"lunge_speed": 8.0, "lunge_start": 4, "lunge_frames": 8,
		"shake": 0.4, "exclusive": false,
	})
	_save_move(leg_pick)
	# Bull catch (heavy_high, exclusive): anti-air grab catching airborne victims into a powerbomb.
	var bull_catch := _mk({}, {
		"id": &"dragon_grappler_bull_catch", "button": HEAVY, "pose": &"bull_catch",
		"height": HIGH, "is_throw": true, "anti_air_grab": true, "is_heavy": true,
		"armor_hits": 1, "hold_unbreakable": true, "hold_frames": 16,
		"hold_kind": &"powerbomb", "taunt_after_throw": true,
		"startup": 8, "active": 8, "recovery": 30, "damage": 130.0,
		"hitstun": 28, "knockback": Vector3(0, 2.5, 5.0), "knockdown": true,
		"ground_bounce": true, "hitbox_offset": Vector3(0, 1.95, 1.0), "hitbox_radius": 0.9,
		"shake": 0.65, "exclusive": true,
	})
	_save_move(bull_catch)
	# Spear (dash_attack, shop-taught): lunging tackle from 4-6 m, armour 1, knockdown; sway slides past.
	var spear := _mk({}, {
		"id": &"dragon_grappler_spear", "button": LIGHT, "pose": &"spear",
		"is_heavy": true, "armor_hits": 1, "z_counterable": true,
		"startup": 10, "active": 12, "recovery": 26, "damage": 95.0,
		"hitstun": 24, "knockback": Vector3(0, 4.0, 10.5), "knockdown": true,
		"loop_group": &"blow_away", "guard_results": G_KI, "guard_stun": 16, "guard_ki_cost": 24.0,
		"hitbox_offset": Vector3(0, 1.0, 0.95), "hitbox_radius": 0.65,
		"lunge_speed": 17.0, "lunge_start": 8, "lunge_frames": 18, "track_frames": 6,
		"shake": 0.5, "exclusive": false,
	})
	_save_move(spear)
	# Reversal (counter, exclusive): counter stance turns an incoming strike into a mashable arm-lock hold.
	var reversal := _mk({}, {
		"id": &"dragon_grappler_reversal", "button": LIGHT, "pose": &"armlock",
		"is_throw": true, "is_heavy": true,
		"hold_unbreakable": true, "hold_frames": 66, "hold_tick_interval": 12,
		"hold_tick_damage": 12.0 * DAMAGE_SCALE, "hold_mash_frames": 8, "hold_kind": &"armlock",
		"startup": 3, "active": 5, "recovery": 24, "damage": 60.0,
		"hitstun": 22, "knockback": Vector3(0, 3.0, 7.0), "knockdown": true,
		"hitbox_offset": Vector3(0, 1.25, 0.95), "hitbox_radius": 0.7,
		"shake": 0.4, "exclusive": true,
	})
	_save_move(reversal)
	# Belt lasso (Heel turn's BLAST, exclusive): twirls the belt overhead (the tell), then a high grab
	# out to mid range that reels you to arm's length. Duck it, sway off its line, or break it like the
	# Clinch; both recover together, so the grab that follows is a guess. No armour of its own.
	var belt_lasso := _mk({}, {
		"id": &"dragon_grappler_belt_lasso", "pose": &"belt_lasso",
		"height": HIGH, "is_throw": true, "is_heavy": true,
		"hold_frames": 18, "hold_kind": &"lasso",
		"startup": 20, "active": 4, "recovery": 36, "damage": 48.0,
		"hitbox_offset": Vector3(0, 1.35, 0.8), "hitbox_radius": 0.35, "hitbox_length": 3.9,
		"strike_range": 5.3, "track_frames": 12,
		"grants_hit_ki": false, "shake": 0.25, "exclusive": true,
	})
	_save_move(belt_lasso)
	# Super 1: Mountain carry — stomps twice & lowers horns (tell), runs across arena with armour 2;
	# carries on catch and slams down; sway sideways to make it overrun and stumble.
	var mountain_carry := _mk({}, {
		"id": &"dragon_grappler_mountain_carry", "pose": &"mountain_carry",
		"is_throw": true, "is_heavy": true, "armor_hits": 2,
		"hold_unbreakable": true, "hold_frames": 36, "hold_mash_frames": 4,
		"hold_kind": &"carry", "taunt_after_throw": true,
		"startup": 24, "active": 26, "recovery": 38, "damage": 200.0,
		"hitstun": 28, "knockback": Vector3(0, 4.0, 7.5), "knockdown": true,
		"ground_bounce": true, "hitbox_offset": Vector3(0, 1.1, 1.0), "hitbox_radius": 0.78,
		"lunge_speed": 16.5, "lunge_start": 24, "lunge_frames": 26, "track_frames": 18,
		"grants_hit_ki": false, "hitstop": 10, "shake": 0.7, "exclusive": true,
	})
	_save_move(mountain_carry)
	# Super 2: Giant swing — spinning hold that sweeps teammates & minions nearby, then hurls victim.
	var swing_sweep := _mk({}, {
		"id": &"dragon_grappler_giant_swing_sweep", "pose": &"",
		"active": 1, "damage": 90.0, "hitstun": 22,
		"knockback": Vector3(0, 4.0, 9.5), "knockdown": true, "radial": true,
		"is_heavy": true, "guard_results": G_KI, "guard_stun": 14, "guard_ki_cost": 18.0,
		"grants_hit_ki": false, "shake": 0.35, "exclusive": true,
	})
	_save_move(swing_sweep)
	var giant_swing := _mk({}, {
		"id": &"dragon_grappler_giant_swing", "pose": &"giant_swing",
		"is_throw": true, "is_heavy": true, "armor_hits": 1,
		"hold_unbreakable": true, "hold_frames": 72, "hold_tick_interval": 18,
		"hold_tick_damage": 20.0 * DAMAGE_SCALE, "hold_mash_frames": 6, "hold_kind": &"swing",
		"taunt_after_throw": true, "spawn_move": load(swing_sweep.resource_path),
		"startup": 14, "active": 6, "recovery": 34, "damage": 160.0,
		"hitstun": 28, "knockback": Vector3(0, 5.5, 14.0), "knockdown": true,
		"hitbox_offset": Vector3(0, 1.1, 1.05), "hitbox_radius": 0.75,
		"lunge_speed": 9.0, "lunge_start": 6, "lunge_frames": 8,
		"grants_hit_ki": false, "hitstop": 10, "shake": 0.65, "exclusive": true,
	})
	_save_move(giant_swing)
	# Ultimate: Title match — 1 s chest-beat / horn-glow tell, then unblockable Z-counterable
	# command grab into 3-stage Suplex -> Slam -> Piledriver (mash window per stage to escape).
	var title_match := _mk({}, {
		"id": &"dragon_grappler_title_match", "pose": &"title_match",
		"is_throw": true, "is_unblockable": true, "is_ultimate": true, "z_counterable": true,
		"is_heavy": true, "armor_hits": 2, "hold_unbreakable": true,
		"hold_kind": &"title_match", "taunt_after_throw": true,
		"startup": 58, "active": 8, "recovery": 38, "damage": 180.0,
		"hitstun": 32, "knockback": Vector3(0, 3.0, 6.0), "knockdown": true,
		"ground_bounce": true, "hitbox_offset": Vector3(0, 1.25, 1.05), "hitbox_radius": 0.85,
		"lunge_speed": 13.0, "lunge_start": 52, "lunge_frames": 12,
		"grants_hit_ki": false, "hitstop": 14, "shake": 0.9, "exclusive": true,
	})
	_save_move(title_match)
	for extra: Resource in [clinch, leg_pick, bull_catch, spear, reversal, belt_lasso,
			mountain_carry, giant_swing, title_match]:
		d.moves.append(load(extra.resource_path))
	d.throw = &"dragon_grappler_clinch"
	d.heavy_low = &"dragon_grappler_leg_pick"
	d.heavy_high = &"dragon_grappler_bull_catch"
	d.dash_attack = &"dragon_grappler_spear"
	d.counter = &"dragon_grappler_reversal"
	d.super1 = &"dragon_grappler_mountain_carry"
	d.super2 = &"dragon_grappler_giant_swing"
	d.ultimate = &"dragon_grappler_title_match"


## Bulwark kit ("the fortress", docs/story_generals_kits.md §4.6):
## - Shop teaches ONLY Club tail (heavy_low) and Siege ram (dash_attack).
## - Exclusive: Hammer fist (heavy, the Shrug cancel's answer), Helm butt
##   (heavy_high, crushes a guard), Quake rise (get-up stomp ring), Avalanche
##   (super1: three stomps, three rings), Fault line (super2: floor crack),
##   Fortress fall (ultimate: leap onto your spot, ring on landing).
## The plates themselves are the `plates` skill (Fighter, Tuning.boss).
func _apply_bulwark_kit(d: Resource) -> void:
	for m: Resource in d.moves:
		m.exclusive = true
		_save_move(m)
	# Shockwave ring payload (Quake rise; Fortress fall's is an unblockable
	# copy): only the low guard holds it (at a ki price); jump it.
	var shockwave := _mk({}, {
		"id": &"dragon_bulwark_shockwave", "pose": &"", "height": LOW,
		"active": 1, "damage": 55.0, "hitstun": 20, "hitstop": 4,
		"knockback": Vector3(0, 3.5, 5.0), "knockdown": true, "loop_group": &"trip",
		"guard_results": [UNBL, UNBL, KI], "guard_stun": 12, "guard_ki_cost": 18.0,
		"grants_hit_ki": false, "shake": 0.3, "exclusive": true,
	})
	_save_move(shockwave)
	var shockwave_res: Resource = load(shockwave.resource_path)
	# Fault line's crack: same rules, harder.
	var crack := _mk({}, {
		"id": &"dragon_bulwark_fault_crack", "pose": &"", "height": LOW,
		"active": 1, "damage": 185.0, "hitstun": 24, "hitstop": 10,
		"knockback": Vector3(0, 5.0, 4.0), "knockdown": true, "loop_group": &"launch",
		"guard_results": [UNBL, UNBL, KI], "guard_stun": 14, "guard_ki_cost": 45.0,
		"grants_hit_ki": false, "shake": 0.4, "exclusive": true,
	})
	_save_move(crack)
	# Hammer fist (heavy, exclusive): both fists down, long wind-up, armoured.
	var hammer_fist := _mk({}, {
		"id": &"dragon_bulwark_hammer_fist", "button": HEAVY, "pose": &"hammer_fist",
		"is_heavy": true, "armor_hits": 2, "startup": 28, "active": 5, "recovery": 36,
		"damage": 150.0, "hitstun": 30, "knockback": Vector3(0, -4.0, 3.0), "knockdown": true,
		"ground_bounce": true, "loop_group": &"bounce", "guard_results": G_FIN_MID,
		"guard_stun": 18, "guard_ki_cost": 30.0, "hitbox_offset": Vector3(0, 1.1, 1.3),
		"hitbox_radius": 0.8, "shake": 0.6, "exclusive": true,
	})
	_save_move(hammer_fist)
	# Helm butt (heavy_high, exclusive): ram-horned headbutt; guarding it crashes the guard.
	var helm_butt := _mk({}, {
		"id": &"dragon_bulwark_helm_butt", "button": HEAVY, "pose": &"helm_butt",
		"height": HIGH, "is_heavy": true, "armor_hits": 1, "crushes_guard": true,
		"startup": 20, "active": 5, "recovery": 30, "damage": 95.0, "hitstun": 28,
		"stagger_frames": 34, "loop_group": &"heavy_stagger", "knockback": Vector3(0, 0, 3.0),
		"guard_results": G_KI_HIGH, "guard_stun": 16, "guard_ki_cost": 20.0,
		"hitbox_offset": Vector3(0, 1.7, 1.05), "hitbox_radius": 0.62,
		"lunge_speed": 6.0, "lunge_start": 14, "lunge_frames": 8, "shake": 0.5, "exclusive": true,
	})
	_save_move(helm_butt)
	# Club tail (heavy_low, shop-taught): radial tail spin at shin height; backflip or jump.
	var club_tail := _mk({}, {
		"id": &"dragon_bulwark_club_tail", "button": HEAVY, "pose": &"club_tail",
		"height": LOW, "is_heavy": true, "radial": true, "startup": 18, "active": 6, "recovery": 30,
		"damage": 80.0, "hitstun": 24, "knockback": Vector3(0, 3.0, 6.0), "knockdown": true,
		"loop_group": &"trip", "guard_results": G_HEAVY_LOW, "guard_stun": 14, "guard_ki_cost": 16.0,
		"hitbox_offset": Vector3(0, 0.35, 0), "hitbox_radius": 2.2, "shake": 0.4, "exclusive": false,
	})
	_save_move(club_tail)
	# Siege ram (dash_attack, shop-taught, armour and all): scrapes, then an armoured
	# shoulder charge; sway it and it stumbles at the end.
	var siege_ram := _mk({}, {
		"id": &"dragon_bulwark_siege_ram", "button": LIGHT, "pose": &"siege_ram",
		"is_heavy": true, "armor_hits": 2, "z_counterable": true, "startup": 22, "active": 22, "recovery": 40,
		"damage": 110.0, "hitstun": 26, "knockback": Vector3(0, 4.0, 11.0), "knockdown": true,
		"loop_group": &"blow_away", "guard_results": G_KI, "guard_stun": 16, "guard_ki_cost": 26.0,
		"hitbox_offset": Vector3(0, 1.1, 1.0), "hitbox_radius": 0.75,
		"lunge_speed": 16.0, "lunge_start": 20, "lunge_frames": 24, "track_frames": 18,
		"shake": 0.55, "exclusive": false,
	})
	_save_move(siege_ram)
	# Quake rise (getup_attack, exclusive): gets up with a stomp, a short ring round it.
	var quake_rise := _mk({}, {
		"id": &"dragon_bulwark_quake_rise", "button": LIGHT, "pose": &"quake_rise",
		"height": LOW, "radial": true, "track_frames": 0, "startup": 12, "active": 4, "recovery": 24,
		"damage": 45.0, "hitstun": 20, "knockback": Vector3(0, 3.0, 5.0), "knockdown": true,
		"loop_group": &"trip", "guard_results": [UNBL, UNBL, KI], "guard_stun": 12,
		"guard_ki_cost": 14.0, "hitbox_offset": Vector3(0, 0.3, 0), "hitbox_radius": 1.5,
		"spawn_kind": &"hazard_ring", "spawn_frame": 12, "spawn_move": shockwave_res,
		"shake": 0.4, "exclusive": true,
	})
	_save_move(quake_rise)
	# Avalanche's own ring: a landed one floors you clear of the rest, so each
	# is worth the super.
	var avalanche_ring := _mk({}, {
		"id": &"dragon_bulwark_avalanche_ring", "pose": &"", "height": LOW,
		"active": 1, "damage": 170.0, "hitstun": 30, "hitstop": 10,
		"knockback": Vector3(0, 9.0, 6.0), "knockdown": true, "loop_group": &"trip",
		"guard_results": [UNBL, UNBL, KI], "guard_stun": 14, "guard_ki_cost": 30.0,
		"grants_hit_ki": false, "is_heavy": true, "shake": 0.5, "exclusive": true,
	})
	_save_move(avalanche_ring)
	# Super 1: Avalanche — three stomping steps at you, a ring per stomp, the last the biggest.
	var avalanche := _mk({}, {
		"id": &"dragon_bulwark_avalanche", "pose": &"avalanche", "armor_hits": 2,
		"startup": 20, "active": 0, "recovery": 82, "damage": 0.0,
		"spawn_kind": &"hazard_ring", "spawn_frame": 20, "spawn_move": load(avalanche_ring.resource_path),
		"spawn_count": 3, "spawn_interval": 26, "track_frames": 70,
		"lunge_speed": 2.5, "lunge_start": 0, "lunge_frames": 72,
		"grants_hit_ki": false, "air_hang_frames": -1, "exclusive": true,
	})
	_save_move(avalanche)
	# Super 2: Fault line — slams the floor; a crack runs at you (low): jump or sway.
	var fault_line := _mk({}, {
		"id": &"dragon_bulwark_fault_line", "pose": &"fault_line", "armor_hits": 1,
		"startup": 24, "active": 0, "recovery": 40, "damage": 0.0,
		"spawn_kind": &"hazard_crack", "spawn_frame": 24, "spawn_move": load(crack.resource_path),
		"grants_hit_ki": false, "air_hang_frames": -1, "exclusive": true,
	})
	_save_move(fault_line)
	# Ultimate: Fortress fall — leaps onto where you stood at take-off, lands with a
	# radial slam and a big ring, stuck in the floor after (the punish).
	var fortress_ring: Resource = shockwave.duplicate()
	fortress_ring.id = &"dragon_bulwark_fortress_ring"
	fortress_ring.is_unblockable = true
	_save_move(fortress_ring)
	var fortress_fall := _mk({}, {
		"id": &"dragon_bulwark_fortress_fall", "pose": &"fortress_fall", "armor_hits": 3,
		"is_heavy": true, "radial": true, "startup": 60, "active": 6, "recovery": 72,
		"damage": 320.0, "hitstun": 40, "knockback": Vector3(0, 4.5, 7.0), "knockdown": true,
		"loop_group": &"blow_away", "is_unblockable": true, "is_ultimate": true,
		"hitbox_offset": Vector3(0, 0.6, 0), "hitbox_radius": 2.2,
		"lunge_start": 14, "lunge_frames": 46, "leap_height": 5.5, "track_frames": 13,
		"spawn_kind": &"hazard_ring", "spawn_frame": 60, "spawn_move": load(fortress_ring.resource_path),
		"grants_hit_ki": false, "hitstop": 14, "shake": 0.9, "exclusive": true,
	})
	_save_move(fortress_fall)
	for extra: Resource in [hammer_fist, helm_butt, club_tail, siege_ram, quake_rise,
			avalanche, fault_line, fortress_fall]:
		d.moves.append(load(extra.resource_path))
	d.heavy = &"dragon_bulwark_hammer_fist"
	d.heavy_high = &"dragon_bulwark_helm_butt"
	d.heavy_low = &"dragon_bulwark_club_tail"
	d.dash_attack = &"dragon_bulwark_siege_ram"
	d.getup_attack = &"dragon_bulwark_quake_rise"
	d.super1 = &"dragon_bulwark_avalanche"
	d.super2 = &"dragon_bulwark_fault_line"
	d.ultimate = &"dragon_bulwark_fortress_fall"


## Clawer kit ("the raider", docs/story_generals_kits.md §4.3):
## - Shop teaches ONLY Tail reaper (heavy_low) and Pounce (heavy_high).
## - Rakes: the light string guards only as a steep ki guard (Rend's shred);
##   the third rake comes late (a rhythm break); the fourth and fifth need
##   frenzy (CLAWER_KICK_FRENZY / CLAWER_ENDER_FRENZY). BLAST in the first
##   three rakes' cancel window is Twitch (a feint into a sway).
## - Exclusive: Twitch, Cross-up (dash_attack: runs through you, slashes your
##   back), Raptor rake (super1: pounce into a flurry and a launching flip),
##   Crosswind (super2: three passes through you), Flay (ultimate: tears ki,
##   fills frenzy; needs half frenzy).
## Frenzy, thin skin and Feral are the `rend` skill (Fighter, Tuning.boss).
const CLAWER_RAKE_SHRED := {&"dragon_clawer_jab1": 18.0, &"dragon_clawer_jab2": 18.0,
	&"dragon_clawer_hook": 20.0, &"dragon_clawer_kick": 24.0, &"dragon_clawer_ender": 28.0}
const CLAWER_RAKE_LATE := 6  # frames the third rake's startup comes late
# Each landed rake adds a point, so a fresh string that lands reaches the
# fourth rake on its own; on guard (no points) it stops at three, and the
# fifth always needs frenzy built before the string.
const CLAWER_KICK_FRENZY := 3
const CLAWER_ENDER_FRENZY := 5
const CLAWER_FLAY_FRENZY := 3  # half of BossTuning.frenzy_max's default


func _apply_clawer_kit(d: Resource) -> void:
	var twitch_id := &"dragon_clawer_twitch"
	for m: Resource in d.moves:
		m.exclusive = true
		if CLAWER_RAKE_SHRED.has(m.id):
			# Fresh arrays: duplicate() may share them with the Brawler's moves.
			var shred: Array[int] = []
			shred.assign(G_KI)
			m.guard_results = shred
			m.guard_ki_cost = CLAWER_RAKE_SHRED[m.id]
		if m.id in [&"dragon_clawer_jab1", &"dragon_clawer_jab2", &"dragon_clawer_hook"]:
			var into: Array[StringName] = m.cancel_into.duplicate()
			into.append(twitch_id)
			m.cancel_into = into
		match m.id:
			&"dragon_clawer_hook":
				m.startup += CLAWER_RAKE_LATE
				m.cancel_start += CLAWER_RAKE_LATE
				m.cancel_end += CLAWER_RAKE_LATE
			&"dragon_clawer_kick":
				m.min_frenzy = CLAWER_KICK_FRENZY
			&"dragon_clawer_ender":
				m.min_frenzy = CLAWER_ENDER_FRENZY
		_save_move(m)
	# Twitch (BLAST mid-string, exclusive): a slash's wind-up, no hitbox, into a sway.
	var twitch := _mk({}, {
		"id": twitch_id, "button": BLAST, "pose": &"twitch", "feint_sway": true,
		"startup": 7, "active": 0, "recovery": 0, "damage": 0.0, "grants_hit_ki": false,
		"exclusive": true,
	})
	_save_move(twitch)
	# Maul (Pounce's follow-up on a hit): three rakes on top of you.
	var maul := {"single_target": true, "guard_results": G_KI, "guard_stun": 10, "guard_ki_cost": 18.0,
		"hitbox_offset": Vector3(0, 1.0, 0.8), "hitbox_radius": 0.65, "hitstop": 3, "exclusive": true}
	var maul_ids: Array[StringName] = [&"dragon_clawer_maul_1", &"dragon_clawer_maul_2", &"dragon_clawer_maul_3"]
	var maul_poses: Array[StringName] = [&"claw_jab", &"claw_jab2", &"claw_hook"]
	var mauls: Array[Resource] = []
	for i in maul_ids.size():
		var last := i == maul_ids.size() - 1
		var next_id: StringName = &"" if last else maul_ids[mini(i + 1, maul_ids.size() - 1)]
		var mm := _mk(maul, {
			"id": maul_ids[i], "pose": maul_poses[i], "startup": 4, "active": 2,
			"recovery": 24 if last else 6, "damage": 35.0 if last else 18.0, "hitstun": 26,
			"knockback": Vector3(0, 3.0, 6.0) if last else Vector3(0, 0, 0.5), "knockdown": last,
			"loop_group": &"trip" if last else &"", "is_heavy": last, "auto_next_on_hit": next_id,
		})
		_save_move(mm)
		mauls.append(mm)
	# Pounce (heavy_high, shop-taught): leaps from 3-6 m and dives claws first;
	# on a hit it lands on you for the maul. Overhead: a low guard fails.
	var pounce := _mk({}, {
		"id": &"dragon_clawer_pounce", "button": HEAVY, "pose": &"pounce", "is_heavy": true,
		"startup": 26, "active": 4, "recovery": 30, "damage": 45.0, "hitstun": 34,
		"knockback": Vector3(0, 0, 0.5), "guard_results": G_KI_HIGH, "guard_stun": 14, "guard_ki_cost": 30.0,
		"hitbox_offset": Vector3(0, 0.9, 0.7), "hitbox_radius": 0.8,
		"lunge_start": 8, "lunge_frames": 18, "leap_height": 1.6, "leap_range": 6.5, "track_frames": 7,
		"auto_next_on_hit": maul_ids[0], "whiff_punish": true, "shake": 0.4, "exclusive": false,
	})
	_save_move(pounce)
	# Tail reaper (heavy_low, shop-taught): radial low sweep with the bladed tail.
	var tail_reaper := _mk({}, {
		"id": &"dragon_clawer_tail_reaper", "button": HEAVY, "pose": &"tail_reaper",
		"height": LOW, "is_heavy": true, "radial": true, "startup": 14, "active": 6, "recovery": 26,
		"damage": 70.0, "hitstun": 24, "knockback": Vector3(0, 3.0, 5.0), "knockdown": true,
		"loop_group": &"trip", "guard_results": G_HEAVY_LOW, "guard_stun": 12, "guard_ki_cost": 20.0,
		"hitbox_offset": Vector3(0, 0.35, 0), "hitbox_radius": 2.0, "shake": 0.35, "exclusive": false,
	})
	_save_move(tail_reaper)
	# Cross-up (dash_attack, exclusive): runs through you, turns, slashes your back.
	# The run is short and fast so the slash lands before a guard turns round
	# (Tuning.fighter.turn_speed_deg): sway it instead.
	var cross_up := _mk({}, {
		"id": &"dragon_clawer_cross_up", "button": LIGHT, "pose": &"claw_dash_punch", "is_heavy": true,
		"z_counterable": true, "startup": 12, "active": 4, "recovery": 30, "damage": 70.0,
		"hitstun": 26, "knockback": Vector3(0, 3.0, 6.0), "knockdown": true, "loop_group": &"blow_away",
		"guard_results": G_KI, "guard_stun": 14, "guard_ki_cost": 30.0,
		"hitbox_offset": Vector3(0, 1.2, 0.9), "hitbox_radius": 0.6,
		"lunge_start": 2, "lunge_frames": 9, "dash_through": 1.5, "leap_range": 6.0, "track_frames": 1,
		"whiff_punish": true, "shake": 0.4, "exclusive": true,
	})
	_save_move(cross_up)
	# Super 1: Raptor rake — pounce into a flurry, ending in a launching flip.
	var rake := {"single_target": true, "grants_hit_ki": false, "guard_results": G_KI, "guard_stun": 12,
		"guard_ki_cost": 15.0, "hitbox_offset": Vector3(0, 1.1, 0.85), "hitbox_radius": 0.6, "hitstop": 3,
		"exclusive": true}
	var raptor := _mk(rake, {
		"id": &"dragon_clawer_raptor_rake", "pose": &"pounce", "is_heavy": true,
		"startup": 22, "active": 4, "recovery": 30, "damage": 50.0, "hitstun": 40,
		"knockback": Vector3(0, 0, 0.3), "guard_ki_cost": 100.0, "hitbox_offset": Vector3(0, 0.9, 0.7),
		"hitbox_radius": 0.85, "lunge_start": 6, "lunge_frames": 16, "leap_height": 1.8, "leap_range": 8.0,
		"track_frames": 5, "auto_next_on_hit": &"dragon_clawer_raptor_rake_2",
	})
	var raptor_chain := [[&"dragon_clawer_raptor_rake_2", &"claw_jab", &"dragon_clawer_raptor_rake_3"],
		[&"dragon_clawer_raptor_rake_3", &"claw_jab2", &"dragon_clawer_raptor_rake_4"],
		[&"dragon_clawer_raptor_rake_4", &"claw_hook", &"dragon_clawer_raptor_rake_finish"]]
	var raptors: Array[Resource] = [raptor]
	for c: Array in raptor_chain:
		raptors.append(_mk(rake, {
			"id": c[0], "pose": c[1], "startup": 3, "active": 2, "recovery": 6, "damage": 32.0,
			"hitstun": 30, "knockback": Vector3(0, 0, 0.5), "lunge_speed": 2.0, "lunge_frames": 4,
			"auto_next_on_hit": c[2],
		}))
	raptors.append(_mk(rake, {
		"id": &"dragon_clawer_raptor_rake_finish", "pose": &"claw_uppercut", "is_heavy": true,
		"startup": 6, "active": 3, "recovery": 28, "damage": 110.0, "hitstun": 40,
		"knockback": Vector3(0, 9.0, 2.0), "knockdown": true, "hitstop": 12, "shake": 0.6,
	}))
	for r: Resource in raptors:
		_save_move(r)
	# Super 2: Crosswind — three passes through you, turning between them.
	var swoop := {"pose": &"claw_dash_punch", "is_heavy": true, "radial": true, "active": 12,
		"damage": 50.0, "hitstun": 30, "knockback": Vector3(0, 0, 2.0), "guard_results": G_KI,
		"guard_stun": 12, "guard_ki_cost": 25.0, "hitbox_offset": Vector3(0, 1.1, 0), "hitbox_radius": 1.0,
		"dash_through": 2.2, "leap_range": 9.0, "lunge_frames": 12, "grants_hit_ki": false,
		"exclusive": true}
	var crosswinds: Array[Resource] = [
		_mk(swoop, {"id": &"dragon_clawer_crosswind", "startup": 18, "lunge_start": 18, "track_frames": 17,
			"recovery": 4, "chain_next": &"dragon_clawer_crosswind_2"}),
		_mk(swoop, {"id": &"dragon_clawer_crosswind_2", "startup": 12, "lunge_start": 12, "track_frames": 11,
			"recovery": 4, "chain_next": &"dragon_clawer_crosswind_3"}),
		_mk(swoop, {"id": &"dragon_clawer_crosswind_3", "startup": 12, "lunge_start": 12, "track_frames": 11,
			"recovery": 34, "damage": 90.0, "knockdown": true, "knockback": Vector3(0, 4.0, 6.0), "loop_group": &"blow_away",
			"shake": 0.45}),
	]
	for c: Resource in crosswinds:
		_save_move(c)
	# Ultimate: Flay — a lunging three-slash that tears ki out of you and fills
	# its frenzy; only with half its frenzy up.
	var flay := _mk({}, {
		"id": &"dragon_clawer_flay", "pose": &"claw_hook", "is_heavy": true,
		"startup": 16, "active": 15, "recovery": 40, "damage": 100.0, "hitstun": 30,
		"knockback": Vector3(0, 0, 1.5), "multi_hit_interval": 5, "is_unblockable": true,
		"is_ultimate": true, "hitbox_offset": Vector3(0, 1.2, 0.95), "hitbox_radius": 0.75,
		"lunge_speed": 12.0, "lunge_start": 12, "lunge_frames": 12, "track_frames": 14,
		"ki_drain_bars_on_hit": 0.7, "frenzy_on_hit": 2, "min_frenzy": CLAWER_FLAY_FRENZY,
		"grants_hit_ki": false, "shake": 0.5, "exclusive": true,
	})
	_save_move(flay)
	var extras: Array[Resource] = [twitch, pounce, tail_reaper, cross_up, flay]
	extras.append_array(mauls)
	extras.append_array(raptors)
	extras.append_array(crosswinds)
	for extra: Resource in extras:
		d.moves.append(load(extra.resource_path))
	d.heavy_high = &"dragon_clawer_pounce"
	d.heavy_low = &"dragon_clawer_tail_reaper"
	d.dash_attack = &"dragon_clawer_cross_up"
	d.super1 = &"dragon_clawer_raptor_rake"
	d.super2 = &"dragon_clawer_crosswind"
	d.ultimate = &"dragon_clawer_flay"


## Warden kit ("the wall", docs/story_generals_kits.md §4.4):
## - Shop teaches ONLY Turn the tide (counter) and Shield charge (dash_attack).
## - Exclusive: Shield bash (heavy: quick, opens its string, also out of guard
##   stun), Rim strike (heavy_high: crushes a low guard), Shield skid
##   (heavy_low), Pin and palm (throw), Shield throw (super1), Absorbing ward
##   (super2), Judgement (ultimate: a counter stance and its three-hit answer).
## - Every hit it lands chills (frost_on_hit; Tuning.boss "Frost (Warden)").
## Shield guard, reflect, cracks and Unbound are the `aegis` skill (Fighter).
const WARDEN_FROST_LIGHT := 8  # frost of an inherited light hit
const WARDEN_FROST_HEAVY := 15  # and of an inherited heavy one


func _apply_warden_kit(d: Resource) -> void:
	for m: Resource in d.moves:
		m.exclusive = true
		m.frost_on_hit = WARDEN_FROST_HEAVY if m.is_heavy else WARDEN_FROST_LIGHT
		if m.is_throw:  # Pin and palm
			m.frost_on_hit = 40
		if m.spawn_move != null:  # its ki blasts
			m.spawn_move.frost_on_hit = 12
			_save_move(m.spawn_move)
		_save_move(m)
	# Shield bash (heavy): quick and short, stops you dead, opens the string.
	var bash := _mk({}, {
		"id": &"dragon_warden_shield_bash", "button": HEAVY, "pose": &"shield_bash", "is_heavy": true,
		"armor_hits": 1, "guard_cancel": true, "startup": 8, "active": 3, "recovery": 20,
		"damage": 50.0, "hitstun": 26, "hitstop": 12, "knockback": Vector3(0, 0, 1.5),
		"guard_results": G_HEAVY_MID, "guard_stun": 14, "guard_ki_cost": 20.0,
		"hitbox_offset": Vector3(0, 1.3, 0.85), "hitbox_radius": 0.55, "lunge_speed": 6.0, "lunge_frames": 6,
		"cancel_into": [&"dragon_warden_jab1"], "cancel_start": 11, "cancel_end": 26, "cancel_requires_hit": true,
		"frost_on_hit": 20, "shake": 0.35, "exclusive": true,
	})
	# Rim strike (heavy_high): the shield's rim overhead; a low guard doesn't hold it.
	var rim := _mk({}, {
		"id": &"dragon_warden_rim_strike", "button": HEAVY, "pose": &"rim_strike", "height": HIGH,
		"is_heavy": true, "z_counterable": true, "armor_hits": 1, "startup": 22, "active": 4, "recovery": 28,
		"damage": 95.0, "hitstun": 34, "knockback": Vector3(0, 0, 3.0), "stagger_frames": 34,
		"guard_results": G_HEAVY_HIGH, "guard_stun": 16, "guard_ki_cost": 30.0,
		"hitbox_offset": Vector3(0, 1.4, 1.0), "hitbox_radius": 0.65, "lunge_speed": 5.0, "lunge_start": 14,
		"lunge_frames": 8, "frost_on_hit": 25, "shake": 0.45, "exclusive": true,
	})
	# Shield skid (heavy_low): the shield's edge along the floor at the shins.
	var skid := _mk({}, {
		"id": &"dragon_warden_shield_skid", "button": HEAVY, "pose": &"shield_skid", "height": LOW,
		"is_heavy": true, "armor_hits": 1, "startup": 15, "active": 5, "recovery": 26, "damage": 65.0,
		"hitstun": 24, "knockback": Vector3(0, 3.0, 3.0), "knockdown": true, "loop_group": &"trip",
		"guard_results": G_HEAVY_LOW, "guard_stun": 12, "guard_ki_cost": 20.0,
		"hitbox_offset": Vector3(0, 0.35, 1.0), "hitbox_radius": 0.6, "lunge_speed": 7.0, "lunge_start": 9,
		"lunge_frames": 10, "frost_on_hit": 20, "shake": 0.35, "exclusive": true,
	})
	# Shield charge (dash_attack, shop-taught): guards its front all the way
	# in; the skid out of it is open from every side.
	var charge := _mk({}, {
		"id": &"dragon_warden_shield_charge", "button": LIGHT, "pose": &"shield_charge", "is_heavy": true,
		"z_counterable": true, "startup": 12, "active": 20, "recovery": 34, "damage": 85.0, "hitstun": 28,
		"knockback": Vector3(0, 3.5, 8.0), "knockdown": true, "loop_group": &"blow_away",
		"guard_results": G_KI, "guard_stun": 16, "guard_ki_cost": 30.0,
		"hitbox_offset": Vector3(0, 1.15, 0.8), "hitbox_radius": 0.65,
		"lunge_speed": 12.0, "lunge_start": 6, "lunge_frames": 26, "track_frames": 10,
		"shield_from": 1, "shield_until": 32, "frost_on_hit": 30, "shake": 0.45, "exclusive": false,
	})
	# Turn the tide (counter, shop-taught): the bash, then the palm that launches.
	var palm := _mk({}, {
		"id": &"dragon_warden_turn_the_tide_palm", "pose": &"claw_finisher", "is_heavy": true,
		"startup": 9, "active": 4, "recovery": 24, "damage": 75.0, "hitstun": 30,
		"knockback": Vector3(0, 7.0, 4.0), "knockdown": true, "guard_results": G_HEAVY_MID, "guard_stun": 16,
		"guard_ki_cost": KI_GUARD_COST, "hitbox_offset": Vector3(0, 1.35, 0.95), "hitbox_radius": 0.6,
		"lunge_speed": 6.0, "lunge_frames": 8, "frost_on_hit": 25, "shake": 0.5, "exclusive": true,
	})
	var tide := _mk({}, {
		"id": &"dragon_warden_turn_the_tide", "pose": &"shield_bash", "is_heavy": true, "armor_hits": 1,
		"startup": 2, "active": 4, "recovery": 22, "damage": 45.0, "hitstun": 34, "knockback": Vector3(0, 0, 1.0),
		"guard_results": G_HEAVY_MID, "guard_stun": 16, "guard_ki_cost": KI_GUARD_COST,
		"hitbox_offset": Vector3(0, 1.35, 0.95), "hitbox_radius": 0.6, "lunge_speed": 4.0, "lunge_frames": 5,
		"auto_next_on_hit": palm.id, "frost_on_hit": 15, "shake": 0.35, "exclusive": false,
	})
	# Super 1: Shield throw. The disc hits once out, once back.
	var disc := _mk({}, {
		"id": &"dragon_warden_shield_disc", "active": 1, "damage": 90.0, "hitstun": 34, "hitstop": 6,
		"knockback": Vector3(0, 0, 2.0), "guard_results": G_KI, "guard_stun": 14, "guard_ki_cost": 25.0,
		"grants_hit_ki": false, "is_heavy": true, "hitbox_radius": 0.55, "frost_on_hit": 25, "shake": 0.3,
		"exclusive": true,
	})
	_save_move(disc)
	var shield_throw := _mk({}, {
		"id": &"dragon_warden_shield_throw", "pose": &"shield_throw", "startup": 20, "active": 0, "recovery": 26,
		"damage": 0.0, "spawn_kind": &"shield_throw", "spawn_frame": 20, "spawn_move": load(disc.resource_path),
		"needs_shield": true, "grants_hit_ki": false, "exclusive": true,
	})
	# Super 2: Absorbing ward. Faces one way; what it swallowed comes back as a beam.
	var ward_beam := _mk({}, {
		"id": &"dragon_warden_ward_beam", "active": 46, "damage": 18.0, "hitstun": 18, "guard_stun": 12,
		"hitstop": 1, "knockback": Vector3(0, 0, 1.0), "guard_results": G_KI, "guard_ki_cost": 10.0,
		"grants_hit_ki": false, "is_heavy": true, "multi_hit_interval": 6,
		"hitbox_offset": Vector3(0, 1.35, 0.7), "hitbox_radius": 0.7, "hitbox_length": 18.0,
		"travel_speed": 28.0, "ki_power": KI_POWER_BEAM, "beam_homing_deg": 1.0,
		"beam_homing_stop_distance": 4.0, "frost_on_hit": 8, "exclusive": true,
	})
	_save_move(ward_beam)
	var ward_wave := _mk({}, {
		"id": &"dragon_warden_ward_wave", "active": 1, "damage": 60.0, "hitstun": 20, "guard_stun": 10,
		"hitstop": 3, "knockback": Vector3(0, 0, 3.0), "guard_ki_cost": 8.0, "grants_hit_ki": false,
		"hitbox_offset": Vector3(0, 1.3, 0.9), "hitbox_radius": 0.5, "travel_speed": 14.0, "lifetime_frames": 40,
		"ki_power": KI_POWER_BLAST, "frost_on_hit": 25, "exclusive": true,
	})
	_save_move(ward_wave)
	var ward := _mk({}, {
		"id": &"dragon_warden_absorbing_ward", "pose": &"absorbing_ward", "startup": 72, "active": 0,
		"recovery": 54, "damage": 0.0, "spawn_kind": &"ward_beam", "spawn_frame": 72,
		"spawn_move": load(ward_beam.resource_path), "weak_spawn_move": load(ward_wave.resource_path),
		"track_frames": 0, "shield_from": 8, "shield_until": 72, "absorbs_ki": true, "needs_shield": true,
		"grants_hit_ki": false, "exclusive": true,
	})
	# Ultimate: Judgement. Struck in the stance: bash -> antler toss -> the
	# shield dropped on you as you fall. Untouched: a frost ring, then open.
	var drop := _mk({}, {
		"id": &"dragon_warden_judgement_drop", "pose": &"hammer", "is_heavy": true, "startup": 16, "active": 5,
		"recovery": 34, "damage": 220.0, "hitstun": 40, "knockback": Vector3(0, -9.0, 2.0), "knockdown": true,
		"ground_bounce": true, "loop_group": &"slam", "hitstop": 14, "shake": 0.8,
		"is_unblockable": true, "is_ultimate": true,
		"hitbox_offset": Vector3(0, 1.4, 0.9), "hitbox_radius": 1.0, "lunge_speed": 7.0, "lunge_frames": 16,
		"grants_hit_ki": false, "frost_on_hit": 30, "exclusive": true,
	})
	var toss := _mk({}, {
		"id": &"dragon_warden_judgement_toss", "pose": &"antler_toss", "is_heavy": true, "startup": 8,
		"active": 4, "recovery": 26, "damage": 85.0, "hitstun": 40, "knockback": Vector3(0, 9.0, 1.0),
		"knockdown": true, "loop_group": &"launch", "hitstop": 8, "shake": 0.5,
		"is_unblockable": true, "is_ultimate": true,
		"hitbox_offset": Vector3(0, 1.3, 0.9), "hitbox_radius": 0.75, "lunge_speed": 6.0, "lunge_frames": 8,
		"auto_next_on_hit": drop.id, "grants_hit_ki": false, "frost_on_hit": 15, "exclusive": true,
	})
	var answer := _mk({}, {
		"id": &"dragon_warden_judgement_bash", "pose": &"shield_bash", "is_heavy": true, "startup": 5,
		"active": 14, "recovery": 26, "damage": 75.0, "hitstun": 40, "knockback": Vector3(0, 0, 1.0),
		"hitstop": 10, "shake": 0.5, "is_unblockable": true, "is_ultimate": true,
		"hitbox_offset": Vector3(0, 1.3, 0.9), "hitbox_radius": 0.7, "lunge_speed": 20.0, "lunge_frames": 18,
		"auto_next_on_hit": toss.id, "grants_hit_ki": false, "frost_on_hit": 15, "exclusive": true,
	})
	var ring := _mk({}, {
		"id": &"dragon_warden_frost_ring", "height": LOW, "active": 1, "damage": 45.0, "hitstun": 20,
		"hitstop": 4, "knockback": Vector3(0, 0, 3.0), "is_unblockable": true,
		"grants_hit_ki": false, "frost_on_hit": 35, "shake": 0.3, "exclusive": true,
	})
	_save_move(ring)
	var judgement := _mk({}, {
		"id": &"dragon_warden_judgement", "pose": &"judgement", "startup": 98, "active": 0, "recovery": 50,
		"damage": 0.0, "stance_from": 8, "stance_move": answer.id, "spawn_kind": &"frost_ring",
		"spawn_frame": 98, "spawn_move": load(ring.resource_path), "is_ultimate": true, "grants_hit_ki": false, "exclusive": true,
	})
	for m: Resource in [bash, rim, skid, charge, tide, palm, shield_throw, ward, judgement, answer, toss, drop]:
		_save_move(m)
		d.moves.append(load(m.resource_path))
	d.heavy = bash.id
	d.heavy_high = rim.id
	d.heavy_low = skid.id
	d.dash_attack = charge.id
	d.counter = tide.id
	d.super1 = shield_throw.id
	d.super2 = ward.id
	d.ultimate = judgement.id


## Phantom kit ("the shell game", docs/story_generals_kits.md §4.5): Veil and
## illusions are Fighter rules (skill &"veil"); here are its tail lashes,
## the blinks (strike from behind, Mirror step, Hall of mirrors, Vanishing
## act), the homing wisps and Cloak drag. Shop teaches only Whip tail and
## Blink strike.
func _apply_phantom_kit(d: Resource) -> void:
	for m: Resource in d.moves:
		m.exclusive = true
		if m.id == d.throw:
			# Cloak drag: wrapped up, gone together, dropped from above.
			m.hold_kind = &"cloak"
			m.hold_frames = 30
			m.damage = 100.0 * DAMAGE_SCALE
			m.knockback = Vector3(0, -9.0, 1.5)
			m.shake = 0.45
		_save_move(m)
	# Whip tail (heavy_high, shop-taught): a fast high lash far in front; duck it.
	var whip_tail := _mk({}, {
		"id": &"dragon_phantom_whip_tail", "button": HEAVY, "pose": &"whip_tail", "height": HIGH, "is_heavy": true,
		"startup": 14, "active": 3, "recovery": 26, "damage": 62.0, "hitstun": 26,
		"knockback": Vector3(0, 0, 3.0), "guard_results": G_HEAVY_HIGH, "guard_stun": 13, "guard_ki_cost": 24.0,
		"hitbox_offset": Vector3(0, 1.4, 0.8), "hitbox_radius": 0.32, "hitbox_length": 2.4, "strike_range": 3.9,
		"shake": 0.3, "exclusive": false,
	})
	# Tail snare (heavy_low): the same reach at the ankles; jump it.
	var tail_snare := _mk({}, {
		"id": &"dragon_phantom_tail_snare", "button": HEAVY, "pose": &"tail_snare", "height": LOW, "is_heavy": true,
		"startup": 18, "active": 4, "recovery": 30, "damage": 55.0, "hitstun": 24,
		"knockback": Vector3(0, 3.0, 2.0), "knockdown": true, "loop_group": &"trip",
		"guard_results": G_HEAVY_LOW, "guard_stun": 13, "guard_ki_cost": 22.0,
		"hitbox_offset": Vector3(0, 0.3, 0.8), "hitbox_radius": 0.3, "hitbox_length": 2.4, "strike_range": 3.9,
		"shake": 0.3, "exclusive": true,
	})
	# Blink strike (dash_attack, shop-taught): gone, then slashing from behind.
	var slash := {"pose": &"claw_heavy", "is_heavy": true, "guard_results": G_KI, "guard_stun": 14,
		"guard_ki_cost": 30.0, "hitbox_offset": Vector3(0, 1.2, 0.95), "hitbox_radius": 0.65, "shake": 0.4,
		"exclusive": true}
	var blink_strike := _mk(slash, {
		"id": &"dragon_phantom_blink_strike", "button": LIGHT, "z_counterable": true,
		"startup": 24, "active": 4, "recovery": 28, "damage": 70.0, "hitstun": 26,
		"knockback": Vector3(0, 3.0, 6.0), "knockdown": true, "loop_group": &"blow_away",
		"lunge_start": 8, "lunge_frames": 10, "blink": true, "blink_through": 1.3, "leap_range": 7.0,
		"track_frames": 20, "exclusive": false,
	})
	# Mirror step (counter): out of a caught hit, behind you, at once.
	var mirror_step := _mk(slash, {
		"id": &"dragon_phantom_mirror_step", "startup": 14, "active": 4, "recovery": 24, "damage": 85.0,
		"hitstun": 30, "knockback": Vector3(0, 6.0, 4.0), "knockdown": true, "loop_group": &"blow_away",
		"lunge_start": 1, "lunge_frames": 8, "blink": true, "blink_through": 1.2, "leap_range": 5.0,
		"track_frames": 13,
	})
	# Super 1: Hall of mirrors — it and three illusions come out in a ring
	# round you and lunge together; only the one with a shadow hits.
	var hall := _mk({}, {
		"id": &"dragon_phantom_hall", "pose": &"cloak_rise", "startup": 30, "active": 0, "recovery": 1,
		"damage": 0.0, "lunge_start": 10, "lunge_frames": 18, "blink": true, "blink_ring": 3.5, "blink_latch": 10,
		"leap_range": 14.0, "mirrors": 3, "keeps_mirrors": true, "grants_hit_ki": false,
		"chain_next": &"dragon_phantom_hall_strike", "exclusive": true,
	})
	var hall_strike := _mk(slash, {
		"id": &"dragon_phantom_hall_strike", "startup": 34, "active": 6, "recovery": 36, "damage": 190.0,
		"hitstun": 34, "knockback": Vector3(0, 5.0, 8.0), "knockdown": true, "loop_group": &"blow_away",
		"guard_ki_cost": 60.0, "lunge_speed": 15.0, "lunge_start": 24, "lunge_frames": 14,
		"keeps_mirrors": true, "grants_hit_ki": false, "hitstop": 10, "shake": 0.6,
	})
	# Super 2: Will-o'-wisps — three slow flames homing in from the sides.
	var wisp := _mk({}, {
		"id": &"dragon_phantom_wisp", "pose": &"", "active": 1, "damage": 60.0, "hitstun": 22,
		"knockback": Vector3(0, 0, 2.0), "guard_results": G_KI, "guard_stun": 12, "guard_ki_cost": 18.0,
		"hitbox_offset": Vector3(0, 1.25, 0.8), "hitbox_radius": 0.38, "travel_speed": 4.6, "homing_deg": 110.0,
		"lifetime_frames": 240, "grants_hit_ki": false, "ki_power": KI_POWER_CHARGED, "exclusive": true,
	})
	_save_move(wisp)
	var wisps := _mk({}, {
		"id": &"dragon_phantom_wisps", "pose": &"firestorm", "startup": 16, "active": 0, "recovery": 14,
		"damage": 0.0, "spawn_kind": &"ki_blast", "spawn_frame": 16, "spawn_count": 3, "spawn_spread_deg": 70.0,
		"spawn_move": load(wisp.resource_path), "grants_hit_ki": false, "air_hang_frames": 16, "exclusive": true,
	})
	# Ultimate: Vanishing act — gone for two seconds, then one huge slash from
	# anywhere round you; its shadow is there first. Whiffed, it is wide open.
	var vanishing := _mk({}, {
		"id": &"dragon_phantom_vanishing_act", "pose": &"cloak_rise", "startup": 136, "active": 0, "recovery": 1,
		"damage": 0.0, "lunge_start": 14, "lunge_frames": 120, "blink": true, "blink_ring": 2.6, "blink_latch": 34,
		"leap_range": 14.0, "grants_hit_ki": false, "chain_next": &"dragon_phantom_vanishing_slash",
		"is_ultimate": true,
		"exclusive": true,
	})
	var vanishing_slash := _mk({}, {
		"id": &"dragon_phantom_vanishing_slash", "pose": &"claw_hammer", "is_heavy": true,
		"startup": 14, "active": 5, "recovery": 62, "damage": 370.0, "hitstun": 44,
		"knockback": Vector3(0, 8.0, 9.0), "knockdown": true, "loop_group": &"blow_away",
		"is_unblockable": true, "is_ultimate": true,
		"hitbox_offset": Vector3(0, 1.2, 1.4), "hitbox_radius": 1.7, "hitstop": 14, "shake": 0.8,
		"grants_hit_ki": false, "exclusive": true,
	})
	for m: Resource in [whip_tail, tail_snare, blink_strike, mirror_step, hall, hall_strike, wisps,
			vanishing, vanishing_slash]:
		_save_move(m)
		d.moves.append(load(m.resource_path))
	d.heavy_high = whip_tail.id
	d.heavy_low = tail_snare.id
	d.dash_attack = blink_strike.id
	d.counter = mirror_step.id
	d.super1 = hall.id
	d.super2 = wisps.id
	d.ultimate = vanishing.id


## `payload` = a projectile / beam hit: only its damage and hitbox scale.
func _variant_move(src: Resource, p: Dictionary, prefix: String, overrides: Dictionary, payload: bool) -> Resource:
	var m: Resource = src.duplicate()
	_rename_refs(m, prefix)
	if src.spawn_move != null:
		var shot: Resource = _variant_move(src.spawn_move, p, prefix, overrides, true)
		_save_move(shot)
		m.spawn_move = shot
	m.damage = src.damage * p["damage"]
	m.guard_ki_cost = src.guard_ki_cost * p["guard_ki"]
	var o: Vector3 = src.hitbox_offset
	m.hitbox_offset = Vector3(o.x, o.y * p["height"], o.z * p["reach"])
	m.hitbox_radius = src.hitbox_radius * p["reach"]
	if not payload:
		var after := _after_hit_scale(p)
		m.startup = maxi(roundi(src.startup * p["frames"]), 1)
		m.recovery = maxi(roundi(src.recovery * after), 1)
		for prop: String in FRAME_PROPS:
			if prop != "startup" and prop != "recovery" and src.get(prop) > 0:
				m.set(prop, _variant_frame(src, m.startup, src.get(prop), p["frames"], after))
		if src.cancel_start > src.startup:  # rounding can't cancel before the hit
			m.cancel_start = maxi(m.cancel_start, m.startup + 1)
		if src.is_heavy and not src.single_target and not src.is_throw:
			m.armor_hits = maxi(src.armor_hits, p.get("armor_heavies", 0))
	var key := String(src.id).trim_prefix(BASE_PREFIX)
	if p.get("claws", false) and not payload and not key in CLAW_KEEP_POSE and m.pose in CLAW_POSES:
		m.pose = StringName(CLAW_PREFIX + String(m.pose))
	if overrides.has(key):
		for prop: String in overrides[key]:
			var v: Variant = overrides[key][prop]
			if prop in ID_LIST_PROPS:
				var arr: Array[StringName] = []
				for x: StringName in v:
					arr.append(x)
				v = arr
			elif prop in GUARD_PROPS:
				var res: Array[int] = []
				res.assign(v)
				v = res
			m.set(prop, v)
		overrides.erase(key)
	return m


## Scale of the frames after a move's active frames (recovery, late cancels):
## RECOVERY_SCALE_SHARE of the way from the Brawler's (1) to the profile's
## `frames`.
func _after_hit_scale(p: Dictionary) -> float:
	return lerpf(1.0, p["frames"], RECOVERY_SCALE_SHARE)


## Frame `t` of `src` (counted from the move's start) on the variant's
## timeline: up to the hit it scales with `frames`, the active frames keep
## their length, and from there on it scales by `after`.
func _variant_frame(src: Resource, startup: int, t: int, frames: float, after: float) -> int:
	if t <= src.startup:
		return maxi(roundi(t * frames), 1)
	if t <= src.startup + src.active:
		return startup + t - src.startup
	return startup + src.active + roundi((t - src.startup - src.active) * after)


## Points every move reference of `r` at the prefix's copies.
func _rename_refs(r: Resource, prefix: String) -> void:
	for prop: Dictionary in r.get_property_list():
		if not prop["usage"] & PROPERTY_USAGE_STORAGE:
			continue
		var v: Variant = r.get(prop["name"])
		if v is StringName and String(v).begins_with(BASE_PREFIX):
			r.set(prop["name"], StringName(prefix + String(v).trim_prefix(BASE_PREFIX)))
		elif v is Array and not v.is_empty() and v[0] is StringName:
			var a: Array = v.duplicate()
			for i in a.size():
				a[i] = StringName(prefix + String(a[i]).trim_prefix(BASE_PREFIX))
			r.set(prop["name"], a)


## New MoveData from a shared base dict overlaid with specifics.
func _mk(base: Dictionary, props: Dictionary) -> Resource:
	var m := MoveDataScript.new()
	for src: Dictionary in [base, props]:
		for k: String in src:
			var v: Variant = src[k]
			if k in ID_LIST_PROPS:
				var arr: Array[StringName] = []
				for x: StringName in v:
					arr.append(x)
				v = arr
			elif k in GUARD_PROPS:
				var res: Array[int] = []
				res.assign(v)
				v = res
			m.set(k, v)
	m.damage *= DAMAGE_SCALE
	return m


## Held-Y version of finisher `p` (BT3 charged rush finisher): reached through
## `charge_move` once the hold gate sees the button held, it winds up again,
## holds at charge_frame and blows the victim away (knockback `blow`) from
## CHARGE_KNOCKDOWN; below that it hits like the tapped one.
func _charged(p: Dictionary, id: StringName, blow: Vector3) -> Dictionary:
	var c := p.duplicate()
	c.merge({
		"id": id, "hold_gate": false, "charge_frame": 4, "charge_max_frames": 45,
		"startup": maxi(p["startup"], 8) + 4, "charge_damage_mult": 1.8, "charge_guard_mult": SMASH_KI_GUARD_MULT,
		"knockdown": true, "knockback": blow, "short_knockback": p["knockback"],
		"charge_knockdown_ratio": 0.0 if p.get("knockdown", false) else CHARGE_KNOCKDOWN,
		"loop_group": &"blow_away" if not p.get("knockdown", false) else p["loop_group"],
		"loop_group_weak": p["loop_group"],
		"guard_results": G_KI, "lunge_start": 4,
		"cancel_start": maxi(p["startup"], 8) + 6, "cancel_end": maxi(p["startup"], 8) + 24,
	}, true)
	c.erase("charge_move")
	return c


## `base` overlaid with `props` (for a shared block inside a _mk group).
func _over(base: Dictionary, props: Dictionary) -> Dictionary:
	var d := base.duplicate()
	d.merge(props, true)
	return d


func _save_move(m: Resource) -> void:
	var path := MOVES_DIR + String(m.id) + ".tres"
	var err := ResourceSaver.save(m, path)
	m.take_over_path(path)  # later saves reference this file instead of embedding
	print("write ", path, " -> ", error_string(err))


func _save_char(d: Resource) -> void:
	var path := CHAR_DIR + String(d.id) + ".tres"
	var err := ResourceSaver.save(d, path)
	print("write ", path, " -> ", error_string(err))
