# Sprite's own specials (2026-12-26)

Branch `worktree-sprite-specials`, stacked on `worktree-bulk-specials`.
Worktree: `/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/sprite-specials`.
Kit: `docs/roster_kits.md`.

Launch, fastest first:
- Moves on its own body:
  `godot --path <worktree> res://tools/anim_viewer.tscn -- char=sprite anim=move:pinball`
  (also blink_barrage, blink_barrage_drop, fireflies, ki_blast; the viewer
  doesn't move the body).
- In a match: `godot --path <worktree>` → Play → Versus → you: Sprite,
  CPU 5: Brawler → any stage. Then swap sides, to feel the answers. This
  build has Bulk's kit too.

No screenshots: `tools/offscreen.sh` crashes on this machine at the moment
(`kwin_wayland` aborts, on the base commit too). The new poses were only
checked as flat side / front outlines of its body.

## Try
- [ ] Pinball (special + forward): three dives through the foe, 10 frames
      each. Can you follow it on screen, or does the camera swing too much
      as it changes sides?
- [ ] Guard or sway the first pass: it stops there, open for 28 frames. Is
      that enough time to punish?
- [ ] Fireflies (special, stick neutral): five orbs fan out and home in for
      about 4 seconds. Attack behind them. As the foe: does running or
      shooting them down feel possible, or is it just annoying?
- [ ] Blink barrage (special + back, 5 bars): gone, four strikes from behind,
      then a heel drop that bounces them. Can you tell where Sprite is?
- [ ] As the foe, dodge the first strike (it comes 7 frames after Sprite
      reappears behind you): nothing follows. Is that readable?
- [ ] Twin darts (ki blast): two small shots that curve in from the sides.
      They cost what one blast did.
- [ ] Its hits: small flash with yellow glints, a bright snap on heavies.
      Is it recognisable next to the Brawler's?
- [ ] Still holds: the other fighters look and sound as before, Bulk's green
      rings included.

## Not verified by the agent
- Any sound: `hit_star` was rendered, never listened to.
- Anything in motion or in colour, and how the camera takes three
  pass-throughs and four blinks in a row.
- The web renderer (each heavy adds six glints), gamepad feel, online.
- Balance against people. The CPU runs into Fireflies instead of answering
  them (known gap, `docs/roster_kits.md`), so CPU matches flatter Sprite: play
  this one against a person if you can.

## Notes
