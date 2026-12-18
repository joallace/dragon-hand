# Story generals: looks, claw slashes, fire ki (2026-12-18)

Branch `worktree-story-general-looks` @ e178249. Worktree:
`/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/story-general-looks`.

Launch, fastest first (the generals are CPU-only, not in the lobby):
- Claw slashes on their own body, through the match springs:
  `godot --path <worktree> res://tools/anim_viewer.tscn -- char=dragon_clawer`
  (switch characters on screen: every `dragon_*` is listed now; play the
  moves jab1, jab2, hook, finisher_1, ender, finisher_4, smash_right,
  upper_hook, dash_punch).
- Fire ki and the breath in a real match (P1 plays the general, in P1's
  slot colour, not its own):
  `godot --path <worktree> res://tools/vfx_preview.tscn --resolution 1280x720 --fixed-fps 60 -- out=/tmp/fx only=blast,beam p1=dragon_zoner`
  (and `p1=dragon_bulwark` for a fire beam from the hands).
- In context: `godot --path <worktree>` → main menu → Story → Start Run →
  Fight: Stage 1; the general walks in once half of the last wave is down
  (several minutes in; it wears its own colour there).

Captures: `builds/playtest/general-looks/` (in that worktree, not committed):
`bodies_three_quarter.png` / `bodies_back.png` (grappler, zoner, clawer,
warden, phantom, bulwark; Blender preview colours, not the game palettes),
`before_shared_body.png` (the one body all six wore before),
`claw_jab2_heavy_vs_punch.png` (row 1 the old punch, rows 2-3 claw jab2 /
heavy on the clawer, raw poses without springs),
`claw_hook_hammer_finisher_uppercut.png`, `zoner_breath_side.png`,
`fire_compat_and_bulwark_beam.png` (web renderer zoner + Forward+ bulwark),
`fire_blast_compat.png`.

What changed: each general has its own body (grappler: bull horns, lion
mane, gold championship belt, wrist wraps; zoner: long swept horns, jaw
frill, gold gorget, long whiskers, coat tails; clawer: raptor crest, long
hooked talons, forearm blades, bare scaly shins, bladed tail; warden: wide
antlers, gold circlet, white beard, sash, round shield on the left arm;
phantom: hood, gold mask, tattered cape, whip tail; bulwark: helm with ram
horns, pauldrons, breastplate, greaves, side tassets, club tail) and its own
colours for plates, cloth, horns and hair. Their hand strikes are claw
slashes: the arm winds up high or wide with the talons cocked back, rakes
through the target and follows through low across the body (the air smash
and the rush still play their air tracks; kicks are unchanged). Their ki
blasts, beams and beam supers are fire; the zoner's beams (the breath and
its super) come out of its mouth as a cone that widens over 3 m.

## Try
- [ ] Claw jab / jab2 / hook at match speed (anim_viewer, clawer): each
      reads as a slash, the hand sweeping through the target and on past
      it, not as a punch with open hands. Watch the follow-through hold
      (the punch snapped back, the claw stays raked down until the
      recovery settles).
- [ ] The big ones (finisher_1 diagonal, ender rising diagonal, finisher_4
      both claws raked down, upper_hook rising): the wind-up is readable
      before the hit, and nothing clips badly through the head or chest
      (the hammer's wind-up goes highest).
- [ ] Zoner breath (vfx_preview p1=dragon_zoner, then a Story general
      fight): the flame starts at the snout, not the hands, and widens
      into the 7 m breath; it still lines up with where it hits you
      (the hitbox runs from the hands, ~0.5 m lower).
- [ ] Fire blasts and fire beams (any general): read as fire (yellow heart,
      orange body, red licks rising), clearly not the player's ki. Fade
      when it ends: flames break up, no hard pop.
- [ ] The six bodies in a Story run against their own colours: you can
      tell which general walked in from the silhouette alone (horns,
      shield, cape, pauldrons), and the palettes don't clash with the
      scale colour (warden's saffron cloth on blue; bulwark's dark iron on
      grey).
- [ ] Phantom cape and zoner coat tails during a backflip / knockdown:
      they ride the chest / hips rigidly, so watch for them cutting through
      the legs or the floor.
- [ ] Still holds: the roster (Brawler, Titan, Bulk, Sprite) punches as
      before and its ki is unchanged.

## Not verified by the agent
- Slash feel and readability at match speed with the pose springs: only
  raw poses (pose_sheet) and contact / arc numbers were checked
  (`move_tracks_test`: hands on each hitbox 0.02-0.09 m off; 0.7-1.6 m
  of travel into and past the contact).
- The game palettes on the real bodies in a Story stage (captures show
  P1's slot colour or Blender preview colours).
- The web build itself (the Compatibility renderer was checked on desktop
  only), and how the fire reads on a phone.
- No new sounds: fire still uses the ki blast / beam sounds.
- The zoner's coat tails are mostly hidden behind its tail from the back.
- Rigid cloth and tails through the floor or legs while lying down (the
  shared body already had this for the tail: SPEC_story §17 step 5).

## Notes
