class_name StoryRun
extends RefCounted
## One story mode run (docs/SPEC_story.md §2-§4): a ladder of stage matches
## ending at the HQ. Plain data between matches, never sim state: a stage is
## an ordinary co-op Waves match built by stage_config(), and its outcome
## (result_from(director), read from the sim at MATCH_OVER, the same on every
## peer) is folded in by apply_result(). Saved as to_dict() by StorySave.
##
## The map is the plain stage list of Tuning.story. Gold: each stage's
## budget and health drops come from Tuning.story (StoryStage plays them),
## each player's pickups add to their `gold`. The shop (§7, between stages:
## buy()) spends it on the player's build (StoryBuild: max health, ki bars,
## armour, passives, moves into roles), health drinks, a hired CPU ally and
## the run's one continue. Every purchase is a run operation checked by
## can_buy() (online: the host validates guests' requests with it, §12).

const FORMAT_VERSION := 2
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
## One per human: {"slot", "character", "health_permille", "gold",
## "revived", "build" (StoryBuild dict), "bought" ({item id: count})}.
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


## A new run for `characters` (one per human, slots 0..n-1), generals drawn
## from `run_seed` without repeats while the pool lasts.
static func create(run_seed: int, characters: Array[StringName], p_boss_stats := false) -> StoryRun:
	var r := StoryRun.new()
	r.seed_value = run_seed
	r.boss_stats = p_boss_stats
	r.generals = draw_generals(run_seed, Tuning.story.general_pool, Tuning.story.generals_per_run)
	for i in mini(characters.size(), MAX_PLAYERS):
		r.players.append({
			"slot": i, "character": characters[i], "health_permille": FULL_PERMILLE, "gold": 0, "revived": false,
			"build": StoryBuild.empty(), "bought": {},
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
## missing entries play on the keyboard.
func stage_config(devices: Array = []) -> MatchConfig:
	var t := Tuning.story
	var i := stage
	var c := MatchConfig.from_defaults(MatchConfig.Mode.COOP)
	c.rng_seed = stage_seed(i)
	c.arena_id = t.arena_for(i)
	c.round_time_seconds = t.stage_time_seconds
	c.boss_stats = boss_stats
	c.coop = CoopConfig.new()
	c.coop.structure = CoopConfig.Structure.WAVES
	c.coop.enemy_count = maxi(StoryTuning.pick(t.stage_enemies_per_wave, i), 1)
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
	c.story.gold_budget = maxi(StoryTuning.pick(t.stage_gold, i), 0) if not t.stage_gold.is_empty() else 0
	c.story.health_drops = maxi(StoryTuning.pick(t.stage_health_drops, i), 0) \
			if not t.stage_health_drops.is_empty() else 0
	c.story.general_gold = maxi(StoryTuning.pick(t.general_gold, i), 0) if not t.general_gold.is_empty() else 0
	for k in players.size():
		var p := players[k]
		var ps := PlayerSlotConfig.new()
		ps.slot = int(p["slot"])
		ps.character_id = StringName(p["character"])
		ps.input_kind = PlayerSlotConfig.InputKind.LOCAL
		var dev: Dictionary = devices[k] if k < devices.size() and devices[k] is Dictionary else {}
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
	if not bool(res.get("cleared", false)):
		if continues > 0:
			continues -= 1
			retrying = true
			return
		result = LOST
		return
	retrying = false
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


# --- shop (§7) ---------------------------------------------------------------

## The shop is open between stages: after the first stage, before the next
## one starts (the map's shop nodes come with the world map, step 6).
func shop_open() -> bool:
	return not is_over() and not in_stage and stage > 0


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
func can_buy(slot: int, id: StringName, arg: String = "", unlocked: Array[String] = [],
		generals: Array[StringName] = []) -> String:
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
			if not shop_moves(slot, unlocked, generals).has(arg):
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
func buy(slot: int, id: StringName, arg: String = "", unlocked: Array[String] = [],
		generals: Array[StringName] = []) -> bool:
	if can_buy(slot, id, arg, unlocked, generals) != "":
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
	rng.seed = (seed_value * 1103515245 + stage * 0x2545F491 + salt) & 0x7FFFFFFF
	return rng


## Moves player `slot` can buy at this stop (§7.1): Tuning.story.
## shop_move_offers drawn from every role move of every character, plus
## every move in `unlocked`; leaving out the ones that are already that
## player's move in their role. `generals`: the dragon generals that player
## has beaten in some run (StoryUnlocks.generals): their role moves join
## the draw (§10.2).
func shop_moves(slot: int, unlocked: Array[String] = [], generals: Array[StringName] = []) -> Array[String]:
	var p := player(slot)
	var out: Array[String] = []
	if p.is_empty():
		return out
	var def := CharacterRegistry.load_def(StringName(p["character"]))
	var lo: Dictionary = (p["build"] as Dictionary)["loadout"]
	var fits := func(ref: String) -> bool:
		var role := StoryBuild.role_of(ref)
		if role == &"" or def == null:
			return false
		var m := StoryBuild.resolve_move(ref)
		return m != null and not m.exclusive and m.id != StoryBuild.role_move_id(def, lo, role)
	var bag: Array[String] = []
	for ref in StoryBuild.all_role_moves(generals):
		if fits.call(ref):
			bag.append(ref)
	var rng := _shop_rng(0x0FFE45)
	for k in mini(Tuning.story.shop_move_offers, bag.size()):
		var j := rng.randi_range(0, bag.size() - 1)
		out.append(bag[j])
		bag.remove_at(j)
	for ref in unlocked:
		if not out.has(ref) and fits.call(ref):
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
			"slot": int(p["slot"]), "character": String(p["character"]),
			"health_permille": int(p["health_permille"]), "gold": int(p["gold"]),
			"revived": bool(p.get("revived", false)),
			"build": StoryBuild.normalized(p.get("build", StoryBuild.empty())),
			"bought": _sorted_counts(p.get("bought", {})),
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
		var revived_v: Variant = (pd as Dictionary).get("revived", false)
		var build_v: Variant = StoryBuild.from_dict((pd as Dictionary).get("build", {}))
		var bought_v: Variant = _counts_from((pd as Dictionary).get("bought", {}))
		# dict_int returns the default unchecked when the key is missing.
		if not (pd as Dictionary).has("slot") or slot_v == null or ch == null or ch == &"" or hp_v == null \
				or gold_v == null or not revived_v is bool or build_v == null or bought_v == null \
				or seen.has(slot_v):
			return null
		seen[slot_v] = true
		r.players.append({
			"slot": slot_v, "character": ch, "health_permille": hp_v, "gold": gold_v, "revived": revived_v,
			"build": build_v, "bought": bought_v,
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
	return r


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
