# Story mode: "The Dragon Clan" (plan)

Status: proposal, agreed with the user on 2026-12-17. Source: the user's
voice note of 2026-12-17 (transcribed locally with Whisper, polished by the
user; full text in the appendix) and the follow-up notes in the same
session. Step 0 (co-op crowd fix) is in progress. Run structure (single
run, 4 generals + final boss, carry-over, separate Arena) decided on
2026-12-17 after comparing Picayune Dreams and Madness Project Nexus (§4).

## 1. Why

Today every fight is a disconnected battle: versus, co-op waves, a match
and back to the menu. Story mode ties them into one journey with a reason
to fight, a reward for fighting well, and a climb in difficulty up to a
final boss.

## 2. Story and theme

- A dragon clan wants to rule the world. Its dragons sit on mountains of
  gold (the Lord of the Rings image of the dragon on its hoard).
- The dragons stand for capitalists: they hold all the power and want to
  dictate the world's course according to their interests, in their own
  image.
- Their henchmen are bought and corrupted with the clan's gold: they sell
  out for a fraction of the treasure. They wear the clan's dragon emblem on
  the back of their clothes.
- You travel the world (our stages) fighting the clan's henchmen and its
  dragon generals, then take on the clan's leader at the Dragon Clan HQ.
- **Each general beaten reveals a piece of the clan's story** (Picayune
  Dreams' pattern, §4.1), so later runs, with other generals, fill it in.
- **Endings follow what you do with the gold.** Hoard it and you become a
  dragon yourself; spend it on allies or give it back and you get another
  ending. The gold system is the story's moral choice, which fits the
  capitalism metaphor. The exact rule (gold held at the end, gold given
  away, allies hired) goes in the spec.

## 3. Decisions taken

- **Single player first, online is a real target.** Every rule lives in
  the sim (deterministic, `save_state`/`load_state`, `MatchConfig`), so
  co-op and online story runs can follow without a rewrite.
- **Moves can be bought for any character.**
- **Gold budget per stage.** Each stage drops a fixed amount of gold in
  total. Minions drop coins whether you or an ally hits them, so an ally
  only splits the stage's gold, never adds to it.
- **Co-op must be fixed first** (step 0): the waves are impossibly hard
  because every enemy attacks at once.
- **Story mode is a single run, played in one sitting** (roguelite, not a
  long persistent arena): 4 dragon generals, then the final boss.
- **Gold and stat upgrades reset every run; unlocks carry over.** A move
  bought once stays in the shop's pool on later runs (new options, not
  more power), so every run climbs the same difficulty curve.
- **The long arena is a separate mode, built later** (§4.3), out of the
  story's waves, coins and shop.

## 4. Run structure (Mortal Kombat tower + Picayune Dreams)

- A run is a ladder of stages, like the classic MK tower: you fight your
  way up through several opponents until you reach the final boss.
- Each stage is a run of waves of minions (the co-op Waves mode), ending
  with a dragon general: crowd survival, then a boss, stage after stage.
- **5 bosses per run:** 4 generals, then the final boss.
- **Stage length:** about 4-6 minutes of waves before the general. A
  stage is paced by its boss at the end, not by how long the waves last.
  A whole run lands around 30-45 minutes plus shopping.
- **More generals than slots:** a pool of about 6 generals, 4 drawn per
  run (from the run's seed, so it is deterministic and agreed online), or
  chosen by a branching path on the world map (§5).
- The difficulty climbs stage after stage: CPU level and enemy count per
  wave (`WaveConfig` already carries both), and the bosses get stronger.
  Upgrades compound so late stages feel strong; the ramp keeps up with
  them.
- **Suspend-save at every map node:** the run state is plain data, so
  quitting between stages and resuming later is cheap. There is no
  save mid-match.

### 4.1 Lessons from Picayune Dreams

Picayune Dreams (Mangadrive, 2024) is a bullet heaven whose run is a
string of short levels (about 5 minutes), each capped by a boss, with
upgrades through the run, story pieces unlocked by beating bosses, and
several endings. Notes from reviews, not our own playthrough:

- **Keep it:** the crowd-then-boss rhythm, about five bosses, a different
  boss than on the last run (players praised it), story pieces as the
  reward for beating a boss (repeat runs keep paying out story).
- **Avoid:**
  - Bosses that stall: reviewers disliked a boss regenerating health
    between hits. Ours never regenerate or hide behind invulnerable time;
    a phase changes on damage taken, never on a timer.
  - Too few bosses to keep people playing after the first clear (hence
    the pool, §4).
  - Unbalanced items (weapon balance was a common complaint): every shop
    item gets a `coop_sim` balance pass.
  - A story called short and confusing: keep ours legible (§2).

### 4.2 Why a single run, not a long arena

| | Single run | Long arena (Madness Project Nexus) |
|---|---|---|
| Story pacing | steady climb to the final boss | story lost among hundreds of waves |
| Online co-op | one session; fine before drop-in/reconnect (docs/SPEC_online.md §15, milestone 4) | hours long; one dropped peer ends it |
| Save / sim scope | run state resets: small, testable | persistent character, save versioning |
| Replay | general pool, endings, move unlocks | building up your fighter, grinding |
| Content cost | 6-7 strong bosses | long progression curve, many waves |

### 4.3 Arena mode (later, separate)

The grind of Madness Project Nexus's arena (a persistent fighter, endless
waves that get harder, cash for weapons, armour and hired squadmates)
becomes a mode of its own: endless waves, the story's coins and shop, a
persistent fighter, hired CPU allies, ranks. Once the run, gold and shop
exist, it is mostly a new `MatchConfig` setup and a save file. It does not
change the story run.

## 5. World map (Crash Bandicoot 1 / Castle Crashers, on a globe)

- Between fights, a mini-world overview: a miniature of your fighter walks
  a path from stage node to stage node, like the first Crash's island map
  or Castle Crashers' world map, fitted onto a "real" globe (decided
  2026-12-21): every stage is a real place, so the path runs over the
  Earth from one to the next.
- Nodes are our stages; shop nodes sit between them; the path ends at the
  Dragon Clan HQ.
- The path may fork (Castle Crashers): picking a branch picks which
  general you face next, one way to vary the generals between runs (§4).
- Each node is a suspend-save point (§4).
- The map is presentation only. The run state (gold, upgrades, bought
  moves, cleared nodes) lives in a run resource that is saved and, online,
  agreed by every peer.

## 6. Enemies

- **Minions:** the current co-op wave enemies, dressed as the clan with
  the dragon emblem on their backs.
- **Mini-bosses (dragon generals):** humanoid dragon-folk fighters with
  gold adornments; some of their strikes use claws. They are original
  designs inspired by D&D's dragonkin, without D&D's names or lore.
  A pool of about 6, 4 per run (§4); each carries a piece of the story.
- **Boss rule:** no health regeneration and no stalling behind
  invulnerable time; phases change on damage taken, never on a timer
  (§4.1).
- Every boss stays a ground fighter on the shared rig except the final
  boss's last phase (§7).

## 7. Final boss: three phases at the Dragon Clan HQ

The fight takes place at the clan's HQ, on his mountain of gold. He is the
most adorned of all the dragons.

1. **The golden greatsword.** An enormous sword (Guts in Berserk, Asta in
   Black Clover) made of gold, to fit his wealth. The sword has long
   reach: you must dodge your way in to get close. If you stay away he
   breathes fire, so he pressures you at every range.
2. **The Dragon Hand.** Once he sees how strong you are, he throws the
   sword away and fights with his own hands and claws. He gets faster
   than with the sword: a dangerous knuckle brawler like God Hand's Tiger
   Joe, with claw strikes mixed in (the mini-bosses may use claws too).
3. **The gold dragon.** Beaten in that form, he dives into his mountain of
   gold, merges with it and rises as a giant gold dragon: a set-piece last
   fight in the spirit of God Hand's final Angra battle. It is the one
   non-humanoid fight in the game and needs its own spec section (the
   player stays on the ground; fighters never fly).

## 8. Gold and the shop

- Minions drop gold coins as you hit them and when they go down, out of
  the stage's gold budget (§3).
- Coins are sim entities: spawned, picked up and saved deterministically
  (a new spawnable type: factory case, `spawn_desc`, save/load).
- Health drops too, as in Picayune Dreams (decided 2026-12-17): minions
  drop small health orbs inside a stage, bosses drop big ones (generals
  mid-fight and when beaten, the final boss at each phase change). Health
  carries over between stages. Details: `docs/SPEC_story.md` §5.3.
- The shop (God Hand's casino shop, Cuphead's upgrades, Madness Project
  Nexus's arena purchases) sells:
  - health drinks;
  - max-health and ki upgrades, armour;
  - powers / passive upgrades (Cuphead-style);
  - new moves, for any character;
  - a hired CPU ally.
- Gold, drinks, stat upgrades, powers and hired allies last for the run
  only. A move bought once is unlocked for good: it stays in the shop's
  pool on later runs (it still costs gold each run). Unlocks are a small
  save of their own, outside the run state.
- Every item gets a balance pass with `coop_sim` before it ships: no
  dominant buy (§4.1).

## 9. Technical constraints

- Gameplay only in `sim_tick`, deterministic, every new variable in
  `save_state`/`load_state` (gold, coins, run state, boss phase).
- No magic numbers: gold budgets, prices, boss tuning go in tuning
  Resources; moves through `tools/generate_moves.gd`.
- New mode = new `MatchConfig` setup and `InputSource`s, not fighter
  changes; story run state is plain data (`to_dict`/`from_dict`) so it can
  cross the wire later.
- Models from `tools/blender/build_fighter.py` (dragon-folk body variant,
  gold adornments; the giant dragon is a new model).
- The final boss's phase changes happen mid-fight inside the sim.

## 10. Build order (each step playable on its own)

0. **Co-op crowd fix** (in progress, below).
1. **Spec** `docs/SPEC_story.md` (draft started 2026-12-17; its §16
   lists the questions still to answer): run shape (4 generals + final boss,
   stage length, general pool and draw), gold budget, shop list, unlocks
   save, ending rule, save/rollback impact, online path.
2. **Ladder run:** a sequence of wave stages with a boss slot, run state
   kept between matches, suspend-save at each node. Done 2026-12-18
   (Story on the main menu; generals are roster characters at a higher CPU
   level until step 5).
3. **Gold:** coin drops from the stage budget, pickup, HUD counter,
   save/load test. Done 2026-12-18 (with minion health orbs and the stage
   clear window; gold carries in the run, the shop spends it in step 4).
4. **Shop screen:** items as tuning Resources; bought moves wired through
   `generate_moves.gd` data. Done 2026-12-18 (Shop on the ladder between
   stages; prices are placeholders until the `coop_sim` balance pass).
5. **Mini-bosses:** dragon-folk model variant, gold adornments, claw
   moves, CPU tuning. Four first (one run), then the rest of the pool.
6. **World map** screen with the walking miniature. Done 2026-12-21 as a
   globe (the user's call: each stage is a real place, so the miniature
   walks between them over a low-poly Earth, Crash 1's map fitted onto a
   globe); forks pick between two generals, give nodes take gold for the
   ending, shops only on shop nodes (`docs/SPEC_story.md` §8).
7. **Final boss phases 1 and 2:** greatsword + fire breath, then claws;
   mid-fight phase switch.
8. **Final boss phase 3:** the giant gold dragon set piece.
9. **Story framing:** emblems on minions, a story piece per general,
   the gold-based endings.
10. **Arena mode** (separate, §4.3): endless waves, shop, persistent
    fighter.

### Step 0: co-op crowd fix (status)

Measured with `tests/coop_pressure_test` (default co-op run, 4 enemies at
the default level, an idle player who can't go down, 60 s):

- The attack tokens were never bypassed: almost all of the pressure came
  from enemies holding a token. The rules themselves allowed the swarm:
  2 melee + 1 ranged attackers at once per player, a returned token
  handed straight to the next enemy, and ki blasts still flying after
  their token came back.
- Before: two or more enemies threatening at once 58% of the time, 53% of
  hits from a second enemy within half a second, no threat at all only
  9.5% of the time.
- Change (all in `CoopTuning`): one attacker per player at a time
  (`attackers_per_player`, melee cap 2 -> 1), a breather of
  `token_regrant_delay_frames` (40) after each attack before the next
  token, and a ranged token held (spent: no new attack on it) while its
  projectile flies.
- After: 0% multi-threat, 0% crossfire hits, ~55% quiet, the crowd still
  lands about one hit a second on a player who does nothing (53-58 a
  minute).
- Done: unit tests for the shared cap, breather and spent tokens, save/load,
  full suite, `net_bench` determinism. Still to do: a `/playtest` session
  for the feel (it may now be too easy; the delay and caps are tunable in
  `data/tuning/coop.tres`).

## 11. Open questions

Answered on 2026-12-17 (§3, §4): 4 generals + the final boss; unlocks
carry over, gold and stats don't; the Arena is a separate mode, later.

- Shop between stages only, or also between waves?
- Generals drawn from the seed, picked by map branches, or both?
- The ending rule: gold held at the end, gold given away, allies hired?
- How the giant gold dragon fight plays (the player's options against a
  giant: weak points, platforms of gold, QTE-like finishers?).
- How story text is presented (stills, in-engine scenes, text on the
  world map).

## Appendix: the voice note (polished transcript, Portuguese)

Os chefes serão todos como se fossem da raça Dragonkin, do Dungeons &
Dragons. Vão ser dragões, né? E eles vão ser mini bosses e o boss final.

Basicamente o jogo vai seguir uma lógica do Madness Project Nexus — e,
enfim, aquele Madness Project Nexus clássico que tinha no navegador
também — que tinha o modo Arena, que você vai enfrentar várias waves de
inimigos que vão ficando mais difíceis, e você vai ganhando dinheiro para
comprar aliados, comprar itens, armadura, upgrades. Dá até para misturar
aqui upgrades que tem no Cuphead, por exemplo: você ter mais vida, acessar
alguns poderes. O modo próprio God Hand também tem muito disso. Na loja do
cassino você pode comprar aquelas bebidas que aumentam a sua vida, também
pode comprar golpes novos.

Então você teria, como se fosse uma lógica meio Mortal Kombat clássico,
que você tenha vários sub-bosses, como naquela torre, que você vai
enfrentando vários personagens até você conseguir chegar no boss final.
Acho que dá para ser três sub-bosses e o boss final, ou quatro e o boss
final, enfim, um desses dois. E várias waves até você conseguir chegar no
boss da Arena. E pronto.

Os inimigos (minions) que forem servir esses generais dragões (os bosses)
aí — porque você vai pelo mundo (nossos mapas) combatendo esse povo que é
do clã do dragão aí (minions das waves como no modo coop), que está
querendo dominar o mundo. E eles têm um dragão estampado nas costas, nas
suas roupas. Os inimigos vão largar moedas de ouro enquanto você bate
neles, e assim que você vai ganhando dinheiro.

Porque também esses servos/lacaios do clã do dragão, eles são comprados,
são corrompidos com o ouro que o clã do dragão tem. Assim como o Senhor
dos Anéis, os dragões na história estão em cima de montanhas e montanhas
de ouro. E esses dragões são metáfora para os capitalistas, de certo modo,
que eles detêm todo o poder e querem ditar os rumos do mundo de acordo com
seus interesses, à sua imagem. E para isso eles têm seus lacaios aí, que
se vendem por uma fração de seu tesouro.

E você vai colecionando essas moedas, que você vai usar para conseguir
comprar os itens nas lojas e fazer seus upgrades, para então ficar mais
fácil e conseguir avançar no jogo, porque a dificuldade vai subindo, e a
quantidade de inimigos também. Aí é isso, né. Vamos avançar nesse sentido.

E aí você vai cruzando vários mapas — talvez uma certa X quantidade de
mapas que você vai enfrentando as waves com os mini bosses. E é isso. Esse
é o modo história, com o modo arena / a parte arena, acho que dá para
emprestar, para pegar emprestado vários conceitos interessantes de outros
jogos. E estou vendo algo massa, que dê sentido à essas lutas, que hoje
são somente meras batalhas desconexas.

Follow-up notes (same session, in English): the world map like the first
Crash Bandicoot's or Castle Crashers'; the final boss's three phases
(golden greatsword with fire breath at range, then bare hands and claws
like Tiger Joe, then the giant gold dragon like Angra's last fight); fix
co-op first; single player first with online as a real target; moves
buyable for any character; minions drop gold for ally hits too, out of a
fixed per-stage budget.
