# Lunging attacks: the rear leg no longer trails behind (2026-12-25)

Branch `worktree-attack-gait`.
Launch: `godot --path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/attack-gait`,
then Play → Versus → you: Brawler, CPU 1 (it stands around) → any stage.
Screenshots: `builds/playtest/strike-leg-reach/` (in that worktree, not
committed; one frame in two, `*_strike.png`).

Measured by `tests/strike_gait_test` on the four roster bodies: the furthest
a foot is asked to be from its hip, in leg lengths, went from 1.95 (Sprite's
light string; Brawler 1.68, Titan 1.67, Bulk 1.52) to at most 1.12.

## Try
- [ ] Light string from ~3 m: the rear foot pushes off as the body goes and
      comes in under it. No leg stretched out straight behind.
- [ ] Same string: once the first jab lands he stands in a fighting stance,
      one foot forward and one back, not leaning back behind both feet.
- [ ] Dash, then dash attack: one long stride into the punch.
- [ ] Walk in, then jab as you arrive: no hitch between walk and attack.
- [ ] Heavy from ~3 m: the standing foot takes one step and holds through
      the kick, as before.
- [ ] A string that whiffs: the feet keep stepping through the slide.
- [ ] Sprite and Bulk: the same string (the fastest and the widest body).
- [ ] At full speed, the lunge's short moment with both feet off the floor:
      a quick bound, or floaty?

## Not verified by the agent
- Motion at full speed: only stills and per-frame numbers were looked at.
- The story generals: same code, not covered by the strike test.
- Web renderer, online, gamepad: presentation only, not looked at.

## Notes
