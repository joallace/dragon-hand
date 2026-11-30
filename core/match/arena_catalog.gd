class_name ArenaCatalog
extends RefCounted
## The stages a match can be played on. `MatchConfig.arena_id` holds one of
## IDS; an unknown id (an older or newer peer's config) plays on the default.
## Stages are visual only: the play area is always the circle of
## MatchDirector.arena_radius, so the sim never reads this.

const DEFAULT: StringName = &"default"
const BEACH_BAR: StringName = &"beach_bar"
const TIMES_SQUARE: StringName = &"times_square"
const GREAT_WALL: StringName = &"great_wall"
const EIFFEL_TOWER: StringName = &"eiffel_tower"
const CRISTO_REDENTOR: StringName = &"cristo_redentor"
const TAJ_MAHAL: StringName = &"taj_mahal"
const GIZA: StringName = &"giza"

## Lobby order.
const IDS: Array[StringName] = [DEFAULT, BEACH_BAR, TIMES_SQUARE, GREAT_WALL, EIFFEL_TOWER, CRISTO_REDENTOR, TAJ_MAHAL, GIZA]
const NAMES: Dictionary = {
	DEFAULT: "Stone Ring",
	BEACH_BAR: "Beach Bar",
	TIMES_SQUARE: "Times Square",
	GREAT_WALL: "Great Wall",
	EIFFEL_TOWER: "Eiffel Tower",
	CRISTO_REDENTOR: "Cristo Redentor",
	TAJ_MAHAL: "Taj Mahal",
	GIZA: "Pyramids of Giza",
}


static func display_name(id: StringName) -> String:
	return NAMES.get(id, NAMES[DEFAULT])
