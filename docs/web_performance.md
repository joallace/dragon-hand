# Web / mobile performance notes

What we know about the web build's performance, what is already fixed, and
the optimizations still open, ranked by expected impact. Measure before and
after every change with `tools/frame_probe.tscn` (see CLAUDE.md, Tools):

```sh
tools/web_probe.sh mode=fight frames=2400   # CPU vs CPU in Chrome: spikes per combat event
tools/web_probe.sh mode=events              # each VFX/SFX suspect alone: call cost
tools/web_probe.sh mode=bench               # per-call cost of nodes/materials/tweens/audio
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

Nearly all of it is the stock engine: `index.wasm` is 39.5 MB raw, the game's
`index.pck` only 1.2 MB, so trimming game assets barely moves it.
`tools/serve_web.py` serves pre-compressed Brotli/gzip sidecars (41.0 -> 7.9 MB
in total). Measured in Chrome over localhost at a simulated 5 Mbps, to the menu:
67.5 s raw, 14.6 s Brotli. Any other host needs the same treatment.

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
  `_ready`): an unseen lineup draws every character powered up plus every
  effect material once, in the game's first frame, behind the boot splash.
  A character's first show in the lobby went from a 965 ms frame to 24 ms,
  its first ki aura from 942 ms to 18 ms; the first frame (splash) grew by
  about 2 s. `CharacterRegistry` keeps defs for the session (the resource
  cache dropped them as the pick moved on).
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

Still open: fewer distinct shaders per stage (each one is a compile: e.g.
the curb could share the prop material); splitting the terrain / city grid
loops further; the boot script cascade (`coop_tuning.gd` exporting
`CoopConfig.Structure` pulls the sim graph into the autoloads); the lobby
scene's own open (~280-510 ms: load + instantiate); the co-op KO fade
(`GeometryInstance3D.transparency`) may compile a transparent variant on
the first fade (not seen: no CPU co-op probe run reached a KO fade).

## Already done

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
