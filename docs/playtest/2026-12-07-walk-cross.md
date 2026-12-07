# Side walk crossover, Bulk's walk (2026-12-07)

Branch `worktree-walk-cross` @ d87f9ff (on top of `worktree-walk-gait`).
Launch: `godot --path
/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/walk-cross`, then
Play → Versus tab → you: Bulk, CPU 1: Brawler → any stage. Hold lock-on and
strafe left and right, then walk forward; swap to the Brawler and Sprite
between rounds. Slow motion without a match: `godot --path <same>
res://tools/anim_viewer.tscn --resolution 1280x720 -- char=bulk
"anim=walk:side right"` (-/= speed).
Screenshots: `builds/playtest/walk-cross/` (in that worktree, not
committed): `before/` and `after/`, `<char>-right` = one side-walk cycle
from the front, `bulk-forward` = Bulk's forward walk, front and side.

## Try
- [ ] Strafe sideways while locked on: the feet take turns (never both
      leaving the floor together), the trailing foot crosses over in front
      of the leading one, then the leading foot steps back out. No bunny
      hop. Cadence: Brawler 3.2 cycles/s (two steps each), Titan 2.6,
      Bulk 2.7, Sprite 5.0.
- [ ] While crossing, the boots pass one in front of the other without
      touching, and the hips turn toward the crossing foot then back as
      the legs open. The chest and head stay on the opponent.
- [ ] Flip the stick from strafing right to strafing left (and back)
      several times: the crossing foot switches over a few frames. No
      snap of the hips or arms, and no foot jumps.
- [ ] Bulk walking forward from the front: the feet land roughly under
      his hips (they were about 0.75 m apart, now about 0.43 m), the knees
      point forward, not out, and he stands nearly as tall as in idle.
      The waddle is his hips and torso rocking over each foot.
- [ ] Bulk from the side: his knees still bend a fair amount mid-stride
      (as before). Say if that still reads as squatting.
- [ ] Diagonal walks (stick at 45°): the steps blend between the forward
      walk and the crossover with no legs tangling.
- [ ] Still holds: forward and backward walks on every character look as
      they did on `worktree-walk-gait`. Stopping still settles the feet into
      the stance, and turning in place in free roam still steps.

## Not verified by the agent
- The motion at game speed: only 8-frame strips and test numbers
  (alternating landings, legs crossing at least 0.1 leg length, boots a
  boot length apart fore-aft while side by side, no frame jumps on a
  reversal) were checked.
- How the crossover reads from the match camera, and whether its fore-aft
  stagger (a boot length + 5 cm) looks like a boxer's stance or a stumble.
- Bulk's crossed foot is close to the end of his leg's reach (IK misses
  its footfall by up to 1.7 cm, test limit 2 cm). Watch for a straight,
  locked leg when he strafes at full speed.
- Gamepad feel at partial tilts, the CPU's strafing, the web build, online.

## Notes
