# Native sim core: C++ and Rust against GDScript

2026-12-22, Linux desktop (12 threads), Godot 4.8 editor binary, g++ 11.4 -O3,
rustc 1.100.1. A test, not a plan: nothing in the game uses native sim code.

## What was compared

A ~730-line slice of the sim, written three times with the same behaviour:
GDScript (`tools/native_sim/slice_*.gd`, in `Fighter`'s own style, on the real
`DetMath`, `Targeting`, tuning and Brawler moves), C++
(`native/sim_bench/src/core.cpp`) and Rust (`native/sim_bench/rust/`). It has
input buffering, targeting, 11 states, motion, body separation, hit
resolution, guard, knockdown, hitstop and snapshots. It has no CPU brains,
projectiles, throws, teleports, supers or boss kits.

Both native cores sit behind one C interface and one GDExtension wrapper.
**All three give the same bits** on every tick, 3000 ticks at 2, 6 and 10
fighters, with the Brawler's moves and again in a stress pass (capsule
hitboxes, a knockdown move, a 3 m arena so fighters hit the edge). So a native
core can keep today's determinism on this machine, and in Chrome (Web, below).
Windows builds were not checked.

## Results

Mean µs per call, 6 fighters:

| | GDScript | C++ | Rust |
|---|---|---|---|
| step | 104 | 0.62 (167x) | 0.58 (179x) |
| step + read positions and states out | 111 | 0.88 (125x) | 0.83 (133x) |
| save_state | 22.8 | 0.20 (115x) | 0.19 (118x) |
| load_state | 46.1 | 0.11 (408x) | 0.11 (406x) |
| 8-tick rollback, a save per tick | 1045 | 4.4 (237x) | 4.1 (257x) |

2 fighters: step 129x C++, 131x Rust. 10 fighters: 179x C++, 197x Rust. The two
languages are tied for practical purposes. GDScript here runs in the editor
binary; the release template is ~1.3x faster (SPEC_online §12.1).

The native side only counts events; GDScript builds their Dictionaries and
emits the signals (`load_state` too, two per fighter). A real core would have
to carry events back for `MatchEventHub`, so expect somewhat less than these
ratios.

## What the real sim would gain

`tools/native_sim/profile.tscn`, co-op 2 + 4 (6 fighters), share of `step()`:
CPU brains 39 %, fighters 28 %, combat 18 %, input feed 7 %, the rest 8 %. 
`save_state` takes ~350 µs; timed in separate passes, the fighters alone take
~240 µs and the brains ~110 µs.

Estimates from those shares (**not measured**), for a full 8-tick rollback
with a save per tick, desktop:

| | ms |
|---|---|
| today (`8×(step+save)+load`, means) | 7.4 |
| fighters + combat native, brains still GDScript | ~3 |
| everything native, brains included | ~0.1 |

The middle row leaves out the brains reading fighter state across the
boundary, which would cost some of the gain.

The port would be `fighter.gd` (5400 lines), `cpu_brain.gd` (2600),
`match_director.gd` (1060), combat, projectiles and co-op / story state. 83 of
119 test scripts use `Fighter` or `MatchDirector`, and presentation reads
fighters directly.

## Web

The shipped web export has `variant/extensions_support=false`, so it can't
load a GDExtension. Turning it on switches to Godot's `dlink` template. Same
game, no native code, `net_bench` co-op 2 + 4 in Chrome:

| | nothreads (today) | dlink nothreads |
|---|---|---|
| engine download, Brotli 9 | 7.8 MB | 8.6 MB (+11 %) |
| step / save / load, mean ms | 0.69 / 0.41 / 0.39 | 0.74 / 0.47 / 0.42 |
| 8-tick rollback (load + steps), mean ms | 5.5 | 5.9 (+7 %) |

(Means of the two run pairs on a quiet machine; runs with other jobs going
were up to 2.7x slower on both templates and are left out.)

All remaining GDScript, presentation included, would pay about that 7 %.

### The native cores in Chrome

Chrome 150 headless, same machine, `dlink` nothreads release template,
emscripten 6.0.12 (the version of Godot 4.8's templates), rustc 1.100.1. Mean µs
per call, 6 fighters, average of two runs (they agree within 3 %):

| | GDScript | C++ | Rust |
|---|---|---|---|
| step | 159 | 0.78 (203x) | 0.85 (187x) |
| step + read positions and states out | 168 | 1.21 (139x) | 1.30 (129x) |
| save_state | 32.1 | 0.31 (102x) | 0.32 (101x) |
| load_state | 63.3 | 0.21 (303x) | 0.21 (306x) |
| 8-tick rollback, a save per tick | 1551 | 5.0 (311x) | 5.5 (284x) |

2 fighters: step 122x C++, 117x Rust. 10 fighters: 237x C++, 221x Rust.

- **Same bits as desktop.** All three match on every tick in Chrome, and the
  final state hashes equal the desktop run's for all six passes.
- WASM costs the native cores little: batched, a step is 1.07x (C++) and 1.31x
  (Rust) the desktop time. GDScript is 1.5x its desktop (editor binary) time.
- C++ is 8-10 % faster than Rust at 6 fighters here (step, rollback); on
  desktop Rust was slightly ahead. Neither gap matters next to GDScript.
- A single call from GDScript costs ~0.25 µs more than the work itself, so
  batch where possible.

## Brains and snapshots in Chrome

2026-12-22, the shipped web template (nothreads, no extensions), co-op 2 + 4,
`tool=profile`, 6600 ticks, two runs within ~5 % of each other on the main rows.
Mean µs per tick:

| step() | µs | | save_state() | µs | load_state() | µs |
|---|---|---|---|---|---|---|
| 4 enemy brains | 175 | | 6 fighters | 233 | 6 fighters | 166 |
| 2 human stand-in brains | 97 | | 6 brains | 145 | 6 brains | 102 |
| fighters | 193 | | rest | 43 | rest | 23 |
| combat | 133 | | **whole** | **421** | **whole** | **291** |
| input feed | 53 | | | | | |
| rest | 54 | | | | | |
| **whole** | **705** | | | | | |

Online, the humans' brains don't run (or get saved): a real 2 + 4 match is
about 0.61 ms a step and 0.37 ms a save, less than the bench says.

**Brains.** ~45 µs each. `_choose_target` is a third of it (17 µs): it rebuilds
the list of enemies every tick, even while the target is on hold
(`target_min_hold_frames`). Deciding is 10-11 µs, and `_neutral` is dear (72 µs)
but rare. So thinking less often would gain little; most of the cost is
per-tick bookkeeping.

**Snapshots.** The values are cheap, the Dictionaries aren't. Same values, checked
on 330 live states (µs per call):

| | today | one Dictionary literal | one Array literal |
|---|---|---|---|
| fighter save | 36 | 15.7 (2.3x) | 3.6 (10x) |
| brain save | 22 | 8.9 (2.5x) | 1.6 (14x) |
| brain load | 13.6 | 5.9 (2.3x) | 3.0 (4.6x) |

Today a fighter builds a Dictionary and then `merge`s it into another, and a
brain goes through `get()` / `set()` by name.

**What it adds up to.** A web session rolls back at most 6 ticks
(`net.max_rollback_frames_web`): 7 steps and saves in the worst frame. The real
driver (120±20 ms, delay 0) measured 9.8 / 11.5 ms mean / p95 at depth 7 and
10.8 / 12.8 at depth 8, which puts depth 6 at about 8.7 / 10.2 (only 6 frames
landed there). Estimates (**not measured**: per-call savings times calls, p95
lowered by the same ms as the mean):

| depth-6 frame, ms | mean | p95 |
|---|---|---|
| today | 8.7 | 10.2 |
| Dictionary literals + target choice skipped while on hold | ~7.1 | ~8.6 |
| Array snapshots + the same | ~6.4 | ~7.9 |

The first row of changes keeps the snapshot's shape, so hashes, resyncs and replays
don't notice. Arrays change it: `StateHash`, the resync message and everything
that reads a snapshot by key has to follow. Arrays only just reach the 8 ms
budget; combat (133 µs) and the fighters' own tick (193 µs) are next.

## Verdict

Don't port now. 1v1 is well inside the 8 ms budget, on the web too. Only
co-op / 6+ fighter rollback in the browser is tight, and there cheaper
GDScript work comes first: snapshots, then the brains' target choice (above).

If a bigger online field becomes a goal, port the whole sim, brains included:
half a port leaves the largest cost behind and adds a boundary. Pick C++:
it is as fast on desktop and slightly faster in the browser, and the repo
already builds a C++ GDExtension (`native/strudel/`). Rust's case is memory
safety, not speed. The browser is no obstacle: the gain there is at least as
large as on desktop, for the `dlink` template's costs above.

## Running it

```sh
native/sim_bench/build.sh     # Rust is included when cargo is installed
godot --headless res://tools/native_sim/bench.tscn -- fighters=2,6,10
godot --headless res://tools/native_sim/profile.tscn -- mode=coop humans=2 enemies=4
```

The profile in Chrome needs no emscripten:
`tools/web_tools.sh tool=profile mode=coop humans=2 enemies=4 ticks=6600`.

The native cores in Chrome (once per machine: emsdk, and Rust's wasm target):

```sh
<emsdk>/emsdk install 6.0.12 && <emsdk>/emsdk activate 6.0.12
rustup target add wasm32-unknown-emscripten
source <emsdk>/emsdk_env.sh
native/sim_bench/build.sh web     # ~4 min the first time (godot-cpp)
tools/native_sim/web_bench.sh fighters=2,6,10
```

`web_bench.sh` exports a copy of the project with extensions turned on; the
game's own web presets don't change.

`build.sh` needs the godot-cpp checkout `native/strudel/build.sh` fetches, or
`GODOT_CPP_DIR`. The library isn't committed and `native/sim_bench/` has a
`.gdignore`, so the game never loads it.
