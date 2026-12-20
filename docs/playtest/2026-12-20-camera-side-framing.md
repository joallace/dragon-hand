# Side-angled combat camera (2026-12-20)

Branch `worktree-camera-side-framing` @ 676c85c.
Worktree: `/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/camera-side-framing`.

Launch: `godot --path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/camera-side-framing`,
then Play → Versus → you: Brawler, CPU 4: Brawler (or Titan / Bulwark for
wider bodies) → Stage: Beach Bar (or any stage). For split screen, join P1
and P2 in Versus.

Captures: `builds/playtest/camera-side-framing/` (in the worktree, not committed):
`before/beach_bar_match_0..2.png` (old behind-the-back framing: 0.75 m right
offset, ~9° off-axis), `after/beach_bar_match_0..2.png` (new side-angled
framing: 50° close → 22° far over 1.5–8 m, closer/lower base 4.0 m / 1.9 m),
and `after_split/beach_bar_match_0..2.png` (2-player side-by-side split screen).

## Try
- [ ] Close melee combo (1.5–2 m): land a full rush string and watch the
      enemy guard, flinch, and retaliate. Your fighter stays on the left,
      the enemy sits cleanly unobstructed on the right, and punches/kicks
      connect in the open space between you (`side_angle_close_deg = 50°`).
- [ ] Read enemy tells and dodges: fight CPU 5–7 (Brawler and Titan) and
      check whether high vs low strikes, guard poses, ducks, and side sways
      are easy to read without your own torso blocking them.
- [ ] Controls feel at the side angle: walk forward/back, strafe left/right,
      and flick dodges while locked on. Forward (+Y) still feels like
      advancing toward the opponent rather than sideways.
- [ ] Distance transitions: knock the enemy across the ring with a charged
      smash, then dash back in. The camera smoothly eases from 50° close to
      22° over-the-shoulder at 8 m+ (and back on the dash-in) with no sudden
      whip, and aiming ki blasts / beams at range feels natural.
- [ ] Cross-ups, teleports, and air smashes: vanish behind the opponent and
      trigger an air smash. The yaw swing stays smooth and neither fighter
      leaves the frame.
- [ ] Free roam (hold TARGET ~2.25 s until the badge flips to the arrow):
      walk up to an enemy straight ahead (`free_roam_side_angle_deg = 35°`,
      height 2.2 m). Your fighter sits left-of-center so the enemy shows
      beside you instead of hidden behind your back, and tank turns still
      feel natural.
- [ ] Still holds: 2-player split screen keeps both fighters comfortably
      inside each half-width pane at close, mid, and far range; arena walls
      and props never block the camera near the ring edge.

## Not verified by the agent
- Live motion feel: whether 50° close is the right balance between side
  visibility and "stick up = forward" intuition (if it feels too sideways,
  tune `side_angle_close_deg` down toward 40–44°; if big bodies like Titan
  still clip at point blank, nudge it up slightly).
- Readability at full speed during fast vanish duels, dashes, and air
  smashes, and whether the 50° → 22° transition feels steady during rapid
  spacing changes.
- Free-roam turning feel in motion (only checked statically by unit test).
- Co-op crowds (multiple enemies around you + edge arrows), 4-player 2x2
  split screen, mobile portrait Deck view, and Web (Compatibility) build.
- Gamepad feel and online matches.

## Notes
