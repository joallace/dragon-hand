# Story mode: "The Dragon Clan" (plan)

Status: proposal, agreed with the user on 2026-12-17. Source: the user's
voice note of 2026-12-17 (transcribed locally with Whisper, polished by the
user; full text in the appendix) and the follow-up notes in the same
session. Step 0 (co-op crowd fix) is in progress.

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

## 4. Run structure (Mortal Kombat tower + Madness Project Nexus arena)

- A run is a ladder of stages, like the classic MK tower: you fight your
  way up through several opponents until you reach the final boss.
- Each stage is a run of waves of minions (the co-op Waves mode), like
  Madness Project Nexus's arena mode, ending with a dragon mini-boss.
- 3 or 4 mini-bosses, then the final boss: the count gets decided in the
  spec (step 1).
- The difficulty climbs stage after stage: CPU level and enemy count per
  wave (`WaveConfig` already carries both), and the bosses get stronger.

## 5. World map (Crash Bandicoot 1 / Castle Crashers)

- Between fights, a mini-world overview: a miniature of your fighter walks
  a path from stage node to stage node, like the first Crash's island map
  or Castle Crashers' world map.
- Nodes are our stages; shop nodes sit between them; the path ends at the
  Dragon Clan HQ.
- The map is presentation only. The run state (gold, upgrades, bought
  moves, cleared nodes) lives in a run resource that is saved and, online,
  agreed by every peer.

## 6. Enemies

- **Minions:** the current co-op wave enemies, dressed as the clan with
  the dragon emblem on their backs.
- **Mini-bosses (dragon generals):** humanoid dragon-folk fighters with
  gold adornments; some of their strikes use claws. They are original
  designs inspired by D&D's dragonkin, without D&D's names or lore.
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
- The shop (God Hand's casino shop, Cuphead's upgrades, Madness Project
  Nexus's arena purchases) sells:
  - health drinks;
  - max-health and ki upgrades, armour;
  - powers / passive upgrades (Cuphead-style);
  - new moves, for any character;
  - a hired CPU ally.
- Upgrades last for the run; whether anything carries over between runs
  is open (§11).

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
1. **Spec** `docs/SPEC_story.md`: run shape, mini-boss count, gold
   budget, shop list, save/rollback impact, online path.
2. **Ladder run:** a sequence of wave stages with a boss slot, run state
   kept between matches.
3. **Gold:** coin drops from the stage budget, pickup, HUD counter,
   save/load test.
4. **Shop screen:** items as tuning Resources; bought moves wired through
   `generate_moves.gd` data.
5. **Mini-bosses:** dragon-folk model variant, gold adornments, claw
   moves, CPU tuning.
6. **World map** screen with the walking miniature.
7. **Final boss phases 1 and 2:** greatsword + fire breath, then claws;
   mid-fight phase switch.
8. **Final boss phase 3:** the giant gold dragon set piece.
9. **Story framing:** emblems on minions, intro/outro per stage, ending.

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

- 3 or 4 mini-bosses?
- Does anything carry over between runs (unlocked moves, gold), or is
  every run fresh?
- Is the Arena also a separate mode (endless waves + shop, outside the
  story), or only the story's wave-and-shop loop?
- Shop between stages only, or also between waves?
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
