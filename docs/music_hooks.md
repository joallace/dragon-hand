# Music hooks: songs that follow the game

A song is one Strudel program (`data/music/*.strudel`, or a replacement in
`user://music/`). The game does not switch between songs or sections: it
publishes a set of named numbers while the song plays, and the song decides
what to do with them. Any song can use any hook; a song that uses none plays
as before.

```
MatchMusic ── set_signal / fire ──▶ Music (MusicState: signals, events, cues)
                                        │ at most every state_interval
                                        ▼
                    MusicEngine.set_state ──▶ the song's runtime
                                              game() cue() on() since()
```

## In a song

| Function | Gives | Changes |
| --- | --- | --- |
| `game(name, fallback = 0)` | the signal's value | as soon as what is already queued has played (about `Tuning.music.lookahead`, 0.5 s) |
| `cue(name, grid = 1)` | 1 while the cue is on, else 0 | on the next grid line (`grid` in cycles: 1 = the bar, `1/4` = a beat, 4 = every fourth bar, 0 = at once) |
| `on(name, pattern, grid = 1, cycles = 1)` | the first `cycles` cycles of `pattern`, once per event | starts on the next grid line |
| `since(name, grid = 0)` | cycles since the event last happened (a very large number if never) | |

All four are ordinary Strudel patterns, so everything Strudel has applies:

```js
// Follow a value: the filter opens as the fight heats up.
$: note("0 0 12 0").s("sawtooth").lpf(game("intensity").range(400, 2400))

// A layer that is only there while a cue is on, entering on the bar line.
$: s("bd*4").mask(cue("danger"))
// ...or only while it is off.
$: s("~ sd ~ sd").mask(cue("calm").inv())

// A different pattern per state (index 0 = off, 1 = on).
$: cue("heated").pick([s("hh*8"), s("hh*16")])

// A threshold of the song's own (followed at once, not on the bar line).
$: s("rim*8").mask(game("health_min").lt(.5))

// A one-shot on the beat after an event, and a bar of silence after it.
$: on("ultimate", s("cr"), 1 / 4)
$: melody.mask(since("ultimate", 1 / 4).gte(1))

// The whole song at once.
all((song) => song.postgain(game("paused").range(1, .35)))
```

Things to know:

- A name nobody publishes (the menu, a typo) reads as the fallback, 0 for
  cues, "never" for events. Nothing fails.
- `cue()` works on signals too (anything non-zero is on), and `game()` on
  cues and event counters.
- Reactions are never earlier than the lookahead: music events are queued
  about half a second ahead and are not taken back. Something that must hit
  on the frame (an impact) is a sound effect, not music.
- `cue()` under `.mask()` or as a control value is read per note, exactly on
  its grid. Under `.pick()` it is read once per scheduling slice (an eighth
  of a cycle at normal tempos), so there use grids of whole eighths or more
  (the default bar is fine).
- `on()` and `since()` react to any change of the value: give them events.
  On a signal or a cue they trigger both ways (on and off).
- The tempo cannot follow the game: it is read once, when the song loads.

## What the match publishes

`presentation/audio/match_music.gd` (its header is the reference). There is
one soundtrack for everyone on screen, so these describe the match: "the
fighters" are everyone in versus and the players' team in co-op.

Signals: `fighting`, `health_min`, `health_local`, `ki_max`, `charging`,
`combo`, `intensity`, `timer`, `time_left`, `round_number`, `match_point`,
`final_round`, `paused`, and for co-op `wave`, `last_wave`, `breather`,
`enemies_left`, `downed`.

Events: `hit`, `heavy_hit`, `block`, `guard_break`, `perfect_dodge`,
`vanish`, `super`, `ultimate`, `ko` (co-op enemies: `enemy_ko`),
`downed_player`, `revived`, `fight`,
`round_start`, `round_end`, `match_end`, `wave_start`, `wave_clear`,
`run_end`.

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
| `heated` | `intensity` above 0.5 (off below 0.2) |
| `hurry` | under 15 s on the round clock |
| `finale` | the round or co-op wave that can end the match for either side |
| `calm` | nobody is fighting: round intro / outro, a co-op breather |

Thresholds live here, not in songs, so every song (and a player's
replacement song) agrees on what "danger" means; a song that wants its own
reads the signal with `game()`.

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
    seconds=30 out=/tmp/danger.wav state=danger:1,intensity:0.8
```

`Music.cue_changed(name, on)` reports cue changes in the running game.
