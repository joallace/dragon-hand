# Roster kits: each fighter's own specials

The four roster fighters shared the Brawler's ki blast, rush, beam and big
beam, scaled. Each gets specials of its own, on the same inputs and costs
(super 1 = forward, super 2 = neutral, 2 ki bars; ultimate = back, 5 bars),
and a hit effect of its own. The story generals have theirs already
([story_generals_kits.md](story_generals_kits.md)).

| | ki blast | super 1 | super 2 | ultimate | hit effect | state |
|---|---|---|---|---|---|---|
| **Bulk** | Belly burst | Steamroller | Quake drop | Thunderclap | wide green shock ring | **built** |
| **Sprite** | Twin darts: two weak, quick, curving shots | Pinball: three dash-throughs, each must hit | Fireflies: five slow homing orbs | Blink barrage: teleport strikes, then a drop kick | small yellow star pops | planned |
| **Titan** | Lance: thin, fast, long, slower wind-up | Rising colossus: flying knee, then an overhead hammer that bounces | Skyline: high sweeping beam, duck it | Eclipse: giant lobbed ball that bursts in a ring | long violet slash | planned |
| **Brawler** | Palm shot (as now) | Hundred fists: the rush, the stick picks its ender (launch, slam, blow away) | Dragon wave: the classic beam, now only his | Dragon hand: one lunging palm, a point-blank blast if it lands | orange palm burst | planned |

Shop: both supers of a fighter are sold, its ultimate never is
(`MoveData.exclusive`).

## Bulk: can't be stopped

Numbers in `tools/generate_moves.gd` (`_apply_bulk_kit`, and his profile's
`moves` for the ki blast); [frame_data.md](frame_data.md) has the table.

- **Belly burst.** A fat, slow ball off the gut that dies out after about
  8 m. It swallows ordinary blasts (held: charged ones too). Answer: stay
  out of its range.
- **Steamroller.** 18 frames of wind-up, then belly first across the arena;
  two light hits don't stop it. It can't turn once it rolls. Answer: sway.
- **Quake drop.** Leaps onto the spot the target stood on at take-off, then
  a short ring runs out of the landing. Answer: leave the spot, jump the
  ring (or hold it with a low guard). A long recovery on his belly.
- **Thunderclap.** Eight sumo slaps on the march, then both palms together:
  a burst all round (2.1 m) that crushes any guard. The gap before the clap
  outlasts the slaps' guard stun. Answer: guard the slaps, backflip the clap.
- **Hits** (`CharacterDef.hit_fx = &"shock"`): a blunt green flash with
  little debris; heavies add a wide flat ring and a deep thud (`hit_shock`).

## Adding the next kit

- Name the Brawler moves it replaces in the profile's `drops`, add an
  `_apply_<id>_kit`, and list them in `tests/characters_test`
  (`OWN_KIT_REPLACES`).
- Delete the dropped `.tres` files: the generator only writes.
- Moves the shop sold go in `StoryUnlocks.REPLACED`, so what a player paid
  for becomes its successor.
- The shop copies a super with its `auto_next_on_hit` chain but not its
  `chain_next`: Pinball needs that if it chains that way.
- `worktree-bt3-rush-finishers` also changes how the rush ends: settle that
  before Hundred fists.
