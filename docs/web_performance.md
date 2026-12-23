# Web / mobile performance notes

What we know about the web build's performance, what is already fixed, and
the optimizations still open, ranked by expected impact. Measure before and
after every change with `tools/frame_probe.tscn` (see CLAUDE.md, Tools):

```sh
tools/web_probe.sh mode=fight frames=2400   # CPU vs CPU in Chrome: spikes per combat event
tools/web_probe.sh mode=events              # each VFX/SFX suspect alone: call cost
tools/web_probe.sh mode=bench               # per-call cost of nodes/materials/tweens/audio
HEADLESS=1 tools/web_probe.sh mode=load rematch=2 arena=cristo_redentor  # load, then results -> Rematch twice
tools/web_probe.sh mode=settings            # each render setting's cost in a running match (for phones)
godot --headless res://tools/frame_probe.tscn -- mode=stages  # build cost, triangles, shaders per stage
```

On a phone or another PC: run `python3 tools/serve_web.py --dir builds/web-probe`
after one `tools/web_probe.sh` export, open `https://<host>:8443/?mode=fight`,
and read the `FRAME_PROBE` lines in the browser console.

## Why the web build is different

- **GDScript is several times slower** (WASM). Work that costs ~0.3 ms per
  frame on desktop can cost several ms in the browser. Per-event allocations
  that desktop never notices can push a 60 Hz frame past 16.6 ms. (The
  sim itself, plain arithmetic GDScript, measured only ~1.6× the native
  release template: `tools/web_tools.sh tool=bench`, SPEC_online.md §12.1.)
- **Single-threaded** (`web_nothreads` templates): sim, scripts, rendering
  and (sample-mode) audio calls all run on the browser's main thread.
  The threaded template was measured and is no better (next section).
- **Compatibility renderer** (WebGL2, `rendering_method.web`): no FSR, no
  pipeline-compilation monitors (they read 0), and shaders compile
  synchronously on first use of each variant.
- **Canvas at native resolution**: the canvas uses `devicePixelRatio`, so a
  phone with a ratio of 3 renders the 3D scene at full panel resolution.

Measured costs in Chrome (AMD Lucienne iGPU, 2026-10; desktop-class machine):

| Call | Cost on web |
|---|---|
| `StandardMaterial3D.duplicate()` | ~0.31 ms |
| `StandardMaterial3D.new()` + a few property sets | ~0.01-0.04 ms |
| `MeshInstance3D.new()` + `add_child` | ~0.02-0.04 ms |
| tween with 2 properties + callback | ~0.015 ms |
| reusing a node: color + position + scale | ~0.003 ms |
| `Sfx.play` (sample playback) | ~0.6-2.3 ms |
| `AudioStreamPlayer.play()`, same stream | ~0.27-0.58 ms |

## Threaded vs single-threaded template

Measured 2026-12-16 with Godot 4.8 and the same project, changing only
`variant/thread_support` in the "Web Probe" / "Web Tools" presets. The test
ran in Chrome 150 headless on the AMD Lucienne iGPU (ANGLE GL), on a 12-core
desktop. `tools/web_tools.sh` sends COOP/COEP, so both variants run
there. The threaded variant only starts on a cross-origin isolated page.

| Measure | nothreads | threads |
|---|---|---|
| `mode=fight` p95 frame (3 runs) | 18.2 / 20.3 / 18.6 ms | 22.6 / 25.0 / 21.9 ms |
| `mode=fight` frames over 25 ms (3 runs) | 3 / 39 / 4 | 55 / 120 / 41 |
| `mode=load`: curtain to the reveal | 2842 ms | 2938 ms |
| `mode=load`: first 2400 match frames over 25 ms | 15 | 69 |
| net_bench versus `est_p95` / `full_p95` | 2.17 / 3.08 ms | 3.09 / 4.42 ms |
| net_bench coop 2+4 `est_p95` / `full_p95` | 8.01 / 11.12 ms | 7.11 / 9.81 ms |
| `mode=events` per-call costs | same within noise | same within noise |
| `index.wasm` / `index.js` | 32.0 MB / 283 KB | 31.8 MB / 318 KB |

`tool=music` passes on both variants.

The sim's cost is the same either way, because GDScript stays on the main
thread. Loading is the same too, so `ResourceLoader.load_threaded_request`
gains nothing visible. In a match the threaded build has more and longer
frame spikes, most of them on frames with no event. They are probably
thread sync with the render/audio threads. So the build stays
single-threaded, and needs no COOP/COEP from its host.

These numbers are from one desktop machine. A phone, or a run with
`audio/general/default_playback_type.web` set to Stream, could come out
differently.

## First load

The stock engine is the larger part, but the game's own data counts
(2026-12-23, Godot 4.8, Brotli 9): `index.wasm` 32.0 MB raw / 7.7 MB
compressed, `index.pck` 7.8 / 4.9 MB. The pck was 10.4 / 7.5 MB until the
stage thumbnails and portraits were imported lossy: Godot's default
re-encoded the 0.55 MB of lossy WebPs losslessly, at several times the size
(`tools/generate_picture_imports.gd`; 39-45 dB PSNR against the sources).
Biggest things left in it (raw): the Strudel bundle 0.9 MB, the generals'
models 1.1 MB, scripts 1.7 MB.
`tools/serve_web.py` serves pre-compressed Brotli/gzip sidecars. Measured in
2026-10 (a 1.2 MB pck then) in Chrome over localhost at a simulated 5 Mbps,
to the menu: 67.5 s raw, 14.6 s Brotli. Any other host needs the same treatment.

**Shaders compile during the download** (`addons/web_shader_prewarm`).
`shader_prewarm.js`, in the page's head, compiles the GLSL programs listed
in `shader_prewarm.json` (71 KB gzipped) on a throwaway WebGL context with
`KHR_parallel_shader_compile`, three at a time; the engine's own compiles of
the same text then hit the browser's / driver's program cache. It stops when
the engine takes the canvas: going on beside the game, even one at a time,
hitched menus (540 ms) and matches (200 ms). So what the player gains
depends on how long the download takes; the list is ordered for a short one
(what a first match needs, the slowest compiles first, then the other stages
and story mode). Nothing depends on it: a program missing or changed since
compiles on first use as before, and without the extension it does nothing.

The list is recorded, not generated: `tools/web_shader_prewarm.py record`
(~1.5 min, Chrome + a GPU) tours the menu, the lobby, every stage and story
mode and notes what the engine links. Rerun it after changing a shader or
the engine; the web export prints a warning when it is out of date (hash of
the shader sources, engine version). `... check` measures a first visit and
counts linked programs the list misses. Shadow quality and the like make
other variants: only the defaults are listed.

First visit, headless Chrome / ANGLE GL on Linux, Cristo, empty browser and
Mesa caches, off -> on (2026-12-23):

| Download | Runs each | First match running at | Curtain | Its worst frame | Menu ready at |
|---|---|---|---|---|---|
| 5 Mbps (whole list done) | 1 | 46.2 -> 38.4 s | 7.2 -> 2.7 s | 3.1 -> 0.6 s | 36.3 -> 33.1 s |
| 20 Mbps (~30 of 297 done) | 3 | 26.9 -> 23.0 s | 7.2 -> 3.9 s | 3.1 -> 0.6 s | 17.2 -> 16.4 s |
| local files (3 done) | 2 | 22.3 -> 22.1 s | 7.5 -> 6.3 s | 3.3 -> 2.2 s | 12.2 -> 13.1 s |
| second visit, local files | 2 | 11.8 -> 12.1 s | 1.9 -> 2.1 s | 0.3 -> 0.3 s | 7.2 -> 7.5 s |

So it costs a little when there is no download to hide behind. (Times
include the probe's fixed waits; compare them only with each other.)
Firefox has no `KHR_parallel_shader_compile`: nothing happens there. The
engine's text differs without multiview (Firefox, probably Safari); the
script rewrites that part, checked against Firefox's text only. Not tried:
Windows (ANGLE D3D11, where compiles are slowest), phones, Safari.

With Mesa's cache disabled (`MESA_SHADER_CACHE_DISABLE`) it gains nothing:
test with an empty `MESA_SHADER_CACHE_DIR` instead (`check` does), which is
also what a first visit is (a warm one hides most compile time in every
`mode=load` run).

Still open, by expected impact: a trusted certificate (a self-signed one may
keep phones from caching, so every visit downloads again; not tested); a
service worker for repeat visits (`progressive_web_app/enabled`, needs that
certificate too); a custom size-optimized engine template; profiling boot
after the wasm is up (about 8 s of a 10.6 s load at 6x CPU throttle).

## Load hitches (loading screen, lobby)

WebGL compiles a shader program on its first draw, synchronously: about
200-1000 ms per shader (with its shadow / extra light passes) on a desktop
GPU through ANGLE, so every new shader on screen is a frozen frame. Measure
with `HEADLESS=1 tools/web_probe.sh mode=load arena=<id>` (headless Chrome
on the real GPU: `--use-angle=gl`; FRAME_PROBE lines: the main menu, the
lobby, each character's first show, the curtain by row with each slow
frame's staged shader group, the first match frames) and `godot --headless
res://tools/frame_probe.tscn -- mode=stages` (script cost of each stage
build part). Done:

- **Lobby lineup warm-up** (`LobbyLineup.warm_up`, from the main menu's
  `_ready`): an unseen lineup draws the base roster powered up plus every
  effect material once, in the game's first frame, behind the boot splash.
  A character's first show in the lobby went from a 965 ms frame to 24 ms,
  its first ki aura from 942 ms to 18 ms; the first frame (splash) grew by
  about 2 s. `CharacterRegistry` keeps defs for the session (the resource
  cache dropped them as the pick moved on).
  Since 2026-12-23 only the base roster is in that first frame; the playable
  generals follow over the menu's next ~1.5 s, one load step (def, model
  parts, body) at a time (`_warm_up_rest`). First frame, headless Chrome /
  ANGLE GL, empty Mesa cache, quiet machine: 5.8-6.0 s -> 4.8-5.1 s (what is
  left is ~4.2-4.6 s of shader compiles). The price: one ~85-115 ms frame per
  general while the menu is already up, nearly all of it reading the model's
  ~60 parts (`FighterModel._parts`; loading the file apart from that didn't
  help). A model baked already merged would remove it.
- **Stage built under the curtain** (`Arena.build_next`, parts listed by
  `build_parts()`, big ones split with `_then`): the STAGE row builds it a
  part per frame and `MatchScene` takes it (`Game.take_arena`). Cristo's
  build was ~1.2 s of script in the BUILD frame; its worst part now is
  `_build_terrain` (~350 ms web, 227 ms native).
- **Staged first draw** (`LoadingCurtain._stage_first_draw`): after the
  scene change every visible mesh leaves its render layers and the SHADERS
  row puts them back a shader group per frame (more while frames are fast),
  with `FxMaterials.warm_up`'s meshes held until the curtain lifts. The
  curtain's longest frozen frame: Cristo 5.8 s -> ~1.1 s, the default
  stage 3.8 s -> ~0.95 s; total time to the reveal about the same (it is
  the compiles). Slowest groups left (Cristo): the curb's StandardMaterial3D
  ~1 s, the sea / city / terrace shaders ~0.55-0.65 s each.
- **SFX registered at boot** (`Sfx._register_sample`): every sound's Web
  Audio sample is made when the bank loads, not on its first play mid-match.

Still open: splitting the terrain / city grid
loops further; the boot script cascade (`coop_tuning.gd` exporting
`CoopConfig.Structure` pulls the sim graph into the autoloads); the lobby
scene's own open (~280-510 ms: load + instantiate); the co-op KO fade
(`GeometryInstance3D.transparency`) may compile a transparent variant on
the first fade (not seen: no CPU co-op probe run reached a KO fade).

## Rematch, stage load and the first match (measured 2026-12-16)

Headless Chrome on the desktop GPU (AMD Lucienne iGPU, ANGLE GL), Godot 4.8,
Cristo, CPU vs CPU: `HEADLESS=1 tools/web_probe.sh mode=load rematch=2
arena=cristo_redentor frames=300`. The machine was shared with other
agents' headless Chrome and Godot runs, so single numbers can be off by a
lot; what repeated across three runs is called out below.

| Curtain row | First load | Rematch 1 | Rematch 2 |
|---|---|---|---|
| (results screen open, before it) | – | 0.82 s | 0.70 s |
| STAGE: match scene load + stage build (GDScript) | 0.89 s (worst frame 325 ms) | 0.88 s | 0.87 s |
| BUILD: scene change, `MatchScene._ready` | 0.29 s | 0.10 s | 0.10 s |
| SHADERS: staged first draw + settling | 5.34 s (worst 1.5 s) | 0.70 s | 0.71 s |
| To the reveal | 6.57 s | 1.73 s | 1.71 s |

- **A rematch was a full load (repeated in every run: 1.64-1.75 s to the
  reveal, the STAGE row 0.84-0.91 s, the shader row 0.62-0.72 s); offline
  it now restarts in place (open item A, done), online it still is.**
  `Game.restart_match()` is `start_match()` again: a new curtain, the stage
  rebuilt part by part, a scene change. Nothing of the match outlives it:
  every stage's `Shader.new()` and `_flat_mat()` material dies with the
  match scene, so Godot builds and compiles them again. Chrome's in-session
  GPU program cache makes those second compiles much cheaper than the first
  load's (same run: 5.3 s -> 0.7 s), but the stage build costs the same
  every time: about half of a rematch. On a phone, expect each number
  several times over.
- **Shader compiles are most of the first load.** The first load's shader
  row took 1.6-5.3 s across three identical runs (the spread: the shared
  machine; Mesa's on-disk cache wasn't written, so it isn't a driver cache
  warming). Slowest compiles, in the 5.3 s run (the 1.6 s runs had the
  same order at about a quarter): the prop StandardMaterial3D (its group
  named after the Curb, its first node; open item D) 1.5 s, Sea
  0.87 s, Terrace 0.76 s, City 0.74 s, Clouds 0.35 s, the toon body 0.2 s,
  each effect shader 0.06-0.14 s. The build has no
  `KHR_parallel_shader_compile`: every compile blocks the main thread.
- **The first match's in-fight hitches: not pinned down.** In one run 32 of
  the first match's first 300 frames went over 25 ms, almost none tagged
  with an event and in clusters (a missed vsync, then two sim ticks in the
  next frame); in two others 2 and 12 of 900, and every rematch 1-4.
  Late first-use compiles and the other jobs on the machine both fit.
  `--js-flags=--no-liftoff` (no WASM tier-up) didn't change it, so it
  isn't V8 warming up. Check on a quiet machine or a phone before acting.
- **Steady state, this desktop:** ~4-7 ms of each frame is the renderer
  (draw submission), 60 fps held. `tools/web_probe.sh mode=settings` (15 s
  into the match) moved it by under 1 ms at 1280x577 for shadows off / LOW, MSAA off, glow off,
  50% render scale or the big scenery hidden. Those settings matter where
  fill rate and CPU are short (phones, high device pixel ratios): run
  `?mode=settings` there before picking web defaults (open items 1-3).
- **Scenery is far from a PS1 triangle budget** (`mode=stages`, per frame,
  before the shadow and extra light passes): Cristo 366k (Trees x1600 =
  217k, ~136 each; Balusters x711 = 59k; City x1976 = 47k), Great Wall
  186k (Trees 92k, Conifers 43k), Times Square 168k (cars 82k), Taj Mahal
  149k (Trees 69k), Eiffel 107k, Beach Bar 93k, Giza 63k, default 4k. With
  shadows the Cristo match draws ~527k primitives a frame (373k without).
- **Stage build script** (native; the web build measured ~1.7-2x):
  Cristo 409 ms (`_build_terrain` 189, `_build_city` 147, `_build_trees`
  61), Great Wall 170 (`_build_terrain` 125), Giza 144 (`_build_terrain`
  132), Eiffel 93. The layouts use each stage's fixed `scenery_seed`, not
  the match's, so a built stage depends only on (id, radius, tuning).
- **Fighter animation** (`FighterVisual._process`, native): ~0.2-0.25 ms
  per fighter per frame (walk/turn gait ~25%, track sampling ~13%, leg IK
  ~14%, springs ~9%). Small in 1v1; it grows with a co-op crowd.

### Open: rematch and stage load, ranked

A. **Done (2026-12-17): restart in place (offline).** See "Already done".
   Web not measured yet (no display on the machine it was built on): run
   `HEADLESS=1 tools/web_probe.sh mode=load rematch=2
   arena=cristo_redentor frames=300` and read the "rematch N: in place"
   lines. Still open: the results screen's own open (0.7-0.8 s on web):
   the match is parked, not overlaid, so that cost stays; online
   rematch (new seed, every peer) is still a full load.
B. **Keep the stage between matches (session cache).** Cheaper than A and
   also helps Change Setup / a later match on the same stage: when the match
   scene leaves, detach its `Arena` (keyed by id + radius, the key
   `take_arena` already uses) and keep it on `Game`; the next curtain's
   STAGE row takes it instead of building. Its Shaders and materials stay
   alive, so no Godot recompile and no GL program rebuild. Also keep a
   session table of stage `Shader`s by code, so a stage visited before
   compiles nothing new. Then shorten the curtain's floor
   (`min_visible_sec` 0.9 s + `exit_sec` 0.35 s) when nothing needed
   loading. Expected on this desktop: a rematch ~1.7 s -> ~0.5 s. Watch:
   state a stage changes while it runs (`RoadTraffic.Clock`, the
   renderer light globals, the shadow setting through `video_applied`).
C. **Bake stage geometry offline.** The terrain / city / tree placement is
   generated in GDScript on every load (the STAGE row, ~0.9 s on web for
   Cristo). A generator (like `build_fighter.py` for fighters) writing each
   stage's meshes and MultiMesh transforms to `.res` files turns it into a
   binary resource load; a test holds the baked stage equal to the
   procedural one (`tests/load_hitches_test` already compares part-by-part
   builds). Radius-dependent pieces bake per radius in use, or stay
   procedural.
D. **Fewer distinct stage shaders (fewer first-load compiles).** Each one
   is a 0.35-1.5 s first compile on web (cold driver cache), per stage.
   Done (2026-12-17): `Arena._flat_mat` is on the prop material's shader
   (`PropMesh.material()`'s flags, only colour and roughness set), so every
   stage compiles one StandardMaterial3D shader (`arena_stage_test` holds
   it); that removed one compile on Beach (its headland), the only stage
   with both. The Curb was never its own compile: it draws with Cristo's
   prop material (`_prop_mat`, with ~20 other props: walls, balusters,
   statue, trees, boats), and was only the first node of that draw group,
   so its "1.5 s" is the prop shader's compile, needed by every prop
   stage. (The `mode=stages` "shaders" count keys a StandardMaterial3D by
   its object, so plain materials of one shader count once each.)
   Done (2026-12-17): **one shared stage shader** (`StageShader`,
   `presentation/arena/shaders/stage.gdshader`, a `stage_kind` uniform per
   look) for every stage's props and plain surfaces, grounds (8) and cities
   (4), held for the session, so a later stage compiles none of them again.
   Measured on headless Chrome / ANGLE Vulkan on a desktop GPU (RADV),
   `ANGLE=vulkan HEADLESS=1 tools/web_probe.sh mode=load
   arena=cristo_redentor next=beach_bar,times_square`, mean of 3 runs, base
   -> shared: Cristo (first) 2425 -> 2304 ms to the reveal (in the noise),
   Beach (second) 1197 -> 926 ms, Times Square (third) 1691 -> 1471 ms;
   Beach's compile spikes 669 -> 257 ms. On a first load the one big shader
   costs about what the three small ones did (330-740 ms across runs vs
   ~550-700 ms): compile cost here grows with the code, it is not a fixed
   cost per shader. Looks checked with `web_tools.sh tool=stages`
   (`tools/stage_shots`): grounds and cities pixel-identical; props and
   plain surfaces lose StandardMaterial3D's `diffuse_burley` (one shader has
   one diffuse mode, and the stage shaders' default lights differently
   here), a slight change at grazing light (up to ~10% of pixels by up to
   ~25 levels on the default stage, more on Giza's dunes). Left on their own
   shaders: sky, sea, water, clouds, stone / brick / sandstone / lattice,
   glass, the unshaded and transparent effects, the traffic, and Eiffel's
   deck (`discard` would cost every shared draw its early depth test).
   Shadows off on web (open item 1, or blob shadows only: fighters already
   have one) also drops the shadow-pass variants of every shader.
E. **A PS1 triangle budget for scenery.** Background trees at ~100-140
   triangles each, by the thousand, are most of every big stage's geometry
   (and drawn again in the shadow passes when they cast). Crossed-quad or
   4-12 triangle trees, fewer balusters, no shadow casting for far scenery,
   or the far ring baked into a backdrop. No frame-time change on this
   desktop (not GPU-bound), so measure on a phone (`?mode=settings`, "big
   scenery multimeshes hidden") before spending art time on it.
F. **If the first match's clusters show up on a quiet machine:** they would
   be variant compiles the staged first draw doesn't reach (the shadow
   passes, effects drawn lit and shadowed, a fighter's transparent KO
   fade); tag which with `mode=load frames=900` and draw those under the
   curtain too. Open item 7 (fewer catch-up ticks per frame) softens such
   clusters either way.

## Already done

- **Offline Restart / Rematch / Retry restart in place** (open item A
  above): no curtain, no stage rebuild, no shader recompile.
  `MatchDirector.setup()` keeps a deep copy of `save_state()` just before
  its first round; `restart()` loads it, clears the command log and starts
  that round again, so presentation sees an ordinary round start (same
  config and seed: `tests/restart_test` holds the hashes equal to a fresh
  match's). `MatchScene.restart()` resets what presentation keeps (hub
  tick bookkeeping, HUD announcer / combos / pending callouts, VFX, camera
  shake, view tints, co-op `RunStats` and banners, a new `ReplayRecorder`
  reusing the session's content hash). `Game.finish_match` parks the
  offline match scene out of the tree behind the results screen;
  `Game.restart_match` puts it back and restarts it, from black
  (`Tuning.loading.restart_fade_sec`), and falls back to the curtain for
  anything else (online, still loading, another config); leaving results
  any other way frees it. Native headless, Cristo (`mode=load rematch=2`):
  the press to the restarted match's first tick in one ~30 ms frame,
  against a curtain whose floor alone was 1.25 s (`min_visible_sec` +
  `exit_sec`) and 1.7 s to the reveal on web. Recomputing the
  `ContentHash` for the new replay was 70 of an early 100 ms.
  `tests/rematch_flow_test` drives it through the real screens.

- **Effect shaders kept alive** (`presentation/vfx/fx_materials.gd`): every
  transient material is built with the flags of a session-lifetime template,
  so its shader is never freed and recompiled; `FxMaterials.warm_up()` draws
  each template at match start. Fighter glow varies emission energy and never
  toggles `emission_enabled` (`tests/fx_materials_test` lints this).
- **No `duplicate()` for materials**: `FxMaterials.make()` builds fresh.
- **Pooled hit effects** (`VfxManager`): flashes, sparks and shockwaves reuse
  meshes and materials and animate in `_process`. A heavy hit went from
  3.2-6.7 ms to ~1.6 ms in Chrome; the rest is mostly the hit sound.
- Vanish/reappear flashes share one sphere mesh (`FighterVisual._flash_mesh`).
- **Music off Godot's mixer** (`presentation/audio/music/music_web.js`). The
  no-threads build has no audio thread: Godot's worklet only plays chunks the
  main thread mixes when it gets a "read" message, with a ring buffer of
  about `audio/driver/output_latency.web` (50 ms). Once frames take longer
  than that, anything played as a mixed stream (an `AudioStreamGenerator`,
  which music was) is silence with a burst per frame: the 30 Hz pulsing
  reported on mobile Chrome. Samples (the SFX) don't go through it. The
  synth now runs inside its own AudioWorklet on a separate `AudioContext`
  (`latencyHint: 'playback'`), fed with events half a second ahead, so a slow
  or blocked main thread only delays new notes. Costs: the Music bus volume
  is mirrored by hand (`Music._bus_gain`), bus effects don't reach music, and
  a main-thread stall longer than `Tuning.music.lookahead` (a scene load)
  thins the music out instead of freezing it. `tools/web_tools.sh tool=music`
  checks it keeps playing through 80 ms frames. Not yet confirmed on a phone.
- **Spare song worker**: every song runs in a fresh Worker, and importing the
  910 KB Strudel bundle there was most of a song change (about 150-330 ms of
  a desktop core in Firefox/Chromium, several times that on a phone, right
  when the match scene loads). A worker for the next song is now booted
  `web_spare_worker_delay_msec` after a song settles; with it a change costs
  only the song's evaluation (12-15 ms on desktop).

## Open optimizations

### 1. Lighter video defaults on web (GPU, biggest win on phones)

`core/tuning/video_tuning.gd` defaults apply on every platform:
`default_render_scale = 1.0`, `default_shadow_quality = 2` (HIGH: 4096 atlas,
soft filter quality 2). Add web (or mobile web) defaults and pick them in
`VideoSettings.reset_defaults()` behind a `PlatformCaps` check, e.g.
`OS.has_feature("web_android") or OS.has_feature("web_ios")`, with the values
in `Tuning.video` (no magic numbers). Suggested: render scale 0.5-0.67
(bilinear scaling already works on Compatibility through
`Settings.configure_viewport`; UI stays sharp with `canvas_items` stretch),
shadows OFF or LOW. A saved `user://video.cfg` still overrides them.

### 2. Glow off on web

`presentation/arena/arena.gd` sets `env.glow_enabled = a.glow_enabled`
(`Tuning.arena.glow_enabled = true`). On Compatibility, glow adds several
full-screen downsample/blur passes: costly in fill rate and memory bandwidth
on mobile GPUs. Disable it on web, or make it a Graphics setting.

### 3. MSAA per split-screen viewport

`presentation/view/view_layout.gd` (`_make_view`) hardcodes
`vp.msaa_3d = Viewport.MSAA_2X`. On WebGL2 that is a multisampled framebuffer
plus a resolve per SubViewport. Skip it on web, or tie it to a setting,
especially once the render scale is lowered.

### 4. Cheaper shadows when they stay on

The sun uses `SHADOW_PARALLEL_2_SPLITS` (`arena.gd`): two extra depth passes
over every shadow caster. On web prefer `SHADOW_ORTHOGONAL` (one pass), or
replace shadows with a blob decal under each fighter. Fighters are many
primitive meshes (`FighterVisual._build`), all casting shadows; turning off
casting on small parts (hands, feet boxes, head) cuts shadow draw calls,
which multiplies with the co-op field size. Boulders and pillars cast too
(mountains already don't). Ki blasts and beam segments cast shadows by
default (`ki_blast.gd` `_build_visual`, `beam_visual.gd`); glowing projectiles
probably shouldn't. `FxMaterials.warm_up()` meshes don't cast shadows, so the
first shadow-casting projectile still compiles its shadow-pass variant.

### 5. Hit sounds (~0.6-2 ms per `Sfx.play` on web)

Now the largest per-hit CPU cost on web. Godot plays sounds there as Web
Audio samples (`audio/general/default_playback_type.web` = Sample), and each
`play()` crosses into JavaScript. Ideas, measure each with `mode=events`:
- one `AudioStreamPlayer` per sound id with a fixed stream (and
  `max_polyphony`) instead of swapping `stream`/`bus`/volume on the shared
  voice pool (`presentation/audio/sfx.gd`, `play()` / `_free_voice()`);
  saves the stream swap but not the base `play()` cost (~0.27-0.58 ms);
- cap sounds per frame (a heavy hit plus knockdown plus KO can play several);
- `PLAYBACK_TYPE_STREAM` made `play()` ~0.07 ms in a bench, but then mixing
  runs on the single web thread every frame (constant cost, crackle risk):
  only with a full `mode=fight` comparison.

### 6. Per-spawn allocations in projectiles and dodges

Still allocate on each use (cheap on desktop, worth pooling if `mode=fight`
shows spikes on these events):
- `KiBlast._build_visual()`: `SmoothedVisual` + `KiBlastVisual` with 4
  mesh nodes per blast (meshes and materials are shared: the effect shaders
  take per-blast values as instance uniforms, FxMaterials.Fx).
- `BeamVisual.setup()`: 6 nodes per beam, two more per bend (shared meshes
  and materials).
- `VfxManager.afterimage()` (perfect dodge): one `MeshInstance3D` per fighter
  part plus a tween, every dodge.
- Vanish / reappear flashes are pooled VfxManager sprites now (the old
  per-teleport `FighterVisual._spawn_flash()` node + material is gone).

### 7. Frame catch-up on slow devices

The director ticks in `_physics_process` (`core/match/match_director.gd`)
with Godot's default `physics/common/max_physics_steps_per_frame` (8). When a
device can't hold 60 fps it runs several sim ticks in one frame, making that
frame slower still. On web (offline only; online needs real-time catch-up
and is disabled on web anyway), a lower cap (2-3) degrades into slow motion
instead of a spiral. Set it per platform with a feature override, e.g.
`physics/common/max_physics_steps_per_frame.web=3` in `project.godot`.

### 8. Minor

- Scenery: each boulder/pillar builds its own mesh (`Arena._build_scenery`);
  sharing a few meshes saves memory and build time at match load.
- The main menu's full-screen animated shader (`ui/animated_background.gd`)
  costs battery on phones; not in the match.
- Co-op KO fade sets `GeometryInstance3D.transparency` on fighter parts
  (`FighterVisual._update_ko_fade`): on first use that needs a transparent
  variant of the body shaders (one compile per session, not per hit).

## Not a performance issue: hitstop

Hits freeze attacker and victim 4 (light) / 8 (heavy) ticks, ki blasts 3,
and beam/ultimate ticks freeze both fighters 1 tick every 5-6 ticks
(`hitstop` in `tools/generate_moves.gd`). This is identical on desktop, so
it isn't the web stutter, but 1-3 tick freezes can read as dropped frames.
Game-feel options, undecided: jitter the victim's drawn body during the
freeze (presentation only), skip hitstop on beam ticks / remote projectile
casters, or BT3 style (little or no melee hitstop, camera shake instead; see
`docs/bt3_reference.md` and `docs/reference_mechanics.md` "Hitstop review").
