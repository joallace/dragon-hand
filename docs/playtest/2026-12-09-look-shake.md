# Head look-at and hitstop shake (2026-12-09)

Branch `worktree-head-lookat-hitstop-shake` (on 1b01b72). Launch: `godot
--path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/head-lookat-hitstop-shake`,
then Play → Versus tab → you: Brawler, CPU 1: Titan (slow, easy to circle)
→ any stage. Hold TARGET until free roam turns on (the camera badge
changes), then turn so the CPU stands off to one side of you. For the
shake, land HEAVY hits up close (light hits have no hitstop, so they don't
shake). Co-op with several enemies shows the soft target switching.
Screenshots: `builds/playtest/look-shake/` (in that worktree, not
committed): `look_front_before/after.png`, `look_top_before/after.png`
(free roam, enemy 40° to the right; "before" = look off) and
`shake_00..07.png` (the victim on each frozen tick of a heavy hit).

## Try
- [ ] Free roam, the enemy off to one side but inside the soft lock (50°
      cone, 5 m): your head turns to look at it while your body keeps
      facing where you steered. The chest takes 30% of the turn
      (`look_chest_share`), the head the rest, up to 70°
      (`look_max_yaw_deg`).
- [ ] Turn away until the soft lock drops (past 75°, or walk off 6.5 m):
      the head eases back to straight ahead (about 1/8 s,
      `look_rate` 8/s), with no snap. Turn back: it picks the enemy up again.
- [ ] Co-op / several enemies in free roam: when the soft target switches,
      the head moves over to the new one smoothly. Say if it flicks
      around too much in a crowd.
- [ ] Attack the soft target in free roam: the head stays on it through the
      strike. Say if a head held on the target looks stiff during big
      swings (hook, smash, uppercut) where the track used to move it.
- [ ] Locked on: the head is on the target too, mostly straight ahead since
      the body faces it. Dashing past or circling should keep the eyes on
      the target.
- [ ] Heavy hit up close: the victim's body shakes front to back while the
      hit freezes (8 frames, `hitstop_heavy`): a 4 cm jump back first, then
      side to side each frozen tick, fading out (`hitstop_shake_amplitude`).
      The attacker holds still. Say if 4 cm reads as too little or too much
      from the match camera.
- [ ] Blocked heavy that pushes (push-stop freezes both): the guard shakes at
      half size (`hitstop_shake_blocked_scale`).
- [ ] Still holds: getting hit, reeling, knockdowns, throws and dodges look
      as before (the head lets go of the target in those states); walking,
      turning in place and the dash run are unchanged.

## Not verified by the agent
- Motion feel at speed: how the head turn reads in a real fight from the
  match camera, and whether the shake sells the impact (only stills taken).
- The web build (Compatibility renderer, frame pacing), 144 Hz displays
  (the shake steps per sim tick, so it should look the same; not seen).
- Online: a rollback over a hit is covered by the code (a running shake
  isn't restarted by a resim, a mispredicted hit starts one) but not seen
  over a network.
- Gamepad feel of steering in free roam with the head leading.

## Notes
