# Play-test log

The tests check rules. Only playing checks feel. Each file here is one
play-test session for one change. `/playtest` writes the checklist,
you play and write notes, and `/playtest ingest` turns the notes into tests,
tuning or roadmap items. Then the next session re-checks them.

One file per session (`<yyyy-mm-dd>-<slug>.md`), not one shared log, so
branches that each add a session never conflict at merge time.

## A session file

```markdown
# <Feature> (<yyyy-mm-dd>)

Branch `worktree-foo` @ abc1234. Launch: `godot --path <worktree>`, then
Play → Versus tab → you: Brawler, CPU 4: Titan → Stage: Beach Bar.
Screenshots: `builds/playtest/foo/` (in that worktree, not committed).

## Try
- [ ] Back-dash out of a blocked jab: you're out before the counter lands,
      and it reads as a hop, not a slide.
- [ ] ...

## Not verified by the agent
- How the new whoosh sounds (rendered, never listened to).

## Notes
- feel: back-dash feels floaty, too long in the air (replay: last_1)
- bug: CPU stuck walking into the wall on Giza (replay: last_2)
- tune: heavy kick too slow to be worth it
- idea: a taunt that refills a sliver of ki
- ok: the hop reads well now
```

**Try** is what to do and what you should see or feel, one item each. Tick
it (`[x]`) when it holds, or leave it and write a note.

**Notes** are yours, one line each, starting with a kind:

| kind    | meaning                                  | ingest turns it into                              |
|---------|------------------------------------------|---------------------------------------------------|
| `bug`   | it does something wrong                  | a failing test scene, then the fix                |
| `feel`  | it works but feels off                   | a concrete hypothesis and a tuning/anim change, with numbers before/after |
| `tune`  | a number is wrong (too slow, too strong) | a tuning / MoveData change via the generators, matchup_sim before/after |
| `idea`  | something new                            | a line in `docs/gameplay_roadmap.md` (not built)  |
| `ok`    | it's good, keep it                       | nothing; it's a guard against "fixing" it later   |

`(replay: last_N)` points at `user://replays/last_N.ghr`. Every match is
kept there, newest is `last_1`, and only the last 10 are kept
(`Tuning.net.replay_keep_count`). So write notes before playing many more
matches, or use "Save replay" on the results screen
(`user://replays/saved/`, then write `replay: saved/<file>`). Notes can also go straight into chat:
`/playtest ingest feel: back-dash floaty (last_1)`.

`ingest` appends the outcome to each note line, e.g.
`→ fixed 1a2b3c4 (tests/dash_test)`, `→ tuned 5d6e7f8`, `→ roadmap`,
`→ asked: ...`. A note without `→` is still open.
