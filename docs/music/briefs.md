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
- **Reacts** (Beach Bar's moments; the push is the climax). FIGHT!: the
  accordion flourishes up to a high A, the form starts over at bar 1 on
  the next bar. Ultimate: everything stops on the next eighth under the
  violin's tremolo on F (the break's b9), half a bar of snare roll, the
  push for 8 bars from the second bar line. Danger: the band (pompe, bass,
  accordion, violin, clarinet) drops out on the bar line, 4 bars of drums
  (kick, brushes, backbeat, ride) in the push's groove, an accordion run up the E7b9
  calls the band back into the push, on a crash. Round KO: a deep kick
  and an E7b9 on the accordion ring out, a kick heartbeat. Final KO: the
  band's last cadence, E7b9 to Am6. With no game state: the same 3641
  notes over 70 s as before.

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
- **Reacts** (Beach Bar's moments). FIGHT!: the mizmar calls. Ultimate:
  everything stops under a long mizmar cry on F (the b2), half a bar of
  darbuka roll, the climax (B) for 8 bars. Danger: the band (bass, stabs,
  mizmar, oud, saws) drops out, 4 bars of drums (darbuka, riq, sagat, kick,
  snare) in B's groove, a bar of darbuka roll calls the band back into B. Round KO: a
  deep doum and the F chord (bII) ring out, a doum heartbeat. Final KO:
  the cadence's last step, F falling to E, ringing out. With no game
  state: the same 2243 notes over 70 s.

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
- **Reacts** (Beach Bar's moments). FIGHT!: a conch (shankh) is blown.
  Ultimate: everything stops under a long conch blast, a tabla tihai (a
  phrase played three times) lands on the first beat of the climax (B, 8
  bars). Danger: the band (tanpura, bass, harmonium, sitar, esraj, saws)
  drops out, 4 bars of tabla and drums in B's groove, the conch calls the
  band back. Round KO: a deep bayan stroke and an A7b9 on the harmonium
  ring out, a bayan heartbeat. Final KO: D major over the tanpura. With no
  game state: the same 3542 notes over 70 s.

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
- **Reacts** (Beach Bar's moments). FIGHT!: the berimbau calls the roda.
  Ultimate: everything stops under the choir holding the b9 (C over B),
  half a bar of atabaque roll, the climax (B) for 8 bars. Danger: the band
  (bass, strings, choir, horns) drops out, 4 bars of the roda and drums in
  B's groove, a horn call up the B7b9 brings the band back. Round KO: a
  deep hit and a B7 stab ring out, an atabaque heartbeat. Final KO: E
  minor. With no game state: the same 3044 notes over 70 s.

## dragon_hq: a lament for an emperor (new, awaiting a listen)

The final stage. The user asked for something inspired by "Bergentrückung"
(Asgore's prelude in Undertale), but tenser, with the generated choir. Taken
from it: the mood (a king who has to be fought, grief before rage, a slow
choir over broken chords); no melody or progression is quoted.

- **Place:** the court choir (recorded singers, `choir_ah` / `choir_oh`), a
  lyre, a tolling bell, Roman horns, gold struck on an anvil. G minor, 138
  BPM in 12/8, the only stage song in triplets.
- **Idea:** the old lament bass, sinking by half steps under the riff (G F# F E
  Eb D C# D); the climax answers with the throne theme (a step, a rise, a long
  look down) on the bII.
- **Fight:** a resonant gallop bass, a military backbeat, stabs three against
  the bar's four, the choir chanting faster and faster in the build.
- **Form:** A lyre + ground, the choir hushed, then open; B the theme, choir and
  horns; break (D pedal, the choir almost alone); build; A' horn counter-line.
- **Balance:** the bass carries "aggressive" here too (boss form 0.19 -> 0.46 by
  its level and resonance alone); taking the choir out made no difference.
- **Reacts** (Beach Bar's moments). FIGHT!: the choir shouts twice. Ultimate:
  everything stops under the choir on the b9, half a bar of timpani roll, the
  climax for 8 bars. Danger: the band drops out for 4 bars of drums and anvil,
  the choir climbs the D7b9 to call it back. Round KO: a deep hit and the
  choir's D7b9, a timpani heartbeat. Final KO: G major, the song's only
  major rest.
- **Boss (the Dragon Emperor):** out: the lyre. In: the throne theme down among
  the men in octaves with Ab and Db, the women shouting back, trombones three
  against four, a bass in unbroken triplets, the anvil on two and four; the
  bell and the choir on G against Ab walk him in.

## story_map: the clan's march, the fighter's answer (new, awaiting a listen)

Story mode's world map (not a fight: the walk between two). The user asked
for more tension than the menu, "battling against a powerful wrongdoing
group", and a little epic. D minor at 116 BPM.

- **Idea:** one four-note shape (D A D F, the match theme's opening) makes
  both themes. The clan: trombones and tuba, sinking (Eb leaning on D, the
  slide to Bb minor). The fighter: horns two octaves up, climbing. They
  take turns, then sound together.
- **Around them:** war drums and a 3-3-2 kick, a military snare, a string
  ostinato in 16ths, orchestra stabs on the drums' accents, a wide choir,
  an anvil (the clan's gold being hammered).
- **Form:** A the march (Dm Dm Bbm/Db A7 | Dm Dm Eb A7b9), B the fighter's
  theme (Dm Bb F C | Gm Dm/F Eb A7b9), break (the march far away, a bell, a
  heartbeat), build (the motif climbing A Bb B C#), A' both at once.
- **Menu theme -> take 6:** relaxed 0.93 -> 0.67, aggressive 0.01 -> 0.13,
  arousal 0.38 -> 0.53, arc 0.5 -> 4.7 dB, -16.6 -> -15.8 LUFS (rustel
  reference: relaxed 0.47, aggressive 0.32). Short of the fight targets.
- **The arc** is a `.velocity()` per section in `form`: with single layers
  turned up, the master compressor levelled the march with the climax.
- **Reacts:** to nothing (no fight on the map).

## Boss sections (2026-12-29, awaiting a listen)

Story stages only; how they work: [music_hooks.md](../music_hooks.md), "The
boss". What each takes out of its theme and puts in (chords in the headers):

- **taj_mahal**: out: manjira, harmonium. In: a karnal (long war trumpet)
  and a temple bell, a half-time backbeat, the sitar's riff an octave down
  through G#dim, the esraj trembling on the b2.
- **beach_bar**: out: agogô, cuíca, tamborim, the whistle's calls. In: low
  trombones, a caixa march that never stops, the cavaquinho's riff an
  octave down with the b5, trembling strings.
- **cristo_redentor**: out: pandeiro, most of the berimbau. In: the Dies
  irae chanted low over the gallop, a church bell, half time.
- **eiffel_tower**: out: the swing, the pompe (back as a hammer in the
  climax), brushes, clarinet. In: a pipe organ, the accordion's tune an
  octave down over Bb/A and Bb7.
- **great_wall**: out: the drone, the woodblock, the guzheng's tune. In:
  doubled drums, long horns, the erhu's tune an octave down with Eb and Bb;
  the opera's accelerating woodblock walks the general on.
- **times_square**: out: four on the floor, open hats, the arpeggio. In:
  half time, a wobbling reese and an 808, an alarm ticking on the half
  step, the LED lead an octave down.
- **giza**: out: sagat, oud. In: war
  horns and a choir, the mizmar's call an octave down, the snake in
  sixteenths, Bb (the tritone) against E.

## Extended to 32 bars, not reworked (awaiting a listen)

great_wall, times_square and match: bars 1-16 are the old loop note for
note (judged "platformer" in 2026-11), then an 8-bar climax with its own
chords and lead line, a 4-bar break on a pedal, a 4-bar build. The new
climax is also what plays in danger and after an ultimate. Before -> after:

| | arc (dB) | aggressive | relaxed | LUFS |
|---|---|---|---|---|
| great_wall | 0.1 -> 3.1 | 0.07 -> 0.11 | 0.40 -> 0.56 | -15.5 -> -15.6 |
| times_square | 0.6 -> 5.0 | 0.05 -> 0.11 | 0.45 -> 0.46 | -15.6 -> -15.7 |
| match | 0.6 -> 4.8 | 0.23 -> 0.37 | 0.07 -> 0.12 | -16.3 -> -16.4 |

Great Wall and Times Square stay well under the `aggressive` target: that
is the old sound of bars 1-16. The notes below are for a full rework, if
the listen asks for one (it keeps the reactions).

- **great_wall**. Big drums (taiko: `lt`/`sbd` low, roomy), a pentatonic
  minor erhu line (sawtooth, `penv` slides, `vib`) with tritone stabs for
  menace, a guzheng-like pluck (triangle + FM envelope) for the riff.
  Reacts: taiko strokes call FIGHT!; an ultimate stops the band under the
  gong and a crash (the opera's "kuang"), half a bar of taiko roll, the
  climax (F G Am Am | F G Bb E7b9, the erhu an octave up, war horns);
  danger: the band (gong and crash with it) drops out for 4 bars of taiko, the closing roll
  calls it back; round KO: a deep drum and an E7 on strings, a taiko
  heartbeat; final KO: A minor under the gong.
- **times_square** (night, neon). Hard-hitting: drum'n'bass or breakbeat at
  170-174 with a reese-style bass (`supersaw` low, `lpf`, `shape`) and brass
  stabs; minor with chromatic bass moves. Reacts: a police siren whoops
  FIGHT!, wails while an ultimate stops the band (half a bar of clap roll,
  then the climax: Fm G7 Cm Ab | Fm G7 Db G7b9, a reese, a breakbeat), whoops the band back
  after 4 bars of drums in danger; round KO: an 808 boom and a G7 stab, a
  kick heartbeat; final KO: C minor.
- **match** (default battle, Deltarune-inspired; the Stone Ring stage).
  Already the most "fight" of the old tracks; a rework would give bars
  1-16 the new sounds. Reacts: a fanfare on the lead calls FIGHT!; the lead
  holds the fifth while an ultimate stops the band, half a bar of snare
  roll, then the climax (Gm Dm Eb A | Gm Dm Bb A7b9: four on the floor, a
  new line doubled an octave up, stabs, the open arpeggio, the pedal);
  the lead runs up the A7 to call the band back in danger; round KO: a
  deep hit and an A7; final KO: D minor. It still turns down behind the
  pause menu (the only track that does); its old hurry (a ticking rim) and
  calm (the band settling down) reactions are gone, as in Beach Bar.

## Not reworked yet

- **menu** (an 8-bar loop). Not a fight: anticipation. Slower, a pulse that promises the
  fight (a held pedal, a filtered riff), the match theme's motif.
