# presentation/

Match scene, arena (`Arena.create(MatchConfig.arena_id)`, stages listed in
`core/match/ArenaCatalog` (adding one: its checklist there), picked on the
lobby's `StagePicker` after everyone readies (`LobbyModel.picking_stage`;
online the host steers, `OP_STAGE`); visual only, the
play area is always the arena_radius circle, so nothing solid may stand
inside it; `BeachArena`, `TimesSquareArena` (night, LED screens = one
MultiMesh, pattern in INSTANCE_CUSTOM; fictional brands from tuning) on
`PropArena` + `PropMesh`: repeated props are MultiMeshes of one
vertex-coloured mesh; `PropArena.placements` keeps their transforms for
tests, the headless renderer drops them), split-screen `ViewLayout` (2 side
by side, 3-4 in a 2x2 grid), `FighterCamera`, HUD, VFX, pause menu.

Observes signals only, through `MatchEventHub` (SPEC_ONLINE.md §9): the
immediate stream (`fighter_event`, `fighter_state`, `director_event`; keyed
by tick/sim_id/kind, muted during a rollback resim) drives VFX, SFX, shakes,
flashes; the confirmed stream (`confirmed_event`; instant offline,
`rollback_to`/`confirm_through` online) drives match flow, banners, results
and `RunStats` (co-op per-player stats). Timer, enemies left, bars and the
ki loop read state; only structural director signals (spawn/remove) are
connected directly.

## vfx/

Cel-shaded effects on a few shared ShaderMaterials (`FxMaterials.Fx`;
per-effect values are `instance uniform`s, never a material per effect):
`VfxManager` pools 3D bursts (flash spheres, debris, flat torus rings) and
sprites (`FxMaterials.Shape` = `SHAPE_*` in `shaders/fx_sprite.gdshaderinc`,
`tests/vfx_test` checks), `KiAura` (charge flames + motes), `KiBlastVisual`;
`BeamVisual` uses the same energy shaders. Look them over with
`tools/vfx_preview.tscn` (needs a window: `-- out=<dir> cam=side
only=aura,blast,beam,charge2,fx`).

## audio/

`Sfx` autoload (play by sound name, voice pool, keyed loops, menu focus
blip) and `MatchSfx` (fighter events/states + director signals -> sounds).
Mix volumes in `data/tuning/sfx.tres`; menu sounds play on the UI bus, the
rest on SFX.

`audio/music.gd`: `Music` autoload, songs written in Strudel code as on
strudel.cc (`data/music/*.strudel`; `play(code)` / `play_file` / `stop`,
errors and warnings by signal) on the Music bus, through a
`music/MusicEngine` (`create()` picks the platform's). Desktop
`StrudelEngine`: `strudel_bundle.mjs` (Strudel's real pattern engine, repl
and transpiler, AGPL-3.0, plus our host glue) runs in `JsRuntime` on a
worker thread and turns events into synth records, `StrudelSynth` renders
them. Web `WebMusicEngine`: `music_web.js` (eval'd through
JavaScriptBridge; an id-keyed engine table) runs each song's bundle in its
own module Worker (a spare one is kept booted for the next song) and the
synth as `synth.wasm` (committed, from `native/strudel/web/build_wasm.sh`)
in an AudioWorklet on its own AudioContext, not through Godot's mixer
(main-thread fed in the no-threads build: chops up on slow frames), so
`Music` mirrors the bus volume into it (`set_output_gain`) and bus effects
don't apply; scheduling/results ticked on `process_frame` (audio stays
suspended until the first click). Events are queued
`Tuning.music.lookahead` ahead, a new song comes in on the cycle grid.
Never read by the sim. Tracks: `Tuning.music.tracks` (`menu`, `match`, one
per stage -> `data/music/<name>.strudel`), started by the scene's
`music_track()` (the match: `arena_tracks[arena_id]`, else `match`) or else
by scene folder (`scene_tracks`; never headless, `Music.auto_play`); a file
`user://music/<name>.strudel`
replaces a track without a rebuild and falls back to the built-in one if it
fails to load. Engine sources: `native/strudel/CLAUDE.md`.
