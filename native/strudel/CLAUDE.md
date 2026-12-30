# native/strudel/

GDExtension (C/C++, `build.sh` fetches pinned godot-cpp + quickjs-ng; the
built library in `bin/` is committed): `JsRuntime` (sandboxed quickjs-ng:
scripts get `print` and registered modules, nothing of the engine; time and
memory limits) and `StrudelSynth` (`src/synth.c`: libc-free C, also builds
to WASM with `web/build_wasm.sh`; event layout in `synth.h`, mirrored by
`js/host.mjs`).

Controls follow superdough's names and defaults (list and gaps:
`docs/music/pipeline.md`, "Synth controls"); the JS glue fills in the
defaults, the synth takes raw values (`tests/music_test` builds records
directly). A new control = a field appended before `SYN_RESERVED` in
`synth.h`, `FIELD_RANGES` in `synth.c`, `F` + `FIELDS` in `host.mjs`, the
enum in `tests/music_test.gd`, `FIELDS` in `tools/music_render.gd`; then
rebuild all three (bundle, `build.sh`, `web/build_wasm.sh`).

Recorded sounds (`SYN_SRC_SAMPLE` + bank) come from one file both hosts hand
to `syn_load_samples` (layout in `synth.h`; rendered by
`tools/generate_choir_samples.gd`).

`js/`: the bundle's sources (`host.mjs` glue, pinned npm packages); after
editing, `npm ci --ignore-scripts && npm run build` there (needs Node) and
commit the regenerated `presentation/audio/music/strudel_bundle.*`.

After an import that adds or removes this GDExtension, check
`git diff project.godot` (root CLAUDE.md, Workflow).
