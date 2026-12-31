# Story mode ("The Dragon Clan") — spec

Status: agreed 2026-12-17 (step 1 of `docs/story_mode_plan.md` §10). The
plan holds the why, the story and the decisions taken; this file holds
how it is built. The draft's proposals were all accepted by the user on
2026-12-17, plus health drops (§5.3); §16 lists what is still open.

## 1. Goal

One run, played in one sitting (30-45 minutes plus shopping): a world map
of stages, each stage a few waves of clan minions ending with a dragon
general, gold dropped by the minions, a shop between stages, and the clan's
leader in three phases at the Dragon Clan HQ. Single player first; every
rule is built so co-op and online runs follow without a rewrite.

Not in this spec: the Arena mode (plan §4.3; it reuses §5-§8 later).

## 2. Two layers: the run and the stage match

A run is a chain of ordinary matches. Nothing of the run lives inside the
sim between matches.

| Layer | What | Where | Saved how |
|---|---|---|---|
| **Run** | map position, generals drawn, each player's gold, build, health, story pieces | `StoryRun` (RefCounted, plain data, `to_dict`/`from_dict`) | suspend file (§11), host-authoritative online (§12) |
| **Stage match** | waves, pickups (gold, health), purses, boss phase | `MatchDirector` + `CoopRun` + new `StoryStage` | `save_state`/`load_state` (rollback, replays) |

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
health_drops: int              # minion health drops this stage (§5.3)
general_gold: int              # gold the general carries on top (§5.1)
builds: Array[Dictionary]      # per slot: slot, StoryBuild dict, start health ratio, gold held
```

The waves themselves stay in `MatchConfig.coop.waves`; the last wave gets
a new `WaveConfig.boss: StringName` (the general) on top of its minions.

## 4. Run flow

```
title -> character select -> world map -> stage 1 -> general's power (§7.5) -> map -> shop -> map -> stage 2 ...
      -> stage 4 -> map -> shop -> HQ (final boss, 3 phases) -> ending -> unlocks screen
```

- **5 boss fights:** stages 1-4 end with a general, the HQ is the final
  boss alone, after a short minion wave so the HQ isn't a cold start.
- **A wipe ends the run.** Roguelite rule, as in Picayune Dreams: back to
  the title with an unlocks screen (moves unlocked, pieces seen). One
  **continue** per run, bought in the shop at a steep price, restarts the
  lost stage from its start with the health the team had on entering it.
- **Generals:** a pool of about 6 (plan §6), 4 per run. Linear map
  segments draw from `seed` (seeded `RandomNumberGenerator`, so every peer
  draws the same); a fork on the map (§8) lets the player pick between two
  undrawn generals instead. Never the same general twice in a run.
- **Story pieces:** beating a general adds its piece to `pieces` and, once
  the run ends (cleared or not), to the unlocks save (§11). The ending
  screen shows the pieces seen so far, in story order, with gaps for the
  missing ones.

## 5. Gold and health drops

### 5.1 Gold budget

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

### 5.2 Pickups (new spawnable `&"pickup"`)

One entity type for everything dropped: `Pickup` (`gameplay/story/pickup.gd`,
a `SimEntity`) with a `kind`: GOLD (a coin, value = gold) or HEALTH (an
orb, value = heal in permille of max health, an integer).

- Spawned at the dropper with a small scatter velocity from the stage RNG,
  falls, rests, lives `coin_lifetime_frames` (health:
  `health_lifetime_frames`), then blinks and vanishes (its value is lost).
- **Collecting:** the first eligible team-0 fighter within
  `pickup_radius` takes it; inside `coin_magnet_radius` a coin slides
  toward the nearest eligible one (health orbs don't slide: you go to
  them). A fighter in hitstun, DOWNED or OUT never collects; **a fighter
  at full health doesn't collect health** (it stays for a hurt teammate).
  Ties go to the lowest slot (deterministic).
- **Grab delay:** a coin can't be taken nor pulled by the magnet for its
  first `coin_grab_delay_frames` (it falls in view instead of vanishing
  into the hitter on the hit that dropped it); the release plays a
  `coin_drop` spill (the carrier's `gold_dropped` {value, position}
  event), then the magnet floats it in. Health orbs have no delay.
- A coin adds its value to that slot's purse (§5.4); an orb heals that
  fighter by its value (capped at max health).
- Factory case (`EntityFactory.PICKUP`), `spawn_type()`, `spawn_init`
  {kind, value}; no links to other entities (`resolve_links` only reads
  kind / value back and builds the visual). Saved: position, velocity,
  age, homing (clear window), dead.
- Presentation: a spinning gold coin with a glint; a health orb in its own
  colour with a pulse and a distinct pickup sound. A gold release pops a
  few coins (one entity each, capped by `coin_max_alive`; past the cap a
  release spawns fewer, bigger coins).

### 5.3 Health drops

As in Picayune Dreams, health comes back during a run from drops, not only
from the shop. Fixed counts, like the gold budget, so a stage's healing is
tuned, not luck:

- **Minions:** each stage has `stage_health_drops` (one count per stage
  index). At stage start the stage RNG picks which minions carry one; it
  drops on that minion's KO as a small orb (`health_drop_permille`).
- **Generals:** drop a big orb (`boss_health_drop_permille`) when their
  health crosses `general_health_drop_at` (mid-fight) and another when
  beaten.
- **Final boss:** a big orb at each phase change (into phase 2 and into
  phase 3) and none at the end.
- **Stage clear window:** when the last enemy of a stage falls, the stage
  doesn't end at once: for `stage_clear_frames` every pickup left flies to
  its nearest eligible team-0 fighter and is collected (a health orb with
  nobody hurt is lost; a coin with nobody eligible, e.g. every teammate
  left down, goes to the nearest teammate anyway: gold is never wasted),
  then MATCH_OVER. A world freeze holds the window, like the round timer. The general's last orb and its
  coins are never wasted, and the health they give carries into the next
  stage (§6.4). In story mode `CoopRun._finish(true)` waits for this
  window (a `StoryStage` hook; versus and plain co-op are unchanged).

### 5.4 Purses

- `StoryStage` (core/story/story_stage.gd, owned by the director like
  `CoopRun`, saved with it) holds per-slot gold picked up this stage and
  each minion's carried gold left.
- A hired CPU ally's pickups go to the purse of the player who hired it.
- **Purses are per player:** in co-op each player shops with what they
  picked up; the ending (§9) looks at the team total.

## 6. Stages

### 6.1 Shape

- 3 waves of minions + the general in the last wave, targeting 4-6 minutes per stage at the stage's tuned level. The general
  enters last, `general_entry_delay_frames` after every minion of the last
  wave is down (`general_entry_ratio` 1; 0.5 = beside half of them, the
  rule until 2026-12-28), so the stage ends on a duel. (The Grip
  General's Lackey toss needed a minion: its Belt lasso replaced it.)
- **Entrance:** ENTERING for `general_entrance_frames`, the players without
  control (nothing in flight, coins and bleed-outs on hold, clock stopped);
  every camera goes to it, black bands and a name card, then its fixed
  health bar (§13) fills. All read from `CoopRun.in_entrance()`.
- **Ringside** (`Tuning.story.ringside_arenas`, every stage): who
  hasn't entered yet waits outside the rope, all together on one
  side (-Z): the general in the middle, arms crossed; the next wave on its feet
  at the rope on both sides of it; the later ones seated at the
  tables behind (the Beach Bar's own chairs; elsewhere two rows of the
  stage's own kind of seat, low props kept clear of them:
  `Arena.ringside_seats`, `ArenaTuning` "Ringside"). Each wave leaps in from where it
  stands, so enemies come from that side; once all of it is in, the next
  one gets up and walks around the tables to its place. The sim only knows
  a roster and a bearing per fighter (`CoopRun`, derived from the seed and
  config; `front_wave()` = who is next) and has them on their landing spot
  at once; the waiting bodies (`StorySpectators`) and the leap
  (`EntryLeap`) are drawn. A stage not in the list has them appear at the
  ring's edge. A wave without chairs isn't drawn until it is next.
- **The crowd watches** (`StorySpectators`, `CrowdPoses`, `Tuning.anim`
  "spectator_*" / "crowd_*"): heads follow the nearest player; left alone,
  minions lean in or clap now and then. Some of them cheer a player knocked
  down or guard broken and groan at one of theirs knocked down or beaten;
  all jump up at a player downed or beaten (or the run lost), applaud a new
  wave, and groan at a lost one, at which the general scoffs (its only
  reaction). A wave called to the rope finishes what it is doing first.
- **Crowd sounds** (`CrowdSfx`): a cheer, roar, groan or applause with each of
  those reactions, and while minions wait a mumble, a cough or a lone clap now
  and then; silence once only the general is left. Made of separate voices
  and clappers, a few takes each (`tools/generate_crowd_sfx.gd`).
- Per-stage tables in `StoryTuning` (§14): wave counts, enemies per wave,
  CPU level, enemy health percent, enemies on field. Stage length is
  measured with `coop_sim` (new `story=` preset, §15) and tuned there.

### 6.2 Stage order and arenas

Map nodes name their arena (`arena_id`); the HQ is an arena of its own
(`dragon_hq`, `DragonHqArena` + `Tuning.arena_dragon_hq`, done 2026-12-29;
also in the lobby's stage list): a rocky island at sunset with a round court
of marble and gold, Roman (colonnade, arch, temples) and Egyptian (obelisks,
winged sun). On the general's side (-Z), stairs between two gold dragons go
up to the dais and the leader's golden throne, and right behind it stands
the mountain of gold he merges with in phase 3 (§10.3).

- **The throne is sat on:** a stage may offer `Arena.throne_chair()`; the
  boss then waits seated there (`StorySpectators`) instead of at the rope,
  gets up for the last minion and leaps into the ring from in front of it.
- **For phase 3:** `DragonHqArena.hoard_centre` / `hoard_surface` /
  `hoard_peak` (static, by play radius) say where the gold is, and
  `boss_dive_spot()` where on its slope he dives in and bursts out. Presentation only: anything the
  sim needs there must come from its own tuning, not from the arena.

### 6.3 Breathers

The existing wave breather (revive, `wave_heal_ratio`, ki refill) stays
between waves. Shopping only happens on map shop nodes, not between waves.

### 6.4 Health between stages

Health carries over between stages (`StoryPlayer.health_ratio`), topped up
by `stage_start_heal_ratio` when a stage starts. That gives health drinks
and the health drops (§5.3: minion orbs inside a stage, the bosses' big
orbs) their point and the run its tension. Ki starts each stage at the
normal match start. A slot that ended a stage OUT starts the next one at
`revived_health_ratio`. Healing sources in a run: wave breathers, minion
and boss drops, the stage-start top-up, shop drinks, the *Second wind*
passive.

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
  chain through `cancel_into` lists that belong to their character.
- A move ref is `"<character_id>/<move_id>"` (a generated
  `data/moves/*.tres`). Candidates = every role move of every roster
  character (not the generals': §7.5) that the slot doesn't already have in that role.
  Each shop offers `shop_move_offers` of them, drawn from the run seed and
  the node, **plus every move the player has unlocked** (§11). Buying a
  move unlocks it for good (plan §3: new options, not more power; it
  still costs gold on each run).
- In the sim: the director hands each team-0 config player its build
  (`MatchConfig.story.builds`, `StoryBuild` dict) as `Fighter.story_build`
  in `_apply_mode_flags`, like `health_scale`; the fighter applies it in
  `_ready`. `StoryBuild.loadout_def(def, loadout)` returns a private copy
  (like `build_tuning`) whose `moves` gets the bought `MoveData` appended
  (with the moves it runs into by itself: rush follow-ups, charged
  version, smash variants; not its cancel list) and whose role fields
  point at it. Rebuilt fighters (rollback) go through `_apply_mode_flags`
  too, and the config is immutable and in every replay, so `spawn_init`
  and `load_state` need nothing new.
- A borrowed move keeps its own frame data and animation; only the body
  drawing it changes (characters share the rig). Spawn moves (ki blasts,
  beams) already carry their `MoveData` path, so they work across
  characters. Test: every role move on every character (§15).
- Moves stay generated by `tools/generate_moves.gd`; the shop only picks
  existing ones.

### 7.2 Passives (powers)

Small, Cuphead-style, each a flag the sim reads at a single place, with
its numbers in `StoryTuning`. First set, more later:

- *Second wind*: once per stage, the first time health would hit 0, stay
  at 1 and get a brief guard.
- *Gold sense*: `coin_magnet_radius` x2 for this player.
- *Ki thief*: hits on minions refill extra ki.
- *Perfect payout*: a perfect dodge drops a bonus coin out of the stage
  budget (never adds gold beyond it).
- *Iron skin*: knockdowns from minion hits become flinches.

Passives are part of `StoryBuild`, applied at spawn (`_apply_mode_flags`)
like the loadout. Their one piece of sim state, Second wind's use this
stage, lives in `StoryStage` (saved under `"story"`).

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

### 7.5 A beaten general's powers

Beating a dragon general gives every player one of its powers, Hades-like:
a pick of two or three (`StoryTuning.boon_min_choices`, 2), free, for the
rest of the run. The shop never sells a general's move (nor one unlocked
before this rule).

- **On offer** (`StoryRun.boon_offers`): the moves the general teaches
  (`StoryBuild.taught_moves`: its role moves that aren't exclusive to its
  body, two each) less any already in use. When too few are left (the
  player plays that very general) other generals' fill up, drawn from the
  seed.
- **Owed** (`boon` in the player dict, saved): set for every player when the
  stage is cleared, down or not; `take_boon` (a run operation, like `buy`)
  puts the move in its role, in place of the one there, and clears it. A
  quit before the pick keeps it.
- **The screen** (`StoryBoonPanel`, after the results, before the map):
  a card per power with a looping little fight (`BoonDemo`: a private
  `MatchDirector`, the player's own fighter doing the move on a sparring
  partner, real effects), its name and its buttons. The pick: the card in
  the middle of golden rays, the fighter charging in its aura, a choir
  (`ui_power_chosen`, `tools/generate_choir_sfx.gd`) over the ducked music;
  a press or click skips it after a second.
- Test: `story_boon_test`.

## 8. World map

- `data/story/maps/<id>.tres` (`StoryMap` of `StoryMapNode`s; the run
  walks `StoryTuning.map_id`, `world`): nodes (kind START / STAGE / SHOP /
  GIVE / HQ, arena id, the real place it stands for, its latitude / longitude, and
  a `map_offset` for two stops in one city) and forward edges. Shape rules (`StoryMap.validate`): node 0
  is where the run sets off, a START (an empty stop) or the first STAGE
  (the run begins standing on that fight: the world map's, João Pessoa), edges
  only go forward, every path ends at the one HQ and
  meets the same number of fights, so a fight's stage index is the same
  whichever way the run came. A fork is a node with two exits; the
  branches' fights have different generals.
- **Generals per node:** every STAGE node gets a general from the seed
  (`StoryRun.node_general`: the pool shuffled over the fight nodes in
  stage order, all different while the pool lasts; the world map has six
  fight nodes for the six generals), so a fork always offers two generals
  the run hasn't met. `StoryRun.generals` holds the walked path's (the
  first branch's ahead, until the run picks one).
- **Walking** is a run operation (§12; `StoryRun.can_move` / `move_to`,
  saved), never sim state: only to a node's exits, never off a fight still
  to win. `node` and the walked `path` are in the suspend file
  (`StoryRun` format 3; `from_dict` checks the path follows the edges from
  node 0 and agrees with `stage`).
- **Shop nodes** open the shop (§6.3, `StoryRun.shop_open`): one before
  every stage after the first.
- **Give nodes:** a village or shrine where the player can give
  gold away to the people the clan robbed (`StoryRun.give`,
  `StoryTuning.give_step` a press; counts toward `given_gold`, §9). The
  only place gold leaves the economy outside the shop.
- **The map screen is a globe** (decided 2026-12-21: Crash 1's island map
  fitted onto a "real" Earth): `StoryMapView` inside `StoryScreen`, a
  low-poly globe under a starry sky (`scenes/menus/shaders/story_*`: raised
  land by climate, mountains off the route, shallows, a glow of air; from
  `StoryGlobeLand`'s outlines, baked by `tools/generate_story_globe.tscn`),
  every node at its real place on a plinth with a
  landmark per kind, the path as dotted great-circle arcs, the miniature
  of the player's fighter walking the arcs with the camera following it
  north-up, the generals at the next fights as dark silhouettes; a panel
  with the picture of the stage under the cursor (else where the run
  stands), the player's portrait, health bar and gold (`StoryCard`) and the
  node's actions (Fight, Shop, Give, a Go per exit naming its general).
  Mouse / finger drag and the right stick spin the globe; moving the cursor
  or walking brings the view back. A new run opens with the camera swinging
  in from far off (any press skips it). Presentation only.
  World route: João Pessoa (Beach Bar, where the run begins), Shopping
  Terceirão (João Pessoa's centre, drawn inland of the beach),
  New York (Times Square) or Rio (Cristo Redentor), Cape Verde village
  (give), Marrakesh bazaar, Paris (Eiffel Tower), Istanbul night market,
  Agra (Taj Mahal) or Mutianyu (Great Wall), Kathmandu shrine (give), Siwa
  oasis camp, the Dragon Clan HQ on its island where Crete is (between
  Rome and Egypt; drawn on the globe by `StoryGlobeLand`).
- Every node is a suspend-save point (§11).

## 9. Endings

Decided at the end of the HQ fight from the run's gold:

- **Hoard ending ("a new dragon")** if the team held at least
  `hoard_ratio` of all gold it ever picked up when it reached the HQ
  (gold kept, not spent or given).
- **Free ending** otherwise; gold spent on allies counts like gold given.
- A third, secret ending (all 6 generals' pieces seen + free ending) is a
  later option, not in the first build.

The counters (`given_gold`, gold picked up, gold held) are in `StoryRun`
from the start, so tuning or changing the rule only touches one function.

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
  a time).
- Bosses drop health orbs (§5.3): generals mid-fight and when beaten, the
  final boss at each phase change (the orb pops at the start of the
  transition; once the scene is over he stands `change_grace_frames` more, so
  the player can grab it while the boss can't act).
- Each boss gets a `CpuBrain` profile (`data/tuning/cpu.tres` gains boss
  profiles), not character-specific code.
- As built (step 5): `Fighter.boss` = `CoopRun.is_boss_slot` in
  `_apply_mode_flags` (also on a rollback rebuild); a boss wears its
  def's colour, not the shared enemy colour. The token rule is
  `EncounterDirector._grant_boss`: the token comes at once (no queue, cap
  or breather), the one it held goes back, and none is handed over while
  its attack is under way or its shot still flies; its token counts toward
  the player's attackers, so minions wait. Profiles are
  `CpuTuning.boss_profiles` (character id -> CpuTuning overrides), a
  private copy from `for_character` that the brain takes when it binds its
  fighter. Armour: `armor_heavies` >= 1 on every general (the bulwark 2).
  No regeneration needed new code: nothing heals team 1.

### 10.2 Dragon generals

Dragon-folk characters on the shared rig (`build_fighter.py` dragon-folk
body variant, gold adornments, claws), added through
`generate_moves.gd` profiles. Pool of 6, each a clear play style so the
draw changes the run (names and look later): a grappler, a
zoner with fire breath, a rushdown clawer, a counter-guard specialist, a
teleporter, an armoured heavy. Beating one gives a pick of the moves it
teaches (§7.5).

Kits (proposal, 2026-12-18): `docs/story_generals_kits.md`
gives each general an exclusive skill, its own specials, a turn at the
mid-fight orb and a CPU personality, with the shared building blocks and
a build order; its §7 lists the decisions still open. Built so far: the
zoner, the grappler, the bulwark, the clawer, the warden and the phantom
(each with a `tests/<style>_kit_test`).

Looks (after step 5): each general has its own body on the shared
dragonkin one (`build_fighter.py char=dragon_<style>`,
`fighter_dragon_<style>.glb`: the grappler's bull horns, nose ring, lion mane and
championship belt; the zoner's swept horns, jaw frill, gold gorget and
long open coat; the clawer's raptor crest, long hooked talons, forearm blades,
harness and bare shins; the warden's wide antlers, circlet, beard, sash and round
shield; the phantom's hood, gold mask and tattered cape; the bulwark's
helm with ram horns, pauldrons, breastplate, greaves and club tail) and
its own palette (`CharacterDef.palette`: scales = its colour, plates,
cloth, horns/talons, hair). They strike with their claws: their ground
hand strikes play `MoveTracks`' claw tracks (`claw_<punch>`, the punch's
body and timing with the arm swung through an arc; the air smash and the
rush keep their air tracks), set by `generate_moves.gd` (`claws`). Their
ki is fire, the warden's ice (`CharacterDef.ki_fx`: blasts, beams and beam supers drawn as
flames, `fx_fire` on the energy shaders); the zoner breathes its beams
from the drawn mouth (`fire_breath`; the sim's beam starts at the hands
as any beam's, only the drawing differs). Each taunts its own way
(`StateTracks` `taunt_<id>`, also played after the leap of its entrance):
the grappler cups an ear to the crowd, slaps its belt and throws its arms
wide; the zoner breathes in, huffs and flicks ash off its shoulder; the
clawer prowls, hones its talons and points one at you; the warden bows in
prayer, knocks on its shield and holds out a palm; the phantom hides behind
its arms, bows and hushes you; the bulwark stomps, thumps its breastplate
and raps its helm.

As built (step 5, before the looks above): all six on the one dragonkin
body (`fighter_dragon.glb`, still built as the shared base), apart by colour, uniform `body_scale` (1.1-1.32,
hurtbox scaled to match) and their profile: ids by style
(`CharacterRegistry.GENERAL_IDS`: `dragon_grappler`, `dragon_zoner`,
`dragon_clawer`, `dragon_warden`, `dragon_phantom`, `dragon_bulwark`;
saves and move refs use them, so a later name changes only
`display_name`). Styles come from scaling + move overrides + stats (the
grappler's long, painful throw; the zoner's fire breath = its beam made
short (7 m), wide and quick; the warden's wider counter guard window and
harder counter; the phantom's half-price teleports; the bulwark's double
armour) and their CPU profile. Generals stay out of the lobby
(`CharacterRegistry.ids()`); configs accept them only in boss fields.
Beaten generals: `StoryUnlocks.generals()` (written when a stage with a
general is cleared, `Game.fold_story_result`). Health orbs:
`general_health_drop_at` is integer permille, a general beaten in one blow
drops both orbs; the HQ boss (not a general) drops none until step 7.

### 10.3 Final boss

Three forms in one match, all inside the sim (plan §7). One `Fighter`, one
slot and sim id; `CharacterDef.phase_defs` lists the later forms and the def
follows `boss_phase` (`Fighter._apply_form`), so a rollback lands on the
right one. The changes are at `Tuning.story.final_boss_phase_at`. Moves:
`_apply_emperor*_kit` in `generate_moves.gd`; numbers in `Tuning.boss`.

1. **Dragon Emperor, greatsword** (`dragon_emperor`, 2.7 m, skill
   `heavy_blade`): swings tested along the blade and its arc
   (`MoveData.hitbox_length`, `swing_deg`), from his body to the point: no
   blind spot, hugging him is no answer to a cut (and light up close is
   the pommel, which shoves you back out); a missed heavy sticks
   in the floor (`blade_stuck_frames`). Breathes fire at range. No guard,
   counter or vanish stops the blade, only the right dodge
   (`MoveData.dodge_answers`; the wrong one is hit through its
   invulnerability): a level swing (cuts 1-2, level, reap) takes the front
   dodge or the backflip, what comes straight down or straight in (the
   string's chop, cleave and its crack, thrust, Heaven's fall) a side sway.
   Triumph is swing, swing, chop. The held blade shows which (level at his
   side / upright), and `BladeTrail` colours it: orange = duck or flip,
   blue = sway, with a glint and a sound (`blade_tell`)
   `blade_tell_lead_frames` before it lands. While he swings he tanks
   everything but throws and ultimates, for half damage
   (`MoveData.super_armor`). He can't be beaten on without pause either:
   the fifth plain blow in a row (`stand_ground_hits`) doesn't move him, he
   answers it with the pommel. The pommel shove is the hilt, guardable, and
   a level cut follows it by itself: whoever swings
   on or runs back in is hit, a duck or flip is safe. Dodging a cut, or
   a heavy of his stuck in the floor, buys `stand_ground_dodge_bonus` more
   blows.
2. **Dragon Emperor, Dragon Hand** (`dragon_emperor_hand`, skill `slip`):
   at 55% health he plants the sword, which stays standing in the ring.
   Fast fists and claws. He slips light hits, a ring round his waist each;
   out of rings he is winded (`slip_winded_frames`), wide open.
3. **Golden Emperor** (`dragon_emperor_gold`, 4 m, skill `gilded`): beaten,
   he leaps into the gold and bursts out as this with a health bar of his own
   (`CharacterDef.fresh_health`: he can't be KO'd before it). After God
   Hand's Demon Elvis: a big body on the shared rig, fought like any other.
   No flinching, freezing or throws on him, but he never guards or dodges;
   enough damage (`gilded_stagger_damage`; a perfect duck adds
   `gilded_duck_stagger`) drops him to one knee, where he takes
   `gilded_kneel_damage_mult`. Walking punches, a stomp ring, horn rams,
   molten gobs that burn the floor, a bite from the maw in his chest (it
   lunges twice; mash out), and Gold rush: three rams and a bite, then he
   is spent.

Each change drops a big health orb (§5.3); beating him drops none. He is CPU
only (`CharacterRegistry.BOSS_IDS`).

**The two changes are scenes** (`MatchDirector.in_scene()`): nobody else can
act or be hurt, the round, bleed-out and orb clocks wait, every view shows the
same shots under black bands, and there is no skipping. The beats are frames
in `Tuning.boss`, each an event of his.

- *To the Dragon Hand* (`blade_*`, ~2.8 s): he drops to a knee hanging on the
  sword, rises, lifts it and drives it into the marble (whoever is close is
  shoved back, unhurt), walks past it and cracks his knuckles as the slip
  rings light.
- *To the Golden Emperor* (`golden_*`, ~6.7 s): on one knee he looks back at
  the gold; a wave of fire throws everyone back, unhurt; he leaps over the
  throne into the mountain; coins trickle, it trembles and glows, then he
  bursts out golden and lands in the ring while his new health bar fills.
  In the sim he never leaves his spot: the flight is drawn
  (`presentation/fighter/BossChange`, to `Arena.boss_dive_spot()`), and
  so are the poses, the sword and the shots. A fighter standing between
  camera and boss isn't drawn.

Taunts (`StateTracks` `taunt_<form id>`; the first also on his entrance):
greatsword, he admires the rings on his hand, flicks you away with the back
of it and lowers the blade on you one-handed; Dragon Hand, he sets his crown
straight, puts one hand behind his back and beckons with the other; Golden
Emperor, arms spread, a belly laugh, then he looms over you and scoops you to
the maw.

Looks: a white dragon in gold plate with crimson enamel, crown,
ermine-collared cape with the Dragon Hand on its back, pearls, rubies and
sapphires; the last form is the same body in molten gold, the cuirass and
cape gone for the maw (`build_fighter.py char=dragon_emperor`,
`dragon_emperor_gold`). `FighterVisual._take_form` replaces the drawn body
while he is under the gold. The greatsword is a prop of its own
(`char=greatsword`, origin in the grip; `CharacterDef.weapon_path`). Jewels
are a material tag (`GEM` in the builder, `PIECE_GEM` in `toon.gdshader`) in
their palette slot's colour.

Sim state: `boss_phase`, `phase_frames`, the slips left, `gild_damage`.
Tests: `tests/emperor_kit_test`, `tests/emperor_blade_test` (every blade
move against every dodge and guard, and the drawn wind-ups).

## 11. Saves (user://, never sim state)

| File | Content | When |
|---|---|---|
| `user://story/suspend.dat` | `StoryRun.to_dict()` + content hash + format version | written on every map node, deleted when the run ends |
| `user://story/suspend_party.dat` | the same for a party's run (§12.1), beside the solo one | the same |
| `user://story/unlocks.cfg` | moves unlocked (bought once), generals beaten, story pieces seen, endings seen, runs played / cleared | after every run |

- A suspend file from another content hash (or one that doesn't parse) is
  dropped, with a notice on the story screen.
- There is no save inside a stage: quitting mid-stage abandons the run (the
  title asks first).
- Online: only the host writes the suspend file (§12); unlocks are
  per machine, and every player's own unlocks count for their shop.

## 12. Online and co-op

### 12.1 One machine (done 2026-12-29, `tests/story_party_test`)

- **Gathering:** the lobby's Story tab (`LobbyModel.is_story`; `Mode.STORY`
  is that tab only, a stage is a `COOP` match). 2-4 players pick a fighter
  and a colour; everyone ready goes straight to the map. No rules, CPUs,
  stage picker or online room there. Main menu > Story stays the solo
  screen; its Play Together opens the tab.
- **Taking up a run:** a saved party run is offered first: a card per
  fighter of the run, each player claims a free one (left / right hops),
  a CPU plays the unclaimed ones, with their build and purse. The options'
  Run row starts a new one instead, which replaces the save.
- **Who acts** (`StoryScreen.acting`, input gated in `may_act`): the first
  player here leads and picks the route; shop, give stop and powers go
  round one player at a time, on their own device; Fight asks everyone
  here to confirm. The leader picks the powers of a player who is away.
  While the acting player's pad is unplugged anyone may go on.
- **Purses, builds and powers are personal;** the hired ally is the party's.
- **Scaling:** per player beyond the first, a stage's minions, general's
  health, gold (minions' and general's) and health orbs grow by
  `party_*_percent` (`StoryTuning.party_scaled`); solo is untouched. Wave
  count and levels stay. The field cap (8 offline) still holds, so four
  players meet at most four enemies at a time, the rest wait ringside.

### 12.2 Online (not built)

- Host-authoritative run state, like the lobby.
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
  everyone; the host can resume it offline from its suspend file.
  Reconnect / drop-in wait for milestone 4.

## 13. Presentation

- HUD: gold counter per player (coin icon + number), coin pickup pops, a
  heal flash on the health bar for an orb; a boss bar with name and 5
  layers for generals and the final boss, fixed at the bottom of the screen
  over every view (`HudBossBar`), no pip over the boss or its illusions.
- Map screen (§8), shop screen (list + preview of the move on the
  player's character with `FighterVisual.preview_play_track`), results
  card per stage (gold picked up, health, pieces), ending screen.
- Story text: short text cards on the map before each general and after
  its defeat, stills later.
- All of it observes `MatchEventHub` signals or reads state; never writes
  sim state. Pickups: a spawn is the director's `entity_spawned` (an
  `EntityFactory.PICKUP`), a collection the collecting fighter's event
  `pickup_collected` {kind, value, position} on the hub's keyed stream
  (rollback-safe like any fighter event); purses are read from
  `director.story.purse(slot)`. `boss_phase_changed` comes with the final
  boss. Button names only through `PromptLabel` tokens.

## 14. Tuning (`StoryTuning`, data/tuning/story.tres)

New category: `core/tuning/story_tuning.gd`, one `REGISTRY` line + var in
`tuning_db.gd`, generated with `tools/generate_tuning.gd` (no `--force`).
Starting values are placeholders for `coop_sim` to tune.

| Group | Values |
|---|---|
| Stages (arrays, one per stage index) | `stage_gold`, `stage_waves`, `stage_enemies_per_wave`, `stage_level`, `stage_enemy_health_percent`, `general_level`, `general_gold` |
| Pickups | `gold_per_drop`, `coin_lifetime_frames`, `health_lifetime_frames`, `pickup_blink_frames`, `coin_grab_delay_frames`, `pickup_radius`, `coin_magnet_radius`, `coin_magnet_speed`, `coin_max_alive`, `pickup_scatter_speed`, `stage_clear_frames` |
| Health | `stage_health_drops` (one per stage index), `health_drop_permille`, `boss_health_drop_permille`, `general_health_drop_at`, `stage_start_heal_ratio`, `drink_heal_ratio` |
| Shop | `price_growth`, `max_health_step`, `armor_step`, `max_ki_bars`, `ally_price`, `continue_price`, `shop_move_offers` |
| Bosses | `boss_phase_transition_frames`, `phase2_health_ratio`, `general_entry_ratio`, `general_entry_delay_frames`, `general_entrance_frames` |
| Ringside | `ringside_arenas`, `ringside_entry_frames`, `general_seat_degrees`, `general_seat_clear_degrees`, `ringside_spacing_degrees` |
| Endings | `hoard_ratio` |
| Party (§12.1) | `party_enemies_percent`, `party_boss_health_percent`, `party_gold_percent`, `party_health_drops_percent` |
| Generals | `general_pool` (ids), `generals_per_run` (4) |

Item prices and passive numbers live in their `StoryItem` resources.

## 15. Tests to add

- `story_run_test`: draw is deterministic per seed and never repeats a
  general; `apply_result` folds gold / health / OUT; suspend round trip
  (`to_dict`/`from_dict`), a malformed dict rejected.
- `story_gold_test`: a stage's minions drop exactly the budget (sum of
  every coin = budget + general bonus), whoever hits; integer drops; coin
  expiry loses its gold; pickup tie goes to the lowest slot.
- `story_health_drop_test`: a stage drops exactly `stage_health_drops`
  minion orbs (same minions for the same seed); a general drops at its
  threshold and on defeat, the final boss at each phase change; a fighter
  at full health leaves an orb for a hurt teammate; the stage clear window
  collects what is left, and the health carries into the next stage.
- `pickup_rollback_test`: save mid-drop with live coins and orbs, run K
  ticks, load, run again: same hash. Pickups in `determinism_lint_test`'s
  scope.
- `story_loadout_test`: every buyable role move equipped on every
  character performs (enters startup, hits a dummy), and a rebuilt fighter
  (load_state) keeps the loadout.
- `story_build_test`: max health / ki / armour steps change the numbers by
  the tuned amounts; same on a rebuilt fighter.
- `boss_phase_test`: phase change on the threshold, not on time; no
  regen; transition frames unhittable and idle; save/load during a
  transition.
- `story_shop_demo_test`: the shop's pictures and live previews.
- `story_shop_test`: prices, growth, max counts, gold can't go negative,
  continue only once.
- `net_story_test` (loopback): two peers through MAP -> SHOP -> stage ->
  result; a guest's buy request validated by the host; run-state hashes
  agree; a forged request (not enough gold) is refused.
- `coop_sim` `story=` preset: stage length and clear rate per stage index
  with each build tier, to tune §14.
- Plus the standing ones for sim changes: `determinism_lint_test`,
  `rollback_test`, `net_bench` determinism.

## 16. Decisions and open questions

Decided by the user on 2026-12-17 (every draft proposal accepted):

1. **Losing:** a wipe ends the run; one continue per run, bought in the
   shop (§4).
2. **Purses:** per player; endings use the team total (§5.4, §9).
3. **Shop timing:** only on map shop nodes (§6.3).
4. **Buyable roles:** supers, heavies and specials, not light strings or
   finishers (§7.1).
5. **Ending rule:** share of picked-up gold still held at the HQ; gold
   spent on allies counts as given (§9).
6. **Health carries over** between stages, and **health drops** refill it
   during the run, as in Picayune Dreams: minion orbs inside a stage and
   the bosses' big orbs (§5.3, §6.4).
7. Also accepted: the HQ's short minion wave, give nodes, the first
   passives, the boss token rule, no mid-stage save, host resume offline,
   text cards for story.

Still open: the generals' names and looks, stills for story text.

## 17. Build steps (from the plan's §10, with this spec's pieces)

| Step | Delivers | Spec |
|---|---|---|
| 2 Ladder run (done 2026-12-18: `core/story/`, the general as `WaveConfig.boss`, `StoryScreen` ladder list, `tests/story_run_test`; continues and the HQ's distinct look come with the shop / final boss) | `StoryRun`, `StoryStageConfig`, stage configs from tuning, map as a plain list first, suspend file | §2-§4, §6, §11 |
| 3 Gold and health drops (done 2026-12-18: `core/story/story_stage.gd`, `gameplay/story/pickup.gd`, `PickupVisual`, HUD gold counter + heal callout, `coin` / `heal_orb` sounds; tests `story_gold_test`, `story_health_drop_test`, `pickup_rollback_test`; boss health drops come with step 5) | budget, `pickup` entity (coins, orbs), minion health drops, stage clear window, `StoryStage` purses, HUD counter | §5, §13 |
| 4 Shop (done 2026-12-18: `StoryItem` / `StoryItems` (`data/story/items`, in `ContentHash`), `StoryBuild`, `StoryUnlocks`, `StoryRun.buy` / `can_buy` / `shop_moves`, `CharacterDef.with_loadout` (moved to `StoryBuild.loadout_def` in step 5: `CharacterDef` stays plain data the move generator loads without autoloads), `Fighter.story_build`, the five passives, hired ally, continue, `StoryShopPanel` from the ladder; tests `story_shop_test`, `story_build_test`, `story_loadout_test`; the `coop_sim` balance pass comes later; picture tiles and live previews since 2026-12-31, `story_shop_demo_test`) | `StoryItem`s, shop screen, builds and loadouts in the sim | §7 |
| 5 Generals (done 2026-12-18: the dragonkin body (`build_fighter.py char=dragon`, from the unmerged `worktree-dragon-boss` commit) under all six generals at once, `generate_moves.gd` `_generals()` (ids by style `dragon_grappler` / `_zoner` / `_clawer` / `_warden` / `_phantom` / `_bulwark`, placeholder display names), `CharacterRegistry.GENERAL_IDS` (out of the lobby; `MatchConfig.dict_character(.., generals = true)` for boss fields), `Fighter.boss` + its own colour, the boss token rule (`EncounterDirector._grant_boss`), `CpuTuning.boss_profiles` (`for_character`), general orbs in `StoryStage`, beaten generals in `StoryUnlocks` feeding the shop; test `story_general_test`. Not yet: a model pass on the dragon body (its tail rides the pelvis rigidly and goes through the floor lying down and dips into it walking; its antlers top a crouch past the bound; so `character_model_test` floor checks, `fighter_feet_test` and `strike_gait_test` skip the generals, `walk_gait_test` covers them with a shorter-stepping shared gait), the `coop_sim` tuning pass, story pieces. Since done: per-general bodies and palettes, claw-slash strike tracks, fire ki and the zoner's breath from the mouth (§10.2 "Looks"; `tests/general_looks_test`); still open: a claw trail and fire sounds) | dragon-folk variant, 4 generals then the pool, boss rules, boss health drops | §10.1-§10.2 |
| 6 World map (done 2026-12-21: `StoryMap` / `StoryMapNode` + `data/story/maps/world.tres` (in `ContentHash`, less the drawing fields), `StoryRun` map layer (`node`, `path`, `node_general`, `move_to` / `can_move`, `give` / `can_give`, `goto_stage` for tools and tests, shop on shop nodes only, arenas from the map; format 3), `StoryMapView` (the globe) + `StoryGlobeLand` in the story screen's map panel; `StoryTuning.map_id` / `give_step` (replacing `stage_arenas`), `UiTuning` `story_map_*`; test `story_map_test`. Not yet: online MAP phase (§12), story text cards on the map (step 9), a look pass by eye on the globe) | `StoryMap`, map screen, forks, give nodes | §8 |
| 7 Final boss 1-2 (HQ arena done 2026-12-29, §6.2; the fight done 2026-12-29) | phase state, def swap | §10.3 |
| 8 Final boss 3 (done 2026-12-29) | the Golden Emperor | §10.3 |
| 9 Story framing | pieces, endings, text cards | §4, §9, §13 |
| Couch co-op (done 2026-12-29: the lobby's Story tab, turns on `StoryScreen`, party save, `party_*` scaling; test `story_party_test`) | a party on one machine | §12.1 |
| Online | MAP/SHOP phases, run requests, result check | §12.2 |
