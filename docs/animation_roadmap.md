# Animation roadmap

Follows the pilot (commit 8a1f64b: `PoseSprings`, `MoveTracks` for jab /
jab2 / hook / kick / heavy, idle and walk life, hit kicks; feel in
`data/tuning/anim.tres`). Presentation only throughout: nothing here touches
the sim, save_state or the wire. Each step is one commit, tested on its own.

Ground rules carried over from the pilot:
- A strike's contact pose puts its fist/foot on the move's hitbox center
  (`MoveTracks.CONTACTS`, checked by `tests/move_tracks_test`); key poses keep
  the feet planted like idle unless the move leaves the floor.
- The strike arrives on the first active frame, accelerating (EASE_IN);
  anticipation before, overshoot + hold + settle after.
- Signs: torso/head +X tilts BACK; torso +Y turns the chest left (right
  shoulder forward); limbs +X swing forward. The old POSES were written with
  the torso pitch inverted in places; step 1 fixes the ones still in use.
- Check by eye with `tools/pose_sheet.tscn` (strips); fit contacts with
  `tools/pose_fit.tscn`.

## Step 1: fix the static poses + fitting tool (done)
- Audit every pose still in `FighterVisual.POSES` (state poses: guard,
  hitstun, dash, charge, throw hold/toss, taunt, recoil, ducks, sways...)
  for the inverted lean; fix them, keeping the floor/duck tests green.
- Drop dead poses (`kick_high*`: no move uses it).
- `tools/pose_fit.tscn`: the pilot's throwaway fitter as a tool (searches a
  limb's angles to reach a move's hitbox, reports the floor offset).

## Step 2: tracks for the remaining ground strikes (done, with step 3)
finisher (string ender / counter / rush finish), kick_mid, smash_left,
smash_right, hammer, uppercut, charge_kick, kick_low (sweep), dash_punch
(also the rush), belly_bump, throw. Contacts fitted and tested.

## Step 3: tracks for air, floor and ki moves (done)
jump_kick, dive_kick (airborne: no floor check, contact only), duck_kick,
getup_kick (keeps its procedural spin), ki_blast and beam (no hitbox: the
hands aim at the spawn point; beam holds through its long recovery).

## Step 4: state tracks (done: sways, backflip, charge, hitstun zones, bounce)
Generalize tracks to non-attack states on their own state-frame timeline:
dodges (sways, duck, backflip), dash start/travel/stop, guard enter, hitstun
by height and side (head snap vs body fold), launch -> fall -> knockdown ->
wakeup, charge enter/loop/release, taunt, throw hold/toss, thrown.

Dodge weight (done): the sim carries a dodge at one speed from its first
frame, which drew the backflip as a wheel sliding back and the sways as a
glide. A track's "flight" (`presentation/fighter/DodgeFlight`, `Tuning.anim`
"Dodges") now times the drawn body on its own, never ahead of the sim and
meeting it where the travel ends. The backflip crouches and holds its
ground, pushes off with its arms thrown up, flies a gravity arc (up fast, a
hang, a hard drop), turns slow off the floor and fastest tucked, opens out
at touchdown and lands into a deep crouch with a skid and a landing dip.
The sways drop into a wide lunge at once, and the drawn body eases into the
stop instead of stopping dead. The duck drops in about 2 frames on stiff
springs and rises slower. A dodge cut short (a counter, a hit) eases the
drawn body onto the sim's instead of jumping there. `tests/dodge_anim_test`; captures:
`tools/dodge_sheet.tscn`. Open: the sways' feet slide with the body (real
side-steps need `WalkGait` STRIKE's forward-only lunge made 2D).
A get-up roll plays the same tracks; an air tech flips on the backflip's
curves over its whole fall (`air_flip`).

## Step 5: richer rig (Blender model + rig joints) (done: chest, wrists, ankles)
Split torso into pelvis/spine/chest, add neck, wrists and ankles (maybe a
clenched-fist bone). `tools/blender/build_fighter.py` + `FighterModel` bone
mapping + `FighterVisual._build_rig`; new joints default to 0 so every pose
stays valid, then poses/tracks gain hip rotation separate from the chest,
wrist snap on punches, ankle roll on pivots. `visual_pose_test` /
`move_tracks_test` re-run against the new model.

## Step 6: procedural polish (done)
Foot planting (two-bone IK on the legs so planted feet don't skate while
turning or lunging), head look-at on the target, hitstop shake on the
victim, landing squash, ki aura pulse with the breathing.

Walk (done): `WalkGait` (`presentation/fighter/walk_gait.gd`) replaced the
fixed walk overlay. The cycle advances with the distance the drawn body
travels, and leg IK holds the planted feet on the ground while the body
passes over them. It walks forward (heel strike, toe off), backpedals (the
same played backward: toes first, shorter quicker steps, leaning back, guard
up) and crosses over sideways (the trailing foot crosses in front of the
lead one, a boot length ahead so the boots pass, the pelvis turning with
it; it replaced a step-together skip that read as a bunny hop). Each
character has its own step length, cadence and body motion (`GaitStyle`,
`CharacterDef.gait`: the Titan's heavy strides, the Bulk's waddle on feet
under the hips, the Sprite's springy steps). Feel checks:
`tools/anim_viewer.tscn` walk entries, `tools/pose_sheet.tscn walk=`.
Turning in place (done): standing, or creeping while mostly turning (the
free-roam stick turn), the gait pivots (`WalkGait` TURN): the feet stay
planted while the body turns over them and step back under it, the inside
foot first, once one falls `turn_gait_step_deg` behind (or drifts
`turn_gait_step_legs`), landing ahead of the turn; the stop settles them
square. `turn_overlay` keeps the body's lead and only the light steps of a
slight turn. Viewer: `anim_viewer` "turn" entries.
Dash (done): the dash runs on the gait instead of sliding on a static
pose: its startup and travel are the character's walk turned into a run
(`GaitStyle.as_dash`, `Tuning.anim` "Dash run": longer steps at any speed,
a flight phase) at its dash speed, and its end lag skids (`WalkGait` SKID:
the feet step into the `dash_stop` stance and slide on with
`dash_skid_slide` of the travel). Viewer: `anim_viewer` "dash" (`frame=`
plays a walk / turn / dash up to that frame).
Strike steps (done): grounded attacks no longer slide the feet while the
lunge (or the attack's turn to its target) carries the body. The move's
track still poses the feet (stance, kicking leg), but `WalkGait` STRIKE
keeps each boot on the floor where it is (a per-foot ground offset from the
track's spot). While the move lunges, a foot steps as soon as it will be
`strike_step_legs` off by the lunge's end (the lunge still ahead comes
from the move's `lunge_*` frames plus the friction slide after them,
capped where it will stop at the target along the facing line)
and lands there, so one step per foot covers it: the lead foot first (a
step-in), then the other, one at a time, lifting first and setting down
last (`strike_lift_first`). Out of a lunge, the track's small drifts are
held through (`strike_hold_legs`) and settle in IDLE. Swings last at least
`strike_min_swing_time`, a landed foot stays down `strike_min_plant_time`
(play-test 2026-12-10: 3-frame flicks re-stepping every few frames read as
flicker). A lunge that outruns the steps drags the boot past
`strike_max_reach_legs`; a foot the track lifts (a kick) follows the
track. Walking or dashing in, the walk's feet carry on into it; back in
IDLE they settle; cut short (hitstun), a step sets down where it is and
the feet fade into the new pose. Tuning: `Tuning.anim` "Strike steps";
test: `tests/strike_gait_test` (boot glide on the floor went from
35-240% of the body's travel to under 5%; shortest swing 7 frames,
shortest stay down 4).
Leg reach (done, play-test 2026-12-25): a lunge left the rear foot up to
1.95 leg lengths from its hip, trailing out straight behind. A strike's
foot now stays within what its leg reaches from the hip joint
(`WalkGait.strike_reach`): about to pass it, the boot pushes off without
waiting for the other foot's step, trails through the air with the knee
folding (`strike_swing_reach_share`, `strike_toe_off_legs`), and lands
under the body (`strike_travel_share`, `strike_lead_legs`), not at the far
end of a lunge the string's next hit cuts short. Now at most 1.12.
Captures: `tools/strike_sheet.tscn`.
The rear boot trails on its toes, heel up (`_s_drag`,
`strike_toe_drag_deg`), instead of floating flat: both boots hung 0.1-0.2 m
up through the jab's step-in, now one stays within 0.055.
Strike motion (done, `presentation/fighter/StrikeMotion`, `Tuning.anim`
"Strikes"): what the tracks don't key by hand. A track that opens by
holding a load pose (two equal keys) keeps coiling through the hold and
lets go waist, chest, shoulder, fist, all landing on the contact key; a
strike that connected (`Fighter.move_connected()`) stops on its target and
rebounds, one that missed over-rotates and stumbles (not kicks' standing
foot; slams, launchers, sweeps and claws carry on through a hit). The
jab, cross, hook, heavy and finisher each load their own way (small coil,
rear shoulder back, wide and low, deep crouch with the fist at the hip,
leaning back with the fist behind the head). Hits: `BLOWS` says which way
each strike travels (the `&"hit"` event's `pose`) and the hitstun pose and
kicks follow it; the white flash lasts `hit_flash_time`. Tests:
`move_tracks_test`, `strike_gait_test`.
Head look-at (done): in control (`FighterVisual.LOOK_STATES`: idle, walk,
guard, charge, attack, dash) the head turns toward the aim target's drawn
head, the chest taking a share of the turn (`Tuning.anim` "Look at"). In
free roam that is the soft target, so the head follows the enemy the
fighter will hit while the body keeps pointing where the stick turned it;
with no soft target, a target behind (past `look_release_deg`) or while
reeling, it eases back to straight ahead.
Hitstop shake (done): a fighter hit with hitstop jitters along the line
away from the attacker, alternating, fading out by the freeze's last frame
(`Tuning.anim` "Hitstop shake"); the attacker, frozen too, holds still.
Driven by the victim's `hitstop_left()`, so a hit undone by a rollback
stops shaking. Light hits have no hitstop (`hitstop_light` 0), so only
heavies and moves with their own hitstop shake. Test:
`tests/look_shake_test`.
Landing squash (done): coming down on its feet from the air, the body
dips and springs back (spring kicks on the root, torso, head and arms;
the foot IK bends the knees), harder from a faster drawn fall
(`Tuning.anim` "Landing"); a knocked-down body landing doesn't (it has its
bounce). Ki aura pulse (done): one breath cycle (`FighterVisual.breath()`)
drives the body and the aura. Charging, it eases to a faster, deeper
breath (`charge_breath_hz` / `charge_breath_scale`, no weight shift) and
the flames grow and brighten on each in-breath (`Tuning.vfx`
`aura_pulse_size` / `aura_pulse_power`). Test: `tests/landing_aura_test`.
Step 6 is done.
Open: stopping mid-swing, the foot restarts its
step toward the stance from rest (a one-frame slowdown), and a reversal
of a step that was itself re-aimed can drop the boot a little.
