# Quick revive + per-down escalation (2026-12-08)

Branch `worktree-quick-revive` (on 150d3d1). Launch: `godot --path
/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/quick-revive`, then
Play → Co-op tab → Waves, 2 players (couch, two pads) or you + Ally (CPU),
enemy level 3+ so the CPUs press hard. Endless waves shows the late downs
(4 s bleed-out) fastest.
Captures: `builds/playtest/quick-revive/coop_sim_{before,after}.txt` (in that
worktree, not committed): CPU-only batches, 0/12 cleared both before and
after, so they say nothing about revive feel. Play it.

What changed: a TAUNT tap next to a downed teammate starts a 12-frame
(0.2 s) revive; you're rooted and NOT invulnerable (a hit cancels it), and a
dodge or GUARD press backs out. Each fighter's downs this run (wave breaks
don't reset them) shorten the bleed-out 15 → 10 → 6 → 4 s and lower the
revive health 30 → 20 → 15 → 10 % (the last entry repeats). The CPU ally
waits less before going for a revive.

## Try
- [ ] Revive a friend in the middle of a wave with 2-3 enemies on you: one
      TAUNT tap should get them up most of the time; it should no longer
      feel "virtually impossible".
- [ ] Get hit during the 0.2 s revive: the ring resets and the friend stays
      down. Does that feel fair, or still too easy to lose?
- [ ] Tap TAUNT, then dodge or guard at once: you back out of the revive.
- [ ] Go down 4+ times in one run: the seconds over the downed player read
      15, then 10, 6, 4 (4 from then on). Is the shrinking clear without
      knowing the rule?
- [ ] Revived health drops each time (30 / 20 / 15 / 10 % of the bar);
      after a wave break a downed player also comes back at their current
      step (plus the wave heal).
- [ ] CPU Ally: go down near it on your 3rd-4th down (6 s / 4 s): it
      should reach you and revive in time unless enemies are on it.
- [ ] Still holds: TAUNT far from a downed friend (> 2 m) taunts; TAUNT
      near a bled-out (OUT) friend taunts.

## Not verified by the agent
- How it feels under real CPU pressure with humans (only headless tests:
  revive/ally/waves; coop_sim's CPU teams wipe either way).
- Whether 12 frames reads as a revive animation at all (the pose is the ki
  charge crouch), and the revive sfx timing at that length.
- HUD readability of the shorter countdown at speed; online co-op feel.

## Notes
