# Stage select strip (2026-12-10)

Branch `worktree-stage-select-scroll-cues`. Launch: `godot --path
.claude/worktrees/stage-select-scroll-cues`, then Play → Versus → everyone
ready → the stage select. Screenshots: `builds/playtest/stage-strip/` (in
that worktree, not committed): first card, a middle card, Random (last),
pixel look.

The old picker showed one row of 5 cards and hid the rest on a second row.
Now every stage sits in one sideways strip that scrolls to keep the focused
card centred; cards past an edge are cut off under a fade, a bobbing gold
chevron points that way, and pips under the strip count the stages.

## Try
- [ ] First look at the screen: it is obvious there are more stages than
      the ones fully shown (cut-off card + right chevron + pips).
- [ ] Hold right through the whole list: the strip glides (no jump, no
      lag behind fast presses), the focused card stays near the middle,
      the left chevron appears once the first card scrolls away and the
      right one disappears on Random.
- [ ] Right on Random wraps to Stone Ring: the strip glides back to the
      start (a long sweep: does it read well or feel like a lurch?).
- [ ] Up / down do nothing (one strip now); left / right are the only way.
- [ ] Mouse: click a cut-off card (focuses it, scrolls it in), click a
      chevron (focuses the next card that way), click the focused card
      again (confirms).
- [ ] Chevron bob: noticeable but not distracting.
- [ ] Pixel look (Settings > Graphics > pixel size 2+): chevrons stepped,
      pips square, nothing smooth-edged.
- [ ] Other window sizes / UI scale: the strip, pips and hint still fit.

## Not verified by the agent
- The glide and bob in motion (only still screenshots were taken).
- Mouse-wheel over the strip: it scrolls the strip freely; the next cursor
  move re-centres it.
- Online guest view (host moves the cursor) beyond the existing tests.

## Notes
