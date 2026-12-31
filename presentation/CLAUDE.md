# presentation/

Match scene, arena (`Arena.create(MatchConfig.arena_id)`, built from its
`build_parts()` one `build_next()` at a time: the loading curtain builds it
a part per frame and the match takes it, `Game.take_arena`; a slow part
splits with `_then([...])`, order kept; stages listed in
`core/match/ArenaCatalog` (adding one: its checklist there), picked on the
lobby's `StagePicker` after everyone readies (`LobbyModel.picking_stage`;
online the host steers, `OP_STAGE`); visual only, the
play area is always the arena_radius circle, so nothing solid may stand
inside it; `BeachArena`, `TimesSquareArena` (night, LED screens = one
MultiMesh, pattern in INSTANCE_CUSTOM; fictional brands from tuning) on
`PropArena` + `PropMesh`: repeated props are MultiMeshes of one
vertex-coloured mesh; props, plain surfaces, grounds and cities of every
stage draw with one shared shader (`StageShader`,
`arena/shaders/stage.gdshader`, a `stage_kind` branch per look: one web
compile per session for all of them; a new opaque lit look is a Kind + a
branch, not a new shader; `tests/arena_stage_test` forbids
StandardMaterial3D on stages; diff a stage's look before / after with
`tools/web_tools.sh tool=stages`); `PropArena.placements` keeps their transforms for
tests, the headless renderer drops them; `RoadTraffic`: car/bus meshes
and moving traffic driven in its vertex shader by `drive_time` from a
pausable `RoadTraffic.Clock` node (not TIME, which runs through the pause
menu; other stage shaders' TIME effects still do), INSTANCE_CUSTOM =
start x, lane z, speed, `position_at` mirrors it for tests), ringside seats for
story's waiting fighters: two arcs at the general's bearing, `ArenaTuning`
"Ringside"; a stage overrides `_ringside_seat_mesh` / `_ringside_seat_color`
and passes its low props' batches through `_off_ringside`; a stage with a
`throne_chair()` (`DragonHqArena`, the story's HQ) seats the boss there), split-screen
`ViewLayout` (2 side
by side, 3 = one across the top + two below, 4 = 2x2), `FighterCamera`, HUD, VFX, pause menu.
Touch: `hud/TouchControls` (CanvasLayer over the HUD, built for the first
local touch player) draws and lays out the "Arc" controls from
`Tuning.touch` (landscape; portrait Deck = `ViewLayout.set_view_margins`
band over a controls panel, or Overlay) and feeds `TouchGestures` (the
rules, node-free) which writes `TouchPad`; `docs/touch_controls.md`,
`tests/touch_input_test`.

The final boss's changes of form (docs/SPEC_story.md §10.3) are drawn by
`fighter/BossChange`: pure functions of the sim's state frame for his poses,
leap, sword and camera shots, read by `FighterVisual`, `FighterCamera` and
`MatchHud`; captures: `story_shot only=blade,golden`.

A match can restart in place (offline Restart / Rematch / Retry,
`MatchScene.restart`): the scene, stage, fighters and their visuals are
kept, the round start replays. A new piece that keeps match state beyond
what a round start resets (counters, pending timers, held banners, spawned
nodes) needs a reset there (`tests/rematch_flow_test`); the match may also
sit out of the tree behind the results screen, so `_exit_tree` undoes
must be redone in `_enter_tree` (`Arena`, `TouchControls`).

Observes signals only, through `MatchEventHub` (`docs/SPEC_online.md` §9): the
immediate stream (`fighter_event`, `fighter_state`, `director_event`; keyed
by tick/sim_id/kind, muted during a rollback resim) drives VFX, SFX, shakes,
flashes; the confirmed stream (`confirmed_event`; instant offline,
`rollback_to`/`confirm_through` online) drives match flow, banners, results
and `RunStats` (per-player stats, co-op and versus). Timer, enemies left, bars and the
ki loop read state; only structural director signals (spawn/remove) are
connected directly.

## vfx/

Cel-shaded effects on a few shared Shaders (`FxMaterials.Fx`): each effect
mesh owns a ShaderMaterial on its shader (`FxMaterials.material`, set with
`FxMaterials.param`; pooled meshes keep one per Fx, no shader recompiles).
Never `instance uniform`: the web build hands them zeroed / another mesh's
values once several instances exist (black ki cores, invisible vanish;
`tools/shader_probe.tscn` shows it, `tests/vfx_test` forbids them):
`VfxManager` pools 3D bursts (flash spheres, debris, flat torus rings) and
sprites (`FxMaterials.Shape` = `SHAPE_*` in `shaders/fx_sprite.gdshaderinc`,
`tests/vfx_test` checks), `KiAura` (charge flames + motes), `KiBlastVisual`;
`BeamVisual` uses the same energy shaders. An ended blast / beam doesn't
vanish: `VfxManager` (director `entity_removed`, skipped while
`hub.is_rewinding()`) reparents its visual and calls `dissipate()`
(`fx_dissolve` on the energy shaders; `*_fade_*` in `Tuning.vfx`). Fire
ki (`CharacterDef.ki_fx`, the story generals): `FxMaterials.set_fire` turns
an energy mesh to flames (`fx_fire`, `Tuning.vfx` `fire_*`); `fire_breath`
draws a beam from `FighterVisual.mouth_position()` (`breath_*`), the sim's
beam unchanged. Look them over with
`tools/vfx_preview.tscn` (needs a window: `-- out=<dir> cam=side
only=aura,blast,beam,fade,charge2,fx,fall`; in the real WebGL build:
`HEADLESS=0 tools/web_tools.sh tool=vfx`).

## Web (Compatibility renderer) look

Stage light is tuned on Forward+. Compatibility draws a shadowed sun in
extra passes blended in sRGB (Godot #90259), far brighter and flatter, so
`Arena` multiplies sun / ambient / exposure by the stage's
`compat_shadowed` / `compat_unshadowed` (fitted with
`tools/compat_light_fit.tscn`; refit after changing a stage's light or
adding one). Fighters (`toon.gdshader`, no ambient) undo the sun factor
through the `toon_sun_scale` shader global. Compare a stage on both
renderers with `tools/arena_preview.tscn` (`--rendering-method
gl_compatibility`).

## audio/

`Sfx` autoload (play by sound name, voice pool, keyed loops, menu focus
blip) and `MatchSfx` (fighter events/states + director signals -> sounds).
Mix volumes in `data/tuning/sfx.tres`; menu sounds play on the UI bus, the
rest on SFX. With a single view `MatchSfx` pans a fighter's sounds to its
side of the camera and lowers the far ones (`Tuning.sfx` "Position",
`Sfx.play_panned`: AudioStreamPlayer2D voices, web samples skip bus
effects); split screen, KO / ultimate / match sounds and a Phantom among
its illusions stay centred (`tests/sfx_position_test`). A new fighter sound
goes through `_play_at`. Footsteps come from the drawn walk (`WalkGait.foot_down` ->
`FighterVisual.footstep`), not the sim: `step_<surface>` per stage
(`Tuning.sfx.arena_surfaces`; a new stage or surface needs its
`step_`/`land_` sounds, `tests/footstep_sfx_test` checks), shifted by
`footstep_weight` per character and capped by a token bucket
(`footstep_max_per_second` / `footstep_burst`; web cost). `CrowdSfx` (story):
the ringside crowd's sounds (`Sfx.play_take`: takes `<id>_1`..., from
`tools/generate_crowd_sfx.gd`), one now and then while it waits
(`Tuning.sfx.crowd_idle_gap`) and one per reaction of its bodies
(`StorySpectators.reacted`, whose `REACTIONS` / `REACT_TRACKS` say what the
crowd does at which event; poses in `fighter/crowd_poses.gd`, tracks
`crowd_*` in `StateTracks`; `Tuning.sfx.crowd_react_gap`).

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
`Tuning.music.lookahead` ahead and held until the synth reaches them
(desktop: `StrudelEngine._held`, released in `render()`; web: in the
AudioWorklet), so a moment can take them back: an event or cue flip the
song reads re-queries from the first slice line past
`take_back_margin` (`web_take_back_margin`), and the song reacts within
about a quarter second. A new song comes in on the cycle grid.
Never read by the sim. Tracks: `Tuning.music.tracks` (`menu`, `story_map`,
`match`, one per stage -> `data/music/<name>.strudel`), started by the scene's
`music_track()` (the match: `arena_tracks[arena_id]`, else `match`; the story
screen: `story_map_track` during a run, `follow_scene()` when one starts or
ends) or else
by scene folder (`scene_tracks`; never headless, `Music.auto_play`); a file
`user://music/<name>.strudel`
replaces a track without a rebuild and falls back to the built-in one if it
fails to load. Engine sources: `native/strudel/CLAUDE.md`.
Songs follow the game (docs/music_hooks.md): `Music.set_signal` / `fire`
feed a `MusicState` (signals, event counters, `MusicCue` conditions from
`Tuning.music.cues`), handed to the engine as a flat name -> number map
(`MusicEngine.set_state`, sent with the next event query; events and cue
flips at once, as moments) and read in songs with `game()` / `cue()` /
`on()` / `since()` / `from()` (`host.mjs`).
`audio/match_music.gd` (`MatchMusic`, in the match scene) publishes the
match's; a new hook is a signal, an event or a cue line, not engine code.
Story stages' songs have a boss section on the `boss` cue
(docs/music_hooks.md "The boss", `tests/music_boss_test`); a stage added to
the story map needs one.
The pause is the exception: `Music` itself ducks and low-passes every track
on the `paused` signal (`Tuning.music.pause_*`; desktop: player volume + a
low-pass it adds to the Music bus; web: `set_output_gain` +
`set_output_lowpass`, a BiquadFilter in `music_web.js`), never the songs.

Known gaps. Music: Linux and web so far (no Windows library: `Music` is a no-op
there). Web song workers lose network/storage APIs but are not a true
sandbox like `JsRuntime` (dynamic `import()` still works). Synths and synthesized drums
only (sample names warn; editor widgets like `slider()` aren't there);
the synth approximates Strudel's sound, it is not its audio engine.
Eiffel Tower, Giza, Taj Mahal, Beach Bar and Cristo Redentor went
through the music pipeline; the other tracks predate it. Every stage
track (the match theme too) reacts to the fight's big moments
(docs/music_hooks.md), checked note by note through a scripted match
render, not yet by ear in a real match.
