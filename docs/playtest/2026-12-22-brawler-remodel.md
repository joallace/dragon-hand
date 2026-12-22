# Brawler remodel (2026-12-22)

Branch `worktree-brawler-generic-face` (on top of `worktree-brawler-remodel`). Launch:
`godot --path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/brawler-generic-face`,
then Play → Versus tab → you: Brawler, CPU: Brawler → Stage: Beach Bar.

What changed: a new Brawler body. Open torn jacket on a bare chest and abs,
a generic face like the old model's (no features, one dark brow line),
fingerless gloves, a sash with tails, claw marks on the back,
and a gold gauntlet (the Dragon Hand) on the right arm. Same rig, poses and
hitboxes. The old waist went through the jacket's hem (32 mesh edges); skin
and jacket are now nested shells with a gap (`tests/brawler_clip_test`).
864 → 3376 triangles.

## Try
- [ ] Walk, block, get hit, duck: no skin through the jacket at the belly,
      chest or back.
- [ ] The face: generic like the old one, and it suits the new body (ears and
      sideburns stayed).
- [ ] From behind, at match distance: the claw marks and headband tails read
      well and don't distract.
- [ ] The gold right arm: you like it, and it helps you read rights from lefts.
- [ ] He fits beside Bulk, Titan and Sprite, neither plainer nor busier.
- [ ] Brawler against Brawler: the two are still easy to tell apart.
- [ ] High kicks and deep ducks: the sash tails go through the thigh at
      times (they are rigid). Say so if it bothers you.
- [ ] Web build on a phone: no slower than before in a 4-fighter match.

## Not verified by the agent
- Fast motion by eye: only still frames were looked at.
- Frame rate on the web build or on a phone (only the triangle count).

## Notes
