# Lobby layout + portrait picker (2026-12-02)

Branch `worktree-lobby-overflow` @ dd6f508. Launch: `godot --path
/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/lobby-overflow`,
then Play → lobby (Versus tab). Join with a pad (START) and the keyboard
(ENTER), seat a CPU with X, then switch to Co-op with RB / E.
Screenshots: `builds/playtest/lobby-overflow/{before,after,portraits}/` (in
that worktree, not committed; `tools/lobby_shot.tscn` remakes them).

## Try
- [ ] Window at 1152x648 (the base size), Versus with 3 players + a CPU:
      every card ends above the bottom hint line, and nothing is cut off at
      the bottom (before: the cards ran ~320 px off-screen).
- [ ] The portraits read at a glance: you can tell Brawler / Titan / Bulk /
      Sprite apart at 44 px. The picked one is framed in your colour and lit,
      the rest dimmed. Left / right on the fighter row moves the frame, and
      the frame gets 1 px thicker while your cursor is on that row.
- [ ] A CPU's / the co-op ally's card: X onto it, down to its fighter. The
      frame moves with left / right in the CPU card.
- [ ] Top bar: "Local", the rules line, then {Options} Options / Room code /
      Direct IP, all on one line. Co-op Waves + Endless + Friendly fire
      (the longest rules) stays whole, without "…". Click each button: they
      still work.
- [ ] Host a room (Room code): "Hosting - Room code: XXXXXX" and the rules
      share the bar, the code stays readable, and Copy appears.
- [ ] The tighter card text (trimmed line spacing) is still readable, and no
      descenders (g, y, p) touch the line below. Stats sit in two columns
      (POWER | SPEED ...).
- [ ] Still holds: all ready → "GET READY... N" appears under the cards
      (the cards shrink by that line for the countdown), then the stage
      picker. Options overlay (Y / TAB) unchanged.

## Not verified by the agent
- Readability of the 44-48 px portraits on a real screen / TV distance,
  and whether the guard-pose framing (fists by the face) reads well. Seen
  only in captures.
- How the cards look when they shrink for the countdown line (layout test
  checks the fit, not the look).
- The web renderer (gl_compatibility) and the WASM build: not captured.
- Online as a guest (rules read-only, Leave button) and at other window
  sizes and UI scales than 1152x648 / 1600x648.
- Mouse hover / pressed look of the new small bar buttons.

## Notes
