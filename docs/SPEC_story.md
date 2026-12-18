# Story mode ("The Dragon Clan") — spec

Status: draft (step 1 of `docs/story_mode_plan.md` §10), started
2026-12-17. The plan holds the why, the story and the decisions taken;
this file holds how it is built. Items marked **(proposed)** are this
draft's answer to a question the plan left open: confirm or change them
before the step that needs them (§16).

## 1. Goal

One run, played in one sitting (30-45 minutes plus shopping): a world map
of stages, each stage a few waves of clan minions ending with a dragon
general, gold dropped by the minions, a shop between stages, and the clan's
leader in three phases at the Dragon Clan HQ. Single player first; every
rule is built so co-op and online runs follow without a rewrite.

Not in this spec: the Arena mode (plan §4.3; it reuses §5-§8 later) and
the giant gold dragon's fight design (§10.3, its own section once the
first phases play).

## 2. Two layers: the run and the stage match

A run is a chain of ordinary matches. Nothing of the run lives inside the
sim between matches.

| Layer | What | Where | Saved how |
|---|---|---|---|
| **Run** | map position, generals drawn, each player's gold, build, health, story pieces | `StoryRun` (RefCounted, plain data, `to_dict`/`from_dict`) | suspend file (§11), host-authoritative online (§12) |
| **Stage match** | waves, coins, purses, boss phase | `MatchDirector` + `CoopRun` + new `StoryStage` | `save_state`/`load_state` (rollback, replays) |

- **Run → match:** before a stage, `StoryRun.stage_config()` builds a
  normal `MatchConfig` (Mode.COOP, Structure.WAVES) plus a new
  `MatchConfig.story: StoryStageConfig` (§3.2). The match knows nothing
  else about the run.
- **Match → run:** at MATCH_OVER, `StoryStage.result()` (sim state, so the
  same on every peer) gives per slot: gold picked up, health left, whether
  the slot is OUT, plus cleared / wiped. `StoryRun.apply_result()` folds
  it in. Online, every peer computes it and the host's result hash is
  checked (§12).
- Replays keep working as they are: one `.ghr` per stage match, its config
  carrying the `story` dict.

## 3. Data

### 3.1 `StoryRun` (core/story/story_run.gd)

```
seed: int                      # whole run; stage seeds derive from it
map_id: StringName             # data/story/maps/<id>.tres
node: int                      # current map node
cleared: PackedInt32Array      # nodes done
generals: Array[StringName]    # the 4 drawn for this run, in stage order
players: Array[StoryPlayer]    # one per human slot (+ hired ally, §7.3)
pieces: Array[StringName]      # story pieces earned this run
given_gold: int                # total given away (endings, §9)
result: StringName             # &"" running, &"cleared", &"lost"
```

`StoryPlayer`: slot, owner_peer, character, `gold`, `health_ratio` (carried
between stages, §6.4), `build: StoryBuild`.

`StoryBuild` (what the shop changes; all integers so the wire and the hash
stay exact):
- `max_health_steps`, `ki_bar_steps`, `armor_steps`: counts of bought
  upgrades; sizes per step in `StoryTuning` (§14);
- `passives: Array[StringName]` (§7.2);
- `loadout: Dictionary` role -> move ref (§7.1).

### 3.2 `StoryStageConfig` (core/match/story_stage_config.gd)

On `MatchConfig.story` (null outside story), `to_dict`/`from_dict`
validated like `CoopConfig`:

```
stage_index: int               # 0..4 (4 = HQ)
general: StringName            # boss of the last wave (&"" = none)
gold_budget: int               # total gold the stage's minions carry (§5.1)
builds: Array[Dictionary]      # per slot: slot, StoryBuild dict, start health ratio, gold held
```

The waves themselves stay in `MatchConfig.coop.waves`; the last wave gets
a new `WaveConfig.boss: StringName` (the general) on top of its minions.

## 4. Run flow

```
title -> character select -> world map -> stage 1 -> map -> shop -> map -> stage 2 ...
      -> stage 4 -> map -> shop -> HQ (final boss, 3 phases) -> ending -> unlocks screen
```

- **5 boss fights:** stages 1-4 end with a general, the HQ is the final
  boss alone (a short minion wave first, **(proposed)**, so the HQ isn't a
  cold start).
- **A wipe ends the run (proposed).** Roguelite rule, as in Picayune Dreams:
  back to the title with an unlocks screen (moves unlocked, pieces seen).
  One **continue** per run, bought in the shop at a steep price, restarts
  the lost stage from its start with the health the team had on entering it
  (§16 Q1).
- **Generals:** a pool of about 6 (plan §6), 4 per run. Linear map
  segments draw from `seed` (seeded `RandomNumberGenerator`, so every peer
  draws the same); a fork on the map (§8) lets the player pick between two
  undrawn generals instead. Never the same general twice in a run.
- **Story pieces:** beating a general adds its piece to `pieces` and, once
  the run ends (cleared or not), to the unlocks save (§11). The ending
  screen shows the pieces seen so far, in story order, with gaps for the
  missing ones.

## 5. Gold

### 5.1 Budget

- Each stage has a gold budget (`StoryTuning.stage_gold`, one per stage
  index), split evenly over the stage's minions when the stage starts (the
  remainder goes to the last minion). The general carries a fixed bonus
  on top (`StoryTuning.general_gold`).
- A minion drops gold **as it takes damage**: every `gold_per_drop` worth
  of its carried gold is released when its health crosses the matching
  fraction, and whatever is left drops on its KO. Who hit it doesn't
  matter (plan §3): an ally only splits the stage's gold, never adds to it.
- Integers only: carried gold, thresholds and drops are ints, crossings are
  computed from health ratio steps, so no float rounding reaches the purse.

### 5.2 Coins (new spawnable `&"coin"`)

- A coin is a `SimEntity` (`gameplay/story/coin.gd`): spawned at the minion
  with a small scatter velocity from the stage RNG, falls, rests, lives
  `coin_lifetime_frames`, then blinks and vanishes (its gold is lost).
- **Pickup:** the first team-0 fighter within `coin_pickup_radius` takes
  it; inside `coin_magnet_radius` it slides toward the nearest one. A
  fighter in hitstun, DOWNED or OUT doesn't collect. Ties go to the lowest
  slot (deterministic).
- Picking a coin adds its value to that slot's purse (§5.3).
- Factory case, `spawn_type()`, `spawn_init` {value, origin, velocity
  seed}; no links, so no `resolve_links`. Saved: position, velocity, age.
- Presentation: a gold coin mesh with a spin and a glint; the minion's
  drop pops a few coins per release (several coins per release are one
  entity each, capped by `coin_max_alive`; past the cap a release spawns
  fewer, bigger coins).

### 5.3 Purses

- `StoryStage` (core/story/story_stage.gd, owned by the director like
  `CoopRun`, saved with it) holds per-slot gold picked up this stage and
  each minion's carried gold left.
- A hired CPU ally's pickups go to the purse of the player who hired it.
- **Purses are per player (proposed):** in co-op each player shops with
  what they picked up; the ending (§9) looks at the team total. A shared
  team purse is the alternative (§16 Q2).

## 6. Stages

### 6.1 Shape

- 3 waves of minions + the general in the last wave **(proposed)**,
  targeting 4-6 minutes per stage at the stage's tuned level. The general
  enters when the last wave's minions are half down (its ENTERING state,
  a name banner), so the stage ends on the boss, not on a straggler.
- Per-stage tables in `StoryTuning` (§14): wave counts, enemies per wave,
  CPU level, enemy health percent, enemies on field. Stage length is
  measured with `coop_sim` (new `story=` preset, §15) and tuned there.

### 6.2 Stage order and arenas

Map nodes name their arena (`arena_id`); the HQ is a new arena (the gold
mountain), built in the final-boss steps.

### 6.3 Breathers

The existing wave breather (revive, `wave_heal_ratio`, ki refill) stays
between waves. Shopping only happens on map shop nodes, not between waves
**(proposed)** (§16 Q3).

### 6.4 Health between stages (proposed)

Health carries over between stages (`StoryPlayer.health_ratio`), topped up
by `stage_start_heal_ratio` when a stage starts. That gives health drinks
their point and the run its tension. Ki starts each stage at the normal
match start. A slot that ended a stage OUT starts the next one at
`revived_health_ratio`.

## 7. Shop

A screen on shop map nodes. Each item is a Resource in
`data/story/items/<id>.tres` (`StoryItem`: id, kind, price, step size or
passive / move ref, max count), loaded by a `StoryItems` registry, and
covered by `ContentHash` (a different item set = a different build,
online peers must agree). Prices rise per purchase of the same item
(`price_growth`, integer percent).

| Kind | Effect | Lasts |
|---|---|---|
| Health drink | restore `drink_heal_ratio` of max health now | consumed |
| Max health | +`max_health_step` % max health | run |
| Ki | +1 ki bar (up to `max_ki_bars`) | run |
| Armour | -`armor_step` % damage taken | run |
| Power | a passive (§7.2) | run |
| Move | equips a move into a role (§7.1); unlocks it for good | run (+ unlock) |
| Ally | a hired CPU ally (§7.3) | run |
| Continue | one retry of a lost stage (§4) | run, once |

Every item gets a balance pass with `coop_sim` before it ships (plan
§4.1: no dominant buy).

### 7.1 Moves for any character

- **Roles you can buy into:** `super1`, `super2`, `ultimate`, `heavy`,
  `heavy_high`, `heavy_low`, `dash_attack`, `throw`, `counter`,
  `getup_attack`, `air_smash`. Not the LIGHT string or the finisher: they
  chain through `cancel_into` lists that belong to their character
  (proposed; §16 Q4).
- A move ref is `"<character_id>/<move_id>"` (a generated
  `data/moves/*.tres`). Candidates = every role move of every character
  (generals included) that the slot doesn't already have in that role.
  Each shop offers `shop_move_offers` of them, drawn from the run seed and
  the node, **plus every move the player has unlocked** (§11). Buying a
  move unlocks it for good (plan §3: new options, not more power; it
  still costs gold on each run). **(proposed)**
- In the sim: the fighter's spawn init gains `loadout` (role -> ref).
  `CharacterDef.with_loadout(loadout)` returns a private copy (like
  `build_tuning`) whose `moves` gets the bought `MoveData` appended and
  whose role fields point at it. Rebuilt fighters (rollback) get the same
  copy from `spawn_init`, so `load_state` needs nothing new.
- A borrowed move keeps its own frame data and animation; only the body
  drawing it changes (characters share the rig). Spawn moves (ki blasts,
  beams) already carry their `MoveData` path, so they work across
  characters. Test: every role move on every character (§15).
- Moves stay generated by `tools/generate_moves.gd`; the shop only picks
  existing ones.

### 7.2 Passives (powers)

Small, Cuphead-style, each a flag the sim reads at a single place, with
its numbers in `StoryTuning`. First set **(proposed)**, more later:

- *Second wind*: once per stage, the first time health would hit 0, stay
  at 1 and get a brief guard.
- *Gold sense*: `coin_magnet_radius` x2 for this player.
- *Ki thief*: hits on minions refill extra ki.
- *Perfect payout*: a perfect dodge drops a bonus coin out of the stage
  budget (never adds gold beyond it).
- *Iron skin*: knockdowns from minion hits become flinches.

Passives are part of `StoryBuild`, applied at spawn (`_apply_mode_flags`)
and kept in `spawn_init` like the loadout.

### 7.3 Hired ally

The existing co-op CPU ally (`CoopConfig.ally_*`), hired for the rest of
the run: a character and level from the shop's offer (level scales with
the stage). Its health carries over like a player's; if it ends a stage
OUT it is gone (rehire at the next shop). Single player: at most one; in
co-op only while the team has a free slot (field cap).

### 7.4 Builds in the sim

At spawn, a player fighter's tuning copy (`def.build_tuning`, then
`health_scale`) also takes the build: max health x (1 + steps x step),
ki bars + steps, a damage-taken multiplier from armour. Read from
`MatchConfig.story.builds`, so every peer applies the same numbers.
Floats here are from integer steps and tuning, the same on every
platform.

## 8. World map

- `data/story/maps/<id>.tres` (`StoryMap`): nodes (kind STAGE / SHOP /
  GIVE / HQ, arena id, position on the miniature) and edges. A fork is a
  node with two outgoing edges; each branch's next STAGE node offers one
  of two undrawn generals (§4).
- **Give nodes (proposed):** a village or shrine where the player can give
  gold away to the people the clan robbed (counts toward `given_gold`,
  §9). The only place gold leaves the economy outside the shop.
- The map screen (`scenes/menus/story_map.tscn`) is presentation: a
  miniature walks the path (Crash 1 / Castle Crashers), shows the next
  stage's general silhouette, gold, health. Moving to a node is a run
  operation (§12), not sim state.
- Every node is a suspend-save point (§11).

## 9. Endings

Decided at the end of the HQ fight from the run's gold:

- **Hoard ending ("a new dragon")** if the team held at least
  `hoard_ratio` of all gold it ever picked up when it reached the HQ
  (gold kept, not spent or given).
- **Free ending** otherwise; gold spent on allies counts like gold given
  (proposed).
- A third, secret ending (all 6 generals' pieces seen + free ending) is a
  later option, not in the first build.

The exact rule is §16 Q5; the counters (`given_gold`, gold picked up,
gold held) are in `StoryRun` from the start, so changing the rule only
touches one function.

## 10. Bosses

### 10.1 Boss rules (all bosses)

- No health regeneration, no invulnerable stalling. A phase change happens
  on damage taken (health thresholds), never on a timer; its transition is
  a fixed short animation (`boss_phase_transition_frames`), and the boss
  can't be hit **or** act during it (plan §4.1, §6).
- A boss is a CPU fighter on team 1 with a `boss` flag (applied with the
  mode flags): 5 HUD health bars (`CharacterDef.health_bars`), no
  knockdown from minion-level light hits (super armour on chosen moves,
  set in MoveData), immune to the co-op attack-token cap (it always holds
  one token, so with minions alive it still attacks at most one player at
  a time, **(proposed)**).
- Each boss gets a `CpuBrain` profile (`data/tuning/cpu.tres` gains boss
  profiles), not character-specific code.

### 10.2 Dragon generals

Dragon-folk characters on the shared rig (`build_fighter.py` dragon-folk
body variant, gold adornments, claws), added through
`generate_moves.gd` profiles. Pool of 6, each a clear play style so the
draw changes the run **(proposed, names and look later)**: a grappler, a
zoner with fire breath, a rushdown clawer, a counter-guard specialist, a
teleporter, an armoured heavy. Their role moves join the shop's
candidates (§7.1) once the player has beaten them in some run.

### 10.3 Final boss

Three phases in one match, all inside the sim (plan §7):

1. **Golden greatsword** + fire breath at range: a character def with long
   reach moves (new hitbox shapes, MoveData only).
2. **Dragon Hand:** at `phase2_health_ratio`, a fixed transition throws the
   sword away (a prop entity that stays on the ground, presentation); the
   fighter swaps to its second def (`phase_defs[1]`) without being
   respawned: same sim id, health keeps going down.
3. **Gold dragon:** at 0 health in phase 2, the set piece. Out of scope
   here (plan §11 open question); this spec only reserves the phase state
   so the save format has it from the start.

Sim state: `boss_phase`, `phase_frames`; the def swap is driven from
`spawn_init` + `boss_phase`, so a rollback rebuild picks the right def.

## 11. Saves (user://, never sim state)

| File | Content | When |
|---|---|---|
| `user://story/suspend.dat` | `StoryRun.to_dict()` + content hash + format version | written on every map node, deleted when the run ends |
| `user://story/unlocks.cfg` | moves unlocked (bought once), generals beaten, story pieces seen, endings seen, runs played / cleared | after every run |

- A suspend file from another content hash offers "Abandon run" only.
- There is no save inside a stage: quitting mid-stage abandons the run (the
  title asks first). **(proposed)**
- Online: only the host writes the suspend file (§12); unlocks are
  per machine, and every player's own unlocks count for their shop.

## 12. Online and co-op

- **Same machine co-op** works from the first build: up to 4 humans as
  `StoryPlayer`s (field cap permitting), per-player purses and builds.
- **Online:** host-authoritative run state, like the lobby.
  - New `OnlineRoom` phases MAP and SHOP next to lobby / match / results.
  - Guests send run requests (`story` op: move to node, buy item, give
    gold, ready); the host validates them against `StoryRun` (gold, price,
    max count, node reachable) and broadcasts the new run state (bulk
    channel, `StoryRun.to_dict()`, with its hash).
  - At the start of a run, each guest sends its unlock list; the host
    stores it in `StoryPlayer` so every peer builds the same shop.
  - A stage starts with the usual MATCH_START carrying the `story` config.
  - **Result check:** each peer computes `StoryRun.apply_result()` from
    its own sim and sends its run-state hash; a mismatch is a desync
    (dump + leave, as SPEC_online.md §8).
- **Drop-out:** inside a stage, the usual CPU takeover (SPEC_online.md §13).
  Between stages, a dropped guest's player stays in the run as a CPU with
  its build and purse (spent by nobody). Host leaves = the run ends for
  everyone; the host can resume it offline from its suspend file
  **(proposed)**. Reconnect / drop-in wait for milestone 4.

## 13. Presentation

- HUD: gold counter per player (coin icon + number), coin pickup pops; a
  boss bar with name and 5 layers for generals and the final boss.
- Map screen (§8), shop screen (list + preview of the move on the
  player's character with `FighterVisual.preview_play_track`), results
  card per stage (gold picked up, health, pieces), ending screen.
- Story text: short text cards on the map before each general and after
  its defeat **(proposed)**, stills later (plan §11 open question).
- All of it observes `MatchEventHub` signals (`coin_spawned`,
  `coin_picked(slot, value)`, `boss_phase_changed`) or reads state; never
  writes sim state. Button names only through `PromptLabel` tokens.

## 14. Tuning (`StoryTuning`, data/tuning/story.tres)

New category: `core/tuning/story_tuning.gd`, one `REGISTRY` line + var in
`tuning_db.gd`, generated with `tools/generate_tuning.gd` (no `--force`).
Starting values are placeholders for `coop_sim` to tune.

| Group | Values |
|---|---|
| Stages (arrays, one per stage index) | `stage_gold`, `stage_waves`, `stage_enemies_per_wave`, `stage_level`, `stage_enemy_health_percent`, `general_level`, `general_gold` |
| Gold | `gold_per_drop`, `coin_lifetime_frames`, `coin_blink_frames`, `coin_pickup_radius`, `coin_magnet_radius`, `coin_magnet_speed`, `coin_max_alive`, `coin_scatter_speed` |
| Health | `stage_start_heal_ratio`, `drink_heal_ratio` |
| Shop | `price_growth`, `max_health_step`, `armor_step`, `max_ki_bars`, `ally_price`, `continue_price`, `shop_move_offers` |
| Bosses | `boss_phase_transition_frames`, `phase2_health_ratio`, `general_entry_ratio` |
| Endings | `hoard_ratio` |
| Generals | `general_pool` (ids), `generals_per_run` (4) |

Item prices and passive numbers live in their `StoryItem` resources.

## 15. Tests to add

- `story_run_test`: draw is deterministic per seed and never repeats a
  general; `apply_result` folds gold / health / OUT; suspend round trip
  (`to_dict`/`from_dict`), a malformed dict rejected.
- `story_gold_test`: a stage's minions drop exactly the budget (sum of
  every coin = budget + general bonus), whoever hits; integer drops; coin
  expiry loses its gold; pickup tie goes to the lowest slot.
- `coin_rollback_test`: save mid-drop with live coins, run K ticks, load,
  run again: same hash. Coins in `determinism_lint_test`'s scope.
- `story_loadout_test`: every buyable role move equipped on every
  character performs (enters startup, hits a dummy), and a rebuilt fighter
  (load_state) keeps the loadout.
- `story_build_test`: max health / ki / armour steps change the numbers by
  the tuned amounts; same on a rebuilt fighter.
- `boss_phase_test`: phase change on the threshold, not on time; no
  regen; transition frames unhittable and idle; save/load during a
  transition.
- `story_shop_test`: prices, growth, max counts, gold can't go negative,
  continue only once.
- `net_story_test` (loopback): two peers through MAP -> SHOP -> stage ->
  result; a guest's buy request validated by the host; run-state hashes
  agree; a forged request (not enough gold) is refused.
- `coop_sim` `story=` preset: stage length and clear rate per stage index
  with each build tier, to tune §14.
- Plus the standing ones for sim changes: `determinism_lint_test`,
  `rollback_test`, `net_bench` determinism.

## 16. Open questions (answer before the step that needs them)

1. **Losing:** a wipe ends the run, with one continue bought in the shop
   (proposed), or a free retry of the stage, or no continue at all?
2. **Purses:** per player (proposed) or one team purse in co-op?
3. **Shop timing:** only on map shop nodes (proposed), or also during wave
   breathers?
4. **Buyable roles:** supers, heavies and specials only (proposed), or
   whole light strings too (bigger cross-character `cancel_into` work)?
5. **Ending rule:** gold held at the HQ vs. gold picked up (proposed), or
   counting only gold given at give nodes?
6. **Health carry-over** between stages (proposed) or a full heal per
   stage?
7. The giant gold dragon fight (plan §11), story presentation (text cards
   proposed), general names and looks.

## 17. Build steps (from the plan's §10, with this spec's pieces)

| Step | Delivers | Spec |
|---|---|---|
| 2 Ladder run | `StoryRun`, `StoryStageConfig`, stage configs from tuning, map as a plain list first, suspend file | §2-§4, §6, §11 |
| 3 Gold | budget, `coin` entity, `StoryStage` purses, HUD counter | §5, §13 |
| 4 Shop | `StoryItem`s, shop screen, builds and loadouts in the sim | §7 |
| 5 Generals | dragon-folk variant, 4 generals then the pool, boss rules | §10.1-§10.2 |
| 6 World map | `StoryMap`, map screen, forks, give nodes | §8 |
| 7 Final boss 1-2 | phase state, def swap, HQ arena | §10.3 |
| 8 Final boss 3 | gold dragon (its own spec section) | — |
| 9 Story framing | pieces, endings, text cards | §4, §9, §13 |
| Online | MAP/SHOP phases, run requests, result check | §12 |
