# Air animations for the specials (2026-12-02)

Branch `worktree-air-ki-specials-anim`. Launch: `godot --path
/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/air-ki-specials-anim`,
then Play → Versus tab → you: Brawler, CPU 1: Brawler → any stage. Charge to
full ki first (the ultimate needs the whole gauge).
Screenshots: `builds/playtest/air-ki-specials/` (in that worktree, not
committed): `beam_air_*` / `rush_air_*` are the new air tracks, `beam_30_*`
the ground beam that used to play in the air too.

## Try
- [ ] Jump, then the neutral special (beam) at the top of the jump: knees
      tuck with the hands cupped at the hip, then the chest pitches over both
      palms pushed down-forward with the rear leg braced back, held for the
      whole beam. The beam should leave from the palms (0.005 m off in the
      key pose) and the push should look aimed *down* at the opponent, not
      level over their head.
- [ ] Same with back + special (ultimate) from a jump: same air push, held
      through the longer beam; still reads during the world freeze.
- [ ] When the air beam ends: arms drop and the knees fold back into the
      jump tuck before the fall (about 12 frames). It shouldn't snap.
- [ ] Jump, then forward + special (rush) from a few metres away: the
      fighter balls up with the fist cocked, then dives head-first behind
      the fist, off arm swept back, legs trailing. Landing mid-dive should
      blend into the ground dash punch and the rush combo, with no pop.
- [ ] A whiffed air rush that's still in the air at the end folds back into
      the jump tuck, not the standing pose.
- [ ] Still holds: the same three specials from the ground look exactly as
      before; the jumping ki blast (`air_ki_blast`) is unchanged.
- [ ] Still holds: Titan, Bulk and Sprite use the same air tracks; check one
      of them (the poses are fitted on the Brawler's frame).

## Not verified by the agent
- Motion feel at full speed in a real match (only paused key frames were
  looked at, in `anim_viewer`).
- Whether the air beam's downward push lines up with the beam VFX on screen
  when the opponent is close vs far (the shot's pitch follows the target).
- How the dive-to-ground blend looks on the other roster bodies.
- Web renderer, gamepad, online.

## Notes
