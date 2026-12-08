# Bulk's walk: less side-to-side swing (2026-12-08)

Branch `worktree-bulk-walk-sway` (see the commit "Bulk's walk: less side
sway"). Bulk's gait `sway` 0.06 -> 0.03 (hip shift over the planted foot,
rig units, x1.45 on his wide body) and `roll_deg` 6 -> 3.5 (torso roll),
still about twice the Brawler's waddle. Launch: `godot --path
/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/bulk-walk-sway`,
then Play → Versus tab → you: Bulk, CPU 1: Brawler → any stage. Hold
lock-on.
Screenshots: `builds/playtest/bulk-walk-sway/` (in that worktree, not
committed): `before_<forward|back>.png` / `after_<forward|back>.png`, one
front-view walk cycle each (`tools/pose_sheet.tscn char=bulk view=front`).

## Try
- [ ] Walk straight at the opponent and straight back: the hips and chest
      no longer swing far out to each side every step.
- [ ] It still reads as a heavy waddle (a little roll onto each foot), not
      the Brawler's walk.
- [ ] Still holds: side steps unchanged (sway and roll only apply walking
      forward and back).

## Not verified by the agent
- Motion at game speed and from the match camera: only front-view frame
  strips were compared.

## Notes
