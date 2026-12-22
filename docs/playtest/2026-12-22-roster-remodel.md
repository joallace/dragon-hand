# Titan, Bulk and Sprite remodel (2026-12-22)

Branch `worktree-roster-remodel`. Launch:
`godot --path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/roster-remodel`,
then Play → Versus tab → you: Titan, CPUs: Bulk, Sprite and Brawler → Stage: Beach Bar.

What changed: the Brawler's remodel for the rest of the roster. Same rig,
poses, hitboxes and team colours, same generic face with one brow line.

- Titan: rounded bare trunk, tiger stripes on the back, plated pauldron with
  gold studs, a strap all the way round, shin guards with a gold ridge, toes.
- Bulk: a short open vest (the hole in its back is gone) with a mountain on it,
  prayer beads, braided beard, a gut hanging over a round sash.
- Sprite: crop top with a zip and a bolt on the back, goggles with rims, longer
  scarf tails with gold ends, winged heels.

Skin edges going through the clothes, old model → new, chest straight:
Bulk 296 → 0, Sprite 56 → 0 (`tests/body_clip_test`, now all four bodies).
Triangles: Titan 1646 → 3952, Bulk 1360 → 4016, Sprite 1400 → 3682 (Brawler 3376).

## Try
- [ ] All four together: one cast, none plainer or busier than the others.
- [ ] Each one is recognizable at once from behind, at match distance.
- [ ] Walk, block, get hit, duck: no skin through Bulk's vest or Sprite's top.
- [ ] Titan: the pauldron stays put while the left arm swings; high guard and
      uppercuts look right under it.
- [ ] Bulk: the beads and beard read well and don't clutter the front.
- [ ] Sprite: the scarf's tails, ponytail and bolt don't fight each other.
- [ ] High kicks: Titan's front flap and Bulk's sash tails are rigid and can go
      through the thigh, like the Brawler's.
- [ ] The new portraits in the lobby.
- [ ] Web build on a phone: no slower than before in a 4-fighter match.

## Not verified by the agent
- Fast motion by eye: only still frames were looked at.
- Frame rate on the web build or on a phone (only the triangle count).
- The dragon generals were left alone. In still captures no skin shows through
  their clothes, but their torsos are still the older boxy style next to this.

## Notes
