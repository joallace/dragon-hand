# Co-op enemies circle you, God Hand style (2026-12-22)

Branch `worktree-coop-circling`. Launch:
`godot --path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/coop-circling`,
then Play → Co-op tab → you alone, Run: Brawl, Enemies: 4, default enemy
level → any stage. Set the enemy character to Sprite for the Sprite items.

What changed: enemies waiting for their turn used to pick a new side to run
to about twice a second, at full speed, and run off when you came close. Now
the nearest ones (1 to 3, by enemy level) stand 2.4 m from you and circle
slowly, the others wait further out, anyone at your side walks round to your
front, and the front ones hold their ground when you walk at them.

Measured headless at level 3 (`tests/coop_circling_test`), before → after:
circling speed 5.3 → 2.1 m/s (Brawlers), 6.7 → 2.2 m/s (Sprites); changes of
direction ~50 → ~15 a minute per enemy; a player walking in and jabbing
connects on Sprites 61-80% → 84-92% of the time (Brawlers 89-94% → 88-94%).
`coop_sim`, CPU stand-in for you at levels 2 / 3 / 5: damage taken
644 / 723 / 994 → 651 / 855 / 988 a run, damage dealt 394 / 426 / 462 →
358 / 499 / 545 (5 runs each, so noisy).

## Try
- [ ] Stand still in a Brawl of 4: they surround and stalk you, and it reads
      as "waiting for a chance", not as wandering or standing around.
- [ ] Walk at the nearest one: it stays there (it may guard or dodge your
      hit) instead of running off.
- [ ] Four Sprites: you can catch and hit them. They still attack fast.
- [ ] Turn so an enemy is at your side: it walks round into view before it
      attacks.
- [ ] Walk into the ones waiting further back: they make room, slowly
      enough to catch.
- [ ] Different enemies take turns attacking, not always the same one.
- [ ] Level 1 against level 7: one enemy close, then up to three close.
- [ ] Still holds: one attacker at a time, a breather between attacks
      (an idle player is now hit somewhat more often: 46-51 → 64-73 hits a
      minute in `coop_pressure_test`). Say so if it became too much.
- [ ] Near the arena's edge: they turn back at the rim instead of walking on
      the spot.
- [ ] Still holds: a story stage, minions with the general in the fight.

## Not verified by the agent
- Any of the feel, and how the slow circling walk looks (no captures made).
- Two human players, and online over a real network.

## Tuning (data/tuning/cpu.tres, "Crowds")
- `crowd_front_places` (1 → 3), `crowd_front_distance` (2.4 m).
- `crowd_circle_speed` (1.4 → 2.4 m/s), `crowd_watch_share` (0.35): stand
  and stare more or less.
- `crowd_rest_frames` (120 → 30): raise it for fewer attacks.

## Notes
