# Results screen: a plate under each fighter (2026-12-08)

Branch `worktree-results-plates` (hash in the commit that adds this file).
Launch: `godot --path
/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/results-plates`, then
Play → Versus tab → seat 3 CPUs (4 fighters, free for all) → Options: Rounds
to win 2, CPU level 1 → any stage; finish the match. Then the same with
teams (2v2), then 1v1 with Rounds to win 1, and a timeout draw if you can.
Screenshots: `builds/playtest/results-plates/{before,after}/` (in that
worktree, not committed): `results_<versus|ffa|teams|draw>_3.5.png`.

What changed: the one-line score ("P1 (Brawler) 1 | P2 (Titan) 0 | ...",
which ran off both screen edges with 4 players) is replaced by a plate
under each fighter: tag in the slot colour, character name, one diamond
per round needed to win, filled per round won. The winning team's plates
are lit in their colour, glow, and carry a WINNER tab on the top edge; the
others are dimmed (not in a draw). Online results now lay their 4 buttons
out 2×2 and only show the vote / save lines when they have something to say.

## Try
- [ ] 4-player FFA: each plate sits right under its own fighter, none
      touching the next, all inside the screen; only the winner's plate is
      lit with the WINNER tab.
- [ ] From the couch: is it clear who won and by how much before reading
      the headline? Do the pips read as "first to N" (2 diamonds when it's
      first to 2), filled vs hollow distinguishable at a glance?
- [ ] The dimmed losers: dim enough to read as "lost", still readable
      (tags, names, pips)?
- [ ] 2v2: both winners' plates lit with a tab each, the losing pair
      dimmed; plates in the same order as the fighters (team by team).
- [ ] 1v1 vs CPU, first to 1: one diamond per plate; the CPU's tag in dim
      text, its plate framed in its slot colour.
- [ ] Draw (time out level): nobody lit, no tab, nobody dimmed.
- [ ] The WINNER tab sits over the fighter's feet: it never covers a
      victory pose's feet or the shadow in a way that looks wrong.
- [ ] Still holds: online results (if you can host one): Rematch / Lobby /
      Save replay / Leave as a 2×2 grid, focus moves between them with the
      d-pad both ways; "Waiting for …" and "Saved: …" appear under them.

## Not verified by the agent
- Readability from the couch and on a small screen / the web build
  (Compatibility renderer: the glow is drawn by LacquerBox, untested there).
- Gamepad focus moving through the online 2×2 button grid (only the layout
  is tested headless; the co-op grid already worked this way).
- Online over a real connection (only loopback/headless tests).
- Very long online names in non-Latin scripts (the fallback font's width).

## Notes
