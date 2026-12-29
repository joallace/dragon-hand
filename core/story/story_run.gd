class_name StoryRun
extends RefCounted
## One story mode run (docs/SPEC_story.md §2-§4): a ladder of stage matches
## ending at the HQ. Plain data between matches, never sim state: a stage is
## an ordinary co-op Waves match built by stage_config(), and its outcome
## (result_from(director), read from the sim at MATCH_OVER, the same on every
## peer) is folded in by apply_result(). Saved as to_dict() by StorySave.
##
## The world map (§8, StoryMap Tuning.story.map_id): the run stands on a
## `node` and walks on with move_to() (a run operation, checked by
## can_move()); its fights are the stages, in order (`stage` = fights beaten
## = index of the next one). Every fight node gets a general from the seed
## (node_general: all different while the pool lasts), so a fork offers two
## generals the run hasn't met; `generals` holds the walked path's (the first
## branch's ahead of the run, until it picks). Shop nodes open the shop,
## give nodes take gold for the ending (give()).
##
## Gold: each stage's budget and health drops come from Tuning.story
## (StoryStage plays them), each player's pickups add to their `gold`. The
## shop (§7, on shop nodes: buy()) spends it on the player's build
## (StoryBuild: max health, ki bars, armour, passives, moves into roles),
## health drinks, a hired CPU ally and the run's one continue. Every purchase
## is a run operation checked by can_buy() (online: the host validates
## guests' requests with it, §12).
##
## Beating a dragon general owes every player a pick of its powers (§7.5):
## `boon` in the player dict until take_boon(). Those moves come from nowhere
## else: the shop never sells a general's.

const FORMAT_VERSION := 3
const RUNNING := &""
const CLEARED := &"cleared"
const LOST := &"lost"
const FULL_PERMILLE := StoryStageConfig.FULL_PERMILLE
## from_dict() caps (structural sanity for file data).
const MAX_PLAYERS := 4
const MAX_GOLD := 1 << 30
const MAX_BOUGHT := 99

var seed_value: int = 0
## Stages beaten so far = index of the next stage.
var stage: int = 0
## The generals drawn for this run, in stage order (the HQ's boss is
## Tuning.story.final_boss).
var generals: Array[StringName] = []
## One per human: {"slot", "character", "color" (palette index, -1 = the
## character's own colour), "health_permille", "gold", "revived",
## "build" (StoryBuild dict), "bought" ({item id: count}), "boon" (the
## beaten general whose power they still have to pick, &"" = none)}.
## health_permille is the health carried out of the last stage;
## stage_config adds the stage start top-up, except for a player who ended
## the stage down ("revived": they start at their revive health alone,
## SPEC_story §6.4).
var players: Array[Dictionary] = []
## The hired CPU ally (§7.3), {} when none: {"character", "owner" (the
## hiring player's slot: its pickups go to that purse), "health_permille",
## "revived"}. Gone when it ends a stage down.
var ally: Dictionary = {}
## Continues left (bought in the shop, at most one per run, §4).
var continues: int = 0
## Gold picked up over the whole run / given away (allies hired count as
## given), for the ending (§9).
var picked_gold: int = 0
var given_gold: int = 0
## RUNNING, CLEARED or LOST.
var result: StringName = RUNNING
## A stage match is under way: a run loaded in this state was quit mid-stage
## and is lost (no save inside a stage, SPEC_story §11).
var in_stage := false
## The last stage was lost and a continue spent on it: the ladder offers the
## retry (cleared by the next stage result).
var retrying := false
## Playable dragon generals' stat mode for this run (false = Balanced default
## in story mode, true = full Boss stats). The story screen no longer offers
## Boss: new runs are Balanced; kept so saved runs still load.
var boss_stats := false
## The world map walked (data/story/maps/<id>.tres).
var map_id: StringName = &""
## The node the run stands on (index into the map's nodes).
var node: int = 0
## Every node walked, from the START to `node` (the branches taken).
var path: PackedInt32Array = PackedInt32Array([0])
var _map: StoryMap
## fight node -> general (node_general), built on first use.
var _node_generals: Dictionary = {}


## A new run for `characters` (one per human, slots 0..n-1) on the map
## Tuning.story.map_id, its fights' generals drawn from `run_seed` without
## repeats while the pool lasts. `colors`: each player's palette pick (a
## party's; missing = the character's own colour).
static func create(run_seed: int, characters: Array[StringName], p_boss_stats := false,
		colors := PackedInt32Array()) -> StoryRun:
	var r := StoryRun.new()
	r.seed_value = run_seed
	r.boss_stats = p_boss_stats
	r.map_id = Tuning.story.map_id
	var m := r.map()
	if m != null and m.validate() == "":
		for k in m.fight_count() - 1:
			r.generals.append(r.node_general(m.first_path_fight(0, k)))
	else:
		# Content error (the map is fixed data, in ContentHash): the run can't
		# walk anywhere; tests/story_map_test checks the shipped map.
		push_error("StoryRun: map '%s' is missing or broken (%s)" % [r.map_id,
				m.validate() if m != null else "not found"])
		r.generals = draw_generals(run_seed, Tuning.story.general_pool, Tuning.story.generals_per_run)
	for i in mini(characters.size(), MAX_PLAYERS):
		r.players.append({
			"slot": i, "character": characters[i], "color": colors[i] if i < colors.size() else -1,
			"health_permille": FULL_PERMILLE, "gold": 0, "revived": false,
			"build": StoryBuild.empty(), "bought": {}, "boon": &"",
		})
	return r


## `count` generals from `pool`, shuffled by `run_seed` (seeded RNG; the same
## draw on every peer). No repeats unless the pool is smaller than `count`.
static func draw_generals(run_seed: int, pool: Array[StringName], count: int) -> Array[StringName]:
	var out: Array[StringName] = []
	if pool.is_empty():
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed
	var bag: Array[StringName] = []
	while out.size() < count:
		if bag.is_empty():
			bag = pool.duplicate()
		var i := rng.randi_range(0, bag.size() - 1)
		out.append(bag[i])
		bag.remove_at(i)
	return out


func stage_count() -> int:
	return generals.size() + 1


func is_over() -> bool:
	return result != RUNNING


## More than one player walks this run (its own save file, StorySave).
func is_party() -> bool:
	return players.size() > 1


## Colour player `p` (a `players` entry) wears, as MatchConfig.color_of does.
static func color_of(p: Dictionary) -> Color:
	var pick := int(p.get("color", -1))
	if pick >= 0:
		return Tuning.colors.color(pick)
	var def := CharacterRegistry.load_def(StringName(p.get("character", &"")))
	return def.color if def != null else Tuning.colors.color(int(p.get("slot", 0)))


## The last stage, the clan leader's.
func is_hq(index: int) -> bool:
	return index == stage_count() - 1


## Boss of stage `index`: its general, or the final boss at the HQ.
func boss_for(index: int) -> StringName:
	return generals[index] if index < generals.size() else Tuning.story.final_boss


## Seed of stage `index`'s match, derived from the run seed (integer mix,
## the same everywhere).
func stage_seed(index: int) -> int:
	return (seed_value * 31 + (index + 1) * 0x9E3779B1) & 0x7FFFFFFF


# --- world map (§8) -----------------------------------------------------------

## The map this run walks (cached), or null when it is missing.
func map() -> StoryMap:
	if _map == null and map_id != &"":
		_map = StoryMap.load_map(map_id)
	return _map


## The node the run stands on, or null without a map.
func current_node() -> StoryMapNode:
	var m := map()
	return m.node(node) if m != null else null


## Kind of the current node (START without a map).
func current_kind() -> StoryMapNode.Kind:
	var n := current_node()
	return n.kind if n != null else StoryMapNode.Kind.START


## The general fight node `i` would bring (its STAGE's; the HQ: the final
## boss; other nodes: &""). The run's fights (HQ aside), in stage order then
## node order, take Tuning.story.general_pool shuffled by the seed: all
## different while the pool lasts (draw_generals), the same on every peer.
func node_general(i: int) -> StringName:
	var m := map()
	if m == null or m.node(i) == null or not m.node(i).is_fight():
		return &""
	if m.node(i).kind == StoryMapNode.Kind.HQ:
		return Tuning.story.final_boss
	if _node_generals.is_empty():
		var fights: Array[int] = []
		for k in m.fight_count() - 1:
			for f in m.fights_at(k):
				fights.append(f)
		var drawn := draw_generals(seed_value, Tuning.story.general_pool, fights.size())
		for k in mini(fights.size(), drawn.size()):
			_node_generals[fights[k]] = drawn[k]
	return _node_generals.get(i, &"")


## The node of stage `index`'s fight: the one walked, else the one ahead
## along the first exits, else the first of that index, else -1.
func stage_node(index: int) -> int:
	var m := map()
	if m == null:
		return -1
	for i in path:
		if m.stage_index(i) == index:
			return i
	var ahead := m.first_path_fight(node, index)
	if ahead >= 0:
		return ahead
	var all := m.fights_at(index)
	return all[0] if not all.is_empty() else -1


## Arena of stage `index` (its map node's; the default arena without one).
func arena_of_stage(index: int) -> StringName:
	var m := map()
	var i := stage_node(index)
	return m.node(i).arena_id if m != null and i >= 0 else ArenaCatalog.DEFAULT


## The run stands on the next stage's fight: Fight starts it.
func at_fight() -> bool:
	var m := map()
	return not is_over() and not in_stage and m != null and m.stage_index(node) == stage


## The run may walk on from its node: not on a fight still to win.
func can_leave() -> bool:
	var m := map()
	if is_over() or in_stage or m == null:
		return false
	var k := m.stage_index(node)
	return k < 0 or k < stage


## Nodes the run can walk to from here (two at a fork; none on a fight
## still to win).
func exits() -> PackedInt32Array:
	return map().next_of(node) if can_leave() else PackedInt32Array()


## Why the run can't walk to node `to` now, or "" if it can (online: the
## host's check of a guest's request, §12).
func can_move(to: int) -> String:
	if is_over():
		return "over"
	if in_stage:
		return "in stage"
	if map() == null:
		return "no map"
	if not can_leave():
		return "fight first"
	if not map().next_of(node).has(to):
		return "not next"
	return ""


## Walk to node `to` (see can_move). Onto a fight, its general becomes that
## stage's (the branch picked at a fork). True when moved.
func move_to(to: int) -> bool:
	if can_move(to) != "":
		return false
	node = to
	path.append(to)
	var k := map().stage_index(to)
	if k >= 0 and k < generals.size():
		generals[k] = node_general(to)
	return true


## Tools and tests: put the run before stage `index` as if it had walked
## the first exits from node 0 (on the node just before that fight: the
## shop for every stage after the first; on the fight itself when it is
## node 0) with `index` stages beaten.
func goto_stage(index: int) -> void:
	stage = index
	node = 0
	path = PackedInt32Array([0])
	var m := map()
	if m == null:
		return
	var guard := m.size()
	while guard > 0 and m.stage_index(node) != index:
		guard -= 1
		var nx := m.next_of(node)
		if nx.is_empty() or m.stage_index(nx[0]) == index:
			break
		node = nx[0]
		path.append(node)
		var k := m.stage_index(node)
		if k >= 0 and k < generals.size():
			generals[k] = node_general(node)


## Put the run on the next stage's fight if it isn't there (a result
## applied without walking the map: tools, tests), along the first exits.
func _walk_to_fight() -> void:
	var m := map()
	if m == null:
		return
	var guard := m.size()
	while m.stage_index(node) != stage and guard > 0:
		guard -= 1
		var nx := m.next_of(node)
		if nx.is_empty():
			return
		node = nx[0]
		path.append(node)
		var k := m.stage_index(node)
		if k >= 0 and k < generals.size():
			generals[k] = node_general(node)


## Why player `slot` can't give `amount` gold here, or "" if they can.
func can_give(slot: int, amount: int) -> String:
	var p := player(slot)
	if p.is_empty():
		return "unknown"
	if is_over() or in_stage or current_kind() != StoryMapNode.Kind.GIVE:
		return "closed"
	if amount <= 0:
		return "nothing"
	if int(p["gold"]) < amount:
		return "not enough gold"
	return ""


## Player `slot` gives `amount` gold to the people the clan robbed (a give
## node, §8): it counts toward given_gold (the endings, §9). True when given.
func give(slot: int, amount: int) -> bool:
	if can_give(slot, amount) != "":
		return false
	var p := player(slot)
	p["gold"] = int(p["gold"]) - amount
	given_gold = clampi(given_gold + amount, 0, MAX_GOLD)
	return true


## The player dict of `slot`, or {}.
func player(slot: int) -> Dictionary:
	for p in players:
		if int(p["slot"]) == slot:
			return p
	return {}


## Health (permille of max) player `p` starts stage play with: carried
## health + Tuning.story.stage_start_heal_ratio, capped at full; a player
## who ended the last stage down starts at their revive health, no top-up.
static func start_health(p: Dictionary) -> int:
	var heal := 0 if bool(p.get("revived", false)) else roundi(Tuning.story.stage_start_heal_ratio * FULL_PERMILLE)
	return clampi(int(p["health_permille"]) + heal, 1, FULL_PERMILLE)


## Slot the hired ally plays in: the first after the players.
func ally_slot() -> int:
	var s := 0
	for p in players:
		s = maxi(s, int(p["slot"]) + 1)
	return s


## The match for the next stage. `devices`: per player (same order), the
## local input {"device_kind", "device_id"} (per machine, not run data);
## missing entries play on the keyboard, {"cpu": true} is a player who isn't
## here: a CPU of the hired allies' level stands in, with their build and
## purse. The stage grows with the party (Tuning.story `party_*`), away
## players included.
func stage_config(devices: Array = []) -> MatchConfig:
	var t := Tuning.story
	var i := stage
	var n := players.size()
	var c := MatchConfig.from_defaults(MatchConfig.Mode.COOP)
	c.rng_seed = stage_seed(i)
	c.arena_id = arena_of_stage(i)
	c.round_time_seconds = t.stage_time_seconds
	c.boss_stats = boss_stats
	c.coop = CoopConfig.new()
	c.coop.structure = CoopConfig.Structure.WAVES
	c.coop.enemy_count = clampi(StoryTuning.party_scaled(StoryTuning.pick(t.stage_enemies_per_wave, i),
			t.party_enemies_percent, n), 1, Tuning.coop.max_enemy_count)
	c.coop.enemy_level = StoryTuning.pick(t.stage_level, i)
	c.coop.enemy_health_percent = clampi(StoryTuning.pick(t.stage_enemy_health_percent, i), 0,
			CoopConfig.FULL_HEALTH_PERCENT)
	var waves := maxi(StoryTuning.pick(t.stage_waves, i), 1)
	for w in waves:
		var wc := WaveConfig.new()
		if w == waves - 1:
			wc.boss = boss_for(i)
			wc.boss_level = StoryTuning.pick(t.general_level, i)
		c.coop.waves.append(wc)
	c.story = StoryStageConfig.new()
	c.story.stage_index = i
	c.story.general = boss_for(i)
	c.story.ringside = c.arena_id in t.ringside_arenas
	c.story.gold_budget = maxi(StoryTuning.pick(t.stage_gold, i), 0) if not t.stage_gold.is_empty() else 0
	c.story.health_drops = maxi(StoryTuning.pick(t.stage_health_drops, i), 0) \
			if not t.stage_health_drops.is_empty() else 0
	c.story.general_gold = maxi(StoryTuning.pick(t.general_gold, i), 0) if not t.general_gold.is_empty() else 0
	c.story.gold_budget = StoryTuning.party_scaled(c.story.gold_budget, t.party_gold_percent, n)
	c.story.general_gold = StoryTuning.party_scaled(c.story.general_gold, t.party_gold_percent, n)
	c.story.health_drops = StoryTuning.party_scaled(c.story.health_drops, t.party_health_drops_percent, n)
	c.story.boss_health_percent = StoryTuning.party_scaled(StoryStageConfig.FULL_BOSS_HEALTH,
			t.party_boss_health_percent, n)
	for k in players.size():
		var p := players[k]
		var ps := PlayerSlotConfig.new()
		ps.slot = int(p["slot"])
		ps.character_id = StringName(p["character"])
		ps.color_index = int(p.get("color", -1))
		ps.input_kind = PlayerSlotConfig.InputKind.LOCAL
		var dev: Dictionary = devices[k] if k < devices.size() and devices[k] is Dictionary else {}
		if bool(dev.get("cpu", false)):
			ps.input_kind = PlayerSlotConfig.InputKind.CPU
			ps.cpu_level = StoryTuning.pick(t.ally_level, i)
		ps.device_kind = int(dev.get("device_kind", Bindings.Kind.KEYBOARD))
		ps.device_id = int(dev.get("device_id", -1))
		c.players.append(ps)
		c.story.builds.append({"slot": ps.slot, "health_permille": start_health(p),
				"build": StoryBuild.normalized(p.get("build", StoryBuild.empty())), "purse_slot": ps.slot})
	if not ally.is_empty():
		var ps := PlayerSlotConfig.new()
		ps.slot = ally_slot()
		ps.character_id = StringName(ally["character"])
		ps.input_kind = PlayerSlotConfig.InputKind.CPU
		ps.cpu_level = StoryTuning.pick(t.ally_level, i)
		c.players.append(ps)
		c.coop.ally_enabled = true
		c.coop.ally_level = ps.cpu_level
		c.coop.ally_character = ps.character_id
		c.story.builds.append({"slot": ps.slot, "health_permille": start_health(ally),
				"build": StoryBuild.empty(), "purse_slot": int(ally["owner"])})
	return c


## A stage match's outcome, read from the sim at MATCH_OVER (the same on
## every peer): {"stage": int, "cleared": bool, "slots": {slot: {
## "health_permille": int, "out": bool, "revive_permille": int, "gold": int}}}
## for the config's players (the ally included); revive_permille = the
## fighter's own revive health (Fighter.revived_health_ratio, lower per
## down), used when out; gold = picked up this stage (StoryStage purse; an
## ally's go to its hirer's).
static func result_from(d: MatchDirector) -> Dictionary:
	var slots := {}
	for p in d.config.players:
		var f := d.fighter_for_slot(p.slot)
		if f == null:
			continue
		slots[p.slot] = {
			"health_permille": roundi(f.health_ratio() * FULL_PERMILLE),
			"out": f.is_ko() or f.is_downed() or f.is_out(),
			"revive_permille": roundi(f.revived_health_ratio() * FULL_PERMILLE),
			"gold": d.story.purse(p.slot) if d.story != null else 0,
		}
	return {
		"stage": d.config.story.stage_index if d.config.story != null else -1,
		"cleared": d.last_winner_team == CoopRun.HUMAN_TEAM,
		"slots": slots,
	}


## The stage is about to be played (saved so a quit mid-stage loses the run).
func begin_stage() -> void:
	in_stage = true


## Fold a stage result (result_from) in: cleared = next stage (or the run is
## won after the HQ), carried health per player (a player who ended the
## stage down comes back at their revive health, without the next stage's
## top-up) and the gold each picked up; the ally carries its health too, or
## is gone if it ended down. A wipe spends the continue if there is one (the
## same stage again, health and gold as on entering it), else loses the run.
## A result for another stage than the current one is ignored.
func apply_result(res: Dictionary) -> void:
	if is_over() or int(res.get("stage", -1)) != stage:
		return
	in_stage = false
	_walk_to_fight()
	if not bool(res.get("cleared", false)):
		if continues > 0:
			continues -= 1
			retrying = true
			return
		result = LOST
		return
	retrying = false
	if CharacterRegistry.is_general(boss_for(stage)):
		for p in players:
			p["boon"] = boss_for(stage)
	var slots: Dictionary = res.get("slots", {})
	var revived := roundi(Tuning.coop.revive_health_for(1) * FULL_PERMILLE)
	for p in players:
		var s: Dictionary = slots.get(int(p["slot"]), {})
		if s.is_empty():
			continue
		var out := bool(s.get("out", false))
		var hp := int(s.get("revive_permille", revived)) if out else int(s.get("health_permille", FULL_PERMILLE))
		p["health_permille"] = clampi(hp, 1, FULL_PERMILLE)
		p["revived"] = out
		var gold := maxi(int(s.get("gold", 0)), 0)
		p["gold"] = clampi(int(p["gold"]) + gold, 0, MAX_GOLD)
		picked_gold = clampi(picked_gold + gold, 0, MAX_GOLD)
	if not ally.is_empty():
		var s: Dictionary = slots.get(ally_slot(), {})
		if s.is_empty() or bool(s.get("out", false)):
			ally = {}
		else:
			ally["health_permille"] = clampi(int(s.get("health_permille", FULL_PERMILLE)), 1, FULL_PERMILLE)
			# Its pickups went to its hirer's purse (StoryStage), already counted.
	stage += 1
	if stage >= stage_count():
		result = CLEARED


## The run was quit mid-stage (loaded with in_stage set): lost.
func abandon() -> void:
	in_stage = false
	if not is_over():
		result = LOST


# --- a beaten general's powers (§7.5) -----------------------------------------

## The slot of the first player with a power still to pick, or -1.
func boon_slot() -> int:
	for p in players:
		if not is_over() and not in_stage and not boon_offers(int(p["slot"])).is_empty():
			return int(p["slot"])
	return -1


## The moves player `slot` picks one of: what the general they just beat
## teaches (StoryBuild.taught_moves) and they don't already use. Fewer than
## Tuning.story.boon_min_choices left (they play that very general): the
## other generals' fill up the rest, drawn from the seed.
func boon_offers(slot: int) -> Array[String]:
	var out: Array[String] = []
	var p := player(slot)
	var general := StringName(p.get("boon", &""))
	if general == &"":
		return out
	for ref in StoryBuild.taught_moves(general):
		if _fits(p, ref):
			out.append(ref)
	var bag: Array[String] = []
	for g in Tuning.story.general_pool:
		if g != general:
			bag.append_array(StoryBuild.taught_moves(g).filter(func(r: String) -> bool: return _fits(p, r)))
	var rng := _shop_rng(0xB0057)
	while out.size() < Tuning.story.boon_min_choices and not bag.is_empty():
		var j := rng.randi_range(0, bag.size() - 1)
		out.append(bag[j])
		bag.remove_at(j)
	return out


## Player `slot` takes the power `ref` (one of boon_offers) into its role,
## for the rest of the run. True when taken.
func take_boon(slot: int, ref: String) -> bool:
	if is_over() or in_stage or not boon_offers(slot).has(ref):
		return false
	var p := player(slot)
	var b: Dictionary = p["build"]
	(b["loadout"] as Dictionary)[String(StoryBuild.role_of(ref))] = ref
	p["build"] = StoryBuild.normalized(b)
	p["boon"] = &""
	return true


## Player dict `p` can use move `ref`, and it isn't already their move in its
## role.
func _fits(p: Dictionary, ref: String) -> bool:
	var def := CharacterRegistry.load_def(StringName(p["character"]))
	var role := StoryBuild.role_of(ref)
	if role == &"" or def == null:
		return false
	var m := StoryBuild.resolve_move(ref)
	return m != null and not m.exclusive \
			and m.id != StoryBuild.role_move_id(def, (p["build"] as Dictionary)["loadout"], role)


# --- shop (§7) ---------------------------------------------------------------

## The shop is open on the map's shop nodes only (§6.3), between stages.
func shop_open() -> bool:
	return not is_over() and not in_stage and current_kind() == StoryMapNode.Kind.SHOP


## Times player `slot` bought item `id` this run.
func bought(slot: int, id: StringName) -> int:
	var p := player(slot)
	return int((p.get("bought", {}) as Dictionary).get(String(id), 0)) if not p.is_empty() else 0


## Price of `item`'s next purchase by `slot`: its price, raised by
## Tuning.story.price_growth percent per earlier purchase (integers).
func price(slot: int, item: StoryItem) -> int:
	var v := item.price
	for k in bought(slot, item.id):
		v = v * (100 + Tuning.story.price_growth) / 100
	return v


## Why player `slot` can't buy item `id` (with `arg`: the move ref for MOVE,
## the character for ALLY) right now, or "" if they can. `unlocked`: the
## player's unlocked move refs (StoryUnlocks), which the shop also offers.
func can_buy(slot: int, id: StringName, arg: String = "", unlocked: Array[String] = []) -> String:
	var item := StoryItems.get_item(id)
	var p := player(slot)
	if item == null or p.is_empty():
		return "unknown"
	if not shop_open():
		return "closed"
	if item.max_count > 0 and bought(slot, id) >= item.max_count:
		return "sold out"
	if int(p["gold"]) < price(slot, item):
		return "not enough gold"
	var b: Dictionary = p["build"]
	match item.kind:
		StoryItem.Kind.DRINK:
			if int(p["health_permille"]) >= FULL_PERMILLE and not bool(p.get("revived", false)):
				return "health full"
		StoryItem.Kind.KI:
			if base_ki_bars(StringName(p["character"])) + int(b["ki_bar_steps"]) >= Tuning.story.max_ki_bars:
				return "max ki"
		StoryItem.Kind.ARMOR:
			if StoryBuild.armor_percent(int(b["armor_steps"]) + 1) == StoryBuild.armor_percent(int(b["armor_steps"])):
				return "max armour"
		StoryItem.Kind.PASSIVE:
			if not id in StoryBuild.PASSIVES:
				return "unknown"
			if StoryBuild.has_passive(b, id):
				return "owned"
		StoryItem.Kind.MOVE:
			if not shop_moves(slot, unlocked).has(arg):
				return "not offered"
		StoryItem.Kind.ALLY:
			if not ally.is_empty():
				return "ally hired"
			if players.size() >= MAX_PLAYERS:
				return "team full"
			if StringName(arg) != ally_offer():
				return "not offered"
		StoryItem.Kind.CONTINUE:
			# One per run for the whole team, not per player.
			var team_bought := 0
			for q in players:
				team_bought += bought(int(q["slot"]), id)
			if continues > 0 or (item.max_count > 0 and team_bought >= item.max_count):
				return "sold out"
	return ""


## Buy item `id` for player `slot` (see can_buy). True when bought: the
## gold is paid and the effect applied (a MOVE also needs unlocking on this
## machine: the caller writes StoryUnlocks).
func buy(slot: int, id: StringName, arg: String = "", unlocked: Array[String] = []) -> bool:
	if can_buy(slot, id, arg, unlocked) != "":
		return false
	var item := StoryItems.get_item(id)
	var p := player(slot)
	var cost := price(slot, item)
	p["gold"] = int(p["gold"]) - cost
	var counts: Dictionary = p["bought"]
	counts[String(id)] = int(counts.get(String(id), 0)) + 1
	var b: Dictionary = p["build"]
	match item.kind:
		StoryItem.Kind.DRINK:
			p["health_permille"] = mini(int(p["health_permille"]) + roundi(Tuning.story.drink_heal_ratio * FULL_PERMILLE),
					FULL_PERMILLE)
			p["revived"] = false  # a drink also gives back the stage start top-up
		StoryItem.Kind.MAX_HEALTH:
			b["max_health_steps"] = int(b["max_health_steps"]) + 1
		StoryItem.Kind.KI:
			b["ki_bar_steps"] = int(b["ki_bar_steps"]) + 1
		StoryItem.Kind.ARMOR:
			b["armor_steps"] = int(b["armor_steps"]) + 1
		StoryItem.Kind.PASSIVE:
			(b["passives"] as Array).append(String(id))
		StoryItem.Kind.MOVE:
			(b["loadout"] as Dictionary)[String(StoryBuild.role_of(arg))] = arg
		StoryItem.Kind.ALLY:
			ally = {"character": StringName(arg), "owner": slot, "health_permille": FULL_PERMILLE, "revived": false}
			given_gold = clampi(given_gold + cost, 0, MAX_GOLD)
		StoryItem.Kind.CONTINUE:
			continues = 1
	p["build"] = StoryBuild.normalized(b)
	return true


## Ki bars of `character` before upgrades.
static func base_ki_bars(character: StringName) -> int:
	var def := CharacterRegistry.load_def(character)
	return def.build_tuning(Tuning.fighter).ki_bars if def != null else Tuning.fighter.ki_bars


## Seeded RNG for this shop stop (the same on every peer).
func _shop_rng(salt: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = (seed_value * 1103515245 + stage * 0x2545F491 + node * 0x1B873593 + salt) & 0x7FFFFFFF
	return rng


## Moves player `slot` can buy at this stop (§7.1): Tuning.story.
## shop_move_offers drawn from every role move of every roster character, plus
## every move in `unlocked`; leaving out the ones that are already that
## player's move in their role. Never a general's (unlocked before they
## became the reward for beating it, boon_offers).
func shop_moves(slot: int, unlocked: Array[String] = []) -> Array[String]:
	var p := player(slot)
	var out: Array[String] = []
	if p.is_empty():
		return out
	var bag: Array[String] = []
	for ref in StoryBuild.all_role_moves():
		if _fits(p, ref):
			bag.append(ref)
	var rng := _shop_rng(0x0FFE45)
	for k in mini(Tuning.story.shop_move_offers, bag.size()):
		var j := rng.randi_range(0, bag.size() - 1)
		out.append(bag[j])
		bag.remove_at(j)
	for ref in unlocked:
		if not out.has(ref) and not CharacterRegistry.is_general(StringName(ref.get_slice("/", 0))) and _fits(p, ref):
			out.append(ref)
	return out


## The character the shop offers as an ally at this stop.
func ally_offer() -> StringName:
	var ids := CharacterRegistry.ids()
	return ids[_shop_rng(0xA111).randi_range(0, ids.size() - 1)] if not ids.is_empty() else &""


# --- save -------------------------------------------------------------------

func to_dict() -> Dictionary:
	var gs: Array = []
	for g in generals:
		gs.append(String(g))
	var ps: Array = []
	for p in players:
		ps.append({
			"slot": int(p["slot"]), "character": String(p["character"]), "color": int(p.get("color", -1)),
			"health_permille": int(p["health_permille"]), "gold": int(p["gold"]),
			"revived": bool(p.get("revived", false)),
			"build": StoryBuild.normalized(p.get("build", StoryBuild.empty())),
			"bought": _sorted_counts(p.get("bought", {})), "boon": String(p.get("boon", "")),
		})
	var al := {}
	if not ally.is_empty():
		al = {"character": String(ally["character"]), "owner": int(ally["owner"]),
				"health_permille": int(ally["health_permille"]), "revived": bool(ally.get("revived", false))}
	return {
		"format": FORMAT_VERSION, "seed": seed_value, "stage": stage, "generals": gs,
		"players": ps, "result": String(result), "in_stage": in_stage,
		"ally": al, "continues": continues, "retrying": retrying, "boss_stats": boss_stats,
		"picked_gold": picked_gold, "given_gold": given_gold,
		"map": String(map_id), "node": node, "path": Array(path),
	}


static func _sorted_counts(d: Dictionary) -> Dictionary:
	var keys := d.keys().map(func(k: Variant) -> String: return String(k))
	keys.sort()
	var out := {}
	for k: String in keys:
		out[k] = int(d[k] if d.has(k) else d[StringName(k)])
	return out


## Inverse of to_dict(); null on another format, wrong types, unknown
## characters, items or moves, a bad result or too many players (file data).
static func from_dict(d: Variant) -> StoryRun:
	if not d is Dictionary or d.get("format") != FORMAT_VERSION:
		return null
	var seed_v: Variant = d.get("seed")
	var gs: Variant = d.get("generals")
	var ps: Variant = d.get("players")
	var result_v: Variant = d.get("result")
	var in_stage_v: Variant = d.get("in_stage")
	var retrying_v: Variant = d.get("retrying", false)
	var boss_stats_v: Variant = d.get("boss_stats", false)
	var al: Variant = d.get("ally", {})
	if not seed_v is int or not gs is Array or not ps is Array or not (result_v is String) \
			or not in_stage_v is bool or not retrying_v is bool or not boss_stats_v is bool or not al is Dictionary \
			or (ps as Array).is_empty() or (ps as Array).size() > MAX_PLAYERS \
			or (gs as Array).size() > StoryStageConfig.MAX_STAGE:
		return null
	if not StringName(result_v) in [RUNNING, CLEARED, LOST]:
		return null
	var r := StoryRun.new()
	for g: Variant in gs:
		var id: Variant = MatchConfig.dict_character({"c": g}, "c", true)
		if id == null or id == &"":
			return null
		r.generals.append(id)
	# A running run has a stage left to play; an ended one may be past the end.
	var last := r.stage_count() - 1 if StringName(result_v) == RUNNING else r.stage_count()
	var stage_v: Variant = MatchConfig.dict_int(d, "stage", 0, 0, last, false)
	var cont_v: Variant = MatchConfig.dict_int(d, "continues", 0, 0, 1, false)
	var picked_v: Variant = MatchConfig.dict_int(d, "picked_gold", 0, 0, MAX_GOLD, false)
	var given_v: Variant = MatchConfig.dict_int(d, "given_gold", 0, 0, MAX_GOLD, false)
	if stage_v == null or cont_v == null or picked_v == null or given_v == null:
		return null
	var seen := {}
	for pd: Variant in ps:
		if not pd is Dictionary:
			return null
		var slot_v: Variant = MatchConfig.dict_int(pd, "slot", -1, 0, MAX_PLAYERS - 1, false)
		var ch: Variant = MatchConfig.dict_character(pd, "character", true)
		var hp_v: Variant = MatchConfig.dict_int(pd, "health_permille", FULL_PERMILLE, 1, FULL_PERMILLE)
		var gold_v: Variant = MatchConfig.dict_int(pd, "gold", 0, 0, MAX_GOLD)
		var color_v: Variant = MatchConfig.dict_int(pd, "color", -1, -1, Tuning.colors.count() - 1)
		var revived_v: Variant = (pd as Dictionary).get("revived", false)
		var build_v: Variant = StoryBuild.from_dict((pd as Dictionary).get("build", {}))
		var bought_v: Variant = _counts_from((pd as Dictionary).get("bought", {}))
		var boon_v: Variant = (pd as Dictionary).get("boon", "")
		# dict_int returns the default unchecked when the key is missing.
		if not (pd as Dictionary).has("slot") or slot_v == null or ch == null or ch == &"" or hp_v == null \
				or gold_v == null or color_v == null or not revived_v is bool or build_v == null or bought_v == null \
				or not (boon_v is String or boon_v is StringName) \
				or not (StringName(boon_v) == &"" or CharacterRegistry.is_general(StringName(boon_v))) \
				or seen.has(slot_v):
			return null
		seen[slot_v] = true
		r.players.append({
			"slot": slot_v, "character": ch, "color": color_v, "health_permille": hp_v, "gold": gold_v,
			"revived": revived_v,
			"build": build_v, "bought": bought_v, "boon": StringName(boon_v),
		})
	if not (al as Dictionary).is_empty():
		var ch: Variant = MatchConfig.dict_character(al, "character", true)
		var owner_v: Variant = MatchConfig.dict_int(al, "owner", -1, 0, MAX_PLAYERS - 1, false)
		var hp_v: Variant = MatchConfig.dict_int(al, "health_permille", FULL_PERMILLE, 1, FULL_PERMILLE)
		var revived_v: Variant = (al as Dictionary).get("revived", false)
		if ch == null or ch == &"" or owner_v == null or not seen.has(owner_v) or hp_v == null \
				or not revived_v is bool or (ps as Array).size() >= MAX_PLAYERS:
			return null
		r.ally = {"character": ch, "owner": owner_v, "health_permille": hp_v, "revived": revived_v}
	r.seed_value = seed_v
	r.stage = stage_v
	r.result = StringName(result_v)
	r.in_stage = in_stage_v
	r.retrying = retrying_v
	r.boss_stats = boss_stats_v
	r.continues = cont_v
	r.picked_gold = picked_v
	r.given_gold = given_v
	if not r._map_from(d):
		return null
	return r


## The map, node and path of file data `d`: a valid map whose fights match
## the generals, a path along its edges from the START ending at `node`,
## agreeing with `stage` (the fights walked past are beaten; the one stood
## on is the next or the last beaten). False when anything is off.
func _map_from(d: Dictionary) -> bool:
	var id_v: Variant = d.get("map")
	var path_v: Variant = d.get("path")
	if not (id_v is String or id_v is StringName) or not path_v is Array or (path_v as Array).is_empty():
		return false
	map_id = StringName(id_v)
	var m := map()
	if m == null or m.validate() != "" or m.fight_count() != stage_count():
		return false
	var p := PackedInt32Array()
	for v: Variant in path_v:
		if not v is int or v < 0 or v >= m.size():
			return false
		if not p.is_empty() and not m.next_of(p[p.size() - 1]).has(v):
			return false
		p.append(v)
	if p[0] != 0 or d.get("node") != p[p.size() - 1]:
		return false
	var passed := 0
	for k in p.size() - 1:
		if m.stage_index(p[k]) >= 0:
			passed += 1
	var here := m.stage_index(p[p.size() - 1])
	if not (stage == passed or (here >= 0 and stage == passed + 1)):
		return false
	path = p
	node = p[p.size() - 1]
	# Each stage's general is its fight node's (walked, else the first
	# branch's ahead).
	for k in generals.size():
		if generals[k] != node_general(stage_node(k)):
			return false
	return true


## {item id: count} from file data, or null (unknown item, bad count).
static func _counts_from(v: Variant) -> Variant:
	if not v is Dictionary:
		return null
	var out := {}
	for k: Variant in v:
		var n: Variant = (v as Dictionary)[k]
		if not (k is String or k is StringName) or StoryItems.get_item(StringName(k)) == null \
				or not n is int or n < 0 or n > MAX_BOUGHT:
			return null
		out[String(k)] = n
	return _sorted_counts(out)
