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

## taj_mahal: a fight on the terrace (reworked, awaiting a listen)

- **Keeps:** the tanpura drone (Pa Sa Sa Sa), tabla (dayan theka, the
  bayan's "ghe" bending up with `penv(-5)`), manjira, a sitar (narrow pulse
  + FM, a meend slide into each note), a bowed esraj; D at 160 BPM, now
  raag Bhairav (D Eb F# G A Bb C#) instead of Yaman.
- **Fight:** a growling bass on the D pedal with the Eb neighbour, a 3-3-2
  kick, a harmonium chopping D / Eb / Gm / C#dim over the pedal, the sitar
  riff sequenced a step up per chord, a 3-3-2-3-3-2 bass under the climax
  (Gm Eb D C#dim | Gm Eb Bb+ A7b9), sitar jhala against the high D.
- **Form:** A riff, B esraj up high + jhala + saws, break (drone, sitar
  alap on the b2, tabla solo, no kick), build (bass G A Bb C#, rolls,
  riser), A' (esraj answers).
- **Before -> take 11 (60 s):** Chiptune 0.60 -> Electroclash 0.44 (Chiptune 3rd,
  0.23), relaxed 0.51 -> 0.18, aggressive 0.46 -> 0.70, arc 0.4 -> 4.5 dB,
  -17.0 -> -15.3 LUFS. Most strong-beat rubs are Eb over the D drone (the
  raga's b2): on purpose.

## beach_bar: a fight at the kiosk (reworked, awaiting a listen)

- **Keeps:** Brazil, not surf rock (user): batucada (surdos, caixa 16ths,
  tamborim teleco-teco, agogô, ganzá), cuíca squeaks (`penv(-7)` up-bends),
  the mestre's whistle calling the sections; D minor at 130 BPM.
- **Fight:** the surdo as the kick (deep D2 on 2 and 4, high A2 on 1 and
  3; funk carioca's tamborzão 3-3-4-3-3 in the climax), a distorted bass
  riff with b5 pickups, a cavaquinho riff in fourths answered by supersaw
  brass stabs, Dm Dm Bb A7 phrases ending on the dominant.
- **Form:** A cavaquinho + stabs, B tamborzão + trumpets up high (Gm A7 Dm
  Bb | Gm A7 Bb A7b9), break (surdos and cuíca over a D pedal, Eb held
  against it), build (bass A Bb B C#, rolls, whistle, riser), A' (trumpet
  counter-line).
- **Before -> take 11 (60 s):** aggressive 0.05 -> 0.68, A major -> D minor, arc
  0.1 -> 3.4 dB, Bleep/Techno -> Techno/Electro (Chiptune 4th, 0.18),
  -15.9 -> -14.7 LUFS. Ablation: the bass carries "aggressive" (-0.40
  without it); Chiptune rose whenever the leads got louder than the
  batucada.
- **Reacts** (the first stage track to; docs/music_hooks.md), each moment
  as the bateria would play it. FIGHT!: the whistle calls, the form starts
  over at A on the next bar. Ultimate: everything stops on the next
  eighth under a long whistle blast, half a bar of caixa roll, the climax
  (B) for 8 bars from the second bar line. Danger: the band (bass,
  cavaquinho, brass, trumpets, cuíca) drops out on the bar line, 4 bars of
  bateria in the tamborzão, the whistle calls them back into the climax
  for the rest of the round. Round KO: the beat stops, one surdo hit and an
  A7 stab ring out, a surdo heartbeat through the next round's intro.
  Final KO: the song resolves to D minor (every phrase before ends on A7),
  then silence. Left alone: supers, vanishes, dodges, hits (too frequent
  to be noticed: 3-5 supers and ~13 vanishes a round). With no game state
  it plays the same notes as before (checked: 3890 notes over 70 s, none
  different).

## cristo_redentor: a roda under the statue (reworked, awaiting a listen)

- **Keeps:** Brazil, unlike Beach Bar through capoeira: the berimbau (E
  open / F# pressed, `penv` twang, FM, the gourd as a moving filter), the
  caxixi's "tch tch", atabaque, pandeiro; E minor at 140 BPM (was a samba
  in G minor).
- **Fight:** a galloping bass on the E pedal, a low-strings ostinato on Em
  C/E D/E B7/E, horn calls answering the berimbau, the epic i - bVI - bVII
  - V with a choir (detuned saws, slow attack) in the climax.
- **Form:** A berimbau + bass (strings join at bar 5), B choir + horns up
  high + four-on-the-floor (Em C D B7 | Em C Am B7b9), break (B pedal,
  the choir holding C against it, the roda alone), build (bass C C# D D#,
  rolls, toms, riser), A' (horn counter-line).
- **Before -> take 10 (60 s):** G major-ish -> E minor, arc 0.9 -> 3.2 dB,
  aggressive 0.24 -> 0.45, relaxed 0.39 -> 0.23, Techno/Trance ->
  Synth-pop/Electro, -16.0 -> -15.3 LUFS; happy 0.65 (uncalibrated).

## Not reworked yet (old versions, judged "platformer")

Use the ones above as the model; write each as a 32-bar fight form.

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
