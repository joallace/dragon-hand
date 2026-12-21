# Story flow polish (2026-12-21)

Branch `worktree-story-flow-polish`. Launch:
`godot --path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/story-flow-polish`,
then Story (Abandon a saved run first to see the opening). Screenshots:
`builds/playtest/story-flow/` in that worktree (not committed).

## Try
- [ ] Start Run (the button, and accept on the portrait strip): its own
      rising sound, clearly bigger than the other buttons'. Too loud, too long?
- [ ] The opening: the globe swings in from far off onto Cancún (2.8 s), then
      the panel slides in with Fight focused. Any press or click skips it.
- [ ] Spin the globe with the mouse, the right stick, a finger: the ground
      follows the pointer, a flick carries on and slows down, the poles stop
      it. Moving the cursor to another button brings the view back.
- [ ] Walk an exit (Go): legs step on the ground, no flung or snapping legs,
      and the feet settle on arrival. Try a long arc (Havana to Rio).
- [ ] The card: moving between two Go buttons swaps the stage picture; the
      health bar, coin and portrait read at a glance.
- [ ] Gold is a coin and a number in the shop (held, and each row's price) and
      beside the health bar in a stage, popping as coins are picked up.
- [ ] Globe labels never overlap each other or the fighter, on every stop and
      while spinning; they slide / fade without flicker. A crowded one hides.
- [ ] At a fight the fighter and the general stand on opposite sides of the
      plinth, facing each other; walking in, the fighter stops on the near
      side and turns to the general. Far enough apart
      (`story_map_face_off_gap`)? Look at Cancún, Paris and the HQ.
- [ ] Upright window: the same card along the bottom.

## Not verified by the agent
- How the sound sounds, and how the opening, the spin and the walk feel in
  motion (seen as stills; the walk's feet are measured by story_map_test).
- A real right stick, a real touch screen, the web (WebGL) build.

## Notes
