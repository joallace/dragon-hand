# Co-op crowd: one attacker at a time (2026-12-17)

Branch `worktree-coop-crowd-fix` @ 900f577. Launch:
`godot --path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/coop-crowd-fix`,
then Play → Co-op tab → you alone (no CPU ally), Run: Brawl, Enemies: 4,
default enemy level, Enemy health 100% → any stage. For the waves items:
Run: Waves, 3 waves.
Captures: `builds/playtest/coop-crowd-fix/coop_sim_before.txt` and
`coop_sim_after.txt` (in that worktree, not committed).

What changed: before, up to 2 enemies could attack you in melee plus 1
with ki blasts at the same time, and the moment one finished the next
started. Now one enemy attacks you at a time (melee or ranged), and after
each attack there are 40 frames (2/3 s) before the next enemy may start.
A ki blast in flight still counts as that enemy's attack. The others
circle, guard, charge ki and taunt.

Measured headless (idle player, 4 enemies, 60 s): two or more enemies
attacking at once 58% → 0% of the time, hits right after another enemy's
53% → 0%, time with no attack coming 9.5% → ~55%. CPU stand-in at level
3 (12 runs of 120 s): survives 44 s → 107 s, deals 82 → 500 damage, but
still clears 0 of 12 runs and never KOs an enemy.

## Try
- [ ] Brawl vs 4, stand your ground and fight: only one enemy swings at
      you at a time, and you can read who is coming next.
- [ ] Between attacks you get a short window (2/3 s) to hit back or
      reposition: it should feel like a breather, not like the crowd
      freezing or standing around stupidly.
- [ ] Not too easy: the crowd should still feel threatening (an idle
      player still takes about one hit a second). If it feels toothless,
      say which way: too long a wait between attacks, or too few attackers.
- [ ] Hits from behind: the sim still lands about half its hits from
      outside your facing. Do back attacks feel unfair? (The optional
      offscreen rule, off by default, stops enemies behind you from
      starting attacks.)
- [ ] A ki-blast enemy shoots once, then waits its turn: no blast
      barrage from one enemy while the others also attack.
- [ ] Clearing a Brawl of 4 alone at 100% enemy health: can you win at
      all? The CPU stand-in never KO'd one in 2 minutes. If it drags on,
      that is enemy health, not the crowd: say so (tune note).
- [ ] Still holds: with a CPU ally (or two players), enemies split
      between you and each of you gets one attacker at a time.
- [ ] Still holds: Waves mode, wave breaks, revives and the results
      screen work as before.

## Not verified by the agent
- How fair or fun the crowd feels at full speed, with real dodges and
  guard (the agent only measured an idle player and CPU stand-ins).
- Whether the waiting enemies look natural while they wait (circling,
  taunting, guarding) or read as idle.
- Online co-op feel (determinism and rollback cost were checked headless:
  `net_bench` det=OK).
- Gamepad and web.

## Tuning (data/tuning/coop.tres)
- `attackers_per_player` (1): enemies attacking one player at once.
- `token_regrant_delay_frames` (40): the breather between attacks.
- `melee_tokens_per_player` (1) / `ranged_tokens_per_player` (1).
- `offscreen_attack_rule` (false): no attacks started from behind you.

## Notes
