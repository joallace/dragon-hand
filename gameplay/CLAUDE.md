# gameplay/

`Fighter` (state machine, public contract in its header; `Targeting`
picks/cycles its target), `CombatSystem`, `MoveData`, projectiles,
`CharacterDef`/`CharacterRegistry`.

## Fighter visual and model

`FighterVisual` (read-only view of the fighter: code-posed joint rig; body =
`presentation/fighter/FighterModel`, the low-poly model merged into one
rigidly skinned mesh whose skeleton copies the rig each frame, toon +
outline shaders, palette slot in UV.x, blob shadow; primitives if the
model is missing). Model: `tools/blender/build_fighter.py`, run with
`~/opt/blender-5.3.0-linux-x64/blender --background --factory-startup
--python tools/blender/build_fighter.py -- [char=brawler|bulk|sprite|titan|<those>_cpu|dragon|dragon_<style>
preview=<dir>]` (`dragon`: the story generals' shared body; `dragon_grappler` ... `dragon_bulwark`:
each general's, `DRAGON_STYLES`; `dragon_emperor`, `dragon_emperor_gold`: the final boss and his last form, `greatsword`: his sword) (writes `assets/models/fighter_<char>.glb`; never
hand-edit it), then `--import`. Colours past the primary: the shared ones
in `Tuning.vfx`, or the character's `CharacterDef.palette` (the generals'). One body per character on the same rig
(`CharacterDef.model_path`, set by the `model` key of a
`generate_moves.gd` profile; empty or missing = the Brawler's), drawn
before `body_scale`. Each roster body also has a CPU variant, the clan's
henchman (`char=<fighter>_cpu`: `cpu=True` in the builder drops the
accessories, adds the gold collar, leash and emblem): co-op and story
enemies wear it (`Fighter.henchman`, a mode flag; previews
`preview_henchman`), versus CPUs and hired allies don't. After changing a
roster body, rebuild both files; `cpu_variants_test`. `visual_pose_test` checks the posed model against
the floor, `body_clip_test` that each body's skin (the generals' hide too) stays under its
jacket, vest, top or strap (nested shells: keep the gap when editing one),
`character_model_test` every character's (the story generals'
dragon body: model, rig and walk checked; its floor contacts, feet and
strike steps not yet, see SPEC_story §17 step 5).

Fighter/projectile visuals are `SmoothedVisual`s (presentation/view):
top_level, blended between the last two sim ticks (motion smoothing; the
engine's physics interpolation stays off). Anything framing an entity on
screen reads `SmoothedVisual.render_transform_of(node)`.

## Animation

Plan: `docs/animation_roadmap.md`. Attacks are `MoveTracks` keyframes on the
move's startup/active/recovery, states `StateTracks` (also the results
screen's victory, one per character like the taunts, and the shared
defeat: not fighter states, previews play them with
`FighterVisual.preview_play_track`, boots grounded; a track's optional
"sfx" cues are reported by `preview_cue`, never played by the visual),
every pose completed by
`FighterVisual.complete_pose` (chest twist, flat feet) and sprung
(`Tuning.anim`). Joints a pose leaves out: body and legs from
`FighterVisual.NEUTRAL` (the plain stand the tracks were tuned over, keep
it), arms from `idle`, the fighting stance; `idle`'s footing is matched to
the strike steps (`strike_gait_test`, `move_tracks_test`) and shared by the
standing guards. On this rig torso/head +X tilts BACK. Feet:
`FighterVisual.ground_feet` (leg IK, last thing each frame) keeps boots
out of the floor, so don't fix sinking with root offsets;
`tests/fighter_feet_test` checks every body. Walk:
`presentation/fighter/WalkGait` advances by the distance the drawn body
travels. Its footfalls go on the legs by IK (`_walk_legs`, before
`ground_feet`), and its body overlay goes on the joints. A character's
step length, duty, lift and body motion are a `GaitStyle`: the Brawler's
in `Tuning.anim.gait`, overrides in the `gait` key of its
`generate_moves.gd` profile. Turning in place is the same gait pivoting
(`WalkGait` TURN, `Tuning.anim` `turn_gait_*`), not `turn_overlay`'s steps;
the dash runs on it (`GaitStyle.as_dash` at the dash speed) and skids
(SKID) through its end lag. Grounded attacks keep their track's feet but
hold them on the ground while the lunge carries the body, stepping when
off (`WalkGait` STRIKE, `Tuning.anim` "Strike steps"; `_update_walk`
tells it the lunge still ahead: MoveData's lunge + the friction slide,
stopped at the target), never further from the hip than the leg reaches
(`WalkGait.strike_reach`: past it the foot pushes off);
`tests/strike_gait_test`, captures with `tools/strike_sheet.tscn`.
`presentation/fighter/StrikeMotion` adds what isn't keyed: a held load
(a track's first two keys equal) keeps coiling and uncoils waist to fist,
a hit stops on its target, a whiff stumbles, and `BLOWS` gives the way
each strike sends its victim (a new strike that isn't straight ahead
needs a line there). A held smash is drawn in the load of the
`smash_variants` move the stick points at (`current_pose`, by the rule the
release uses). Claw slashes (the story generals'
hand strikes): `MoveTracks.CLAW_SWINGS` derives `claw_<punch>` key poses,
tracks and contacts from the punch's (same body, arm swung through an arc;
`KEY_POSES` / `TRACKS` / `CONTACTS` are the authored `BASE_*` plus these),
posed by `generate_moves.gd` (`CLAW_POSES`, kept in step by
`move_tracks_test`). Head look-at (`_update_look`, toward
`aim_target()`: the soft target in free roam) and the victim's hitstop
shake (`_update_hitstop_shake`, on `hitstop_left()`) are overlays after
the pose; `tests/look_shake_test`. One breath cycle (`breath()`, faster
and deeper while charging) drives the idle/charge breathing and the
`KiAura` pulse; a feet-first landing kicks the springs into a dip
(`_land_reaction`, scaled by the drawn fall speed);
`tests/landing_aura_test`. Dodges: the backflip and sway tracks name a
"flight" (`presentation/fighter/DodgeFlight`, `Tuning.anim` "Dodges"):
the backflip's turn and lift over the hips, and a drawn travel timed apart
from the sim's one-speed carry, never ahead of it (a dodge stopped at the
ring's edge is drawn short) and meeting it where the travel ends; one cut
short (a counter, a hit) eases onto the sim's (`_carry_flight`). A get-up
roll plays its dodge's track, body and limbs easing out of the lying pose
first (`DodgeFlight.lean_share`); an air tech `air_flip`, stretched to
`Fighter.frames_to_land()`;
`tests/dodge_anim_test`, captures with `tools/dodge_sheet.tscn`.
Throws: past the break window (and in the holds) the sim carries the victim
along a `ThrowPath` (`gameplay/fighter/throw_path.gd`: hurl, suplex for a
back throw, slam, the Title match's three stages...) for
`throw_heave_frames`, and the hit lands as it ends, so nothing jumps; the
visual turns the body by the same sample, `ThrowTracks` poses the thrower
over it and `_grip_victim` puts its hands on the body (IK; the left alone
with a sword in hand). A new `hold_kind` needs a path or a placement of its
own in `_tick_thrown`; `tests/throw_path_test`, captures with
`tools/strike_sheet.tscn` `case=throw`.
`tests/walk_gait_test` holds planted feet,
cadence, heel/toe, the side walk's crossover (alternating feet, legs
crossing, boots passing), the pivot steps, reach, legs clear of each other
in every direction and knees ahead in a turning walk, on every body;
`tools/gait_probe.tscn` measures it over many stick patterns. Authoring and viewing tools
(`pose_fit`, `pose_sheet`, `anim_viewer`): `tools/CLAUDE.md`;
`tests/move_tracks_test` holds contacts and planted feet.

## ai/CpuBrain

The CPU opponent. Reads public fighter state behind a reaction delay and
emits `InputFrame`s (no cheating, no fighter changes). Difficulty levels and
every behavior knob live in `data/tuning/cpu.tres` (`Vector2` =
weakest..strongest level, lerped per level).
