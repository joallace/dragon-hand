# Walk turns: diagonal swaps, W A S D circles (2026-12-08)

Branch `worktree-walk-stride` (on top of `worktree-walk-cross`): 0d6a14d
(diagonal swaps), then the circling fix after the first round of notes.
Launch: `godot --path
/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/walk-stride`, then
Play → Versus tab → you: Sprite (fastest steps, showed it worst), CPU 1:
Brawler → any stage. Hold lock-on; swap to Bulk and the Brawler between
rounds.
Screenshots: `builds/playtest/walk-turns/` (in that worktree, not
committed). Diagonals: `before/` (`worktree-walk-cross`) and `after/`
(0d6a14d), `<char>_diag_swap_*` = stick swapping between the forward
diagonals. Circling: `circle_before/` (0d6a14d, what was played) and
`circle_after/`, `sprite_wasd_front34` = W A S D at a key every 0.15 s,
one cell every 2 frames.

## Try
- [ ] Circle the opponent quickly with W, A, S, D, W... (a key every
      ~0.15 s) and with the stick swept round: the feet stay under the
      hips, apart, stepping in turn. They no longer bunch together and
      glide sideways round a wider circle outside the body (their midpoint
      sat 0.34-0.73 leg lengths outside the circle, now 0.0-0.14).
- [ ] Same circles, slower (a key every ~0.3 s): no foot dragging low
      across the floor to a new spot (a swing used to cover up to 0.5 m
      within 2 cm of the floor; now no more than 2x a straight walk's).
- [ ] Walk diagonally and keep flipping the diagonal (forward-left ↔
      forward-right, then forward-right ↔ back-right): no leg flung out
      to the side or left far behind (fixed in 0d6a14d, confirmed in
      play; recheck it held).
- [ ] Turning sharply mid-step, a foot left behind lifts and catches up
      early (a quick catch step). Say if that reads as a stumble or a skip.
- [ ] Still holds: a steady strafe left or right still crosses over (the
      narrow crossover stance only fades out while the walk is turning).
      Straight walks forward and back look as on `worktree-walk-cross`.
- [ ] Still holds: a full reversal (forward ↔ back, left ↔ right) still
      plays the step backward without a foot popping, and stopping
      still settles the feet into the stance.

## Not verified by the agent
- Motion at game speed: only frame strips and test numbers (feet outside
  the curve, floor sweep, reach, footfall gaps, no frame jumps, planted
  feet not sliding) were checked.
- Free roam (not locked on): the body turns to face its travel there, so
  the curve prediction sees a straight line and doesn't kick in. Say if
  circling in free roam still glides.
- Stick circles faster than one turn per 0.8 s (spun round): the feet
  still sit ~0.24 leg lengths outside the circle on Sprite.
- How the turns read from the match camera, gamepad partial tilts, the
  CPU's walking, the web build, online.

## Notes
- feel: diagonal walk legs stretching → fixed 0d6a14d (tests/walk_gait_test)
- feel: quick circling, feet together gliding sideways away from the body,
  a "leg" outer circle (chosen over "boot dragging on the floor")
