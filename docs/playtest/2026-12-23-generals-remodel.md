# Dragon generals remodel (2026-12-23)

Branch `worktree-generals-remodel`. Launch:
`godot --path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/generals-remodel`,
then Story → a new run (each stage ends in a general). To look at all six
without fighting: `godot --path <the same> res://tools/anim_viewer.tscn -- char=dragon_zoner`
(Q / E changes character).

What changed: the roster's remodel for the six generals. Same skeleton, poses,
hitboxes, palettes and breakable pieces.

- All: a rounded trunk with belly plates, a sculpted muzzle with a dark mouth,
  brows and fangs, joints without gaps, fingers and toes under the talons, a
  smooth tail with a pale underside.
- Grappler: smooth bull horns with gold rings, nose ring, tusk necklace, a
  fuller mane, a championship belt with side plates.
- Zoner: a long open coat with gold edges, split round the tail.
- Clawer: crossed harness, stripes, torn pants, curved talons and blades.
- Warden: ringed shield with rivets, gold-edged sash, split skirt, ringed beard.
- Phantom: a real hood with a face opening, a curved mask, a curved cape split
  round the tail, its hem in tatters.
- Bulwark: rounded cuirass, three-plate pauldrons, bone ram horns, knee spikes.

Hide edges going through what they wear, old model → new, chest straight:
Bulwark 128 → 0, Warden 14 → 0 (`tests/body_clip_test`, now the generals too).
Triangles: 1874-2264 → 5268-6844 (roster: 3376-4016).

## Try
- [ ] A general next to your fighter: same cast, same level of detail.
- [ ] Each general is recognizable at once at match distance, from the front
      and from behind.
- [ ] Bulwark: break the helm, the breastplate and the greaves one by one. Each
      piece goes away whole and the body under it looks finished.
- [ ] Warden: the shield's cracks show on its new face, and the arm looks right
      once it is thrown.
- [ ] Phantom: the left half of the mask breaks off at the turn.
- [ ] Zoner: the breath still comes out of the mouth.
- [ ] Zoner and Warden walking and kicking: the coat's skirt and the Warden's
      are rigid, so thighs go through them. Say so if it bothers you.
- [ ] Knock each one down: the tail lies beside the body.
- [ ] Web build on a phone: no slower than before in a general fight, above all
      the Phantom's illusions (several bodies at once).

## Not verified by the agent
- Fast motion by eye: only still frames were looked at.
- Frame rate on the web build or on a phone (only the triangle count).

## Notes
