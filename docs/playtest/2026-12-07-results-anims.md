# Results screen victory / defeat animations (2026-12-07)

Branch `worktree-results-anims` @ 81f6ba8. Launch: `godot --path
/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/walk-anims`, then
Play → Versus tab → you: Titan, CPU: Sprite → Options: Rounds to win 1,
CPU level 1 → any stage; win the round. Then lose one (let the CPU hit
you), then Co-op tab with a CPU ally, Run: Waves, Waves 1.
Screenshots: `builds/playtest/results-anims/` (in that worktree, not
committed): `results_<versus|teams|coop|wipe>_<0.5|1.4|3.5>.png` (seconds
after the screen opens), and `<track>_front34.png` strips of each track's
raw poses (no springs).

## Try
- [ ] Win as each character (Brawler, Titan, Bulk, Sprite): ~0.35 s after
      the screen opens your fighter plays its own victory once (2 s) and
      holds the last pose, breathing. Brawler: crouch, fist up, two
      pumps. Titan: slow fist, clench, arms crossed. Bulk: both arms up,
      shaking, roar. Sprite: spinning hop, cheer with a leg kicked back,
      waves.
- [ ] The loser (and both fighters in a draw, everyone in a wiped co-op
      run): reels back, knees buckle, kneels, falls onto the hands, pounds
      the floor once, stays head down. Watch the way down: knees and boots
      never dip through the floor, nothing pops.
- [ ] Versus 1v1: the two fighters stand above the score line, each over
      their own name in it, turned slightly toward each other, in their
      slot colour.
- [ ] 2v2 (Versus tab, 4 slots, teams): fighters in the order the score
      line names them (team by team), the whole winning team celebrates.
- [ ] Co-op (cleared and wiped): each player's fighter stands in the stats
      card right above their own stats column; the table still shows every
      row without a scrollbar with 2-3 players.
- [ ] Readability at a glance: from the couch, is it clear who won before
      reading the headline? Are the co-op fighters (smaller, ~1/5 of the
      screen tall) big enough, especially kneeling?
- [ ] Sound: as the fighters start, a rising "ta-DAAA" when someone won,
      a sinking, wobbling "wah-wahhh" on a draw or a wiped run; it reads
      over the menu music (+3 / +2 dB in sfx.tres) without drowning it.
- [ ] Sound on the beats: whooshes as arms swing up, Bulk's stomp, Sprite's
      hop and landing; the defeat's knees thud, hands slap, fist pounds.
      Each lands on its motion, not early or late; two losers' thuds sound
      as one, not doubled.
- [ ] Still holds: Rematch / Change Setup / Main Menu keep focus and react
      at once (the animation never blocks input); online results (rematch
      votes, opponent left) still lay out with the fighters on screen.

## Not verified by the agent
- Motion feel and timing in the real game: the tracks were checked as
  strips and three screenshots per screen, plus a headless test that the
  live defeat never sinks into the floor; nobody watched them play at
  speed.
- The web renderer (Compatibility) and web frame time with 2-4 extra
  preview fighters on the results screen.
- Online co-op with 4 players: the lineup shrinks to its minimum (100 px)
  and the stats table shows 2 rows plus a scrollbar at 1152x648; that
  trade-off was not tried on a real screen.
- The sounds were rendered and checked by pitch contour (victory rises
  ~a fifth, defeat drops ~a third then slides) but never listened to; the
  volume offsets are a guess from RMS.

## Notes
