# Story generals: kits (proposal)

Status: proposal, 2026-12-18, for the user to pick from (§7). Builds on
`docs/SPEC_story.md` §10 (boss rules, the six generals) and the looks
already built (§10.2 "Looks"). Built: the Zoner (§4.2), the Grappler
(§4.1), the Bulwark (§4.6), the Clawer (§4.3), the Warden (§4.4, with
frost added) and the Phantom (§4.5), notes at the end of the last four.

## 1. Why

The six generals look different but fight the same. Each is the
Brawler's whole moveset scaled by a few numbers (damage, frames, reach, size),
a handful of overrides (the grappler's throw, the zoner's breath, the
warden's counter, the phantom's cheap teleports, the bulwark's double
armour) and a `CpuTuning.boss_profiles` entry that moves the CPU's
sliders. Under the horns they are one fighter.

Both references say that is not enough for a boss:
- God Hand (`god_hand_sauce.md` §7): variety between enemies comes from
  **which options a type has at all**, and personality is authored per
  type, not one brain with different sliders.
- BT3 (`bt3_sauce.md` §8): one moveset, but characters differ by **skill
  bits** (blast deflect, rush parry, vanishing step), and giants play by
  other rules (half stagger, can't be thrown).

So each general gets, on top of its body:
1. an **exclusive skill**: a sim rule only it has (the warden's shield
   guards every height and sends ki blasts back);
2. **signature moves** in place of the Brawler's in several roles;
3. its **own three specials** (super1, super2, ultimate);
4. a **turn** at the mid-fight orb: the second half plays differently;
5. a **CPU personality** built from behaviours, not slider values;
6. one **lesson**: the player skill it tests, different from every other
   general's (§3).

## 2. Rules every kit follows

- **Readable.** Every exclusive mechanic has a tell the player can see
  and a currency they can drain (shield cracks, throat glow, plates, ki,
  talon glow). No coin flips (`bt3_sauce.md` §5).
- **No stalling** (SPEC_story §10.1): no healing, no free invulnerable
  escapes. Every defensive trick costs something visible and has a
  cooldown.
- **One lesson each.** No two generals share their best answer (§3).
- **The turn** happens at `general_health_drop_at` (50 %, where the first
  big orb already pops): the orb, then `boss_phase_transition_frames`
  where the general can't be hit or act, then the second half of its kit.
  It reuses the final boss's `boss_phase` state (SPEC_story §10.3):
  generals run phases 0-1, the final boss 0-2, one phase system and one
  test. The warden can reach its turn early by a second road (§4.4).
- **Whole kit at every stage.** Generals are drawn in any order, so the
  kit doesn't grow with the stage index. The CPU level
  (`StoryTuning.general_level`) changes how often it uses each piece and
  how short its tells are. A general drawn first is the same character as
  one drawn fourth, only less sharp.
- **Co-op.** Every kit works against 1-4 players under the boss token
  rule (one attack at a time), and each has a team answer.
- **Shop.** Signature moves that need a general's body or skill (the
  shield throw, the holds) stay exclusive. Each general teaches two lesser
  moves: beating it gives a pick of them (SPEC_story §7.5; "Shop teaches"
  below, from when the shop sold them). A
  borrowed move keeps its animation on the player's body, so the taught
  moves are ones that read without horns, shield or tail.
- **Sim rules as always:** state in `save_state`, numbers in tuning or
  MoveData, moves from `generate_moves.gd`, no libm.

Tags on each item: **[data]** MoveData / `generate_moves.gd` only,
**[rule]** a new sim rule, **[entity]** a new spawnable, **[cpu]** a brain
behaviour, **[model]** `build_fighter.py`, **[fx]** presentation only.
New attack animations are counted in §5.

## 3. At a glance

| General | Style | Exclusive skill | Specials (super1 / super2 / ultimate) | The turn | Tests |
|---|---|---|---|---|---|
| Grappler | walks you down; every strike leads to a grab | **Iron grip**: grabs in two heights, grab armour, holds you mash out of, can't be thrown | Mountain carry / Giant swing / Title match | **Heel turn**: throws chain, more grab armour | dodging grabs by height (duck the high, backflip the low), staying grounded |
| Zoner | mid range, backs off, fire everywhere | **Furnace**: heat per breath forces a vent; ground fire lingers; fireballs eat ki blasts | Firestorm / Fire breath / Dragon's furnace | **Stoked**: fire lasts longer, more heat before a longer vent | closing the gap, moving, waiting for the vent |
| Clawer | in your face, changing rhythm, feints | **Rend**: claws shred guard ki; frenzy speeds it up per hit landed, reset by a perfect dodge | Raptor rake / Crosswind / Flay | **Feral**: frenzy stops cooling down; whiffs cost it more | dodging instead of guarding, perfect dodges |
| Warden | patient wall at the centre, punishes | **Aegis**: the shield guards every height from the front, reflects ki blasts, cracks under smashes | Shield throw / Absorbing ward / Judgement | **Unbound**: the shield goes, fast two-handed palms | going round, throws, not attacking into counters |
| Phantom | never where you look, flanks, whip-tail pokes | **Veil**: vanishes out of hits for ki; illusions that cast no shadow | Hall of mirrors / Will-o'-wisps / Vanishing act | **Unmasked**: two illusions per teleport, cheaper veil, slower reappearance | reading the floor (shadows), draining its ki |
| Bulwark | slow, unstoppable, walks through everything | **Plate**: helm / breastplate / greaves armour by hit height, broken piece by piece | Avalanche / Fault line / Fortress fall | **Stripped**: sheds the rest, faster, no armour | hit heights, charge smashes, jumping shockwaves |

### Your tools against each general

★ the answer, ✔ works, ~ so-so, ✘ punished.

| Your tool | Grappler | Zoner | Clawer | Warden | Phantom | Bulwark |
|---|---|---|---|---|---|---|
| LIGHT string | ✘ grab armour eats it | ★ once you're in | ✔ after a perfect dodge | ✘ pushed off, countered | ★ short pokes bait its veil | ✘ armour, no flinch |
| Charge smash | ✔ on a whiffed grab | ✔ on the vent | ✘ it hits you out of the charge | ★ cracks the shield | ✘ it veils out | ★ breaks plates |
| Throw | ✘ reversed | ✔ | ✔ | ★ goes through the shield | ★ can't be veiled | ✘ until the breastplate breaks |
| Ki blast | ✔ only the spear answers it | ✘ swallowed by fireballs | ✔ checks its approach | ✘ reflected | ✔ forces a teleport (costs it ki) | ✘ chips the plate |
| Beam | ✔ | ~ its breath answers | ✔ | ✘ absorbed, sent back | ✘ it teleports round | ~ pushes it back, it keeps walking |
| Jump | ✘ caught in the air | ✔ over low fire | ~ | ~ | ✔ over the tail snare | ★ over the rings |
| Guard | ✘ grabs go through | ✘ the breath drains ki | ✘ shredded | ✔ | ✘ blink strikes from behind | ✘ the helm butt crushes it |
| Dodge | ★ duck high grabs, backflip low ones | ✔ sway through the breath | ★ the whole fight | ✔ | ★ away from the shadow | ✔ sway the ram |
| Get behind (sway, teleport, side smash) | ✔ | ★ close the gap | ✔ | ★ the shield faces one way | ~ it does this to you | ✔ |

## 4. Kits

### 4.1 Grappler, "the clinch" (`dragon_grappler`)

*Bull horns, lion mane, championship belt, wrist wraps.*

**Style.** A pro wrestler. Walks you down with open hands and a low
centre, never backs off, rarely throws more than two strikes in a row:
every strike is there to get it to arm's length. Slow, heavy strikes (as
now). A showman: after a big throw it plays to the crowd.

**Exclusive skill: Iron grip.**
- **Grabs in two heights** [rule]: a **high clinch** (arms raised) whiffs
  over a ducking victim; a **low leg pick** (crouched, hands low) can't be
  ducked but misses a backflip or a sway. Both go through guard and break
  like any throw (a timed guard press). A whiffed grab has a long
  recovery: the punish.
- **Grab armour** [data]: its grabs absorb one light hit in their startup
  (`armor_hits`), so jabbing it as it reaches gets you grabbed.
- **Holds** [rule]: its command grabs (not the clinch or the leg pick)
  hold instead of throwing at once: damage every few frames, the victim
  mashes to shorten it, and a teammate hitting the grappler frees them
  (the existing third-party `lock_broken`).
- **Can't be thrown** [rule]: a throw on it is reversed into its clinch.
  You don't out-grapple the grappler.

**Signature moves.**

| Role | Move | What it does |
|---|---|---|
| throw | Clinch | high grab, quick, breakable (today's long painful throw, made high) [data + rule: grab height] |
| heavy_low | Leg pick | low grab, trips you into a slam [data + rule: grab height] |
| heavy_high | Bull catch | anti-air grab that only catches an airborne victim (a jump, a launch), into a powerbomb [rule] |
| dash_attack | Spear | lunging tackle from 4-6 m, armour 1, knockdown; sway sideways and it slides past [data] |
| counter | Reversal | the counter stance catches a strike and turns it into an arm-lock hold [rule: hold] |
| ki_blast (Heel turn, target within 5.3 m) | Belt lasso | twirls its belt overhead (20 frames), then a high grab out to mid range: a break window on the taut belt, then it reels you to arm's length for little damage and you both recover together, so the clinch / leg pick that follows is a guess; duck it, sway off its line or break it; a miss leaves it open for 36 frames [rule: hold] |

**Specials.**
- **super1, Mountain carry:** stomps twice and lowers its horns (the
  tell), then runs across the arena with armour 2; on a catch it carries
  you and slams you down. Sway sideways and it overruns and stumbles.
- **super2, Giant swing:** a hold that spins you round and hurls you.
  The spin is a radial hit around it, so teammates and minions nearby get
  swept by your body.
- **ultimate, Title match:** beats its chest, horns glowing (1 s tell),
  then an unblockable command grab (Z-counterable: vanish it). On a catch:
  suplex, slam, piledriver, each with a mash window to break out early.

**The turn, Heel turn.** A landed grab can go straight into a second one
unless you break between them (a second break window). Grab armour 2. It
takes its belt off to lasso you (it replaced the Lackey toss, a minion
hurled at you, once generals fought alone).

**Tells and openings.** Arms high = clinch (duck). Belt twirling overhead =
lasso (duck, or sway late: it aims for its first 12 frames). Crouched with hands
low = leg pick (backflip, sway). Horns down and a stomp = spear or carry
(sway sideways). Every whiffed grab has a long recovery. After landing a
big throw it taunts, and taunts take extra damage (existing rule): time
for a charge smash.

**Tests:** dodging grabs by their height, punishing whiffs, staying on
the ground. **Punishes:** mashing jabs, jumping in, ducking on reflex
(the CPU answers repeated ducks with the leg pick, God Hand's answer to a
ducker, `god_hand_reference.md` "Enemies as a group").

**Co-op:** hit it to free a held teammate; spread out against the giant
swing.

**CPU personality** [cpu]: walk-down (steady approach, guard down, never
retreats), mixes grab heights, leg-picks a ducker, taunts after a landed
big throw, lassos someone who keeps away (at most every 5 s).

**Shop teaches:** Leg pick (heavy_low), Spear (dash_attack). **Keeps:**
holds, Bull catch, Reversal, the three specials.

**Story angle:** the monopolist: once it has hold of something it never
lets go.

### 4.2 Zoner, "the furnace" (`dragon_zoner`)

*Swept horns, jaw frill, gold gorget, long whiskers, coat tails; breathes
its beams from the mouth.*

**Style.** Keeps you at 5-8 m: backs off, strafes, breathes, lobs fire.
Weak up close (short string, no counter), so its whole kit is about
keeping you out.

**Exclusive skill: Furnace.**
- **Heat** [rule]: every breath and fireball adds heat, which cools
  slowly while it isn't breathing. At full heat it **vents**: about 1.5 s
  of coughing smoke, open to anything, taking extra damage. Its gorget
  and throat glow brighter with heat [fx], so you see the vent coming. A
  high-level zoner pauses to cool before it vents; that pause is your
  breather.
- **Burning ground** [entity: hazard]: its ground breath and lobbed
  fireballs leave fire patches that hurt whoever stands in them for a few
  seconds. Standing back lets the arena fill with fire, so staying away
  loses too.
- **Fireballs eat ki** [data]: its fireballs have a high `ki_power`, so
  your ki blasts are swallowed. Zoning the zoner loses.

**Signature moves.**

| Role | Move | What it does |
|---|---|---|
| ki_blast | Ember | quick, cheap small fireball (as now) [data] |
| ki_blast charged | Lobbed fireball | arcs to where you stand and leaves a fire patch; keep moving [data: projectile gravity + hazard] |
| heavy_low | Ground breath | breath aimed at the floor in a line, leaving a strip of fire [data + hazard] |
| heavy (close range) | Flame burst | a ring of fire around it that pushes you off (radial, push-off on guard); long recovery: bait it and punish [data] |
| (dodge) | Retreating breath | its backflip can cancel into the breath [rule: dodge into special] |

**Specials.**
- **super1, Firestorm:** three fireballs fanned out, each swallowing ki
  blasts.
- **super2, Fire breath:** the 7 m cone it has now, its main tool. Guarding
  it is a ki guard: standing in it behind your guard drains you [data].
- **ultimate, Dragon's furnace:** rears back and sweeps one long breath
  through 180° at one height. Head raised = a high sweep (duck under it);
  head lowered to the floor = a low sweep that burns the ground (jump it).

**The turn, Stoked.** Fire patches last longer and its embers leave small
ones too. Its heat cap rises (more breaths before a vent), but the vent
gets longer.

**Tells and openings.** Throat glow = heat (near full: wait for the
vent). The gorget flares before a breath. Head high or low before the
furnace. Flame burst has a long recovery.

**Tests:** closing distance (dash, sway through the breath, an offensive
teleport after a hit), moving instead of standing still, patience.
**Punishes:** standing back, ki-blast wars, guarding the breath.

**Co-op:** it breathes at one player at a time (the token); the other
walks in from the side.

**CPU personality** [cpu]: keeps a range band (backs off and strafes when
you get close), cools off near full heat (more at higher levels), flame
bursts when you're close and committed, lobs onto a player who stands
still.

**Shop teaches:** Flame burst (heavy), Ground breath (heavy_low; the fire
patch works on any body, since spawn moves carry their MoveData).
**Keeps:** heat, fireballs, Firestorm, Dragon's furnace. The breath super
joins the shop draw today once the zoner is beaten: keep it there or
pull it (§7).

**Story angle:** the industrialist: burns everything round it, leaves the
ground scorched and chokes on its own smoke.

### 4.3 Clawer, "the raider" (`dragon_clawer`)

*Raptor crest, long hooked talons, forearm blades, bare scaly shins,
bladed tail.*

**Style.** Always in your face, short reach, fast feet. Its strings change
rhythm and it feints. It doesn't guard: it dodges, like you. Light-bodied:
it takes full knockback and juggles easily, the only general that does.

**Exclusive skill: Rend.**
- **Guard shred** [data]: every claw hit you guard is a ki guard at a high
  price, and at 0 ki your guard crashes. Guarding the clawer is a losing
  game: dodge (God Hand: defence is a movement, `god_hand_sauce.md` §1).
- **Frenzy** [rule]: each hit it lands in a row raises its frenzy, and its
  talons glow hotter [fx]: faster startups and longer strings, up to a
  cap. Frenzy cools when it stops landing. A **perfect dodge** or a
  **knockdown** resets it to 0.
- **Thin skin** [data]: full knockback (no `knockback_taken_mult`
  discount), and a perfect dodge freezes it longer than anyone.

**Signature moves.**

| Role | Move | What it does |
|---|---|---|
| light string | Rakes | claw strings where one hit comes late (a rhythm break), so a mashed dodge whiffs early [data] |
| (in strings) | Twitch | a feint: starts a slash and cancels it into a side step, no hitbox; baits your dodge or counter [data] |
| heavy_high | Pounce | leaps from 3-6 m and dives claws first (an air lunge); anti-air it with the upper hook or sway; on a hit it lands on you for a three-rake maul [data] |
| heavy_low | Tail reaper | a radial low sweep with the bladed tail: backflip or jump [data] |
| dash_attack | Cross-up | dashes past you and slashes from behind (guard fails from behind) [data] |

**Specials.**
- **super1, Raptor rake:** pounce into a multi-hit flurry, ending in a
  tail flip that launches (the rush shape, with claws).
- **super2, Crosswind:** three passes through you from alternating sides.
  Before each it plants a foot on the side it comes from (the tell): sway
  the right way each time. A perfect dodge on the last pass leaves it
  reeling.
- **ultimate, Flay:** a lunging multi-slash that tears ki out of you on
  hit (2 bars) and fills its frenzy. Only with its frenzy at least half
  full.

**The turn, Feral.** Drops into a lower, wider prowl (gait). Frenzy no
longer cools between strings (only a perfect dodge or a knockdown resets
it), and a whiffed pounce costs it twice the recovery.

**Tells and openings.** Talon glow = frenzy (bright: dodge, don't guard).
Tail raised and a crouch before a pounce. The planted foot before each
crosswind pass. Whiffed pounces and cross-ups recover slowly.

**Tests:** dodging instead of guarding, perfect dodges, anti-air timing.
**Punishes:** holding guard, slow charge smashes, mashing dodges (the late
hit and the feint).

**Co-op:** frenzy built on one player resets when another knocks it
down, so teammates bail each other out.

**CPU personality** [cpu]: feints when you react to its startups, dodges
instead of guarding (`smart_dodge_chance` up, guard down), never
retreats, punishes whiffs at once.

**Shop teaches:** Tail reaper (heavy_low; a spinning sweep on a tailless
body), Pounce (heavy_high). **Keeps:** rend, frenzy, Twitch, Crosswind,
Flay.

**Story angle:** the raider: tears what it catches apart and takes the
pieces; Flay strips your ki.

**As built (2026-12-21).** Skill bit `rend` (`Fighter` "Rend" section,
numbers in `Tuning.boss` "Rend (Clawer)"), moves in `generate_moves.gd`
`_apply_clawer_kit`, CPU verbs `feint_chance`, `pounce_chance`, `no_guard`
(`Tuning.cpu`), test `tests/clawer_kit_test`. Choices the text above left
open:
- Frenzy is 0-6 points, +1 per clean hit (Flay +2 more per slash), cooling
  a point every 30 frames after 75 without a clean hit. Each point makes
  startups 7 % faster (frame skips, like Stripped; active frames,
  recoveries, leaps, dash-throughs, throws and charges keep their timing).
- "Longer strings": rakes 4 and 5 need 3 and 5 frenzy (`MoveData.min_frenzy`,
  also Flay's gate at 3 = half). Every landed rake adds a point, so a fresh
  string that lands reaches the fourth rake; on guard it stops at three; the
  fifth needs frenzy built earlier.
- Guard shred is data: the rakes guard only as ki guards at 18-28 ki each
  (a full string guarded costs about a bar); the 0-ki crash is the usual
  ki-guard rule.
- Thin skin: full knockback (`knockback_taken_mult` 1.0), and any perfect
  dodge on its strike resets frenzy and staggers it 44 frames (a perfect
  duck alone gives 40). This applies to every Crosswind pass, not only the
  last.
- Twitch is BLAST in the first three rakes' cancel window (a BLAST
  `cancel_into` entry with `MoveData.feint_sway`): 7 frames of wind-up,
  then a side sway (stick side, else alternating).
- Pounce and Raptor rake reuse the Bulwark's leap (`leap_height`, with a new
  `MoveData.leap_range`); a leap / dash-through heavy is never turned into a
  ki blast out of close range. Cross-up and Crosswind are a new dash-through
  (`MoveData.dash_through`): a run along the floor to that far past the
  target's latched spot, through bodies (no separation), then a snap round
  to face it. The Cross-up's run is short (9 frames), so the slash lands
  before a guard (12°/frame) turns round. Crosswind's passes chain
  unconditionally (`MoveData.chain_next`).
- Feral: frenzy stops cooling; a whiffed `whiff_punish` move (Pounce,
  Cross-up) recovers twice as long (drawn stretched).
- CPU: dodges every strike it can and never stands guarding (`no_guard`),
  feints when a rake is blocked or it sees you react, pounces from 3 m out.
- Not built: Feral's lower prowl (gait), the planted-foot tell before each
  Crosswind pass (they use the claw dash punch's wind-up), Flay's last slash
  knocking down, frenzy on the boss bar. The Pounce shows the Fortress
  fall's landing ring as its tell.

### 4.4 Warden, "the wall" (`dragon_warden`)

*Wide antlers, gold circlet, white beard, saffron sash, round shield on
the left arm.*

**Style.** A temple guardian. Holds the centre, steps forward behind the
shield, waits for you to commit, punishes. It turns everything you throw
at it back on you: counters for strikes, the shield for ki.

**Exclusive skill: Aegis.**
- **Shield guard** [rule]: its guard covers every height from the front
  (no high / mid / low guess against it), costs it no ki, and pushes your
  strings off (push-off). Front only (about 120°): the sides and back are
  open, and any guard already fails from behind.
- **Reflect** [rule]: a ki blast that meets the guarding shield flies back
  at its caster (new owner and team, back along its path). An ultimate goes
  through the shield and the ward.
- **Cracks** [rule + model]: a full-charge smash or a super on the shield
  cracks it (drawn on the model); the third crack breaks it. A
  wrong-height charge strike (from 30% charge) cracks the shield instead of
  crashing the guard. Throws go through, as every throw does.
- **Wide counter** [data]: its counter stance catches any hit of a string,
  not only the first, in its wider window (4 frames today).

**Signature moves.**

| Role | Move | What it does |
|---|---|---|
| heavy | Shield bash | quick, short, push-stop (freezes you), opens its string; also comes out of guard stun (a reversal out of block) [data + rule: guard cancel] |
| heavy_high | Rim strike | overhead with the shield's rim; crushes a low guard [data] |
| heavy_low | Shield skid | slides the shield's edge along the floor at your shins [data] |
| dash_attack | Shield charge | charges behind the shield, guarding its front all the way, knockdown; sway round it and hit its back as it skids [data + rule: shield guard while moving] |
| throw | Pin and palm | pins you under the shield, palm strike [data] |
| counter | Turn the tide | today's harder counter: bash into palm [data] |

**Specials.**
- **super1, Shield throw:** throws the shield as a returning disc: out on
  a curve and back to its arm, hitting once going out and once coming back
  (from behind, on the return). While it flies the warden has no shield
  guard, only the usual guard by pose: your window. If the warden is hit
  while the shield is out, it fails to catch it: the shield lands on the
  floor and the warden fights without it until it walks over and picks it
  up [entity: returning projectile + prop].
- **super2, Absorbing ward:** raises the shield in a glowing ward. Every
  ki blast or beam that hits it during the ward is stored, then released
  as one fire beam, stronger for each thing stored (a weak wave if nothing
  was). The ward doesn't turn: walk round it and hit its back. Don't shoot
  [rule].
- **ultimate, Judgement:** a counter ultimate. It takes a stance with its
  eyes glowing (about 1.5 s). Any strike or ki on it in that window sets
  off a retaliation (shield bash, antler toss, the shield dropped on you
  where you lie). If nothing hits it, it ends with a short shockwave and
  is open. The answer is to not attack, or to throw it (grabs beat
  counters).

**The turn, Unbound.** At 50 %, **or when the shield breaks**, whichever
comes first (breaking the shield is the second road): it drives the shield
into the floor, where it stays as a prop, and fights two-handed: faster
palm strings, a wider counter window, no shield guard, no reflect.

**Tells and openings.** Shield pushed forward = shield charge (sway
round). Glowing ward = don't shoot. Judgement stance = don't strike. Rim
raised overhead = high (don't guard low). Shield in the air = no shield
guard. Shield on the floor = it is going to get it (stand in the way).

**Tests:** going round (sways, teleports behind, side smashes), throws,
patience against counters, cracking the shield with charge smashes.
**Punishes:** ki spam, strings into the shield, attacking into Judgement.

**Co-op:** the classic team boss: the shield faces one player while the
other hits its back.

**CPU personality** [cpu]: walks forward behind its guard, watches your
attack before answering (God Hand's "watch"), turns to face a flanker
(slowly while guarding, so the back stays a target), goes to pick up the
shield, raises the ward when you charge ki or fire.

**Shop teaches:** Turn the tide (counter), Shield charge (dash_attack,
drawn as a shoulder charge on a shieldless body). **Keeps:** shield guard,
reflect, shield bash, Shield throw, Absorbing ward, Judgement.

**Story angle:** the clan's priest: preaches the hoard's doctrine and
turns every argument back on you.

**As built (2026-12-21).** Skill bits `aegis` and `frost` (`Fighter`
"Aegis" / "Frost" sections, numbers in `Tuning.boss`), the thrown /
dropped / planted shield is `WardenShield`, moves in `generate_moves.gd`
`_apply_warden_kit`, CPU verbs `shield_advance_*`, `guard_bash_chance`,
`ward_*_chance`, `stance_ultimate_range`, `fetch_shield_chance`
(`Tuning.cpu`), test `tests/warden_kit_test`.

**Added: frost.** The wall is cold. Every hit of the Warden's, and every
strike of yours on its raised shield, fills a frost gauge on *you* (0-100:
20 per strike on the shield, 8 a palm, 15-40 a heavy or throw).
- The fuller it is the slower you walk (up to 30 %) and the bluer you
  look. After 90 frames without more it thaws (15 a second); charging ki
  melts it much faster.
- Full, you freeze on the ground as soon as you flinch: 80 frames in a
  block of ice, 6 fewer per button mashed. The next hit shatters it for
  20 % more damage. Afterwards no frost sticks for 5 s, so it can't loop.
- Guarding takes 40 % of a hit's frost and never the last point: a guard
  can't be frozen.
- Its ki is ice instead of fire (`ki_fx = &"ice"`): the ward's "fire beam"
  is an ice beam, Judgement's closing shockwave a frost ring.

Choices the text above left open:
- The shield covers 60° to each side and holds any height in one pose. It
  can walk while guarding (55 % speed) and turns at a quarter speed.
- One super cracks the shield once (75 frames between cracks). Ki from a
  super (a beam) cracks it; a plain ki blast is reflected.
- Wide counter: any strike of a string or a heavy, in the stance's window.
- The Shield bash out of a block comes from guard stun frame 4, so strings
  into the shield are punished in reach. The CPU does it 15-60 % of the time.
- Shield throw needs the shield; Unbound it throws a disc of ice instead,
  which is gone once home. The disc's bow closes at the target's spot.
- Absorbing ward stores up to 4 (a blast 1, a beam 2), +40 % power each past
  the first;
  it is open while it winds up and after the release.
- Not built: the shield stuck in the floor has no collision, no sound of
  its own for any of this (existing sounds are reused), cracks or frost on
  the boss bar.

### 4.5 Phantom, "the shell game" (`dragon_phantom`)

*Hood, gold mask, tattered cape, whip tail.*

**Style.** Never where you look: teleports to your flanks and back, pokes
with its whip tail from mid range, never trades blows head on. It fights
on ki: when it runs dry it must charge in the open.

**Exclusive skill: Veil.**
- **Veil** [rule]: when a clean hit would land, it vanishes instead and
  reappears near you, like a vanish escape, for 1.5 ki bars and a cooldown.
  Not against throws, not during its own attack's active frames, not while
  charging ki, and never at 0 ki. Its ki bar is the fight's currency
  (drawn on its boss bar [fx]): every save is paid for, so it never stalls
  for free.
- **Illusions** [entity]: from the turn on (and in Hall of mirrors), a
  teleport leaves an illusion where it stood: a hollow copy that mirrors
  its moves. Lock-on can pick it, so the lock doesn't give the real one
  away. It pops in one hit and never deals damage; popping one wastes your
  attack and gives the phantom a little ki. **Illusions cast no shadow**,
  and only the real mask glints [fx].
- **Shadow first** [fx]: before every reappearance its shadow shows on the
  floor for a few frames, on all its teleports.

**Signature moves.**

| Role | Move | What it does |
|---|---|---|
| heavy_high | Whip tail | fast tail lash at about 3.5 m, high (duck it) [data] |
| heavy_low | Tail snare | low lash at range that trips you (knockdown); jump it [data] |
| dash_attack | Blink strike | a short teleport through you and a slash from behind; the cape flares first (the tell): dodge [data + rule: teleport inside a move] |
| throw | Cloak drag | wraps you in the cape, teleports with you, drops you from above [rule] |
| counter | Mirror step | the counter stance vanishes and strikes from behind [rule] |

**Specials.**
- **super1, Hall of mirrors:** splits into four around you (three
  illusions). All four lunge at once and only the one with a shadow hits.
  Hit it first (that ends the rest) or dodge away from it.
- **super2, Will-o'-wisps:** three slow homing flames that come at you
  from the sides while it moves in: crossfire.
- **ultimate, Vanishing act:** it leaves the arena for about 2 s (a fixed
  time, then a guaranteed attack: a set-up, not a stall), then strikes
  with a huge slash from a seeded direction. Its shadow shows on the floor
  first: watch the floor and dodge away.

**The turn, Unmasked.** The gold mask cracks: two illusions per teleport
and a cheaper veil, but every reappearance takes longer (more time to read
the shadow).

**Tells and openings.** The shadow before every reappearance; no shadow
under illusions; the cape flare before a blink strike; low ki = it will
charge soon (attack then); during its own attacks it can't veil (punish
its whiffs).

**Tests:** reading the floor, attrition (cheap pokes that make it spend
ki rather than big combos), throws.
**Punishes:** big combos and charge smashes (it veils out), locking on and
trusting the lock.

**Co-op:** a team drains its ki faster; one player pops illusions while
the other watches the shadows.

**CPU personality** [cpu]: flanks by teleport (today's
`teleport_flank_share`), recharges when dry (backs off and charges), leaves
illusions on the side it isn't attacking from, veils only when it can pay.

**Shop teaches:** Whip tail (heavy_high; a spinning back kick on a
tailless body), Blink strike (dash_attack). **Keeps:** veil, illusions,
Cloak drag, Mirror step, the three specials.

**Story angle:** the shell company: never where the money is; only the
one with a shadow is real.

**As built (2026-12-21).** Skill bit `veil` (`Fighter._try_veil`, numbers
in `Tuning.boss` "Veil (Phantom)"), moves in `generate_moves.gd`
`_apply_phantom_kit`, CPU knobs `recharge_*`, `poke_chance`
(`Tuning.cpu`), test `tests/phantom_kit_test`. Choices the text above
left open:
- A veil costs 1.5 bars with a 240-frame cooldown; Unmasked, 0.75, but
  every reappearance takes 8 frames longer. It can't veil during any part
  of its own attacks, recovery included.
- An illusion is a real `Fighter` with `illusion_of` set, in slots of its
  own (`MatchDirector.ILLUSION_SLOT_BASE`, never a player's or a crowd
  enemy's). It copies the phantom's state each tick and isn't counted for
  round ends, waves, the field cap or revives. At most 4 at once, 3 s
  each; popping one gives the phantom a quarter bar. "On the side it isn't
  attacking from" is where they are placed, not a CPU choice.
- Moves that teleport are data: `MoveData.blink*` (vanish for the lunge,
  come out past / behind / in a ring round the target). Hall of mirrors
  and Vanishing act are two moves chained, the second one the strike.
- The lock may pass to an illusion by a seeded pick when they appear.
- Cloak drag is the usual throw up to its break window, then both are gone
  16 frames and you drop from 2.8 m, 4 m away.
- Not built: a dedicated ki bar on the boss bar (the ki strip on it is
  drawn thicker), a crack animation (the left half of the mask just goes).

### 4.6 Bulwark, "the fortress" (`dragon_bulwark`)

*Helm with ram horns, pauldrons, breastplate, greaves, side tassets, club
tail.*

**Style.** Slow and unstoppable. Walks straight at you through anything,
doesn't dodge, rarely guards: it takes your hit and swings back. Huge,
slow single blows with long wind-ups.

**Exclusive skill: Plate.**
- **Armour by height** [rule + model]: helm (HIGH hits), breastplate
  (MID), greaves (LOW). A hit at a plated height deals a fraction of its
  damage and wears that piece (light hits a little, heavies more, charge
  smashes most); at 0 the piece breaks off and falls, and the model hides
  it [fx]. You pick the height with the stick on HEAVY (forward high,
  neutral mid, back low).
- **What a broken piece opens:** helm, high hits stagger it and the upper
  hook launches it; breastplate, it flinches to mid hits and can be
  thrown; greaves, sweeps knock it down.
- **Shrug** [rule]: while a piece holds, hits at that height don't flinch
  it, and right after its plate absorbs a hit it can answer at once (an
  armour cancel into its hammer fist).
- **Unthrowable while plated** [rule]: a grab slips off the breastplate.
- **Walks through fire** [data]: ki blasts only chip the plates; a beam
  pushes it back but it keeps walking.

**Signature moves.**

| Role | Move | What it does |
|---|---|---|
| heavy | Hammer fist | both fists down, huge damage, long wind-up, armoured [data] |
| heavy_high | Helm butt | ram-horned headbutt that crushes a guard [data] |
| heavy_low | Club tail | radial tail spin at shin height: backflip or jump [data] |
| dash_attack | Siege ram | armoured shoulder charge across the arena; it scrapes the floor twice first; sway, and it stumbles at the end [data] |
| getup_attack | Quake rise | gets up with a stomp: a low shockwave ring [data + hazard] |

**Specials.**
- **super1, Avalanche:** three stomping steps toward you, each sending a
  shockwave ring along the floor (it hits only at the ring's edge: jump
  each one), the third the biggest. A jump-rope rhythm.
- **super2, Fault line:** slams the ground; a crack runs along the floor
  at you and knocks you down (low): jump or sway.
- **ultimate, Fortress fall:** leaps high and comes down where you stood
  when it jumped (its shadow grows there), with a big ring on landing. Get
  out from under it, then jump the ring. It is stuck in the floor after:
  the punish.

**The turn, Stripped.** At 50 % it tears off whatever plates are left and
roars: no armour, full damage taken, faster walk and strikes, a brawler
for the second half. Breaking plates early makes the first half shorter;
it doesn't bring the turn forward.

**Tells and openings.** Every big blow winds up high and long. A lifted
leg = stomp or ring. Floor scrapes = siege ram. A growing shadow =
fortress fall. Long recovery after a ram, a fall or a hammer fist.

**Tests:** choosing hit heights, charge smashes, jumping rings, punishing
long recoveries.
**Punishes:** jab strings (no flinch, and it answers through them),
guarding (helm butt), throwing too early.

**Co-op:** two players break two pieces at once; jump the rings together.

**CPU personality** [cpu]: walks through (never retreats, never dodges,
keeps walking into projectiles), answers through its armour, stomps a
player who stays close on the ground.

**Shop teaches:** Club tail (heavy_low), Siege ram (dash_attack, with its
armour). **Keeps:** plates, Shrug, Avalanche, Fault line, Fortress fall.

**Story angle:** the enforcer: armour bought with the hoard, and you strip
its protections one by one.

**As built (2026-12-20).** Skill bit `plates` (`Fighter._try_plate`,
numbers in `Tuning.boss` "Plate (Bulwark)" / "Shockwaves (Bulwark)"),
moves in `generate_moves.gd` `_apply_bulwark_kit`, test
`tests/bulwark_kit_test`. Choices the text above left open:
- The hit that breaks a piece lands in full (a reward for the smash that
  does it); plates don't apply while it is knocked down or guard-crashed,
  and a plated hit can't KO (like armour). Pauldrons go with the
  breastplate, the side tassets with the greaves; the ram horns and
  gauntlets stay. The model hides a broken piece through a tag in its
  UV.y (`build_fighter.py` `armour()`) that the toon shaders discard.
- "Faster strikes" when Stripped: startups and recoveries run
  `stripped_attack_speed` faster (an extra frame now and then); active
  frames, spawns, the leap and throws keep their timing.
- A playable Bulwark in Balanced stats has `balanced_plate_points_scale`
  plates.
- Helm butt crushes a guard through a new `MoveData.crushes_guard`.
- Rings and the Fault line crack are `Hazard` shapes (RING, a moving
  CRACK); only the low guard holds them, at a ki price (Fortress fall's ring:
  nothing does, like every ultimate, `roster_kits.md`).
- Not built: the plate wear shown on the boss bar, crack decals, falling
  plate props (the broken piece just disappears with a burst of debris).

### Damage and balance (2026-12-28)

What a landed special does to a standing Brawler (1000 health, full boss
stats; `tools/special_damage.tscn`, held to a band by
`tests/general_specials_test`: 2-bar supers 40-80, ultimates 70-115; the
roster's do 47-85 and 81-110):

| General | super1 | super2 | ultimate |
|---|---|---|---|
| Grappler | 50 | 60 | 107 (was 117) |
| Zoner | 45 (was 30) | 43 | 95 (was 11: its one hit floored you) |
| Clawer | 63 | 48 (was 34) | 75 (was 30), plus the ki it tears off |
| Warden | 45 (was 35) | 76 full, 15 empty (was 9) | 95 (was 73) |
| Phantom | 48 | 45 | 93 (was 83) |
| Bulwark | 43 (was 14) | 46 (was 19) | 94 (was 56) |

- **Fire burns once** per `fire_patch_hit_interval_frames`, however many
  patches overlap (`Fighter._burn_wait`): Ground breath did 110, now 50
  to someone who stands in it for its whole 4 s.
- Phantom's wisps do 45 at arm's length and from 4.5 m out, but 15 (one of
  the three) at 2-3 m.
- Clawer's Pounce 44 -> 29; Grappler's Leg pick 30 -> 23, Clinch 35 -> 31,
  and less on Bull catch and Reversal.
- Bodies: Zoner and Clawer got health and damage, Phantom lost some of both
  and pays more for veils and teleports, Warden trades a little health for
  damage.

CPU vs CPU, level 5, mean win % against the other generals (28 rounds per
pair, two seeds; before: 16 rounds, one seed): Grappler 61 -> 49, Zoner
70 -> 57, Clawer 7 -> 49, Warden 38 -> 54, Phantom 89 -> 40, Bulwark
35 -> 50. Single pairings still lean hard (Grappler over Phantom, Clawer over
Grappler).

**Every story level (3-7).** Some kits gain far more from sharp reactions
than others (at level 7 the Grappler won 3 %, the Phantom 90 %; at level 3
the Zoner 85 %, the Warden 15 %), so each general's CPU has its own skill
per level (`level_skills` in `CpuTuning.boss_profiles`, 0..1; the roster's
is even steps). Level 5 is the anchor, 0.714 for all. Mean win % now:

| Level | Grappler | Zoner | Clawer | Warden | Phantom | Bulwark | rounds per pair |
|---|---|---|---|---|---|---|---|
| 3 | 48 | 58 | 50 | 43 | 40 | 61 | 24 |
| 4 | 46 | 62 | 40 | 48 | 52 | 52 | 10 |
| 5 | 50 | 46 | 62 | 38 | 48 | 56 | 10 |
| 6 | 54 | 46 | 46 | 40 | 56 | 58 | 10 |
| 7 | 48 | 62 | 41 | 49 | 54 | 46 | 24 |

(4 to 6 were measured before the last small nudges to levels 3, 4, 6 and 7.)
- The Belt lasso (added after this table) left the Grappler's mean where it
  was, with / without it: 55 / 58 at level 3, 53 / 55 at 5, 48 / 48 at 7 (24
  rounds per pair, same seeds).
- The Grappler's strings grow with its skill (`max_string_hits`, two hits at
  level 3, the whole string at 7): sharp opponents break its grabs, and two
  hits a string was all the rest of its damage.
- The Zoner uses fewer Flame bursts and supers at low levels: they did most
  of its damage there.
- The top is steep: 0.02 of skill near 1.0 moves a win rate by 10-20 points.
- Only against each other. Against the roster (Balanced stats) all six win
  80-100 % at level 3 and 2-40 % at level 7.

## 5. Building blocks

Shared pieces, so six kits don't mean six engines:

| Block | What | Generals | New sim state | Size |
|---|---|---|---|---|
| `CharacterDef.skills` | BT3-style skill bits (`shield_guard`, `reflect`, `plates`, `heat`, `frenzy`, `veil`, `unthrowable`...), each read at one place in the sim; numbers in a new `BossTuning` (`data/tuning/boss.tres`) | all | none (def data) | S |
| General phases | `boss_phase` + transition (SPEC_story §10.3) on generals, at `general_health_drop_at` or a skill's trigger | all | `boss_phase`, `phase_frames` (already planned for step 7) | M, shared with step 7 |
| Grab heights | `MoveData.height` on throws: HIGH whiffs on a duck, LOW misses a backflip | grappler | none | S |
| Holds | THROWN with a struggle: damage per interval, mashing shortens it, a third-party hit frees (existing `lock_broken`) | grappler | hold frames, struggle count | M |
| Reflect | a ki blast meeting a shield guard changes owner and team and heads back | warden | blast caster and velocity | S |
| Store and release | a guard pose that stores the `ki_power` it takes and fires a beam scaled by it | warden | stored power | M |
| Returning projectile + prop | `spawn_kind &"boomerang"`: out on a curve and back to the caster; dropped if the caster is in hitstun when it returns; lies on the floor until picked up | warden | position, leg, dropped | M |
| Piece durability | points per piece and broken flags; the model hides broken pieces | warden (shield), bulwark (3 plates) | ints | M (+ model) |
| Hazard | one entity for a lingering patch (fire) or an expanding ring (shockwave): shape, radius growth, lifetime, height band, hit interval | zoner, bulwark | position, radius, age | M |
| Lobbed shot | gravity on a ki blast, aimed to land on the target's spot | zoner | none new | S |
| Meters | heat, frenzy, veil cooldown: one int each on the fighter | zoner, clawer, phantom | ints | S each |
| Feint, guard shred, cross-up | MoveData only: a move with no hitbox and cancels; a steep KI_GUARD cost; a lunge that passes the target | clawer | none | S |
| Teleport inside a move | a move that teleports partway through (blink strike, cloak drag, mirror step) | phantom | uses the TELEPORT state | M |
| Illusions | hollow team-1 fighters spawned through the wave spawner: one hit, no damage, no gold or orbs, no shadow, targetable | phantom | spawn records (as wave enemies) | L |
| CPU verbs | behaviours a boss profile switches on, as data: walk-down, keep a range band, cool off, feint, dodge instead of guard, retrieve a prop, recharge when dry, walk through, taunt after a throw, lasso | all | brain state (`CpuBrain.save_state`) | M-L |
| Shop exclusion | signature moves marked exclusive (`MoveData.exclusive` or a list in `StoryTuning`) and left out of `shop_moves` | all | none | S |

- **Animation is the long pole**, more than the code: about 6-8 new
  attack tracks per general (~40 in all), each started from the closest
  existing one (the tail reaper from the sweep, the hammer fist from the
  finisher's hammer, Crosswind's passes from the dash punch).
- **Model:** separable pieces in `build_fighter.py` for the bulwark's
  three plates and the warden's shield (hidden per piece from sim state,
  with crack decals), and the shield as its own prop while thrown or on
  the floor.
- **Spec fit:** SPEC_story §10.1 gives bosses "a CpuBrain profile, not
  character-specific code". The CPU verbs keep that rule: each verb is a
  generic behaviour any profile can switch on, with no
  `if id == &"dragon_warden"` in the brain.
- **Final boss check** (SPEC_story §10.3): no general carries a weapon
  besides the shield, so the greatsword stays unique. The zoner is the
  only general that breathes, and the final boss's breath punishes range
  rather than playing a zoning game. Its phase 2 brawling (Tiger Joe,
  claws) should not reuse the clawer's frenzy or shred.

## 6. Build order

Each step is a playable general with a test scene per skill (scripted
inputs prove the rule: the reflected blast hits its caster, a HIGH hit
wears the helm), a save/load round trip of the new state,
`determinism_lint_test`, `rollback_test`, `net_bench` determinism and a
`coop_sim story=` fight-length check.

1. **Framework + Warden:** skills, general phases, shop exclusion, the
   first CPU verbs; shield guard, reflect, cracks, the returning shield,
   the ward, Judgement. Your example, and the general with the most rules.
2. **Bulwark:** plates by height, the hazard entity (rings).
3. **Zoner:** heat, fire patches (the same hazard), lobbed shots.
4. **Grappler:** grab heights, holds, Bull catch, lackey toss (now the Belt lasso). After this
   step a whole run (4 generals) has real kits.
5. **Clawer:** shred, frenzy, feints, Crosswind.
6. **Phantom:** veil, teleport moves, shadows, illusions (the biggest
   piece, last).

Until its step lands, a general keeps its current kit, so runs keep
working throughout.

## 7. Decisions for you

1. **Exclusive vs taught:** signatures stay out of the shop and each
   general teaches two lesser moves (§2), instead of every role move
   joining the shop (SPEC_story §7.1 today). The zoner's breath super
   joins the shop draw today: keep it there or pull it?
2. **The turn at the mid orb** for every general, with the warden's
   second road (shield broken)?
3. **Phantom illusions** (the one L-sized block): keep them, or build a
   cheaper phantom with the veil and shadows only (Hall of mirrors and
   illusions cut)?
4. **Lackey toss:** the grappler throwing its own minions at you, with
   their gold spilling out: in or out? (Out, 2026-12-28: generals fight
   alone; the Belt lasso took its place.)
5. **Build order:** warden first (your example), or another general?
6. **Names:** still placeholders ("Grip General"...). The "story angle"
   lines are suggestions for their story pieces, not names.
