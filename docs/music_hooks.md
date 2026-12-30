# Music hooks: songs that follow the game

A song is one Strudel program (`data/music/*.strudel`, or a replacement in
`user://music/`). The game does not switch between songs or sections: it
publishes a set of named numbers while the song plays, and the song decides
what to do with them. Any song can use any hook; a song that uses none plays
as before.

```
MatchMusic ── set_signal / fire ──▶ Music (MusicState: signals, events, cues)
                                        │ events and cue changes at once,
                                        │ moving signals every state_interval
                                        ▼
                    MusicEngine.set_state ──▶ the song's runtime
                                              game() cue() on() since() from()
```

## In a song

| Function | Gives | Changes |
| --- | --- | --- |
| `game(name, fallback = 0)` | the signal's value | as soon as what is already queued has played (about `Tuning.music.lookahead`, 0.5 s) |
| `cue(name, grid = 1)` | 1 while the cue is on, else 0 | on the next grid line (`grid` in cycles: 1 = the bar, `1/8` = an eighth, 4 = every fourth bar, 0 = at once) |
| `on(name, pattern, grid = 1, cycles = 1)` | the first `cycles` cycles of `pattern`, once per event | starts on the next grid line |
| `since(name, grid = 0)` | cycles since the event last happened (a very large number if never) | |
| `from(name, pattern, grid = 1)` | `pattern` started over on the grid line after each event (before the first, as it is) | |

All five are ordinary Strudel patterns, so everything Strudel has applies:

```js
// A layer that is only there while a cue is on, entering on the bar line.
$: s("bd*4").mask(cue("danger"))
// ...or only while it is off.
$: s("~ sd ~ sd").mask(cue("calm").inv())

// A different pattern per state (index 0 = off, 1 = on).
$: cue("danger").pick([s("hh*8"), s("hh*16")])

// The song's form begins again at every FIGHT! call, on the next bar.
$: from("fight", arrange([8, verse], [8, chorus]))

// Everything stops on the next eighth after an ultimate, for a bar...
$: band.mask(since("ultimate", 1 / 8).gte(1))
// ...while a one-shot rings out from that eighth.
$: on("ultimate", s("cr"), 1 / 8)

// A threshold of the song's own (followed once what is queued has played).
$: s("rim*8").mask(game("health_min").lt(.5))

// The whole song at once. velocity, not postgain: the three multiply, and
// a control set on the whole song replaces the one its layers set.
all((song) => song.velocity(game("ki_max").range(.8, 1)))
```

Behind the pause menu every track is already turned down and muffled
(low-pass) by the engine, after the synth (`Tuning.music.pause_*`, the
`paused` signal): a song does nothing for it, and one that also ducks on
`paused` would duck twice (`tests/music_test` checks the tracks).

Things to know:

- A name nobody publishes (the menu, a typo) reads as the fallback, 0 for
  cues, "never" for events. Nothing fails.
- `cue()` works on signals too (anything non-zero is on), and `game()` on
  cues and event counters.
- An event or a cue change the song reads is a moment: the engine takes
  back the notes it had queued from just ahead of the audio
  (`Tuning.music.take_back_margin`, 0.05 s, plus the output buffer, 0.2 s;
  `web_take_back_margin` in a browser) and asks the song for them again
  with the new state, so the song reacts on the first grid line after that
  instead of after the whole lookahead: 0.25-0.5 s on an eighth-note grid,
  inside an ultimate's freeze. Signals that only move (`game()`) are not
  moments: they follow once what is queued has played. Something that must
  hit on the frame (an impact) is a sound effect, not music.
- `cue()` under `.mask()` or as a control value is read per note, exactly on
  its grid. Under `.pick()` it is read once per scheduling slice (an eighth
  of a cycle at normal tempos), so there use grids of whole eighths or more
  (the default bar is fine).
- `on()`, `since()` and `from()` react to any change of the value: give
  them events. On a signal or a cue they trigger both ways (on and off).
- A window counted with `since()` knows nothing of rounds: an ultimate's
  8-bar climax would carry on into the next round when the ultimate won
  the round, so the stage tracks end it at the next FIGHT!
  (`.mul(since("fight").gt(since("ultimate")))`).
  `tests/music_reactions_test` plays every match track through scripted
  rounds and checks it.
- The tempo cannot follow the game: it is read once, when the song loads.

## What gets noticed

A reaction is heard when it is sudden, tied to a big moment, lands on the
beat and happens rarely: the music cuts out on an ultimate's world freeze,
only the drums play at low health, the beat stops on the final KO. Slow,
continuous changes (a filter opening as a fight "heats up") go unnoticed
mid-fight; a heat meter that was on for nearly the whole fight was dropped
for that reason. How often each moment comes up in CPU fights
(`tools/music_moments_probe.tscn`, level 7): `danger` once a round, on
for the last 30 s or so (a third of the fight); supers 3-5 and vanishes
12-14 a round (too common to mark); ultimates rare (a full ki gauge; the
CPU spends its ki on supers); `final_ko` once a match.

Every stage track follows the fight the same way (the moments, each
track's take on them: the "Reacts" lines in `docs/music/briefs.md`).
`data/music/beach_bar.strudel` was the first and is the worked example: a
`layer()` helper gives every `$:` block its form (restarted at FIGHT!),
its climax in danger and after an ultimate, and silence while calm, so
each moment is one line per instrument, not one per layer and moment. A part's
section-dependent controls (`.lpf("<...>")`, `.mask("<...>")`) go inside
the part, or they would not start over with it. With no state (the
prelude on strudel.cc) a song plays its plain form. Hear the reactions in a
scripted match: `tools/music/pipeline.sh <song> <take>` renders the match
story (`tools/music/match_story.json`), and the listening page marks
each moment.

## The boss

In story mode the general (at the HQ, the final boss) comes in alone once
its wave is down, with a 3.3 s leap nobody can act in
(`Tuning.story.general_entrance_frames`). The songs of the stages on the
story's map and the HQ's have a section for it, a tenser version of the same theme: the
`boss` cue, on from the entrance to the end of the run. All eight are built
the same way:

- **Entrance.** Everything stops on the next eighth under a sting (the
  tonic against its b2, on the boss's own voice), a bar of roll, and the
  fight starts on the second bar line (Eiffel Tower, whose bars are short:
  the third), 2-4 s in, about when the boss lands.
- **Boss fight.** A 24-bar form of its own: riff 8, climax 8, break 4,
  build 4. The theme's riff is still in it, usually an octave down with the
  b2 and the b5 in its chords; the bass runs in sixteenths (Eiffel: driven
  8ths); the cheerful layers go (agogô, manjira, pompe, open hats...) and
  one low voice comes in (karnal, trombones, chant, organ, horns, reese).
- Ultimate, danger and the KOs work as in the plain song, with the boss's
  climax. An ultimate or a danger from before the entrance is dropped, so
  the boss always gets its riff first (`tests/music_boss_test`).
- In the code: `layer()` goes silent when a boss is in, `bossLayer()` gives
  a part of the boss form, and all of them sit in one `$:` block behind a
  `.pick()`, so a fight without a boss doesn't pay for them.

Not for the match theme (no story stage plays it). The Dragon Clan HQ's
is the Dragon Emperor's: one section for his three forms (nothing publishes
which form he is in).

## What the match publishes

`presentation/audio/match_music.gd` (its header is the reference). There is
one soundtrack for everyone on screen, so these describe the match: "the
fighters" are everyone in versus and the players' team in co-op.

Signals: `fighting`, `health_min`, `health_local`, `ki_max`, `charging`,
`combo`, `timer`, `time_left`, `round_number`, `match_point`,
`final_round`, `paused`, and for co-op `wave`, `last_wave`, `breather`,
`enemies_left`, `downed`, `boss_in`.

Events: `hit`, `heavy_hit`, `block`, `guard_break`, `perfect_dodge`,
`vanish`, `super`, `ultimate`, `ko` (co-op enemies: `enemy_ko`),
`downed_player`, `revived`, `fight` (the FIGHT! call; co-op: also each
wave after a breather),
`round_start`, `round_end`, `match_end`, `wave_start`, `wave_clear`,
`run_end`, `final_ko` (with the `round_end` that decides the match, or with
`run_end`; `match_end` only comes after the outro, about 2.5 s later).

Online, signals are read from the sim state every frame and the fighter
events come from the hub's immediate stream, so a mispredicted hit can leave
a "ghost" accent, like a ghost spark; round and wave events wait for
confirmation.

## Cues

Named conditions over the signals: `MusicTuning.cues` (the defaults are in
`core/tuning/music_tuning.gd`; `data/tuning/music.tres` overrides them),
each a `MusicCue`: a Godot expression that turns it on,
an optional looser one that turns it off (so it does not flicker around a
threshold) and a minimum time on.

| Cue | On when |
| --- | --- |
| `danger` | a round is being fought and someone still in it is under 30% health (off above 40%), or a co-op player is down |
| `hurry` | under 15 s on the round clock |
| `finale` | the round or co-op wave that can end the match for either side |
| `calm` | nobody is fighting: round intro / outro, a co-op breather |
| `boss` | a story general or the final boss is in: from its entrance to the end of the run |

Thresholds live here, not in songs, so every song (and a player's
replacement song) agrees on what "danger" means; a song that wants its own
reads the signal with `game()`. No built-in track reads `hurry` or
`finale` (left alone, like supers); they stay for replacement songs.

## Adding a hook

- A signal or event: `Music.set_signal(&"name", value)` / `Music.fire(&"name")`
  from presentation code (during a match: `MatchMusic`). Whoever sets
  signals calls `Music.clear_signals()` when it goes away.
- A cue: one `MusicCue` in `MusicTuning.cues`. A signal named like a Godot
  function (`round`, `floor`...) cannot be used in a condition.
- Nothing else: no engine, bundle or song change is needed for a new name.

## Trying a song in a state

```sh
godot --headless res://tools/music_render.tscn -- song=res://data/music/match.strudel \
    seconds=30 out=/tmp/danger.wav state=danger:1,final_round:1
```

`Music.cue_changed(name, on)` reports cue changes in the running game.
