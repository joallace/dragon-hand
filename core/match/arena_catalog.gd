class_name ArenaCatalog
extends RefCounted
## The stages a match can be played on. `MatchConfig.arena_id` holds one of
## IDS; an unknown id (an older or newer peer's config) plays on the default.
## Stages are visual only: the play area is always the circle of
## MatchDirector.arena_radius, so the sim never reads this.
##
## The lobby's stage picker (scenes/menus/stage_picker.gd) lists IDS in order,
## then a Random choice: a "choice" is an index into IDS, or RANDOM_CHOICE
## (= IDS.size()), resolved to a real id by `resolve` when the config is built.
##
## Adding a stage: its id in IDS, NAMES and BLURBS, its case in
## `Arena.create`, then its picker thumbnail (PREVIEW_DIR/<id>.webp) with
## `godot res://tools/stage_thumbnails.tscn -- only=<id>` and `--import`
## (a stage without one shows a placeholder; tests/stage_picker_test
## asks for it), and its floor's footstep surface in
## Tuning.sfx.arena_surfaces (else it sounds like default_surface).

const DEFAULT: StringName = &"default"
const BEACH_BAR: StringName = &"beach_bar"
const TIMES_SQUARE: StringName = &"times_square"
const GREAT_WALL: StringName = &"great_wall"
const EIFFEL_TOWER: StringName = &"eiffel_tower"
const CRISTO_REDENTOR: StringName = &"cristo_redentor"
const TAJ_MAHAL: StringName = &"taj_mahal"
const GIZA: StringName = &"giza"
## Story mode's last stage (docs/SPEC_story.md §6.2).
const DRAGON_HQ: StringName = &"dragon_hq"

## Lobby order.
const IDS: Array[StringName] = [DEFAULT, BEACH_BAR, TIMES_SQUARE, GREAT_WALL, EIFFEL_TOWER, CRISTO_REDENTOR, TAJ_MAHAL, GIZA,
		DRAGON_HQ]
const NAMES: Dictionary = {
	DEFAULT: "Stone Ring",
	BEACH_BAR: "Beach Bar",
	TIMES_SQUARE: "Times Square",
	GREAT_WALL: "Great Wall",
	EIFFEL_TOWER: "Eiffel Tower",
	CRISTO_REDENTOR: "Cristo Redentor",
	TAJ_MAHAL: "Taj Mahal",
	GIZA: "Pyramids of Giza",
	DRAGON_HQ: "Dragon Clan HQ",
}
## One line under the name on the stage picker.
const BLURBS: Dictionary = {
	DEFAULT: "A tiled ring under open skies, mountains on the horizon.",
	BEACH_BAR: "Plastic tables, palms and the sea, behind a bar on the beach.",
	TIMES_SQUARE: "Midnight crossroads under a wall of glowing screens.",
	GREAT_WALL: "An autumn dawn on a bastion, the wall snaking over the ridge.",
	EIFFEL_TOWER: "Sunset on the tower's first deck, Paris spread out below.",
	CRISTO_REDENTOR: "The summit of Corcovado, open arms over the bay of Rio.",
	TAJ_MAHAL: "Golden hour on a marble dais where the garden's canals cross.",
	GIZA: "A roped-off dig in the desert, the Sphinx and pyramids looking on.",
	DRAGON_HQ: "Marble and gold on a rocky isle, a throne before a mountain of treasure.",
}
const RANDOM_NAME := "Random"
const RANDOM_BLURB := "Let fate pick the battlefield."
## Picker thumbnails: PREVIEW_DIR/<id>.webp (tools/stage_thumbnails.tscn).
const PREVIEW_DIR := "res://assets/ui/stages"


static func display_name(id: StringName) -> String:
	return NAMES.get(id, NAMES[DEFAULT])


static func blurb(id: StringName) -> String:
	return BLURBS.get(id, "")


## The stage picker's last choice, after every stage.
static func random_choice() -> int:
	return IDS.size()


## Stages + Random.
static func choice_count() -> int:
	return IDS.size() + 1


static func is_random(choice: int) -> bool:
	return choice == random_choice()


## A choice kept in range (unknown -> the first stage).
static func clamp_choice(choice: int) -> int:
	return choice if choice >= 0 and choice < choice_count() else 0


## The stage a choice plays on; Random draws one from `seed_value` (the
## match's seed: online only the host builds the config, so every peer
## gets the same stage). The config keeps the drawn stage, so a rematch /
## retry replays it; a new draw needs a trip through the picker.
static func resolve(choice: int, seed_value: int) -> StringName:
	if is_random(choice):
		return IDS[posmod(seed_value, IDS.size())]
	return IDS[clamp_choice(choice)]


static func choice_name(choice: int) -> String:
	return RANDOM_NAME if is_random(choice) else display_name(IDS[clamp_choice(choice)])


static func preview_path(id: StringName) -> String:
	return "%s/%s.webp" % [PREVIEW_DIR, id]


## The stage's thumbnail, or null before tools/stage_thumbnails made one.
static func preview(id: StringName) -> Texture2D:
	var path := preview_path(id)
	return load(path) as Texture2D if ResourceLoader.exists(path) else null
