# Times Square traffic (2026-12-08)

Branch `worktree-beach-cars` (on top of the Beach Bar traffic, 33d5ab8).
Launch: `godot --path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/beach-cars`,
then Play → Versus tab → you vs a CPU → Stage: Times Square. Look left and
right from the ring at the two avenues.
Screenshots: `builds/playtest/times-square-traffic/forward/` and
`.../compat/` (web renderer), in that worktree, not committed.

## Try
- [ ] Both avenues flow toward the tower with the ball (-Z), taxis, cars
      and buses at 6-10 m/s (20-35 km/h), one speed per lane: nobody drives
      into the car ahead.
- [ ] Headlights at the front, red tail lights at the back, taxi roof signs
      on top: they ride with their car, never lag or float beside it.
- [ ] Look down an avenue to the end of the canyon (both ends): cars drive
      into the closing buildings and come out of the far ones, no pop.
- [ ] The cross streets: cars wait at the red light, short of the avenues;
      the avenue signals now show green (and the walk sign don't-walk).
- [ ] Web build: frame time unchanged (202 vehicles + their lights in 5
      draw calls, moved on the GPU), taxis read as taxis.
- [ ] Still holds: the facades and screens got a new random arrangement
      (the jam used to share their RNG); check you're happy with it and with
      the new stage-picker thumbnail.

## Not verified by the agent
- Motion itself: the captures are stills.
- Whether the flowing traffic distracts from the fight more than the jam did.
- Web build frame time (only the desktop Compatibility renderer was rendered).

## Notes
