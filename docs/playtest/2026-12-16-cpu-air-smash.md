# CPU air smash (2026-12-16)

Branch `worktree-cpu-air-smash` @ e412ea1. Launch: `godot --path
/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/cpu-air-smash`,
then Play → Versus tab → you: Brawler, CPU 1: Brawler at **God Hand** (top
level: air smash chance 0.6) → any stage. Let it charge a bar or two first
(it needs 1 bar per air smash). For the level scaling, repeat at **Normal**.
No screenshots: this is CPU behaviour, not visuals. Numbers below are from
`tools/cpu_probe` (Brawler mirror, 4 rounds per level).

What changed: back + Y at a target in the air is the air smash (vanish onto
their back, hammer them into a ground bounce, 1 bar, one per combo). The
CPU used to press back + Y for its sweep / low kick / low finisher and get
an air smash by accident. Now it never does that (those come out mid), and
it goes for the air smash on purpose. Chance per level (`CpuTuning.air_smash_chance`):
Punching Bag and Rookie never, Easy 6%, Normal 17%, Hard 28%, Expert 39%,
Master 49%, God Hand 60%.

## Try
- [ ] Jump at the God Hand CPU from 3-10 m with its ki at 1+ bar: about 6
      jumps in 10, it vanishes and hammers you down out of the jump (it sees
      the jump in 5-7 frames; a jump is ~37 frames in the air). Is a 1-bar
      anti-air this reliable fair at the top, or does it kill jumping?
- [ ] Same at Normal: it should catch only the odd jump (17%, and it sees
      the jump in ~19-26 frames instead of 5-7, so many jumps land first).
- [ ] Stand still and let it string you: its launcher (upper hook) is
      followed by the air smash straight off the hit about a third of the
      time (`air_smash_chase_share` 0.35); otherwise the usual teleport behind
      you + string. It never cuts that string short to air smash you as it
      reappears.
- [ ] After its air smash bounces you: no second vanish on the bounce (one
      per combo), and no "not enough ki" flash on its side.
- [ ] Watch its ki gauge: a bar only goes when you see it vanish (air
      smash or teleport chase). It no longer loses a bar to a sweep / low kick
      that turned into an air smash while you were in the air.
- [ ] Does the top CPU now burn so much ki on air smashes (8-11 per round
      in CPU mirrors, both CPUs together) that it rarely reaches its supers?
      Or does it feel like the right BT3 aggression?
- [ ] Still holds: its low kicks against your guard and its sweeps on the
      ground are unchanged (only a low heavy at a target in the air goes mid).
      Co-op: the CPU ally can now air smash the enemy that is in its way, so
      check that it still gets to a downed partner in time.

## Agent numbers
`cpu_probe` (Brawler mirror, 4 rounds per level), origin/main → this branch:
- Air smash share of damage: L4 1.4% (all accidental) → 8.5%; L7 ~0% → 10.2%.
- Ground bounces per round (both CPUs): L4 1.8 → 7.8; L7 1.0 → 10.8.
  Teleports (chases + air smashes) per round: L4 7.5 → 15.8; L7 9.8 → 16.0.
- Round length about the same (L4 139 → 140 s, L7 92 → 88 s).

## Not verified by the agent
- How playing against it feels: fair, readable or oppressive as an anti-air
  at the top levels, and whether 8-11 air smashes a round is too many.
- Its vanish / reappear and the slam as seen in a real match (same move and
  effects as yours; not re-captured).
- Cross-character balance: `matchup_sim` was not run (≥50 rounds a pairing is
  ~5 h per tree). Every character has an air smash, but Titan's is slower
  (14f startup) and Sprite's faster (9f).
- Co-op crowds (several enemies air smashing one player), online, web,
  gamepad.
- A low heavy the CPU pressed a few frames early (still in the input buffer)
  could still turn into an air smash if you leave the ground right then.
  That's rare, because those presses only follow a hit or a block.

## Notes
