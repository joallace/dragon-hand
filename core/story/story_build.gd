class_name StoryBuild
extends RefCounted
## What the story shop changes on a player (docs/SPEC_story.md §3.1, §7):
## a plain Dictionary, integers and ids only, so the wire, replays and hashes
## stay exact. Lives in StoryRun's player dicts between stages and in
## StoryStageConfig.builds during one; the director hands it to the
## fighter at spawn (Fighter.story_build), which applies it in _ready.
##
##   {"max_health_steps": int, "ki_bar_steps": int, "armor_steps": int,
##    "passives": Array[String] (sorted), "loadout": {role: "<character>/<move>"}}

## Roles a bought move can fill (§7.1): not the LIGHT string or the
## finisher, which chain through their own character's cancel lists.
const ROLES: Array[StringName] = [
	&"super1", &"super2", &"ultimate", &"heavy", &"heavy_high", &"heavy_low",
	&"dash_attack", &"throw", &"counter", &"getup_attack", &"air_smash",
]
## Passive ids (= their StoryItem ids, §7.2); each read at one place:
## second_wind (Fighter._take_hit; amount = invulnerable frames after),
## gold_sense (Pickup magnet; amount = radius multiplier), ki_thief
## (Fighter._on_hit_dealt on a minion; amount = ki), perfect_payout
## (Fighter._on_perfect_dodge; amount = gold, out of the stage budget),
## iron_skin (Fighter._take_hit: a minion's knockdown is a flinch).
const PASSIVES: Array[StringName] = [&"second_wind", &"gold_sense", &"ki_thief", &"perfect_payout", &"iron_skin"]
## from_dict caps (structural sanity, not rules).
const MAX_STEPS := 20


static func empty() -> Dictionary:
	return {"max_health_steps": 0, "ki_bar_steps": 0, "armor_steps": 0, "passives": [], "loadout": {}}


static func is_empty(b: Dictionary) -> bool:
	return int(b.get("max_health_steps", 0)) == 0 and int(b.get("ki_bar_steps", 0)) == 0 \
			and int(b.get("armor_steps", 0)) == 0 and (b.get("passives", []) as Array).is_empty() \
			and (b.get("loadout", {}) as Dictionary).is_empty()


static func has_passive(b: Dictionary, id: StringName) -> bool:
	return (b.get("passives", []) as Array).has(String(id))


## Copy in a fixed shape: passives sorted, loadout keys sorted (hash-stable).
static func normalized(b: Dictionary) -> Dictionary:
	var ps: Array = []
	for p: Variant in b.get("passives", []):
		if not ps.has(String(p)):
			ps.append(String(p))
	ps.sort()
	var lo := {}
	for k: Variant in b.get("loadout", {}):
		lo[String(k)] = String(b["loadout"][k])
	var keys := lo.keys()
	keys.sort()
	var out_lo := {}
	for k: String in keys:
		out_lo[k] = lo[k]
	return {
		"max_health_steps": int(b.get("max_health_steps", 0)), "ki_bar_steps": int(b.get("ki_bar_steps", 0)),
		"armor_steps": int(b.get("armor_steps", 0)), "passives": ps, "loadout": out_lo,
	}


## Validated, normalized copy of file / wire data; null on wrong types, an
## unknown passive or role, a move ref that doesn't resolve, or steps out of
## range.
static func from_dict(d: Variant) -> Variant:
	if not d is Dictionary:
		return null
	var out := empty()
	for key: String in ["max_health_steps", "ki_bar_steps", "armor_steps"]:
		var v: Variant = MatchConfig.dict_int(d, key, 0, 0, MAX_STEPS)
		if v == null:
			return null
		out[key] = v
	var ps: Variant = d.get("passives", [])
	var lo: Variant = d.get("loadout", {})
	if not ps is Array or not lo is Dictionary or (ps as Array).size() > PASSIVES.size() \
			or (lo as Dictionary).size() > ROLES.size():
		return null
	for p: Variant in ps:
		if not (p is String or p is StringName) or not StringName(p) in PASSIVES:
			return null
		(out["passives"] as Array).append(String(p))
	for role: Variant in lo:
		var ref: Variant = lo[role]
		if not (role is String or role is StringName) or not StringName(role) in ROLES \
				or not (ref is String or ref is StringName) or resolve_move(String(ref)) == null \
				or role_of(String(ref)) != StringName(role):
			return null
		(out["loadout"] as Dictionary)[String(role)] = String(ref)
	return normalized(out)


## Damage taken in percent with `steps` armour upgrades (floored at
## Tuning.story.armor_floor_percent).
static func armor_percent(steps: int) -> int:
	return maxi(100 - steps * Tuning.story.armor_step, Tuning.story.armor_floor_percent)


## The number of passive `id`'s StoryItem (0 if there is none).
static func passive_amount(id: StringName) -> float:
	var it := StoryItems.get_item(id)
	return it.amount if it != null else 0.0


## "<character_id>/<move_id>" for `move_id` of `character`.
static func move_ref(character: StringName, move_id: StringName) -> String:
	return "%s/%s" % [character, move_id]


## The MoveData a ref names: a move of that character's def (null if the
## character is unknown or doesn't have it).
static func resolve_move(ref: String) -> MoveData:
	var parts := ref.split("/")
	if parts.size() != 2 or not StringName(parts[0]) in CharacterRegistry.ids():
		return null
	var def := CharacterRegistry.load_def(StringName(parts[0]))
	return def.move(StringName(parts[1])) if def != null and parts[1] != "" else null


## The move `def` uses for `role` under `loadout` (its own when not bought).
static func role_move_id(def: CharacterDef, loadout: Dictionary, role: StringName) -> StringName:
	if loadout.has(String(role)):
		var m := resolve_move(String(loadout[String(role)]))
		if m != null:
			return m.id
	return def.get(role) as StringName


## Every role move of every character, as refs: the shop's move candidates
## (§7.1). Sorted (characters in registry order, then roles in ROLES order).
static func all_role_moves() -> Array[String]:
	var out: Array[String] = []
	for c in CharacterRegistry.ids():
		var def := CharacterRegistry.load_def(c)
		if def == null:
			continue
		for role in ROLES:
			var id := def.get(role) as StringName
			if id != &"" and def.move(id) != null:
				out.append(move_ref(c, id))
	return out


## The role `ref`'s move fills on its own character (&"" if none).
static func role_of(ref: String) -> StringName:
	var parts := ref.split("/")
	if parts.size() != 2 or not StringName(parts[0]) in CharacterRegistry.ids():
		return &""
	var def := CharacterRegistry.load_def(StringName(parts[0]))
	for role in ROLES:
		if def.get(role) == StringName(parts[1]):
			return role
	return &""
