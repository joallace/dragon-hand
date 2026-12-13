# 3-4 fighter HUD in one row (2026-12-13)

Branch `worktree-hud-4p-compact`. Launch: `godot --path
/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/hud-4p-compact`, then
Play → Versus tab → 4 seats (2v2: teams 1/2/1/2; then a 3-way free for all)
→ any stage. Screenshots: `builds/playtest/hud-columns/{before,after}/` (in
that worktree, not committed; `tools/arena_preview.tscn -- match=1
players=4 teams=0,1,0,1 [split=1]`; `before/` = 2v2 without split).

What changed: with 3-4 fighters the panels no longer stack in two rows per
side. Each side splits its width into columns (one HUD row, no taller than
the 1v1 HUD): left team P1 at the edge, P3 next to the timer; right team P2
at the edge, P4 next to the timer. Combo, callout and the online pause tag
sit under each panel in its column. 1v1 and co-op are unchanged.

## Try
- [ ] 2v2 in 2x2 split screen (the main complaint): the bars only cover a
      thin strip at the top of the two upper views (~15% of their height,
      was ~25% plus combo lines), the lower views are clear; each player
      finds their own bar quickly (name + colour). Bars are grouped by team,
      not by view: P3 (lower-left view) has its bar above P1's view. Does
      that bother you, or would you rather have each bar inside its own
      view (P3 / P4 at the bottom of the screen)?
- [ ] Health readability: a ~240 px column (at 1152 wide) still shows the
      stacked health layers and the damage trail clearly at a glance.
- [ ] Land a long combo and a GUARD CRASH with a P3/P4 fighter: "N HITS" and
      the callout appear under that fighter's column without covering a
      neighbour's bar.
- [ ] 3-way FFA: P1, P3 on the left, P2 alone at the right edge (an empty
      column next to the timer). Does that read as fine or lopsided?
- [ ] Round pips (2v2): both teammates' panels show the team's wins.
- [ ] Still holds: 1v1 HUD looks exactly like before (full-width bars).

## Re-check
- [ ] Low-health glow (tuned 94d39d6, 2026-12-12-hurt-idle) still reads on
      the narrower, shorter 3-4 fighter bars once a fighter is on their last
      health bar.

## Not verified by the agent
- Readability at speed and on a TV at couch distance (split screen was
  captured with CPUs, `after/split2v2_*.png`, never played).
- Long online display names next to the round pips in a column (could
  overlap the pips).
- Web renderer.

## Notes
