# Dragon Hand

3D Godot 4.8 fighting game (formerly "God Hand Tenkaichi"; the repo folder
keeps that name): God Hand (right-stick dodges) x Budokai Tenkaichi
(ki charging, specials, teleport/vanish), ground-only — fighters never fly.
Typed GDScript. Godot binary: `godot` on PATH (a link to the current
engine); scripts default to it, `GODOT=<binary>` overrides.

## Testing

```sh
tests/run_all.sh            # all headless test scenes; non-zero exit on failure
tests/run_all.sh combat     # name filter
tests/run_all.sh -j 1       # serial (default: one process per core)
```

Tests are scenes (`tests/*.tscn`), not `godot --script`: bare scripts run
before autoloads exist. See `tests/README.md`. Always wrap Godot calls in
`timeout`. Run the suite before committing.

## Workflow (every agent, subagents included)

- **One worktree per task, from `origin/main`.** Before the first edit,
  isolate: `EnterWorktree` / `claude -w <name>` (both branch from
  `origin/main`), or `git worktree add .claude/worktrees/<name> -b
  worktree-<name> origin/main`. Local `main` may hold commits the user is
  still testing: branch from it only when asked. Never edit the repo-root
  checkout (it is the user's), and never touch or remove another agent's
  worktree. A fresh worktree has no `.godot/` cache: `run_all.sh` imports
  first; anything else run `timeout 180 godot --headless --import` once.
- **Edit with Edit/Write, keep shell commands plain.** No file edits through
  `python3 - <<EOF` / `sed -i` / `cat > file` scripts, and in a worktree
  never `cd` to the repo root or chain `cd … && git …`: the worktree guard
  refuses commands it can't verify, and each refusal is a wasted retry. Run
  git as separate, simple commands from the worktree directory. Generators
  (`tools/generate_*.gd`, Blender) are fine.
- **Never push.** No `git push` to origin (or any remote), no PRs, no
  `gh` command that writes to GitHub. Commit locally on the worktree branch
  and the user reviews, merges and pushes. No commits on `main`, no merges
  into it, no force/rewrite of branches you didn't create. `git push` is
  also denied in `.claude/settings.json`; never work around the deny.
- **Parallel agents share state outside git:** `user://` (one app-data dir
  per project name, so every worktree shares `controls.cfg`, `online.cfg`,
  `replays/`), `/tmp`, and the git stash stack. Use your own temp dir, and
  a WIP commit instead of a bare `git stash`.
- **Done means checked.** Bug: first a failing test scene that reproduces
  it, then the fix. Sim change: `determinism_lint_test` and `rollback_test`
  pass, new sim state is covered by a save/load round trip, and touching the
  rollback hot path also runs `net_bench`'s determinism check. Visual/feel
  changes the tests can't see: finish with `/playtest` (captures + a
  `docs/playtest/` checklist for the user; `/playtest ingest` turns their
  notes into tests/tuning) and say what was not verified.
- **Merging is the user's;** `/integrate` reports unmerged branches, trial
  merges, merge-order conflicts and lost docs (`check <merge>`), and
  cleans up merged worktrees only on their say-so.
- **Check `git diff project.godot` after an import that adds or removes a
  GDExtension:** Godot rewrites the file (reorders keys, drops
  `rendering_method.web`); restore everything but your own change.
  Don't run the editor's Project > Upgrade Project Files (or
  `--run-upgrade-tool`): on the next editor start (an export counts) it
  resaves every scene and `.tres`, dropping tuning values equal to the
  script defaults and rewriting generated files.
- **Report with evidence:** commands run and their result (not just "tests
  pass"), worktree path, branch, commit hash, and follow-ups noticed but
  left out of scope.
- **Plan before cross-cutting changes** (sim + net, save_state shape, a new
  spawnable type, protocol): read the relevant SPEC.md / SPEC_ONLINE.md
  section first and ask when the intent is ambiguous instead of guessing.
- **Independent review** for non-trivial diffs before the final commit:
  `/code-review` or a subagent that didn't write the code, against the spec
  it was built from; fix correctness findings, skip style.
- **Keep this file lean:** only cross-cutting rules here; what one area
  needs goes in that folder's `CLAUDE.md` (loaded when you work there).
  When the user corrects the same thing twice, add a line; a rule that must
  never break belongs in `.claude/settings.json` (deny rule / hook) instead.

## Layout

Each area's details live in its own `CLAUDE.md`, read it before working there:

- `core/` — mode-agnostic foundation: input, match director, sim
  entities/hash, net + rollback + replays, tuning, settings, platform caps.
- `gameplay/` — `Fighter`, combat, moves, characters, `FighterVisual` +
  model + animation, `CpuBrain`.
- `presentation/` — match scene, arenas, camera, HUD, VFX, SFX, music.
- `native/strudel/` — the JS runtime + synth GDExtension.
- `scenes/menus/` (screens) and `ui/` (widgets, skin, button legends).
- `tools/` — sims, benches, probes, previews (index below).
- `docs/` — specs, references, roadmaps; `docs/export.md` for builds.

## Rules

- **No magic numbers.** Shared constants go in a tuning Resource
  (`core/tuning/*.gd` + `data/tuning/*.tres`); per-move numbers go in MoveData.
  New category: add a script, one `REGISTRY` line + var in `tuning_db.gd`, then
  `godot --headless --script res://tools/generate_tuning.gd` (`-- --force`
  overwrites ALL .tres with script defaults — avoid if values were hand-tuned).
- Movesets/characters are generated by `tools/generate_moves.gd`; edit that,
  then rerun it, rather than hand-editing `data/moves/*.tres`. Roster
  variants (`_profiles`) scale the Brawler's moves, so a Brawler change
  reaches them; rerun `tools/matchup_sim.tscn` after changing either.
- Sound effects are sfxr sounds: `data/sfx/<name>.sfs` (sfxr.exe's own format,
  editable with `wine ~/Downloads/sfxr/sfxr.exe`) rendered to
  `assets/sfx/<name>.wav` by `godot --headless --script
  res://tools/generate_sfx.gd` (port of sfxr's synth in `tools/sfxr/`; writes
  missing .sfs from its PRESETS, `-- --force` overwrites them). Never
  hand-edit the .wav files; rerun the script, then `--import`.
- Generated assets are never hand-edited: fighter models come from
  `tools/blender/build_fighter.py` (`gameplay/CLAUDE.md`).
- Gameplay runs only in `sim_tick` (never `_process`/`_physics_process`), must
  be deterministic, and every sim variable must round-trip through
  `save_state`/`load_state` (future rollback netcode).
- Sim code never calls libm-backed math (`sin`, `atan2`, `angle_to`,
  `rotated`, `Basis(axis, angle)`, `pow`...), the global RNG or the clock: use
  `DetMath` (`core/sim/det_math.gd`) and a seeded `RandomNumberGenerator`.
  `tests/determinism_lint_test` enforces it (`# det-ok: <reason>` to allow).
- Gameplay never polls `Input`; it reads `InputFrame`s. New modes = new
  `InputSource` + `MatchConfig` setup, not fighter changes.
- Presentation never writes gameplay state, and observes the sim only
  through `MatchEventHub` signals or by reading state
  (`presentation/CLAUDE.md`).
- UI text never names buttons ("A", "Esc"): use `PromptLabel` tokens
  (`ui/CLAUDE.md`).

## Tools

Usage, flags and caveats: `tools/CLAUDE.md`. Headless unless noted.

- `matchup_sim` — CPU vs CPU roster balance per pairing.
- `frame_data_sheet` — frame data for every move (md/csv).
- `coop_sim` — CPU-only co-op batches.
- `net_bench` — rollback cost + determinism check.
- `frame_probe` — presentation hitches on the real match scene (desktop/web).
- `pose_fit`, `pose_sheet` (window), `anim_viewer` (window), `dodge_sheet`
  (window) — animation.
- `vfx_preview`, `arena_preview`, `stage_thumbnails` (window) — effects /
  stage screenshots, stage picker thumbnails; `stage_shots` — every stage
  in WebGL, headless, to diff a rendering change.
- `character_portraits`, `lobby_shot`, `results_shot`, `touch_shot`
  (window) — lobby portraits, lobby / results / touch controls screenshots.
- `compat_light_fit` (window), `shader_probe` — web (Compatibility) light
  correction per stage, renderer feature check for the effect shaders.
- `music_render`, `music_check` — Strudel songs offline (also through a
  scripted match) / engine end to end.
- `music_moments_probe` — how often each music moment happens in CPU
  matches.
- `music/pipeline.sh` — writing a song: renders, mood/style analysis,
  harmony check, match story, listening page (`docs/music/pipeline.md`;
  rules in `docs/music/style.md`: fight first, stage colour second).
- `replay_hash` — replay determinism check, CPU match recording.
- `web_tools.sh`, `crossplay_e2e.sh` — tools in the WASM build, cross-play.

## Design references

`docs/bt3_reference.md` and `docs/god_hand_reference.md` hold mechanics and
numbers from the two games' decompilations, converted to 60 Hz (God Hand
also from the God Hand: Rearmed recompilation and the retail ELF:
`tools/reference/gh_disasm.py` disassembles a function by name), with ideas
for steering toward each; `docs/reference_mechanics.md` compares them with
ours. `docs/bt3_sauce.md` / `docs/god_hand_sauce.md` explain why they feel
good (BT3 per-move tables read from your own disc data with
`tools/reference/bt3_data.py`; `tools/reference/bt3_script.py` plays a
scripted two-pad fight in the BT3 port headless and prints health per frame,
`--probe` adds ki, action id, stun and smash charge through gdb:
test a BT3 rule there before copying it, code reading alone was wrong once;
`tools/reference/ghr_script.py` does the same for God Hand through
Rearmed's headless test mode, from an F5 save state);
`docs/gameplay_roadmap.md` is the staged plan that follows (proposal). Describe mechanics in our own words; never copy decomp code.

## Known gaps

Music: Linux and web so far (no Windows library: `Music` is a no-op
there). Web song workers lose network/storage APIs but are not a true
sandbox like `JsRuntime` (dynamic `import()` still works). Synths and synthesized drums
only (sample names warn; editor widgets like `slider()` aren't there);
the synth approximates Strudel's sound, it is not its audio engine.
Eiffel Tower, Giza, Taj Mahal, Beach Bar and Cristo Redentor went
through the music pipeline; the other tracks predate it. Every stage
track (the match theme too) reacts to the fight's big moments
(docs/music_hooks.md), checked note by note through a scripted match
render, not yet by ear in a real match.

Online 1v1, co-op and team versus / couch + online (milestones 2, 3, 5)
are implemented and tested headless, but not yet play-tested
Linux↔Windows over a real WAN; drop-in / reconnect is milestone 4
(SPEC_ONLINE.md §15). Headless tests
see real gamepads plugged into the machine (net_results_test swallows
real input events for that reason). Touch controls (web, `docs/touch_controls.md`) are tested headless only,
not yet on a real phone. The CPU only knows the moveset roles in `CharacterDef`
(string, heavies, supers), not character-specific tricks.
