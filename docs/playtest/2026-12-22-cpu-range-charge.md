# Bosses and minions: specials in range, one long ki charge (2026-12-22)

Branch `worktree-cpu-range-charge`. Launch:
`godot --path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/cpu-range-charge`,
then Play → Story (generals), or Co-op → Brawl (ordinary enemies).

What changed (every CPU fighter, versus included):
- Ki blasts, beams and ranged supers start only where they can reach (at most
  ~9 m for a blast, 6 to 10 m for most beams); from farther off the CPU
  closes in first.
- Supers picked within 5 m used to fizzle (a 1-frame ki charge came out
  instead). They come out now, so expect more of them up close.
- Ki is charged in one go, with half a bar or more to fill. Close in and it
  stops, and it doesn't try again for 3 s.

Measured headless, before → after: the Zoner's breath (7 m long) started from
up to 35 m → 8 m; charges under 40 frames, all generals, 70 of 113 → 2 of 40
(an earlier build of this change; the final one is held by
`tests/cpu_range_charge_test`). `coop_sim story=0`, CPU stand-in's health left
after 240 s: level 5 59% → 34%, level 7 74% → 48% (8 runs each, noisy):
enemies are harder.

## Try
- [ ] Run to the far side from a general: it comes after you or charges, and
      doesn't throw specials that can't reach.
- [ ] Zoner: still feels like a ranged fighter, not a brawler.
- [ ] Stay far away: it charges once, long, and you have time to punish it.
- [ ] Step in and out of its reach while it charges: no stuttering charges.
- [ ] Fight close: supers up close are fair to read and dodge.
- [ ] Minions: blasts and beams come from mid range.
- [ ] Difficulty: is it too hard now?

## Not verified by the agent
- Any of the feel; human players, and online over a real network.

## Tuning (data/tuning/cpu.tres)
- `ranged_max_travel_frames` (24): lower = shoots from closer.
- `charge_min_bars` (0.5), `charge_start_distance` (6 m),
  `charge_retry_frames` (180).
- Too many supers: `beam_weight`, `rush_weight`, `close_rush_share`, and the
  same keys in `boss_profiles`.

## Notes
