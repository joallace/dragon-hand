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
core can keep today's determinism on this machine.
Windows and WASM builds were not checked.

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
**Not measured: the native cores inside the browser**, which needs
emscripten 6.0.12, the version of Godot 4.8's templates.

## Verdict

Don't port now. 1v1 is well inside the 8 ms budget, on the web too. Only
co-op / 6+ fighter rollback in the browser is tight, and there cheaper
GDScript work comes first: brains and fighter snapshots are the two biggest
single costs.

If a bigger online field becomes a goal, port the whole sim, brains included:
half a port leaves the largest cost behind and adds a boundary. Pick C++:
speed is equal, and the repo already builds a C++ GDExtension
(`native/strudel/`). Rust's case is memory safety, not speed. Measure it in
the browser before starting.

## Running it

```sh
native/sim_bench/build.sh     # Rust is included when cargo is installed
godot --headless res://tools/native_sim/bench.tscn -- fighters=2,6,10
godot --headless res://tools/native_sim/profile.tscn -- mode=coop humans=2 enemies=4
```

`build.sh` needs the godot-cpp checkout `native/strudel/build.sh` fetches, or
`GODOT_CPP_DIR`. The library isn't committed and `native/sim_bench/` has a
`.gdignore`, so the game never loads it.
