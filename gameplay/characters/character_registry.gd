class_name CharacterRegistry
extends RefCounted
## Maps character ids to CharacterDef resources (data/characters/<id>.tres)
## and builds Fighter nodes from them. Add a character = add its def to the
## generator (tools/generate_moves.gd) and its id to IDS, then render its
## lobby portrait (`godot res://tools/character_portraits.tscn -- only=<id>`,
## then `--import`; without one the lobby shows its initial).

const DIR := "res://data/characters/"
const IDS: Array[StringName] = [&"brawler", &"titan", &"bulk", &"sprite"]
## Lobby portraits: PORTRAIT_DIR/<id>.webp (tools/character_portraits.tscn).
const PORTRAIT_DIR := "res://assets/ui/portraits"

## Every def loaded so far, kept for the session (read-only data). The
## resource cache alone drops one as soon as nobody holds it, and the lobby
## lets go of a character each time the pick moves on: loading it again
## (moves and all) is a frame hitch on the web build.
static var _defs: Dictionary = {}


static func ids() -> Array[StringName]:
	return IDS.duplicate()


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
