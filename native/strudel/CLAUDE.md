# native/strudel/

GDExtension (C/C++, `build.sh` fetches pinned godot-cpp + quickjs-ng; the
built library in `bin/` is committed): `JsRuntime` (sandboxed quickjs-ng:
scripts get `print` and registered modules, nothing of the engine; time and
memory limits) and `StrudelSynth` (`src/synth.c`: libc-free C, also builds
to WASM with `web/build_wasm.sh`; event layout in `synth.h`, mirrored by
`js/host.mjs`).

`js/`: the bundle's sources (`host.mjs` glue, pinned npm packages); after
editing, `npm ci --ignore-scripts && npm run build` there (needs Node) and
commit the regenerated `presentation/audio/music/strudel_bundle.*`.

After an import that adds or removes this GDExtension, check
`git diff project.godot` (root CLAUDE.md, Workflow).
