# CPU openings + roster recovery scaling (2026-12-09)

Branch `worktree-cpu-balance-explore` @ 509a974. Launch: `godot --path
/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/cpu-balance-explore`,
then Play → Versus tab → you: Brawler, CPU: Brawler at **Hard** (or
**Master**, reactions are faster) → any stage. For the roster items, swap
in Titan and Sprite (you and the CPU).
No screenshots: the captures are numbers (matchup sim, frame data; see the
commits and `docs/frame_data.md`).

What changed for a player:
- Recovery after a move's hit no longer scales fully with a character's
  speed, only half way. Titan and Bulk recover faster than before, Sprite
  slower; startups (the telegraph) are unchanged. On guard: Titan finisher
  -35 → -30, Brawler -24, Sprite -16 → -20. Titan's string links have 2-3
  frames of slack (was ~1).
- The CPU no longer swings at you while you lie on the floor (you have no
  hurtbox there). It waits guarding just outside your get-up strike, or
  charges ki if it is far away.
- The CPU goes after you when it sees you charge ki (dash attack in reach,
  a ki blast or closing in), letting go of its own charge. At the top
  level it does so on most charges.

## Try
- [ ] Charge ki 8-10 m from a Hard / Master CPU: it breaks off (its own
      charge too) and comes at you: a dash attack in reach, else a blast
      or a dash in. You can still guard or dodge out of the charge's
      release. Does charging still feel worth doing at all?
- [ ] Get knocked down near the CPU and stay down: no jabs or dash
      attacks whiffing over you; it stands just out of your get-up
      strike, guarding. Rise with the get-up strike (LIGHT): it should
      block or be just out of reach, not eat it while swinging.
- [ ] Knock the CPU far (blow-away) and stay down: from far away it may
      charge ki. Does it stop charging when you get up and close in?
- [ ] You: Brawler, CPU: Titan. Block Titan's finisher (-30 now) and
      punish with a jab string: still clearly punishable, just less free
      than before.
- [ ] Titan's jab string (jab, jab, hook, kick, ender) by hand: it
      chains as reliably as the Brawler's (it dropped easily before).
- [ ] Sprite: its finishers are a little less safe on guard (-20,
      was -16). Does Sprite still feel quick?
- [ ] Still holds: the CPU juggles after its upper hook (launcher) and
      teleport-chases at high levels; it still taunts while you lie down
      sometimes.

## Not verified by the agent
- Anything by feel: only CPU vs CPU numbers (matchup sim, `tools/cpu_probe`).
- Balance with a human: CPU vs CPU still has Titan at ~24% at the top
  level (its slower startups get perfect-dodged by 5-frame reactions), and
  Bulk at ~69% at Hard. Neither is fixed here.
- Whether the CPU walking back off a floored player reads as "waiting"
  or as passive.
- Co-op: enemies without an attack token don't contest a charge; not
  played.

## Notes
