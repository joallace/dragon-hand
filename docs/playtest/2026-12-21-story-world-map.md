# Story world map, the globe (2026-12-21)

Branch `worktree-story-world-map` @ 535b02f. Launch:
`godot --path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/story-world-map`,
then Story → pick a fighter → Start Run (a saved run on another build is
dropped with a notice: the save format changed). The globe opens at San
Francisco harbour; Go walks to Cancún (Beach Bar). To reach the first fork,
win the Cancún stage, then go to Havana market. Screenshot: `builds/playtest/story-world-map/menu_story.png`
(in that worktree, not committed).

## Try
- [ ] The globe reads as Earth at a glance: the Americas, Africa, Europe in
      the right places, Cancún / New York / Rio / Paris / Agra / the Great
      Wall labels sitting on their countries (the land mask is hand-drawn
      and coarse: 2.5° facets).
- [ ] Press Go: the miniature walks the dotted arc to the next node (3 m/s
      on a 10 m globe: San Francisco → Cancún about 2 s, the Atlantic
      crossings about 4-5 s), legs stepping in time, turning to face the
      arc, landing on the plinth; the panel's buttons come back when it
      arrives. Does the walk feel too slow or too fast?
- [ ] The camera follows it around the globe, north up, the miniature to the
      right of the panel; no swing or lurch at the start / end of a walk.
- [ ] At Havana market (a fork): two Go buttons, each naming its general;
      focusing one rings that node; the two fights ahead (New York, Rio)
      show their generals as dark silhouettes. Pick Rio: the stage plays on
      Cristo Redentor against that general.
- [ ] Cape Verde fishing village (give node): Give 25 G takes 25 gold and
      the "Given back so far" total rises; the button greys out at 0 gold.
- [ ] Shop only opens on the shop nodes (Havana, Marrakesh, Istanbul, Siwa),
      not on a fight or a give node.
- [ ] Main Menu mid-map, then Story again: the run comes back on the same
      node, the path walked so far gold.
- [ ] Upright window (or a phone-shaped window): the panel sits along the
      bottom half, the globe above it; turning the window mid-walk lands the
      miniature and frees the panel.
- [ ] Still holds: Fight / Retry after a spent continue, Abandon (asks
      first), the shop panel and Done back to the map.

## Not verified by the agent
- How the walk feels (speed, the turn at the start of an arc) and whether
  the camera follow is comfortable; seen only as stills.
- The generals' silhouettes: `preview_tint` darkens the body colour; the
  generals' own palette parts (gold, horns) may still show colour.
- Label overlap where nodes are close (Siwa oasis camp / Dragon Clan HQ at
  Giza overlap a little).
- The web (Compatibility) renderer and touch: the globe uses vertex colours
  and an unshaded dot material; not checked in WebGL.
- Gamepad / keyboard focus moving between the action list and the
  Abandon / Main Menu row.
- Online: the MAP phase (SPEC_story §12) isn't built; story is offline only.

## Notes
