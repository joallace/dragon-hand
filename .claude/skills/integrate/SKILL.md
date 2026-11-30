---
name: integrate
description: Before the user merges work into main - list branches not yet merged (age, worktree, live job), trial-merge each against main without touching any checkout, flag conflicts, branches that conflict with each other, and files/doc sections a merge would lose; audit merge commits for lost docs; offer to remove worktrees and branches already merged. Use when the user asks what is left to merge, wants to merge or clean up branches/worktrees, or after a hand merge.
argument-hint: "[report | check <merge-commit>... | cleanup | build <branch>...]"
disable-model-invocation: true
---

# /integrate

The user merges branches into local `main` by hand and pushes themselves.
This skill gives them the facts first and checks merges afterwards.
Without it, branches sat unmerged for weeks, merged worktrees piled up on
disk, and a hand merge (`8c682a4 Merge de documentos`) dropped the God Hand
research docs. Root CLAUDE.md rules still apply. You never push and never
commit or merge on `main`. You never `--force` a removal, never `git branch
-D`, and never `reset --hard`.

Helper: `.claude/skills/integrate/integrate.sh` (read-only; `help` lists
subcommands; exit 1 = something flagged, not a failure). Run it from your
current directory as a plain command. Never `cd` to the repo root first: the
worktree guard refuses that.

Arguments: `$ARGUMENTS` (empty = `report`).

## report (default)

1. Run `.claude/skills/integrate/integrate.sh report`. It takes a few
   seconds and prints, for every branch not merged into `main`, newest
   first:
   - its age, commits ahead/behind, last 3 subjects;
   - its worktree, uncommitted files and any **LIVE JOB**;
   - a trial merge into `main`: clean, or the conflicting files;
   - an audit of that merge result (LOST FILE / DROPPED / LOST HEADING /
     ONE-SIDED, see `check`);
   - docs the branch deletes.

   Then it lists clean branches that **conflict once another is merged
   first**: merge order matters for those, or they share a registry such as
   `arena_catalog.gd` / `tuning_db.gd`.
2. Summarise for the user. Don't paste the raw output; group it:
   - **Ready**: clean, no flags. Give one line each on what it is (from the
     commit subject), plus the suggested merge order. Branches that conflict
     with each other go one after another, with the conflict named, e.g.
     "the 4 arena branches all add to `arena_catalog.gd`: merge one, then
     the others need a small resolve".
   - **Conflicts with main**: the files, and whether it's a docs-only
     conflict (CLAUDE.md is the usual one) or code. If a branch is far behind
     (`-40` or more), say so, and say if its work may be stale or superseded:
     check whether main already has something similar (`git log main
     --grep`).
   - **Needs a look**: uncommitted files in its worktree (work never
     committed: name the files with `git -C <wt> status --short`), a live
     job, deleted docs, audit flags.
   - **origin/main**: if local main is ahead, those commits are unpushed. The
     user may still be testing them; mention it, don't act on it.
3. Offer the next step, without doing it: `build` for the ready ones, or
   the exact commands the user would run (`git merge --no-ff <branch>` on
   main, then `integrate.sh check HEAD`).

## check <merge-commit>...

Audits merge commits already made (default to `HEAD` on main if the user
just merged by hand, or to a range: list them with `git log --merges
--format=%h -n 20 main`). For each one it reports:

- `LOST FILE`: a file that a parent has and didn't delete is gone from the
  result.
- `DROPPED`: only one parent changed the file, yet the result is still the
  merge base's version. A hand resolution threw that change away (any file
  type).
- `LOST HEADING`: a markdown heading that should have survived the merge
  is missing.
- `ONE-SIDED`: both parents changed a `.md` file and the result equals one
  of them, so the other side's edits are gone wholesale.

On a flag, show the user what was lost (`git diff <merge> <merge>^2 --
<path>` or `^1`). Offer the fix as a new commit on a worktree branch that
restores the lost part. Don't fix it on main. Against this repo's 41 past
merges it flags only `8c682a4`, the five docs that `c103305` later
restored.

## cleanup

1. Run `.claude/skills/integrate/integrate.sh cleanup`. It lists branches
   merged into `main` or `origin/main`, each tagged:
   - `[removable]`, with its size and which base holds it;
   - `[no worktree]`: branch only;
   - `[directory gone]`: needs `git worktree prune`;
   - `[skip: ...]` for:
     - uncommitted changes, or `git status` failing (`?`);
     - a live job, or job state unknown when jq is missing;
     - a worktree whose branch was never committed to (it may be starting,
       or hold uncommitted work: "merged" only because it has nothing of
       its own);
     - the current/main checkout.
2. Show the user a compact table: how many are removable and the disk
   space freed. Then ask **once** with AskUserQuestion: remove all
   removable, pick some, or none. Skipped ones are never offered. For
   uncommitted ones, show `git -C <wt> status --short` and let the user
   decide another time. The changes might be unsaved work (`stage-music`,
   `props-spike` had some).
3. Run the approved commands exactly as printed, **one per Bash call**: `git
   worktree remove <path>`, then `git branch -d <branch>`. `-d` only accepts
   a branch merged into your current HEAD (or its upstream). A worktree from
   `origin/main` refuses branches that are merged only into local `main`
   ("merged into main" without origin/main in the listing). Leave those in
   the report, with the command for the user to run on main. On any other
   refusal (untracked files), report it and move on. Never
   escalate to `--force` / `-D`. Run `git worktree prune` once at the end if
   any directory was gone.
4. Report what was removed, what was refused and why, and the space freed.

## build <branch>... (optional, only when the user asks)

Builds an integration branch the user can fast-forward main to. You do the
conflict resolution, and they keep the final merge.

1. Create the worktree from local `main`, which is what's being merged
   into, so this is the "when asked" exception to the `origin/main` rule.
   Run `git worktree add <main checkout>/.claude/worktrees/integrate-<yyyymmdd>
   -b integrate-<yyyymmdd> main`, using the **absolute** path of the main
   checkout (first line of `git worktree list`). A relative path from inside
   another worktree would nest it there. Then `EnterWorktree` with that
   `path`. (Don't
   create it some other way and then `reset --hard`: auto mode denies
   that.)
2. Merge the branches in the order from `report`. Use one `git merge --no-ff
   <branch>` per call. Resolve conflicts with the Edit tool, keeping both
   sides' intent. For registries (catalog, tuning_db, CLAUDE.md lists),
   that means keeping every entry. After each merge commit, run
   `integrate.sh check HEAD` and fix any flag before the next merge.
3. Generated files that conflict (`data/moves/*.tres`, tuning `.tres`,
   models): resolve the generator source, then rerun the generator (root
   CLAUDE.md), and don't hand-merge the output.
4. Run `tests/run_all.sh` (it imports first). For branches that touch sim
   code, also run the sim checks root CLAUDE.md names (determinism lint,
   rollback, net_bench). Report failures; don't paper over them.
5. Report in the evidence format: worktree, branch, commit, which branches
   are in and in what order, each conflict and how it was resolved, the
   check and test output. Give the user the command: on main, `git merge
   --ff-only integrate-<date>`. Then offer `cleanup`.
