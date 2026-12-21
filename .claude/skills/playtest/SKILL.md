---
name: playtest
description: Close the play-test loop for a feel/visual/audio/gameplay change - capture screenshots or numbers with the project's preview tools, write a play-test session file (docs/playtest/) saying exactly what to try and what to feel for, launch the game for the user; with `ingest`, turn the user's play notes into failing tests, tuning changes or roadmap items. Use at the end of any change the tests can't judge (how it looks, sounds or feels), or when the user reports play-test notes.
argument-hint: "[ingest [notes...] | <branch or feature>]"
---

# /playtest

Tests check rules, not feel. Sessions used to end at "tests pass, not
play-tested", and the user's feel complaints came back weeks later as
broad prompts. This skill makes the hand-off explicit: you say exactly what
to try, the user plays and writes notes, and the next run turns the notes
into tests or tuning. Session file format and note kinds:
`docs/playtest/README.md` (read it first). Root CLAUDE.md workflow rules
apply: worktree, Edit tool, no push.

Arguments: `$ARGUMENTS`
- empty or a branch/feature name → **prepare** a session for that change
  (default: the current worktree's branch);
- `ingest [notes]` → **ingest** notes (from the arguments, else from open
  session files).

## Prepare

Run it in the worktree of the change, after its tests pass. It goes as the
last step of a feature, before the final report.

1. **What changed, for a player.** `git log --oneline origin/main..HEAD` and
   `git diff --stat origin/main...HEAD`. List only player-visible effects:
   moves, timings, animation, stage, VFX, SFX, music, CPU behaviour, menus.
   If nothing is player-visible (refactor, tooling, docs), say so and stop:
   no session needed.
2. **Capture what you can see without the user.** Pick the tools from this
   table that fit. Commands, flags and caveats are in `tools/CLAUDE.md`.
   Always use `timeout`. A fresh worktree needs `timeout 180 godot
   --headless --import` once. Run window tools through `tools/offscreen.sh
   -m <tool> key=value... out=<dir>` (no window on the user's desktop, no
   hangs; look at its `sheet.png` first). Write the output to `builds/playtest/<slug>/`
   (gitignored) in the worktree.

   | change                      | capture                                                        |
   |-----------------------------|----------------------------------------------------------------|
   | stage / arena               | `arena_preview` (spots + `match=1`), both renderers if web matters |
   | animation / pose / model    | `anim_viewer ... shot=`, `pose_sheet`, `pose_fit` contact numbers |
   | VFX                         | `vfx_preview out= only=`                                       |
   | move frame data / damage    | `frame_data_sheet char=` before and after (diff the md)        |
   | balance / CPU               | `matchup_sim` (≥50 rounds per pairing; mirror = noise floor)   |
   | hitches / perf              | `frame_probe mode=fight` (and `mode=events` for new effects)   |
   | music                       | `music_render` peak/RMS/voices (you still can't hear it)       |
   | SFX                         | `generate_sfx` output exists; you can't hear it either         |

   **Before vs after:** when the change alters something that already
   existed (not new content), capture the same shot on the base too. Use
   `git worktree add --detach <main checkout>/.claude/worktrees/<slug>-base
   origin/main` with the **absolute** main-checkout path (first line of `git
   worktree list`); a relative path would nest it inside your worktree.
   Import, run the same command, then `git worktree remove` it (it's yours)
   before you finish.
   Look at the images yourself (Read) and note what you see. Don't just
   save them.
3. **Write the session file** `docs/playtest/<yyyy-mm-dd>-<slug>.md` in the
   README format, with these parts:
   - **Header**: the branch and short hash.
   - **Launch line**: `godot --path <absolute worktree path>` plus the exact
     menu path to reach the change (Play → lobby tab → characters, CPU level
     → stage), with the setup that shows it fastest.
   - **Try**: 3-8 items. Each is one action and the observable result to
     look or feel for, with the number behind it where there is one ("jab
     is +2 on block: you can jab again before Titan's jab hits"). Order
     them by what the change most likely got wrong. Add a "still holds"
     item for anything nearby it might have broken.
   - **Not verified by the agent**: every judgment you couldn't make. That
     means sound, motion feel, readability at speed, web renderer, gamepad
     feel, and online.
   - **Re-check**: notes from older sessions that `ingest` fixed in this
     area (`grep -l "→ fixed\|→ tuned" docs/playtest/*.md`). Each becomes a
     Try item, so the user confirms the fix.
   - **Notes**: an empty section for the user.
4. **Commit** the session file on the worktree branch with the change, so it
   merges with the feature.
5. **Launch for the user** if there is a display: run `godot --path <worktree>`
   with `run_in_background` (never headless, never with `timeout`).
   Otherwise give the command.
6. **Report**: the path of the session file, a 2-3 line summary of what
   you saw in the captures (with paths), and how to send notes back: edit
   Notes in the file, or `/playtest ingest <kind>: <note> (last_N)`. Don't
   claim the feature "feels" anything; the user decides.

## Ingest

Turns notes into changes. Each note gets an outcome. Work in a fresh
worktree from `origin/main` per the root rules, or in the feature's
worktree if the user says the notes are for that branch before it merges.

1. **Collect open notes.**
   - Notes in `$ARGUMENTS` come first. Each starts with a kind; if it
     doesn't, infer the kind and say which you chose. Add them to the
     matching session file, or to a new `<date>-notes.md`.
   - Then read `docs/playtest/*.md` in the user's main checkout (first
     entry of `git worktree list`; **read only**, it's the user's
     checkout). Also read the session files in your own worktree. A note
     is open when it has no `→` on its line.
   - If the user's checkout has uncommitted edits to a session file (their
     notes), copy the notes into your worktree's copy. Tell them their
     local edit can be dropped (`git restore docs/playtest/<file>`) once
     your branch is merged, since it would otherwise conflict.
2. **Find the moment.** When a note names a replay, copy
   `~/.local/share/godot/app_userdata/Dragon Hand/replays/<last_N>.ghr` to
   `$CLAUDE_JOB_DIR/tmp` (or your own temp dir) right away, because later
   matches roll it over. `Replay.load_file` it, then call
   `ReplayPlayer.create_director(replay, parent)` in a throwaway scene and
   step the director, printing fighter states / moves per tick, to find the
   moment and the move involved. A replay only plays back against the same
   content hash (same tuning/moves). Use it to understand the situation, then
   write the regression test as a scripted scene, not as the replay.
3. **Handle each note by kind** (README table):
   - `bug`: first a test scene that reproduces it and fails, then the fix
     (root rule). Run the sim checks too if sim code changed.
   - `tune`: change the tuning `.tres` / MoveData through the generators
     (root Rules). Put the numbers before → after in the commit message.
     Run `frame_data_sheet` and, for anything that affects balance,
     `matchup_sim`.
   - `feel`: turn the note into one concrete, testable cause (e.g. "air
     time of back-dash is 22f vs God Hand's 14f, see
     `docs/god_hand_reference.md`") and change that. Check the design
     references first (`docs/*_reference.md`, `docs/*_sauce.md`). If two
     readings are equally plausible, ask **one** AskUserQuestion with both
     options and their numbers, and don't guess. Batch all such questions
     into a single call.
   - `idea`: add a line to `docs/gameplay_roadmap.md` under the fitting
     stage, or under a "Play-test ideas" list at its end. Don't build it.
   - `ok`: nothing to change. Note it in the report if a later change
     touches that area.
4. **Mark outcomes** on each note line: `→ fixed <hash> (tests/x_test)`,
   `→ tuned <hash>`, `→ roadmap`, `→ asked`, or `→ won't fix: <reason>`
   (only with the user's agreement).
5. **Close the loop.** Run **Prepare** for the changes you just made. The
   fixed and tuned notes become its Re-check items. Then report in the
   evidence format (root CLAUDE.md) with a one-line outcome per note.
