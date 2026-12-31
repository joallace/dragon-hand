# Walk legs: diagonals, walking turns, taps (2026-12-22)

Branch `worktree-gait-naturalness`. Launch: `godot --path
/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/gait-naturalness`,
then Play → Versus tab → you: Brawler, CPU 1: Bulk → any stage. Swap to
Titan and Sprite between rounds.
Numbers: `tools/gait_probe.tscn` (see `tools/CLAUDE.md`).

What changed: backing away at an angle the trailing foot crosses behind (it
went through the other leg); walking while turning, steps land ahead for the
turn and shorten in a sharp one (knees were wrung up to 65° out and 54° in);
a walk's first step is close to full size, and quick taps no longer hover.

## Try
- [ ] Free roam (lock-on off), stick held diagonally forward, full and half
      tilt: the knees point where the body faces, no leg wringing round or
      trailing under the other. The steps are quicker and shorter than
      straight ahead. Say if that reads as pattering.
- [ ] Same, stick diagonally back.
- [ ] Locked on, back away diagonally left and right: the trailing leg
      passes behind the other one. Say if that reads as a stumble.
- [ ] Locked on, roll the stick from a side strafe to a back diagonal and
      back: the crossing foot changes from in front to behind over a step.
- [ ] Tap the stick quickly in any direction: small steps, no floating.
- [ ] Hard 90° changes at full speed still take a short hop (both feet up to
      ~0.15 s) and the legs may brush. Say if this is what still looks off.
- [ ] Still holds: straight walks, side strafe crossover, circling with W A
      S D, turning in place, the dash.

## Not verified by the agent
- Motion at game speed and from the match camera (strips and numbers only).
- Gamepad feel, the CPU's walking, the web build, online.

## Notes
