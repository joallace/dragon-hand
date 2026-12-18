class_name CharacterRegistry
extends RefCounted
## Maps character ids to CharacterDef resources (data/characters/<id>.tres)
## and builds Fighter nodes from them. Add a character = add its def to the
## generator (tools/generate_moves.gd) and its id to IDS, then render its
## lobby portrait (`godot res://tools/character_portraits.tscn -- only=<id>`,
## then `--import`; without one the lobby shows its initial).

const DIR := "res://data/characters/"
const IDS: Array[StringName] = [&"brawler", &"titan", &"bulk", &"sprite"]
## Story mode's dragon generals (docs/SPEC_story.md §10.2): CPU-only bosses,
## never in the lobby roster (`ids()`); a config takes them only where a
## boss goes (WaveConfig.boss, StoryStageConfig.general, StoryRun.generals).
const GENERAL_IDS: Array[StringName] = [
	&"dragon_grappler", &"dragon_zoner", &"dragon_clawer", &"dragon_warden", &"dragon_phantom", &"dragon_bulwark",
]
## Lobby portraits: PORTRAIT_DIR/<id>.webp (tools/character_portraits.tscn).
const PORTRAIT_DIR := "res://assets/ui/portraits"

## Every def loaded so far, kept for the session (read-only data). The
## resource cache alone drops one as soon as nobody holds it, and the lobby
## lets go of a character each time the pick moves on: loading it again
## (moves and all) is a frame hitch on the web build.
static var _defs: Dictionary = {}


static func ids() -> Array[StringName]:
	return IDS.duplicate()


## The roster and the generals: every character with a def (body, move and
## model tests walk these).
static func all_ids() -> Array[StringName]:
	var out := IDS.duplicate()
	out.append_array(GENERAL_IDS)
	return out


static func is_general(id: StringName) -> bool:
	return id in GENERAL_IDS


## A roster character or a general.
static func is_known(id: StringName) -> bool:
	return id in IDS or id in GENERAL_IDS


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
