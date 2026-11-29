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

## id -> PackedInt32Array of pips per Stat (built on first use).
static var _pips: Dictionary = {}


## The stat's raw value for `d` (only compared across the roster).
## POWER: damage of the full LIGHT string + its finisher. SPEED: walk speed
## over the string's mean startup (feet and hands). REACH: the string's and
## the heavy's mean hitbox reach. TOUGH: health over knockback taken. KI:
## charge rate.
static func raw(d: CharacterDef, base: FighterTuning) -> PackedFloat32Array:
	var t := d.build_tuning(base)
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
		damage += m.damage
		startup += m.startup
	var fin := d.move(d.finisher)
	if fin != null:
		damage += fin.damage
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
	out[Stat.TOUGHNESS] = t.max_health / maxf(t.knockback_taken_mult, 0.01)
	out[Stat.KI] = t.ki_charge_per_frame
	return out


## Pips (1..Tuning.ui.lobby_stat_pips) per Stat for character `id`.
static func pips(id: StringName) -> PackedInt32Array:
	if _pips.is_empty():
		_build()
	if _pips.has(id):
		return _pips[id]
	var mid := PackedInt32Array()
	mid.resize(Stat.size())
	mid.fill(ceili(Tuning.ui.lobby_stat_pips / 2.0))
	return mid


## Forget the cached pips (tests that change the roster's data).
static func clear_cache() -> void:
	_pips.clear()


static func _build() -> void:
	var top := Tuning.ui.lobby_stat_pips
	var ids := CharacterRegistry.ids()
	var raws: Dictionary = {}
	for id in ids:
		raws[id] = raw(CharacterRegistry.load_def(id), Tuning.fighter)
	var lo := PackedFloat32Array()
	var hi := PackedFloat32Array()
	for s in Stat.size():
		lo.append(INF)
		hi.append(-INF)
		for id in ids:
			lo[s] = minf(lo[s], raws[id][s])
			hi[s] = maxf(hi[s], raws[id][s])
	for id in ids:
		var p := PackedInt32Array()
		for s in Stat.size():
			var span := hi[s] - lo[s]
			var k := 0.5 if span < 0.0001 else (float(raws[id][s]) - lo[s]) / span
			p.append(1 + roundi(k * (top - 1)))
		_pips[id] = p
