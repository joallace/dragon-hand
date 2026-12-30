class_name CharacterRegistry
extends RefCounted
## Maps character ids to CharacterDef resources (data/characters/<id>.tres)
## and builds Fighter nodes from them. Add a character = add its def to the
## generator (tools/generate_moves.gd) and its id to IDS, then render its
## lobby portrait (`godot res://tools/character_portraits.tscn -- only=<id>`,
## then `--import`; without one the lobby shows its initial).

const DIR := "res://data/characters/"
const IDS: Array[StringName] = [&"brawler", &"titan", &"bulk", &"sprite"]
## Story mode's dragon generals (docs/SPEC_story.md §10.2). Playable through
## `playable_ids()` (always available while Tuning.story.generals_always_playable
## is true, else unlocked as each general is beaten in StoryUnlocks.generals()).
## Base roster (`ids()`) stays separate for random co-op minions, story allies
## and stat-sheet normalisation.
const GENERAL_IDS: Array[StringName] = [
	&"dragon_grappler", &"dragon_zoner", &"dragon_clawer", &"dragon_warden", &"dragon_phantom", &"dragon_bulwark",
]
## The final boss's forms (docs/SPEC_story.md §10.3), in the order he takes
## them. Boss fields only: never playable, never a general.
const EMPEROR: StringName = &"dragon_emperor"
const BOSS_IDS: Array[StringName] = [EMPEROR, &"dragon_emperor_hand", &"dragon_emperor_gold"]
## Lobby portraits: PORTRAIT_DIR/<id>.webp (tools/character_portraits.tscn).
const PORTRAIT_DIR := "res://assets/ui/portraits"

## Every def loaded so far, kept for the session (read-only data). The
## resource cache alone drops one as soon as nobody holds it, and the lobby
## lets go of a character each time the pick moves on: loading it again
## (moves and all) is a frame hitch on the web build.
static var _defs: Dictionary = {}


## Base roster ids (never includes generals).
static func ids() -> Array[StringName]:
	return IDS.duplicate()


## Generals unlocked for player selection on this machine, in GENERAL_IDS
## order. Controlled by Tuning.story.generals_always_playable (flip to false
## to require beating each general in story mode, StoryUnlocks.generals()).
static func unlocked_generals() -> Array[StringName]:
	if Tuning.story.generals_always_playable:
		return GENERAL_IDS.duplicate()
	var beaten := StoryUnlocks.generals()
	var out: Array[StringName] = []
	for id in GENERAL_IDS:
		if id in beaten:
			out.append(id)
	return out


## Characters selectable by players (base roster + unlocked generals). Pass
## `generals` to override the unlocked general list (tests / synced lobby).
static func playable_ids(generals: Variant = null) -> Array[StringName]:
	var out := IDS.duplicate()
	var gs: Array = unlocked_generals() if generals == null else generals
	for g: Variant in gs:
		var id := StringName(g)
		if id in GENERAL_IDS and not id in out:
			out.append(id)
	return out


static func is_playable(id: StringName) -> bool:
	return id in playable_ids()


## The roster and the generals: every character with a def (body, move and
## model tests walk these).
static func all_ids() -> Array[StringName]:
	var out := IDS.duplicate()
	out.append_array(GENERAL_IDS)
	return out


static func is_general(id: StringName) -> bool:
	return id in GENERAL_IDS


static func is_final_boss(id: StringName) -> bool:
	return id in BOSS_IDS


## A roster character, a general or a form of the final boss.
static func is_known(id: StringName) -> bool:
	return id in IDS or id in GENERAL_IDS or id in BOSS_IDS


static func load_def(id: StringName) -> CharacterDef:
	var d: CharacterDef = _defs.get(id)
	if d != null:
		return d
	var path := DIR + String(id) + ".tres"
	if not ResourceLoader.exists(path):
		push_error("CharacterRegistry: missing %s (run tools/generate_moves.gd)" % path)
		return CharacterDef.new()
	d = load(path) as CharacterDef
	if d != null:
		_defs[id] = d
	return d


static func display_name(id: StringName) -> String:
	var d := load_def(id)
	return d.display_name if d.display_name != "" else String(id).capitalize()


static func portrait_path(id: StringName) -> String:
	return "%s/%s.webp" % [PORTRAIT_DIR, id]


## The character's lobby portrait, or null before tools/character_portraits
## made one.
static func portrait(id: StringName) -> Texture2D:
	var path := portrait_path(id)
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## A fighter with its def and placeholder visual. The caller sets `slot`
## before adding it to the tree (the tint depends on it).
static func create_fighter(id: StringName) -> Fighter:
	var f := Fighter.new()
	f.def = load_def(id)
	var visual := FighterVisual.new()
	visual.name = "Visual"
	f.add_child(visual)
	return f
