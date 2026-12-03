# Fight-first stage music: Taj Mahal, Beach Bar, Cristo Redentor (2026-12-02)

Branch `worktree-stage-music-taj-beach-cristo` (on top of local `main`
4bf7211, which has the music pipeline). Listen first on the page, then in
a match:

- Page: open `builds/music_preview/index.html` in that worktree (after
  `SECONDS_LONG=60 tools/music/pipeline.sh <song> <take>` if it is gone).
  Compare `0-before` with `taj_mahal/11-final`, `beach_bar/11-final`,
  `cristo_redentor/10-final`; "Copy notes" puts your notes on the clipboard
  for `docs/music/feedback.md`.
- Game: `godot --path <worktree>`, then a versus match on each of Taj
  Mahal, Beach Bar and Cristo Redentor. Let each play past 50 s (the loop
  is 32 bars: 48 s at 160 BPM, 55-59 s at 140 / 130 BPM).

## Try
- [ ] Beach Bar: Brazil (batucada, cuíca, the whistle, cavaquinho), not
      surf rock and not a party: the distorted bass and the brass stabs
      make it a fight; the climax (bars 9-16) drops into the funk carioca
      tamborzão with trumpets on top.
- [ ] Cristo Redentor: Brazilian but clearly not Beach Bar: capoeira
      (berimbau "dong-ding" with the gourd wah, atabaque, pandeiro), epic
      rather than festive; the choir and high horns lift the climax, the
      break (choir holding C over a B pedal) holds its breath.
- [ ] Taj Mahal: Indian colour (tanpura, tabla with the bending bayan,
      sitar slides, esraj) in raag Bhairav (the flat 2nd and 6th sound
      tense), driving rather than meditative; jhala and the 3-3-2 bass push
      the climax.
- [ ] None of the three sounds like a platformer or a chip tune any more
      (the old versions did).
- [ ] Each loop has an arc: riff, a louder climax, a thinner break, a
      snare-roll build back into the riff.
- [ ] Level against the SFX: hits and announcer still on top; these three
      don't feel louder or quieter than Eiffel Tower / Giza.

## Not verified by the agent
- How any of it sounds: judged from renders, spectrograms, the Essentia
  mood models and a review of the notes only. "happy" is 0.49-0.65
  (uncalibrated; see docs/music/style.md).
- Whether the berimbau, cuíca, sitar and tabla imitations read as those
  instruments.
- The web build (not run in a browser here). Windows has no music library.

## Notes
