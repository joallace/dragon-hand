# Low hits: no leg flicker (2026-12-12)

Branch `worktree-low-hit-leg-flicker` @ 9706a9e. Launch: `godot --path
/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/low-hit-leg-flicker`,
then Play → Versus tab → you: Brawler, CPU 1 (slowest): any → any stage.
Then try Titan, Bulk and Sprite too (each has its own sweep and duck kick).
Screenshots: `builds/playtest/low-hit-flicker/` (in that worktree, not
committed; the sweep in `anim_viewer` at frames 14/22/40. Stills can't show
the flicker, which was motion: re-stepping).

What changed: a low kick drags the kicking boot along the floor, too low
for the strike steps to see it as a kick, so they kept the boot planted and
stepped it again and again (2-5 times) to catch up with the move.
Now that leg follows the move's own sweep along the floor.

## Try
- [ ] Sweep (stick back + HEAVY, within 3 m): after the lunge the kicking
      leg sweeps out and back along the floor in one motion. No quick
      little steps of that foot during the active frames or the recovery
      (it used to lift 3-4 times while the body stood still).
- [ ] Duck kick (duck flick, then HEAVY): the kick goes out and comes back
      in, then at most one step back into the stance.
- [ ] Sweep on Bulk and Sprite: same, one clean sweep. Bulk: watch the
      back foot on the very first frame. A small 5 cm drag there is
      known and unchanged, and should not read as a pop.
- [ ] Sweep that connects from 2-3 m on Sprite: the support foot may step
      forward, then back once. That's a separate, older issue (the lunge
      step aims for the full lunge and the hit stops it short). Note it if
      it reads as fidgeting.
- [ ] Still holds: jab strings, the mid heavy kick, walk-in and dash attacks
      step as before (committed steps, no flicker; the 2026-12-10 fix).
- [ ] Still holds: a sweep cut short by a hit fades into hitstun without
      the kicking leg snapping.

## Re-check
- [ ] 2026-12-10 strike-steps: "the feet sit in strange positions and keep
      flickering while attacking" (fixed a92da9a). Now try it on low hits
      as well as the jab string.

## Not verified by the agent
- How the sweep looks and feels in motion at speed (only headless numbers:
  `tests/strike_gait_test` counts steps per foot once the body stands).
- Gamepad feel, web renderer, online.
- Low moves of other characters beyond these two (all four bodies were
  tested on the sweep and the duck kick only).

## Notes
