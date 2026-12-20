class_name WaveConfig
extends Resource
## One wave of a co-op Waves run (CoopConfig.waves).

## Enemies in this wave (0 = CoopConfig.enemy_count).
@export var count: int = 0
## CPU level override (-1 = CoopConfig.enemy_level).
@export var level: int = -1
## Character override (&"" = CoopConfig.enemy_character).
@export var character: StringName = &""
## Boss of the wave (story mode's general, SPEC_story §6.1): a character
## that enters on top of the wave's enemies once Tuning.story.
## general_entry_ratio of them are down, at full health (the enemy health
## percent doesn't apply). &"" = no boss.
@export var boss: StringName = &""
## The boss's CPU level (-1 = Tuning.cpu.default_level).
@export var boss_level: int = -1


func to_dict() -> Dictionary:
	return {
		"count": count, "level": level, "character": String(character),
		"boss": String(boss), "boss_level": boss_level,
	}


## Inverse of to_dict(); null on wrong types or an unknown character, numbers
## clamped (network/replay data). Missing boss keys (older replays) = none.
static func from_dict(d: Variant) -> WaveConfig:
	if not d is Dictionary:
		return null
	var w := WaveConfig.new()
	var count_v: Variant = MatchConfig.dict_int(d, "count", 0, 0, Tuning.coop.max_enemy_count)
	var level_v: Variant = MatchConfig.dict_int(d, "level", -1, -1, Tuning.cpu.level_count() - 1)
	var ch: Variant = MatchConfig.dict_character(d, "character", true)
	var boss_v: Variant = MatchConfig.dict_character(d, "boss", true)
	var boss_level_v: Variant = MatchConfig.dict_int(d, "boss_level", -1, -1, Tuning.cpu.level_count() - 1)
	if count_v == null or level_v == null or ch == null or boss_v == null or boss_level_v == null:
		return null
	w.count = count_v
	w.level = level_v
	w.character = ch
	w.boss = boss_v
	w.boss_level = boss_level_v
	return w
