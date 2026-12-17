# Rematch / Restart in place (2026-12-17)

Branch `worktree-rematch-in-place` @ 9ab2e79. Launch:
`godot --path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/rematch-in-place`,
then Play → Versus tab → you: any character, CPU 7: any → Stage: Cristo
Redentor (the slowest stage to load: the difference shows most there).
Rounds to win 1 and a 20 s timer end matches fastest. Co-op items: Play →
Co-op tab, you + CPU ally, default horde.
No screenshots: the agent's machine had no display.

What changed: offline Restart (pause menu), Rematch (versus results) and
Retry (co-op results) no longer go through the loading curtain. The same
match restarts at its first round's intro, from black fading out over
0.4 s (`Tuning.loading.restart_fade_sec`). Online rematch is unchanged.

## Try
- [ ] Finish a match, press Rematch: black, then the fade over "ROUND 1"
      with no loading screen (it took ~1.7 s on web before; ~30 ms of work
      now). The fade reads as a cut back to the start, not a glitch.
- [ ] After the Rematch: nothing of the match before is left: no "P1 WINS"
      banner, no combo counter, no hit sparks, afterimages or a fading ki
      blast, no camera shake, no ki-charge sound, win pips empty, both
      health and ki bars full, timer back at the start.
- [ ] Cameras start framed on the fighters (snapped at their spawn spots),
      not swinging over from where the last match ended.
- [ ] Mid-fight, pause → Restart Match: the menu closes, the match is back
      at its round intro with the same stage on screen (no curtain), and
      the press that chose Restart doesn't make your fighter attack once
      the fight starts.
- [ ] The fighters' shading after Rematch looks like it did in the first
      match (not brighter or flatter): the stage light correction is put
      back when the match returns from behind the results screen.
- [ ] Music: the stage's song starts again from its beginning after
      Rematch (results play the menu track); after pause → Restart it keeps
      playing and the round start cue lands.
- [ ] Co-op: let the horde wipe you (or clear it), Retry: the horde comes
      back at full size, "WIPED OUT" / "STAGE CLEAR" is gone, and the next
      results' stats count only the new run (KOs, damage, time).
- [ ] Still holds: Change Setup and Main Menu from the results, and pause
      → Change Setup / Quit, go where they did; a new match from the lobby
      still loads through the curtain. Save replay on the results after a
      Rematch keeps the second match (`replay_hash` plays it back).

## Not verified by the agent
- How the 0.4 s fade from black looks, and whether it wants a fade-out
  before it too (now: instant black on the press).
- Sound and music after a restart (never listened to).
- The web build: in-place restart was only measured natively headless
  (~30 ms to the first tick on Cristo); run
  `HEADLESS=1 tools/web_probe.sh mode=load rematch=2 arena=cristo_redentor frames=300`
  on a machine with a display and read the "rematch N: in place" lines.
- Touch controls after a Rematch (the overlay leaves and re-enters the
  tree): still drawn, laid out and answering, on a phone.
- Split-screen (2-4 local players) after a Rematch.
- Online rematch is unchanged (still a full load): not re-checked.

## Notes
