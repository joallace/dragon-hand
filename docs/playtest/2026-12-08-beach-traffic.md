# Beach Bar traffic (2026-12-08)

Branch `worktree-beach-cars` (from local `main` @ b3f7002). Launch:
`godot --path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/beach-cars`,
then Play → Versus tab → you vs a CPU → Stage: Beach Bar. Stand on the bar's
side of the rope and look past the bar, inland.
Screenshots: `builds/playtest/beach-traffic/forward/` and `.../compat/`
(web renderer), in that worktree, not committed.

## Try
- [ ] Look past the bar at the avenue: cars and the odd bus (yellow or blue)
      drive both ways, on the right like in Brazil: facing the bar, the
      near lanes head to your left, the far lanes to your right, 8-14 m/s
      (30-50 km/h).
- [ ] Watch a car along the bay's curve: it turns with the road, never
      slides sideways or drives off the asphalt.
- [ ] Facing the bar, look far right (the headland) and far left (the
      city horizon): no car pops in or out where the loop wraps (they
      shrink to nothing in the last 30 m, ~480 m away, or inside the hill).
- [ ] Lane paint: white edge lines, dashed lane lines, a double yellow
      centre line; it should not shimmer or crawl when the camera moves.
- [ ] Web build (`tools/web_tools.sh` or an export): the cars aren't blown
      out to pure white and the stage's frame time is unchanged (all 73
      vehicles are one draw call each for cars and buses, moved on the GPU).
- [ ] Still holds: the bar, palms, tables and towers look as before.

## Not verified by the agent
- Motion itself: the captures are stills (two runs show the cars at
  different spots, so they move, but speed and smoothness are unseen).
- Whether the traffic distracts from the fight at the camera's usual angle.
- Web build frame time (only the desktop Compatibility renderer was rendered).
- No before/after capture of the road: before, it was plain dark asphalt.

## Notes
