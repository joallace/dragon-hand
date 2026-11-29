class_name TargetingTuning
extends Resource
## How a human fighter picks its target among several enemies (Targeting).
## Edit data/tuning/targeting.tres. Scores are unitless: higher = better.

## Score lost per radian between the fighter's forward and the candidate.
@export_range(0.0, 10.0) var angle_weight: float = 1.0
## Score lost per meter of horizontal distance.
@export_range(0.0, 10.0) var distance_weight: float = 0.2
## Past far_range (m) each further meter costs far_weight more, so a distant
## enemy straight ahead doesn't beat the ones in the brawl.
@export_range(0.0, 50.0) var far_range: float = 6.0
@export_range(0.0, 10.0) var far_weight: float = 0.35
## Score bonus for a candidate within close_range (m): in striking range.
@export_range(0.0, 20.0) var close_range: float = 3.0
@export_range(0.0, 10.0) var close_bonus: float = 0.6
## Score bonus for a candidate currently attacking this fighter.
@export_range(0.0, 10.0) var attacking_bonus: float = 0.8
## Score bonus for the enemy this fighter hit within engaged_frames (keeps
## the camera on the one being comboed).
@export_range(0.0, 10.0) var engaged_bonus: float = 0.4
@export_range(0, 600) var engaged_frames: int = 90
## Left stick tilted past intent_stick_threshold (fraction of full tilt)
## counts as intent: the auto pick loses intent_weight per radian between
## the stick's world direction and the candidate (walk toward the one you
## want). Kept below angle_weight so strafing round a target doesn't flip it.
@export_range(0.0, 1.0) var intent_stick_threshold: float = 0.5
@export_range(0.0, 10.0) var intent_weight: float = 0.6
## Auto pick keeps the current target unless another beats it by this much.
@export_range(0.0, 10.0) var hysteresis_margin: float = 0.35
## Frames between automatic re-evaluations while not manually locked.
@export_range(1, 600) var retarget_check_frames: int = 20
## TARGET tap with the stick tilted (intent_stick_threshold): locks the
## enemy nearest to the stick's direction within directional_cone_deg of it
## (score = -directional_weight * angle off the stick - distance terms).
## None there: the tap cycles (stick x picks the way, as below).
@export_range(0.0, 180.0) var directional_cone_deg: float = 80.0
@export_range(0.0, 10.0) var directional_weight: float = 2.0
## Neutral TARGET tap cycles among enemies within cycle_range (m) first; one
## further away is only reached when none other is that close (or by aiming
## the stick at it).
@export_range(0.0, 100.0) var cycle_range: float = 8.0
## |stick x| (fraction of full tilt) that turns a cycling TARGET tap counter-clockwise
## (stick left) instead of clockwise (neutral / right).
@export_range(0.0, 1.0) var cycle_stick_threshold: float = 0.5
## TARGET held this many frames toggles free roam (God Hand controls and
## camera, no auto-facing); a shorter press is a tap, acting on release:
## cycles the target, or in free roam turns around. Long (~2.25 s) so a
## held TARGET doesn't flip camera modes by accident.
@export_range(1, 600) var free_roam_hold_frames: int = 135
## Free roam soft lock (God Hand): the best enemy within soft_lock_range (m)
## and soft_lock_cone_deg of the facing becomes the soft target; it stays
## while within the wider keep range / cone. Attacks track it, ki blasts and
## beams aim at it; with none, they go straight where the fighter faces.
@export_range(0.0, 50.0) var soft_lock_range: float = 5.0
@export_range(0.0, 180.0) var soft_lock_cone_deg: float = 50.0
@export_range(0.0, 50.0) var soft_lock_keep_range: float = 6.5
@export_range(0.0, 180.0) var soft_lock_keep_cone_deg: float = 75.0
## A free roam attack starting with a soft target turns up to this much
## toward it at once (then tracks at attack_track_turn_deg like any attack),
## so a jab's short startup still lands on a target off to the side.
@export_range(0.0, 180.0) var soft_lock_snap_deg: float = 30.0
