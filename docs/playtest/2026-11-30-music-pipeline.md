# Fight-first stage music: Eiffel Tower and Giza (2026-11-30)

Branch `worktree-music-pipeline` (on top of local `main` 8052485, which has
the stage songs). Listen first on the page, then in a match:

- Page: open `builds/music_preview/index.html` in that worktree (after
  `tools/music/pipeline.sh eiffel_tower 4-final` / `giza 4-final` if it is
  gone). Compare `0-before` with `4-final`; "Copy notes" puts your notes on
  the clipboard for `docs/music/feedback.md`.
- Game: `godot --path <worktree>`, then a versus match on Eiffel Tower, then
  one on Giza. Let each play past 40 s (the loop is 32 bars).

## Try
- [ ] Eiffel Tower: still recognisably the bal-musette track you liked
      (accordion, pompe, violin), but tense: the bass growls under it, the
      riff climbs instead of dancing.
- [ ] Eiffel Tower: the climax (bars 9-16, violin up high, saws) lifts,
      the break (E pedal, violin tremolo) holds its breath, the snare-roll
      build pulls you back into the riff.
- [ ] Giza: the Hijaz flavour (darbuka, mizmar, oud) is there, but it feels
      like a fight, not a stroll through a level.
- [ ] Neither track sounds like a platformer or a chip tune any more.
- [ ] Level against the SFX: hits and announcer still on top; the music
      doesn't feel louder or quieter than the other stages.
- [ ] Other stages and the menu still sound right after the synth changes
      (shorter default reverb, superdough's delay defaults, master limiter).

## Not verified by the agent
- How any of it sounds: judged from renders, spectrograms and the
  Essentia mood models only. "happy" stays high on both (0.78 / 0.60),
  which may just be the fast backbeat (docs/music/style.md); your ears
  decide.
- The web build (synth.wasm rebuilt, not run in a browser here).
- Windows (no music library there yet).

## Notes
