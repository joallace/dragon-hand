# Roster kits: each fighter's own specials

The four roster fighters shared the Brawler's ki blast, rush, beam and big
beam, scaled. Each gets specials of its own, on the same inputs and costs
(super 1 = forward, super 2 = neutral, 2 ki bars; ultimate = back, 5 bars),
and a hit effect of its own. The story generals have theirs already
([story_generals_kits.md](story_generals_kits.md)).

| | ki blast | super 1 | super 2 | ultimate | hit effect | state |
|---|---|---|---|---|---|---|
| **Bulk** | Belly burst | Steamroller | Quake drop | Thunderclap | wide green shock ring | **built** |
| **Sprite** | Twin darts: two weak, quick, curving shots | Pinball: three dash-throughs, each must hit | Fireflies: five slow homing orbs | Blink barrage: teleport strikes, then a drop kick | small yellow star pops | **built** |
| **Titan** | Lance: thin, fast, long, slower wind-up | Rising colossus: flying knee, then an overhead hammer that bounces | Skyline: high sweeping beam, duck it | Eclipse: giant lobbed ball that bursts in a ring | long violet slash | **built** |
| **Brawler** | Palm shot (as now) | Hundred fists: the rush, the stick picks its ender (launch, slam, blow away) | Dragon wave: the classic beam, now only his | Dragon hand: one lunging palm, a point-blank blast if it lands | orange palm burst | planned |

Shop: both supers of a fighter are sold, its ultimate never is
(`MoveData.exclusive`).

Every ultimate, the generals' too: no guard, counter stance or Warden shield
stops it (`MoveData.is_unblockable`), only a dodge. Throwing it
(`MoveData.is_ultimate` on each move of the chain), its user tanks weak ki
blasts for reduced damage: `ki_power` up to
`FighterTuning.ultimate_armor_ki_power`, so not charged ones, Bulk's belly
burst or the Zoner's embers. Strikes, grabs and beams stop it as usual. The rules:
`tests/ultimate_rules_test`.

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
  a burst all round (2.1 m). One slap that lands leads into the rest. Answer:
  backflip as he starts, and again before the clap.
- **Hits** (`CharacterDef.hit_fx = &"shock"`): a blunt green flash with
  little debris; heavies add a wide flat ring and a deep thud (`hit_shock`).
  Every kit's own hits wear the fighter's colour in the match (lobby pick,
  enemy colour), not a fixed one (`VfxManager.own_hit_color`).

## Sprite: everywhere at once

Numbers in `tools/generate_moves.gd` (`_apply_sprite_kit`, and its profile's
`moves` for the ki blast). No new sim rules: homing, fans, dash-throughs and
blinks are the generals', and every follow-up is an `auto_next_on_hit`.

- **Twin darts.** Two weak, quick shots thrown wide that curve in. An
  ordinary blast cancels one; the other still comes.
- **Pinball.** Headfirst through the target and back, three times; the last
  pass blows away. Each pass only comes if the one before hit. Answer: guard
  or sway the first, then punish 28 frames of recovery.
- **Fireflies.** Five slow orbs let go in a wide fan, all homing in for about
  4 seconds, so Sprite can attack behind them (point blank the outer two swing
  past). Answer: keep moving, or shoot them down (each is as weak as a plain
  blast). Known gap: the CPU judges a shot once, as it is fired, and forgets
  slow ones from afar (`CpuBrain._defend_blast`; the Phantom's wisps too), so
  it runs into them.
- **Blink barrage.** Gone, back behind the target with a strike, four times
  over, then a drop kick that bounces them off the floor. Answer: dodge the
  first strike and nothing follows.
- **Hits** (`&"star"`): a small flash with glints popping out of it, a
  bright snap on heavies (`hit_star`).

## Titan: owns the distance

Numbers in `tools/generate_moves.gd` (`_apply_titan_kit`, and his profile's
`moves` for the ki blast). New rules, all in MoveData: a ki blast with a
`hitbox_length` is a lance, `sweep_high_only` keeps a sweeping beam high, and
`burst_ring_scale` makes a shot end in a floor ring.

- **Lance.** 1.5 m long, 14 cm thin, nearly twice a plain blast's speed,
  after a wind-up twice as long. Answer: move on the wind-up.
- **Rising colossus.** A flying knee from about 4.5 m; only if it hits, he
  goes up and hammers them into the floor, and they bounce. Answer: guard or
  sway the knee, then punish 36 frames of recovery.
- **Skyline.** One beam at head height (`Tuning.boss.furnace_high_y`) swept
  100 degrees across his front, 12 m out. Always high, whatever the stick.
  Answer: duck as it comes round (or a sway timed to it); within about 3 m,
  running round him toward the side it starts from (your right) gets out too.
  Fired from a jump it goes over standing heads.
- **Eclipse.** A giant ball lobbed onto the target's spot, that bursts in a
  ring where it lands. Whoever the ball hits is spared the ring. Answer:
  leave the spot, then jump the ring.
  Swallowed in a ki clash it leaves no ring. Known gap: the CPU doesn't jump
  floor rings, this one or the Bulwark's.
- **Hits** (`&"slash"`): a small flash and a long cut, crossed by a
  shorter one on heavies, with a tearing sound (`hit_slash`).

## Adding the next kit

- Name the Brawler moves it replaces in the profile's `drops`, add an
  `_apply_<id>_kit`, and list them in `tests/characters_test`
  (`OWN_KIT_REPLACES`).
- Delete the dropped `.tres` files: the generator only writes.
- Moves the shop sold go in `StoryUnlocks.REPLACED`, so what a player paid
  for becomes its successor.
- The shop copies a super with its `auto_next_on_hit` chain but not its
  `chain_next`: chain a sold super by hits, or teach `StoryBuild.loadout_def`.
- `worktree-bt3-rush-finishers` also changes how the rush ends: settle that
  before Hundred fists.
