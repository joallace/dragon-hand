# Story mode: the ladder run (2026-12-18)

Branch `worktree-story-run-structure` @ b63bf9d. Launch:
`godot --path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/story-run-structure`,
then main menu → Story → pick a fighter (left / right) → Start Run →
Fight: Stage 1. A run saved by an earlier session comes back on its own;
Abandon Run starts over.
Captures: `builds/playtest/story-ladder/` (in that worktree, not
committed): `menu_story.png` (the ladder mid-run), `menu_main_menu.png`,
`coop_sim_story_level3.txt` / `_level7.txt` (stage pacing with a CPU
stand-in).

What changed: a story run is 5 stages in a row (Beach Bar, Great Wall,
Taj Mahal, Times Square, then the HQ at Giza). Each stage is 3 waves of
clan minions (the HQ: 1), weaker minions (40% → 70% health over the run)
but rising CPU levels. The last wave holds a **general**: a roster
character at a high CPU level (4 → 8 over the run) and full health, who
walks in once half of that wave is down. The generals are drawn per run,
the HQ's boss is Titan. The dragon generals themselves come in step 5,
gold in step 3. Your health carries from stage to stage, +25% at each
stage start; if you ended a stage down you start the next one at your
revive health without the top-up. A wipe ends the run. No retry, no
Change Setup; Abandon Run asks first.

Measured headless (CPU stand-in for you, 4-6 runs per stage): at level 3
it never gets the general out and is wiped after 3.6 min on stage 1 down
to 1.7 min at the HQ. At level 7 (the strongest) it clears stage 1 half
the time in 6.3 min, the general entering at ~5 min, and is wiped at the
HQ in 2 min. The stand-in plays worse than a person against crowds (it
never KO'd an enemy in the co-op crowd session), so these are bounds,
not your numbers.

## Try
- [ ] Stage 1 start to finish: does it last about 4-6 minutes, and
      does the general's entry (half of the last wave down) come at a
      moment you notice? There is no banner yet: say whether you even
      saw who walked in.
- [ ] The general fight: a roster character at CPU level 4 (of 8) on stage 1,
      full health while the minions are at 40%. Hard but fair, or a wall?
- [ ] Clear stage 1 and read the ladder: your health carried (e.g.
      "Health 64%  (+25% at the stage start)"), stage 1 CLEARED, stage 2
      NEXT with its general. Readable at a glance?
- [ ] Carried health: start stage 2 hurt. Does it add tension, or does
      a low start feel like a trap you can't get out of (the only healing
      now: wave breathers and the +25%)?
- [ ] Difficulty ramp: how far do you get? The sim says the HQ is much
      harder than stage 1 (CPU level 4 minions at 70% health vs level 1
      at 40%, Titan at the top level 8); say where it went from fun to
      unfair.
- [ ] Pause in a stage → Abandon Run → Keep playing: back in the fight.
      Abandon → main menu; Story again shows "RUN OVER" and a fresh setup.
- [ ] Quit the game from the ladder (Main Menu or close it), launch again,
      Story: the run resumes at the same stage and health.
- [ ] Still holds: Play → Co-op Waves and Versus work as before (Retry /
      Rematch, Change Setup in pause and results), and the main menu fits
      (its emblem shrinks a little on short windows to make room for Story).

## Not verified by the agent
- How long a stage takes for a person, and whether the difficulty curve
  is fun: the CPU stand-in can't play a crowd well enough to tell.
- Whether the general's entry reads at speed with no banner or sound.
- The ladder screen upright (a phone): the layout test says it fits
  648x1152; no screenshot (the window capture stalled on this display).
- Gamepad: the stage plays on the device you used last in the menu.
- Online / co-op story: not in this step (single player only).

## Notes
