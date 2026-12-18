# Story mode: gold and health drops (2026-12-18)

Branch `worktree-story-gold-drops` (on top of `worktree-story-run-structure`;
hash in the commit that adds this file). Launch:
`godot --path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/story-gold-drops`,
then main menu → Story → pick a fighter → Start Run (or Abandon Run first if
an older run resumes) → Fight: Stage 1.
No screenshots: no capture tool frames pickups yet, and window captures
stalled on this Wayland session last time. The numbers below are from the
headless tests (`tests/story_gold_test`, `story_health_drop_test`).

What changed: clan minions now carry the stage's gold (stage 1: 100 G split
over its 9 minions, the general 50 G more) and drop it as coins **while you
hurt them**, 5 G per step of health lost, the rest on the KO. Two minions per
stage on stage 1 (picked by the run's seed) also drop a green health orb
(+15% health) when they fall. Walk over a coin to take it; within 2.5 m a
coin slides to you. Coins vanish after 10 s (blinking for the last 2 s),
orbs after 15 s. At full health you don't take orbs (they wait for a hurt
teammate). When the general falls the stage doesn't end at once: for 1.5 s
every coin and orb left flies to you, then the results. Your gold shows
beside your name in the HUD ("0 G") and on the ladder screen; it's kept for
the shop (step 4), nothing spends it yet.

## Try
- [ ] Hit a minion a few times without finishing it: coins pop out of it
      before the KO, a few at a time. Does the gold read as *earned by
      hitting*, or is the trickle too small to notice?
- [ ] Walk past coins: they slide in from about 2.5 m and the counter
      beside your name pops up. Too strong (vacuum) or too weak (you chase
      every coin)?
- [ ] Leave coins on the floor: they blink in their last 2 s and vanish
      after 10 s. Too short while a crowd is on you?
- [ ] Take a hit to about half health, then KO the minion that drops a green
      orb (two per stage): walking over it heals 15% with a "+15% HEALTH"
      callout and its own sound. At full health you walk through it.
- [ ] Beat the general: its 50 G pops out, the stage holds for 1.5 s while
      every pickup flies to you, then the results. Satisfying, or a dead
      pause?
- [ ] Back on the ladder: your gold total (e.g. "Health 64%  ·  150 G")
      and the health from the stage clear's orbs carried into it.
- [ ] Sounds: the coin chirp and the orb shimmer. Annoying when 10 coins
      come in at once (the clear window)?
- [ ] Still holds: Play → Co-op Waves and Versus (no coins, no gold
      counter, stages end at once); pause → Abandon Run still asks first.

## Not verified by the agent
- How the coins and orbs look in a real match (size, glow, spin, blink):
  never rendered on screen, only built headless.
- How the two new sounds (`coin`, `heal_orb`) sound: rendered by
  `generate_sfx`, never listened to.
- Whether the 1.5 s clear window feels good, and whether the magnet radius
  and lifetimes suit a person in a crowd (the CPU stand-in can't judge it).
- Gold totals per stage over a real run (tests: 150 G on stage 1 when every
  coin is collected; nothing tuned against the shop's prices yet).
- Web renderer, gamepad, upright (phone) HUD with the gold counter, online
  and co-op story (single player only so far).

## Notes
