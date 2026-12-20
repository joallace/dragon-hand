# Bulwark kit: plates, shockwaves, Fortress fall (2026-12-20)

Branch `worktree-bulwark-kit` @ e16ba25.
Worktree: `/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/bulwark-kit`.
Kit: `docs/story_generals_kits.md` §4.6 and its "As built" notes.

Launch, fastest first:
- Moves on its own body: `godot --path <worktree> res://tools/anim_viewer.tscn -- char=dragon_bulwark anim=move:fortress_fall`
  (also hammer_fist, helm_butt, club_tail, siege_ram, quake_rise, avalanche,
  fault_line; the viewer doesn't move the body, so the leap and the ram's
  travel only show in a match).
- In a match (plates, rings, leap, CPU): `godot --path <worktree>` → Play →
  Versus → you: Brawler, CPU 7: Bulwark General (generals show in the
  lobby once beaten in a story run, or with `Tuning.story.generals_always_playable`)
  → any stage. Versus plays it in **Balanced** stats (60-point plates, not 100).
- As a boss, full numbers: Story → Start Run → Fight; the Bulwark is one of
  the drawn generals (it walks in once half of the last wave is down).

Captures: `builds/playtest/bulwark-kit/` (in the worktree, not committed):
`plates_180.png` / `plates_0.png` (front / back: all plates, helm off,
breastplate + pauldrons off, greaves + tassets off, all off; the shader
discard, outline included, leaves no holes), `move_*.png` (anim_viewer at
the contact frame: hammer_fist 28, helm_butt 20, fortress_fall 30 / 60,
avalanche 20, siege_ram 30).

## Try
- [ ] Jab its head, kick its shins, hit its chest: each piece flashes
      (spark + gold debris), you see "blocked"-style chip, it doesn't flinch.
      Enough hits on one height (10 points a light, 28 a heavy, up to 60 a
      charged smash, of 100) and that piece **disappears** from the model
      with a big break burst; hits there now land in full.
- [ ] Right after a plate takes a blow it glows warm for 16 frames: if it
      presses Heavy in that window it cancels into Hammer fist. Does the
      CPU's answer read as "shrugged it off", and is it punishable if you
      expect it?
- [ ] Ki blasts from range only chip (4 points, no Shrug glow) and it walks
      through them; a beam pushes it back while idle.
- [ ] Avalanche: three expanding dust rings 26 frames apart, the last one
      bigger. Jump each ring; a low guard holds them at a ki price. Fault
      line: a crack runs along the floor toward you (side-step it).
- [ ] Fortress fall: a ground ring grows where it will land (≈46 frames of
      warning), it leaps ~5.5 m and slams with a ring. Is the warning
      readable from the camera, and does running out of the marker feel fair?
- [ ] At half health it turns: every plate left comes off at once (dust
      ring), it glows faint red, walks 30% faster and its attacks start and
      recover 25% faster (Hammer fist 69 → 57 frames).
- [ ] Throw it while plated: the grab slips (spark, block sound). Break the
      breastplate first and it can be thrown.
- [ ] Still holds: the other generals and the roster look unchanged (the
      toon shader gained a piece mask; only the Bulwark's model is tagged).

## Not verified by the agent
- Every sound: plate/stomp/shed/shrug/leap reuse existing sfxr sounds at
  other pitches (hit_block, guard_break, counter_guard, ground_bounce,
  jump); none were listened to.
- Motion in a live match: the leap arc, the ram's travel, the stomp timing
  against the rings, the Stripped speed-up (frame skips) for stutter.
- Readability of the dust rings / crack on each stage's floor colour, and
  the landing marker at camera distance.
- Web (Compatibility) renderer: the shader discard was only seen on
  Forward+ (integer ops + discard are GLES3-safe in principle).
- Gamepad feel, online, co-op with several players hitting the plates.
- Balance: one coop_sim pass only (story stage 0, CPU level 8, 6 runs:
  cleared 2/6 vs the Bulwark, mean 382.6 s, 28% health left; the same seeds
  vs the Grappler: 2/6, 391.9 s, 17%); no matchup_sim (generals aren't in it).

## Notes
