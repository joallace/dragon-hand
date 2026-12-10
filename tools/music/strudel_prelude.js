// Dragon Hand's game hooks, as in the middle of a fight where nothing
// happens: paste this above a song on strudel.cc to hear it there (the
// music pipeline puts it above the rustel reference render too). In the
// game the engine defines the real ones (docs/music_hooks.md).
const game = (name, fallback = 0) => pure(fallback)
const cue = (name, grid = 1) => pure(0)
const on = (name, pattern, grid = 1, cycles = 1) => silence
const since = (name, grid = 0) => pure(1e9)
const from = (name, pattern, grid = 1) => pattern

