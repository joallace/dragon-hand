# Clawer kit: frenzy, feint, Pounce, Cross-up, Crosswind, Flay (2026-12-21)

Branch `worktree-general-kit-next` @ 764250f.
Worktree: `/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/general-kit-next`.
Kit: `docs/story_generals_kits.md` §4.3 and its "As built" notes.

Launch, fastest first:
- Moves on its own body: `godot --path <worktree> res://tools/anim_viewer.tscn -- char=dragon_clawer anim=move:cross_up`
  (also twitch, pounce, maul_1..3, tail_reaper, raptor_rake, crosswind,
  flay; the viewer doesn't move the body, so the leap and the dash-through
  runs only show in a match).
- In a match: `godot --path <worktree>` → Play → Versus → you: Brawler,
  CPU 7: Claw General (generals show in the lobby once beaten in a story
  run, or with `Tuning.story.generals_always_playable`) → any stage. Play
  the Clawer yourself too (you: Claw General) to feel Twitch and the gates.
- As a boss, full numbers: Story → Start Run → Fight; the Clawer is one of
  the drawn generals.

Captures: `builds/playtest/clawer-kit/` (in the worktree, not committed):
`frame_data.md` (frame_data_sheet), `move_*.png` (anim_viewer: pounce 24,
cross_up 12, flay 20, twitch 6, tail_reaper 20).

## Try
- [ ] Cross-up: from ~3-5 m it runs *through* you (no shove) and slashes
      your back 12 frames in. Hold guard facing it: the slash should still
      knock you down (your guard turns 12°/frame, too slow). Sway or jump it
      instead. Near the ring's edge it should pass beside you, not stop on you.
- [ ] Rakes on guard: each blocked rake costs 18-28 ki (about a bar for a
      full string), and at 0 ki your guard crashes. Does turtling feel like
      the wrong answer, and dodging like the right one?
- [ ] Twitch: watch for a rake that stops short and the dragon sways to a
      side (7 frames). Does the feint read as a feint, not a glitch? As the
      Clawer: press Blast in a rake's cancel window.
- [ ] Frenzy: land hits and the talons glow, hotter as frenzy rises (body
      glow past half). Startups get up to 42% faster at 6 points; wait ~2 s
      without getting hit and it cools. Is the speed-up visible as "faster",
      not as stutter (it's frame skips)?
- [ ] Thin skin: perfect-dodge any of its strikes and it reels for 44
      frames with frenzy reset. Is that window long enough to punish?
- [ ] Pounce from mid range (3-6.5 m): a crouch, a 1.6 m leap with the
      landing ring as the tell, then a 3-hit maul if it lands. Readable?
- [ ] At half health (Feral): frenzy no longer cools; a whiffed Pounce or
      Cross-up recovers twice as long (stretched animation). Does the
      punish window show?
- [ ] Crosswind (super 2): three passes through you, the last knocks down;
      Flay (ultimate, needs 3 frenzy): a flurry that tears 0.7 ki bars per
      slash. Still holds: the other generals and the roster play unchanged.

## Not verified by the agent
- Every sound: feint/dash-through/frenzy-reset/ki-torn reuse existing sfxr
  sounds (swing_light, dash, stagger, ki_guard); none were listened to.
- Motion in a live match: the dash-through runs and the snap round, the
  Pounce arc, the frame-skip speed-up, the stretched whiff recovery.
- Readability of the talon glow at camera distance and on bright stages.
- Feral's lower prowl and the planted-foot tell before Crosswind passes are
  not built (the doc asks for them).
- Web (Compatibility) renderer, gamepad feel, online, co-op crowds.
- Balance: one coop_sim pass only (story stage 0, CPU level 8, 6 runs,
  420 s): cleared 4/6 vs the Clawer, mean 377.3 s, 48% health left; the
  same seeds vs the Bulwark: 1/6, 368.8 s, 7%. The Clawer looks the easier
  general for a CPU player (it dodges instead of guarding, and the CPU
  player's guard-crush pressure doesn't apply); no matchup_sim (generals
  aren't in it).

## Notes
