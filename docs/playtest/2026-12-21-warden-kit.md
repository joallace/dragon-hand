# Warden kit: Aegis, Shield throw, Absorbing ward, Judgement, frost (2026-12-21)

Branch `worktree-ward-general-kit` @ 7efadcb.
Worktree: `/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/ward-general-kit`.
Kit: `docs/story_generals_kits.md` §4.4 and its "As built" notes.

Launch, fastest first:
- Moves on its own body: `godot --path <worktree> res://tools/anim_viewer.tscn -- char=dragon_warden anim=move:shield_bash`
  (also rim_strike, shield_skid, shield_charge, shield_throw,
  absorbing_ward, judgement, judgement_toss).
- In a match: `godot --path <worktree>` → Play → Versus → you: Brawler,
  CPU 7: Ward General (generals show in the lobby once beaten in a story
  run, or with `Tuning.story.generals_always_playable`) → any stage. Play
  the Warden yourself too.
- As a boss, full numbers: Story → Start Run → Fight; the Warden is one of
  the drawn generals.

Captures: `builds/playtest/warden-kit/` (in the worktree, not committed):
`frame_data.md`, `move_*.png` (anim_viewer), `match/*.png` (guard, cracks,
Judgement, ward, disc, dropped shield, chill, ice, Unbound, frost ring).

## Try
- [ ] Frost (my addition, not in the spec): hit its shield five times in a
      row, or eat a string. You turn blue and walk up to 30% slower, and at
      full you freeze for 80 frames (mash to cut it: about 38). Fair and
      readable, or annoying? Charging ki thaws you.
- [ ] Strings into the shield: pushed off, chilled, and the Warden may bash
      out of the block (from frame 4 of its guard stun). Does it teach you to
      stop, or feel like a cheap shot?
- [ ] Going round: its guard covers 60° to each side and turns at a quarter
      speed. Sway round or teleport behind and hit. Is the back reachable?
- [ ] Break the shield: three full-charge smashes, supers or wrong-height
      charge strikes (75 frames apart). Cracks show on the disc; the third
      plants it and starts Unbound early.
- [ ] Ki: fire a blast at the raised shield (it comes back), then shoot into
      the glowing ward (stored, returned as a beam, stronger per shot).
- [ ] Shield throw: hits once out, once back. Hit the Warden while it flies:
      the shield drops, and it should go and fetch it. Do you see the window?
- [ ] Judgement: eyes glow for about 1.5 s. Hit it and you eat bash, toss,
      drop (about 7% of a health bar). Wait, and the frost ring comes, then a
      50-frame opening; a throw beats the stance. Is the eye glow a strong
      enough tell? It is small in the captures.
- [ ] Still holds: the other generals and the roster play unchanged.

## Not verified by the agent
- Every sound: the new events reuse existing sfxr sounds, none listened to.
- Motion in a live match: the poses were only checked as stills.
- Readability at camera distance and on bright or snowy stages.
- Web (Compatibility) renderer, gamepad feel, online over a real network,
  co-op crowds.
- Balance: one coop_sim pass only (story stage 0, CPU level 8, 6 runs,
  420 s cap): cleared 3/6 vs the Warden, mean 382.8 s, 40% health left; the
  same setup gives 1/6 and 7% vs the Bulwark, 4/6 and 48% vs the Clawer.
  Run before the last edge-case fixes (ward counting, shield catch, revive).
- Two Wardens guarding face to face can bounce a blast between them for as
  long as both hold guard; left as is.

## Notes
