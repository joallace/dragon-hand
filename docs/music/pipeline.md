# Music pipeline

How a track gets written, measured and judged. Songs are Strudel code
(`data/music/<name>.strudel`, played by `presentation/audio/music.gd`); the
rules for what they should feel like are in [style.md](style.md), one brief
per track in [briefs.md](briefs.md), the user's listening notes in
[feedback.md](feedback.md).

## Setup (once per machine)

```sh
tools/music/setup.sh     # uv venv (Python 3.11) + Essentia models, outside the repo
```

Needs `uv`. The venv and models live in `~/.local/share/dragon-hand-music`
(`MUSIC_VENV`, `MUSIC_MODELS` override); `tools/music/py` runs scripts in it.
Optional: `rustel` (`~/.rustel/bin/rustel`) for the reference render.

## The loop

1. **Brief.** Read the track's brief: what the stage keeps (an instrument, a
   scale, a rhythm), the form, the targets.
2. **Write** the song with the fight skeleton from style.md: a 32-bar
   `arrange()` (A 8, B 8, break 4, build 4, A' 8; every layer's sections must
   add up to the same 32), the harmony and the form in the header comment.
   Then its **reactions** to the fight's big moments
   ([music_hooks.md](../music_hooks.md), "What gets noticed": sudden, on
   the beat, rare; Beach Bar is the worked example), listed in the header
   too. With no game state the song must play its plain form.
   Keep songs paste-able into strudel.cc: the hooks (`game()`, `cue()`,
   `on()`, `since()`, `from()`) are the only game-only names, and
   `tools/music/strudel_prelude.js` pasted above a song defines them there
   as a fight where nothing happens.
3. **Take:** `tools/music/pipeline.sh <song> <take-label>`. It writes
   `builds/music_preview/<song>/<take>/`:
   - `ours.wav` (the game's synth, `tools/music_render.tscn`) and `ref.wav`
     (rustel, closer to strudel.cc's own sound; the song under the
     prelude);
   - `story.wav` + `story.marks.json`: the song through the match story
     (`tools/music/match_story.json`, a shortened first-to-2 match: FIGHT!,
     super, vanish, ultimate, danger, round KO, round 2, an ultimate in
     danger, the final KO, at fixed times as heard). On the page: the
     level over time with the moments marked, a button per moment that
     plays from 2 s before it. Judge each reaction by ear there: an event
     (`on()`, `since()` on an eighth grid) lands within half a second, on
     the beat; a cue on the bar grid (danger) on the next bar line;
   - `boss.wav` + `boss.marks.json`, for a song with a boss section: the
     same through `tools/music/boss_story.json` (the plain song, the general
     coming in, the whole boss form, an ultimate, danger, the end);
   - `ours.png` / `ref.png`: mel spectrogram, chroma, loudness per 4 bars.
     Look at them (they are how a model "hears" density, register, the arc);
   - `analysis.txt`: loudness, bands, key / mode, arc, mood heads
     (aggressive, happy, party, relaxed, sad), arousal / valence, top Discogs
     styles, ours and the reference side by side;
   - `harmony.txt`: strong beats with a minor second / major seventh (each
     one should be on purpose), pitch-class use, the bass per bar;
   - `builds/music_preview/index.html`: every take of every song with
     players, images, tables and a notes box.
4. **Compare with the targets** in style.md. If the reference render is off
   in the same way as ours, it is the composition; if only ours is, it is
   the synth (`native/strudel/src/synth.c`).
   **Loudness** (`lufs`): the master compressor follows the mix's peaks at
   3:1 above -6 dBFS, so raising a few layers hardly moves it (on Beach Bar
   +3 dB on three leads gave +0.3 LUFS); scale every layer by the same
   factor instead (x1.4 on every layer: -16.2 -> -14.9).
5. **Find the culprit** when a mood is off: `ABLATE=1 tools/music/pipeline.sh
   ...` renders the mix without each `$:` block and prints how each mood
   moves (`ablation.txt`). On Eiffel Tower it showed the handclap backbeat
   carried "happy" (0.76 -> 0.57 without it) and the bass ostinato carried
   "aggressive" (0.66 -> 0.26).
6. **Listen.** The user opens the listening page, writes notes per take and
   copies them into [feedback.md](feedback.md); turn each note into a change
   (or a style.md rule when it is general). Numbers flag a track; the
   user's ears close it.
7. **Gate:** `tests/run_all.sh music` (every track loads without warnings,
   is audible, does not clip; every match track starts over at the next
   round's FIGHT!, even after an ultimate won the round).

Other options: `LAYERS=1` (each block alone, under "Layers alone" on the
page), `SECONDS_LONG=` (render length; default one whole loop, `LOOP_BARS`
= 32 bars at the song's `setcpm` / `setcps`: 40 s at 192 BPM, 59 s at
130; 48 s if the tempo can't be read), `NO_REF=1`, `NO_MOOD=1`,
`NO_STORY=1`, `STORY=<another story.json>`. Single tools:
`tools/music_render.tscn -- song= seconds= out= events= solo=2,3 mute=1`
(`story=<json> marks=<json>` for the match story, `state=danger:1` for a
fixed state),
`tools/music/analyze.py a.wav b.wav --labels a,b --cps 0.8`,
`tools/music/harmony.py events.json`.

## Calibration

The mood targets in style.md are provisional. Put reference tracks in
`~/music_refs/fight/` (fighting-game battle themes) and
`~/music_refs/platformer/` (the feel to avoid), then
`tools/music/py tools/music/calibrate.py ~/music_refs` prints each group's
range and the midpoint per metric; copy the midpoints into style.md. The
references are measured, never copied or committed.

## Synth controls

Our synth (`native/strudel/src/synth.c`) follows superdough's names and
defaults: `s()` sine, sawtooth, square, triangle, `supersaw` (`unison`,
`detune`, `spread`), `pulse` (`pw`, `pwrate`, `pwsweep`, `pw("w:rate:sweep")`),
white / pink / brown noise; drums bd sd hh oh cp rim lt mt ht cr rd and
`sbd` (a synth kick: `decay`, `penv`, `pdecay`; note sets its pitch); a recorded
choir, `choir_ah` and `choir_oh` (below); ADSR,
`lpf` / `hpf` + resonance, the filter envelope, `penv` + `pattack` /
`pdecay` / `psustain` / `prelease` / `panchor` / `pcurve`, FM (`fm`, `fmh`,
`fmattack` / `fmdecay` / `fmsustain` / `fmrelease`, `fmenv`), `vib`,
`shape` / `distort`, `crush`, `noise`, `tremolo` / `tremolosync` (+ depth,
shape, skew, phase), `orbit` + `duck` / `duckattack` / `duckdepth`
(sidechain), `delay` (time defaults to 3/16 cycle, feedback 0.5) and `room`
(size in seconds, default 2). One delay line and one reverb for the whole
song (not per orbit); a master compressor and a -1 dBFS limiter. Missing:
sample packs, `glide`, `vowel`, `phaser`, the 24 dB / ladder filters, `bandf`.

**The choir** is `presentation/audio/music/choir.samples`: nine of the power
choir's singers holding a vowel, one seamless loop per recorded note, rendered
by `godot --headless --script res://tools/generate_choir_samples.gd` (`--
wav=<folder>` also writes the loops to listen to). It plays like an oscillator
(note, ADSR, filters, vibrato; stereo by itself): give it an `.attack()`, or a
short one with a short `.decay()` for a chant. strudel.cc and rustel don't have
it, so a song's choir is missing from `ref.wav`. A new recorded sound: a bank
in the generator, its name in `SRC` (`native/strudel/js/host.mjs`), a bundle
rebuild; the web synth takes files up to 1 MB (`WASM_MAX_SAMPLE_BYTES`).

A layer's `.gain()` replaces the gains its sections set: use `.postgain()`
for a level on the whole layer.
