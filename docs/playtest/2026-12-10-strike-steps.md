# Strike steps: no foot gliding on lunging attacks (2026-12-10)

Branch `worktree-attack-gait`, commit "Strike steps: grounded attacks stop
sliding the feet during lunges" (it carries this file too).
Launch: `godot --path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/attack-gait`,
then Play → Versus → you: Brawler, CPU 1 (it stands around) → any stage.
Start each attack from about 3 m away, where the lunge is longest.

No screenshots: `anim_viewer` plays moves in place, without the sim's
lunge. What `tests/strike_gait_test` measured instead, on all four bodies:
- boot motion along the floor during an attack, as a share of the body's
  travel: before 35-240% (0.35-2.4 m), with no footfalls at all; now 0-4%
  (at most 0.07 m over 1-2 m), 4-10 footfalls per attack;
- largest jump of a boot on the floor in one frame: before up to 0.73 m
  (the heavy's first frame), now at most 0.036 m;
- a heavy cut short by hitstun adds at most 0.017 m a frame to what the
  hitstun reaction already does.

## Try
- [ ] Jab string from ~3 m (light, light, light): the lunge reads as a
      step-in, the front foot stepping first and the rear one following,
      with no boot skating forward under the body.
- [ ] Heavy (kick) from ~3 m: the standing foot steps in and then holds
      still while the kick goes out. The kicking leg looks exactly as before.
- [ ] Walk at the CPU, then jab as you arrive: no hitch when the walk
      hands over to the attack (no pop, no stutter step). The walk's bob
      and arm swing fade out rather than snap.
- [ ] Dash, then dash attack: steps through the fastest lunge. Watch for
      a short skid if a lunge outruns the steps (a boot dragged once it
      is 0.6 leg lengths behind).
- [ ] Fast step-ins (0.07-0.14 s swings): do they read as steps, or as
      the feet twitching? Same at the end of a jab's recovery, where the
      track drifts back to stance and the feet can take 2-3 small steps.
- [ ] Get hit mid-heavy (let the CPU jab you): the legs go into the hit
      reaction the way they did before (no extra snap).
- [ ] Still holds: walk, turn in place, dash/skid, landing, charge,
      spinning back kick (`charge_kick`: STRIKE is off for spinning moves)
      and the get-up kick look the same as before.

## Not verified by the agent
- Motion feel at full speed: whether the step-ins read well, and whether
  the bounding both-feet-up moment on fast lunges looks good or floaty.
- The footstep sounds: each strike step plays one, so a lunge now makes
  2-4 footsteps (the token bucket caps them).
- Moves not in the test (throws, belly bump, uppercut, hammer, rush,
  specials): they go through the same path, but only the jab string,
  heavy, walk-in jab and dash attack were measured.
- Web renderer, online, gamepad: unaffected in principle (presentation
  only), not looked at.

## Re-check
- [ ] (feel note below, round 2) Jab string from ~3 m: per lunge, the front
      foot takes one long step to where the lunge ends and the rear foot
      follows once it is down; no 3-frame flicks. Steps last 7+ frames
      (0.11-0.18 s) and a foot stays down 4+ frames before stepping again
      (round 1: 3-frame swings, re-lifting 1-3 frames after landing).
- [ ] Heavy from ~3 m: one step in, then the stance holds still through
      the kick and its recovery (round 1: 2-4 small steps as the pose
      drifted back; small drifts are now held, up to 0.3 leg lengths).
- [ ] Heavy from close range (already in reach, no lunge): the feet stay
      put. Round 1 stepped forward for a lunge that never happened, then
      snapped the foot back: the "strange positions".

## Notes
- feel: the feet sit in strange positions and keep flickering while
  attacking, as if they never commit to a step (many small steps)
  → fixed (round 2, same branch; tests/strike_gait_test "committed steps"
  / "stays down"): causes were 3-frame swings re-stepping at every 10 cm
  of drift, a first step aimed before the lunge started (it went
  backwards), a step-in for a lunge already stopped at the target, steps
  aimed short of the slide after the lunge, and a drag clamp that
  snapped a landed foot
