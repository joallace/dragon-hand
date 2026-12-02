# Track briefs

One per track: what the stage keeps, what carries the fight, the form.
Rules and targets: [style.md](style.md). Status = last take the user heard
(notes in [feedback.md](feedback.md)).

## eiffel_tower: the bal-musette band, a fight in front of it (awaiting a listen)

The user preferred the 2026-11 bal-musette track (stage-music-2) over the
fight-first rewrite (Am, F/A, Bb/A riff, supersaw wall): this version is
that track, kept note for note, with the fight added under it.

- **Keeps (unchanged):** the accordion tune and its 16-bar mask, la pompe
  and its voicings, the swung brush ride and swish snare, the fill every
  eighth bar, the violin + clarinet bars 9-12; Am6 Dm6 E7 Am6 | F7 E7 Am6
  E7; A minor at 192 BPM. The accordion now has three musette reeds (in
  tune, sharp, flat) on a filtered, driven sawtooth (the bare square read
  as chiptune).
- **Fight:** the b9 (F) on every E7; an `sbd` kick ducking the pompe; a bass
  ostinato (root, octave, fifth, chromatic step) on the upright in four,
  doubled by a driven sawtooth in 8ths in the push; a driven backbeat with
  ghost notes; a low reed doubling the tune in the push.
- **Form (32 bars):** 1-16 the old loop; 17-24 the push (four on the
  floor); 25-28 break on an E pedal (violin tremolo on F, toms), snare
  roll + riser, E rising a half step into F7; 29-32 the tune's second half,
  everything in.
- **Original -> take 4** (`builds/music_preview/eiffel_tower/`): aggressive
  0.03 -> 0.26, relaxed 0.73 -> 0.26, arousal 0.46 -> 0.61, arc 0.6 -> 2.3 dB
  (rustel reference: 5.0), Chiptune 0.19 -> 0.24 (second after Synth-pop;
  the reference lists Polka second); happy 0.74 -> 0.80 (uncalibrated).
  The ablation: the accordion carries "relaxed" (-0.22 without it), the
  pompe and the bass carry "happy" (-0.10 each): both are the character.

## giza: a fight at the dig (reworked, awaiting a listen)

- **Keeps:** darbuka in maqsum (the doum drops in pitch), riq, finger
  cymbals, a mizmar (narrow driven pulse + wide vibrato), an oud taqsim;
  E Hijaz (Phrygian dominant), 150 BPM.
- **Fight:** a snaking bass on E (F and G# around it), a 3-3-2 kick, a
  backbeat snare over the maqsum, E-F-B cluster stabs answering the mizmar,
  the Andalusian cadence (Am G F E) saved for the climax.
- **Form:** A call and response, B mizmar an octave up + saws, break (E
  drone, oud taqsim, darbuka), build (bass A B C D, rolls, riser), A' (oud
  counter-line).
- **Before -> take 2:** Chiptune 0.73 -> 0.08, relaxed 0.86 -> 0.18,
  aggressive 0.06 -> 0.59, arc 0.7 -> 3.2 dB.

## Not reworked yet (old versions, judged "platformer")

Use the two above as the model; write each as a 32-bar fight form.

- **beach_bar** (Rio beach kiosk). Keep Brazil, not surf rock (user): a
  batucada (surdo on 2, caixa 16ths, tamborim, agogo), cuica squeaks
  (`penv` up-bends). Fight: samba-rock / funk carioca weight, a minor key
  (D Dorian or minor), a distorted bass riff, brass stabs (supersaw +
  `shape`), the surdo as the kick.
- **cristo_redentor** (the statue, the city below). Also Brazil, so
  different from Beach Bar: capoeira (a fight art) with the berimbau
  (`penv` twang, FM), atabaque, pandeiro; epic minor harmony (i - bVI - bVII
  - V), a choir-like pad (detuned saws, slow attack) for the climax.
- **taj_mahal**. Raga Bhairav (b2 and b6: tense by itself) or Phrygian
  dominant on a tanpura drone; tabla-like toms + `penv`; a sitar-ish lead
  (pulse + FM + `penv` bends, `vib`); a driving 7/8 or 3-3-2 bass under the
  climax.
- **great_wall**. Big drums (taiko: `lt`/`sbd` low, roomy), a pentatonic
  minor erhu line (sawtooth, `penv` slides, `vib`) with tritone stabs for
  menace, a guzheng-like pluck (triangle + FM envelope) for the riff.
- **times_square** (night, neon). Hard-hitting: drum'n'bass or breakbeat at
  170-174 with a reese-style bass (`supersaw` low, `lpf`, `shape`) and brass
  stabs; minor with chromatic bass moves.
- **match** (default battle, Deltarune-inspired). Already the most "fight"
  of the old tracks; give it the 32-bar arc and the new sounds.
- **menu**. Not a fight: anticipation. Slower, a pulse that promises the
  fight (a held pedal, a filtered riff), the match theme's motif.
