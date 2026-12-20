class_name CharacterSheet
extends RefCounted
## What the lobby's character preview tells a new player: stat bars worked
## out from each character's real data (moves + FighterTuning with its
## stat_overrides), so they follow every rebalance; the words (tagline,
## difficulty, traits) are CharacterDef's. Presentation only: never read by
## the sim.
##
## Bars are relative to the roster: the lowest value of a stat gets 1 pip,
## the highest Tuning.ui.lobby_stat_pips, the rest in between.

enum Stat { POWER, SPEED, REACH, TOUGHNESS, KI }
const NAMES: Array[String] = ["POWER", "SPEED", "REACH", "TOUGH", "KI"]

## id -> PackedInt32Array of pips per Stat (built on first use; separate
## caches for balanced vs boss stats so playable generals show their true
## pips for whichever lobby rule is picked).
static var _pips_balanced: Dictionary = {}
static var _pips_boss: Dictionary = {}


## The stat's raw value for `d` (only compared across the roster).
## POWER: damage of the full LIGHT string + its finisher. SPEED: walk speed
## over the string's mean startup (feet and hands). REACH: the string's and
## the heavy's mean hitbox reach. TOUGH: health over knockback taken. KI:
## charge rate. When `balanced_general` is true, applies Tuning.boss's
## playable-balanced multipliers (matching Fighter._ready).
static func raw(d: CharacterDef, base: FighterTuning, balanced_general := false) -> PackedFloat32Array:
	var t := d.build_tuning(base)
	var dmg_mult := 1.0
	var hp := t.max_health
	var kb := t.knockback_taken_mult
	if balanced_general and CharacterRegistry.is_general(d.id):
		var bt := Tuning.boss
		hp = roundf(hp * bt.balanced_health_scale)
		kb = minf(kb + bt.balanced_knockback_bonus, 1.0)
		dmg_mult = bt.balanced_damage_scale
	var damage := 0.0
	var startup := 0.0
	var reach := 0.0
	var reach_n := 0
	var string_moves: Array[MoveData] = []
	for id in d.light_string:
		var m := d.move(id)
		if m != null:
			string_moves.append(m)
	for m in string_moves:
		damage += m.damage * dmg_mult
		startup += m.startup
	var fin := d.move(d.finisher)
	if fin != null:
		damage += fin.damage * dmg_mult
	var reach_moves := string_moves.duplicate()
	var heavy := d.move(d.heavy)
	if heavy != null:
		reach_moves.append(heavy)
	for m: MoveData in reach_moves:
		reach += m.hitbox_offset.z + m.hitbox_radius
		reach_n += 1
	var out := PackedFloat32Array()
	out.resize(Stat.size())
	out[Stat.POWER] = damage
	out[Stat.SPEED] = t.walk_speed / maxf(startup / maxf(string_moves.size(), 1), 1.0)
	out[Stat.REACH] = reach / maxi(reach_n, 1)
	out[Stat.TOUGHNESS] = hp / maxf(kb, 0.01)
	out[Stat.KI] = t.ki_charge_per_frame
	return out


## Pips (1..Tuning.ui.lobby_stat_pips) per Stat for character `id`, scaled
## against the base roster (so generals don't compress the main 4's bars).
## `boss_stats`: false = Balanced general stats, true = full Boss stats.
static func pips(id: StringName, boss_stats := false) -> PackedInt32Array:
	var cache := _pips_boss if boss_stats else _pips_balanced
	if cache.is_empty():
		_build(boss_stats)
	if cache.has(id):
		return cache[id]
	var mid := PackedInt32Array()
	mid.resize(Stat.size())
	mid.fill(ceili(Tuning.ui.lobby_stat_pips / 2.0))
	return mid


## Forget the cached pips (tests that change the roster's data).
static func clear_cache() -> void:
	_pips_balanced.clear()
	_pips_boss.clear()


static func _build(boss_stats: bool) -> void:
	var top := Tuning.ui.lobby_stat_pips
	var base_ids := CharacterRegistry.ids()
	var all := CharacterRegistry.all_ids()
	var raws: Dictionary = {}
	for id in all:
		raws[id] = raw(CharacterRegistry.load_def(id), Tuning.fighter, not boss_stats)
	var lo := PackedFloat32Array()
	var hi := PackedFloat32Array()
	for s in Stat.size():
		lo.append(INF)
		hi.append(-INF)
		for id in base_ids:
			lo[s] = minf(lo[s], raws[id][s])
			hi[s] = maxf(hi[s], raws[id][s])
	var cache := _pips_boss if boss_stats else _pips_balanced
	for id in all:
		var p := PackedInt32Array()
		for s in Stat.size():
			var span := hi[s] - lo[s]
			var k := 0.5 if span < 0.0001 else clampf((float(raws[id][s]) - lo[s]) / span, 0.0, 1.0)
			p.append(1 + roundi(k * (top - 1)))
		cache[id] = p
