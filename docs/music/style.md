# Music style guide: fight first, stage second

Every track plays under a fight. It has to feel **tense and engaging**; the
stage's local style is colour on top of that, never the genre itself. The
2026-11 stage tracks were folk dance forms (bal-musette, a baladi band, an
Andalusian cadence) played on bare oscillators and read as platformer music;
the analysis said so too (Eiffel: happy 0.74, top style Chiptune; Giza:
Chiptune 0.73, relaxed 0.86). This guide is what to do instead. Workflow and
tools: [pipeline.md](pipeline.md).

## The fight skeleton (every stage track)

- **Minor-side harmony that does not settle.** Harmonic minor, Phrygian,
  Phrygian dominant (Hijaz), Dorian at most. Lean on the bII (Bb in A
  minor), the dominant with a b9 (E7b9), pedal tones under moving chords,
  and progressions that end a phrase on the dominant, not the tonic. A
  major key needs a reason.
- **A driving low end.** The bass is an ostinato in 8ths or 16ths (root
  pedal with octave jumps, a neighbour-note riff, a chromatic climb into the
  next section), not a root-fifth oom-pah. A kick that drops in pitch
  (`sbd`, `penv`) and sidechains the pads (`duck`).
- **Riffs, not tunes.** Short motifs repeated and sequenced (the same shape
  on each chord), call and response between two leads. Long legato melodies
  only in the climax, an octave up, over the busiest drums.
- **Rhythm that pushes.** Backbeat on 2 and 4 (snare + clap), 16th hats or
  shaker in the climax, syncopated stabs, fills into every section. Swing is
  stage colour, never a reason to lose the push.
- **An arc in every loop.** A 32-bar loop at least: A (riff) - B (climax,
  everything in) - break (drums thin out, a pedal and a held dissonance) -
  build (snare roll, rising bass, a riser) - A' (riff with a counter-line).
  No intro: the loop restarts at A. Sections must differ in loudness and
  density (see the arc target below).
- **Weight and bite in the sound.** Saturation (`shape`), detuned stacks
  (`supersaw`, or `superimpose` a few cents up), filter envelopes on bass and
  stabs, reverb only on leads and pads. Bare square / triangle leads with no
  filter or drive sound like a chip tune: give every lead a filter, some
  drive or detune.

## Stage colour (what each place keeps)

The place comes through in one or two instruments, a scale, a rhythm
figure. Briefs per track: [briefs.md](briefs.md).

## Targets the analysis checks (provisional)

Measured by `tools/music/analyze.py` on a 48 s render. **Provisional:** set
from the two "before" takes and the genre, until reference tracks are in
`~/music_refs/{fight,platformer}` and `tools/music/calibrate.py` gives real
midpoints. Update this table then.

| Metric | Target | Before: Eiffel / Giza |
|---|---|---|
| mood `aggressive` | >= 0.25 | 0.03 / 0.06 |
| mood `happy` | <= 0.40 | 0.74 / 0.16 |
| mood `relaxed` | <= 0.55 | 0.73 / 0.86 |
| `arousal` | >= 0.55 | 0.46 / 0.50 |
| top Discogs style | not Chiptune, Children's, Easy Listening | Synth-pop / Chiptune |
| `arc_range_db` (per 4 bars) | >= 3 dB | 0.6 / 0.7 |
| `lufs` | -14 +- 1.5 | -16.9 / -17.1 |
| `peak_db` | <= -1 (the limiter holds it) | |
| strong-beat rubs (`harmony.py`) | each one on purpose | |

After the rework (2026-11-30): Eiffel aggressive 0.54, happy 0.78, relaxed
0.15, arousal 0.58, arc 3.4 dB, -14.9 LUFS, Electroclash / Synth-pop /
Darkwave; Giza aggressive 0.59, happy 0.60, relaxed 0.18, arousal 0.55,
arc 3.2 dB, -15.4 LUFS, Electroclash / Synth-pop / Electro.

**`happy` is the least trusted number.** It rose on Giza when the fight
drums came in, and an ablation on Eiffel showed it follows any fast
backbeat (muting the snare: 0.76 -> 0.57); energetic fight music may well
score high on it too. Do not trade drive for it until calibration says
where fight references sit; `relaxed`, `aggressive`, the arc and the style
list moved the right way and agree with the listening so far.

The numbers flag a track for a listen; they do not replace one. A track is
done when the user's listening notes say so (`docs/music/feedback.md`).
