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
  changes the tests can't see: look at captures yourself (`tools/CLAUDE.md`)
  and say in the report what was not verified. No checklists or session
  files: the user tests and gives notes directly; no further notes means
  they are satisfied (`docs/playtest/` is history, don't add to it).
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
  pass"), commit hashes, and follow-ups noticed but left out of scope.
- **Every session's final report includes this block**, filled in, with
  exactly these three lines (subagents give it to their caller):

  ```
  Branch:  worktree-<name>
  Commits: <n>
  Run:     godot --path /home/<user>/.../.claude/worktrees/<name>
  ```

  `Commits` is what the task added to the branch (`git rev-list --count
  origin/main..HEAD` when it started from `origin/main`). `Run` takes the
  absolute path (`git rev-parse --show-toplevel`), never a relative one, `~`
  or a placeholder, so it works pasted from any directory; append the scene
  and its args if the change is seen in a specific one. Import the worktree
  before reporting (see above) so the command works right away. No worktree
  or no commits: still give the block, with the current branch, `0` and the
  checkout's absolute path.
- **Plan before cross-cutting changes** (sim + net, save_state shape, a new
  spawnable type, protocol): read the relevant section of
  `docs/SPEC_coop_and_teams.md` / `docs/SPEC_online.md` / `docs/SPEC_story.md`
  first and ask when the intent is ambiguous instead of guessing.
- **Independent review** for non-trivial diffs before the final commit:
  `/code-review` or a subagent that didn't write the code, against the spec
  it was built from; fix correctness findings, skip style. Run that subagent
  with `model: sonnet` for UI, docs, tooling and presentation-only diffs;
  keep the session's model for sim, net, `save_state` or rollback.
- **Keep this file lean:** only cross-cutting rules here; what one area
  needs goes in that folder's `CLAUDE.md` (loaded when you work there).
  When the user corrects the same thing twice, add a line; a rule that must
  never break belongs in `.claude/settings.json` (deny rule / hook) instead.

## Layout

Each area's details live in its own `CLAUDE.md`, read it before working there.
`docs/` has specs, references and roadmaps; `docs/export.md` covers builds.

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
  hand-edit the .wav files; rerun the script, then `--import`. Exception: the
  ringside crowd (`crowd_*.wav`) is synthesized voices, edited in `RECIPES`
  of `tools/generate_crowd_sfx.gd`; so is the power choir
  (`tools/generate_choir_sfx.gd`) and the songs' choir
  (`tools/generate_choir_samples.gd`).
- Generated assets are never hand-edited: fighter models come from
  `tools/blender/build_fighter.py` (`gameplay/CLAUDE.md`).
- Gameplay runs only in `sim_tick` (never `_process`/`_physics_process`), must
  be deterministic, and every sim variable must round-trip through
  `save_state`/`load_state` (rollback netcode).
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

Before writing a sim, benchmark, probe or screenshot script, read
`tools/CLAUDE.md`: one probably exists. Songs: `docs/music/style.md` (fight
first, stage colour second) and `docs/music/pipeline.md`.

## Design references

`docs/bt3_reference.md` and `docs/god_hand_reference.md` hold mechanics and
numbers from the two games' decompilations, converted to 60 Hz, with ideas
for steering toward each; `docs/reference_mechanics.md` compares them with
ours. `docs/bt3_sauce.md` / `docs/god_hand_sauce.md` explain why they feel
good; `docs/gameplay_roadmap.md` is the staged plan that follows (proposal).
Before copying a BT3 rule, test it with `tools/reference/bt3_script.py`: code
reading alone was wrong once (scripts for both games:
`tools/reference/CLAUDE.md`). Describe mechanics in our own words; never copy
decomp code.

## Known gaps

Online 1v1, co-op and team versus / couch + online (milestones 2, 3, 5)
are implemented and tested headless, but not yet play-tested
Linux↔Windows over a real WAN; drop-in / reconnect is milestone 4
(`docs/SPEC_online.md` §15). Headless tests
run outside `run_all.sh` see real gamepads plugged into the machine (net_results_test swallows
real input events for that reason). Touch controls (web, `docs/touch_controls.md`) are tested headless only,
not yet on a real phone. The CPU only knows the moveset roles in `CharacterDef`
(string, heavies, supers), not character-specific tricks.
