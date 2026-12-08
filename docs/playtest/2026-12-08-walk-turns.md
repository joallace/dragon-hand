# Walk turns: diagonal swaps, W A S D circles (2026-12-08)

Branch `worktree-walk-stride` @ 0d6a14d (on top of `worktree-walk-cross`).
Launch: `godot --path
/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/walk-stride`, then
Play → Versus tab → you: Sprite (fastest steps, showed it worst), CPU 1:
Brawler → any stage. Hold lock-on; swap to the Brawler and Titan between
rounds.
Screenshots: `builds/playtest/walk-turns/` (in that worktree, not
committed): `before/` (`worktree-walk-cross`) and `after/`,
`<char>_wasd_*` = W A S D round with a diagonal between keys,
`<char>_diag_swap_*` = stick swapping between the two forward diagonals,
`front34` and `top` views, one cell every 4 frames.

## Try
- [ ] Walk diagonally and keep flipping the diagonal (forward-left ↔
      forward-right, then forward-right ↔ back-right): no leg flung out
      to the side or left far behind. Feet stay within about 1.1 leg
      lengths of the hips (they reached 1.5-2.5 before; a straight walk
      reaches 0.4-0.6).
- [ ] Walk in a circle with the keys (W, A, S, D, W...) and with the stick
      swept round: the feet keep stepping at the straight walk's pace
      through every turn (Sprite ~8-10 steps/s, Brawler ~6, Titan ~5).
      No glide with the feet trailing, no "floating".
- [ ] Turning sharply mid-step, a foot that was left behind now lifts and
      catches up early (a quick catch step). Say if that reads as a
      stumble or a skip.
- [ ] Still holds: straight walks forward, back and sideways (the side
      crossover) look exactly as on `worktree-walk-cross`. The new rules
      never kick in there (tested: no early lift-off, cadence unchanged).
- [ ] Still holds: a full reversal (forward ↔ back, left ↔ right) still
      plays the step backward without a foot popping, and stopping
      still settles the feet into the stance.

## Not verified by the agent
- Motion at game speed: only 12-cell strips and test numbers (reach,
  footfall gaps, no frame jumps, planted feet not sliding) were checked.
- Right after a turn a foot can still be ~1.0 leg from the hip for a few
  frames while its swing starts (the eased swing begins slowly). Watch
  for a straight, locked leg at that moment.
- How the turns read from the match camera, gamepad partial tilts, the
  CPU's walking, the web build, online.

## Notes
