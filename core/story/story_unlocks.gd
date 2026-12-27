class_name StoryUnlocks
extends RefCounted
## What story runs unlock for good on this machine (docs/SPEC_story.md §11),
## user://story/unlocks.cfg: moves bought once stay in every later shop
## (§7.1). Never sim state, never run state: the shop screen reads it and
## hands the list to StoryRun.shop_moves(), with the dragon generals beaten
## (their role moves join the candidates). Story pieces and endings join it
## with their build steps.

const DEFAULT_PATH := "user://story/unlocks.cfg"
const SECTION := "unlocks"

## Moves replaced since they could be bought -> what took their place (their
## character's own kit: docs/roster_kits.md); one whose successor isn't sold
## is just gone.
const REPLACED := {
	"titan/titan_rush": "titan/titan_rising_colossus",
	"titan/titan_beam": "titan/titan_skyline",
	"bulk/bulk_rush": "bulk/bulk_steamroller",
	"bulk/bulk_beam": "bulk/bulk_quake_drop",
	"sprite/sprite_rush": "sprite/sprite_pinball",
	"sprite/sprite_beam": "sprite/sprite_fireflies",
}

## Where the file lives (tests point it at their own temp file).
static var path := DEFAULT_PATH


## Move refs ("<character>/<move>") unlocked, sorted; refs that no longer
## resolve (data changed) are left out.
static func moves() -> Array[String]:
	var cfg := ConfigFile.new()
	var out: Array[String] = []
	if cfg.load(path) != OK:
		return out
	var v: Variant = cfg.get_value(SECTION, "moves", PackedStringArray())
	if not (v is PackedStringArray or v is Array):
		return out
	for r: Variant in v:
		if not (r is String or r is StringName):
			continue
		var ref := String(REPLACED.get(String(r), String(r)))
		if StoryBuild.resolve_move(ref) != null and not out.has(ref):
			out.append(ref)
	out.sort()
	return out


## Add `ref` to the unlocked moves (no-op if it already is). True on success.
static func unlock_move(ref: String) -> bool:
	var have := moves()
	if have.has(ref):
		return true
	have.append(ref)
	have.sort()
	var cfg := ConfigFile.new()
	cfg.load(path)  # keep the other keys; a missing file is fine
	cfg.set_value(SECTION, "moves", PackedStringArray(have))
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if cfg.save(path) != OK:
		push_warning("StoryUnlocks: can't write %s" % path)
		return false
	return true


## Dragon generals beaten in some run (§10.2: their role moves then join
## the shop's candidates), sorted; ids that are no general are left out.
static func generals() -> Array[StringName]:
	var cfg := ConfigFile.new()
	var out: Array[StringName] = []
	if cfg.load(path) != OK:
		return out
	var v: Variant = cfg.get_value(SECTION, "generals", PackedStringArray())
	if not (v is PackedStringArray or v is Array):
		return out
	for g: Variant in v:
		if (g is String or g is StringName) and CharacterRegistry.is_general(StringName(g)) \
				and not out.has(StringName(g)):
			out.append(StringName(g))
	out.sort()
	return out


## Add general `id` to the beaten ones (no-op if it already is, or if `id`
## is no general). True on success.
static func beat_general(id: StringName) -> bool:
	if not CharacterRegistry.is_general(id):
		return false
	var have := generals()
	if have.has(id):
		return true
	have.append(id)
	have.sort()
	var cfg := ConfigFile.new()
	cfg.load(path)  # keep the other keys; a missing file is fine
	cfg.set_value(SECTION, "generals", PackedStringArray(have))
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if cfg.save(path) != OK:
		push_warning("StoryUnlocks: can't write %s" % path)
		return false
	return true


static func clear() -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
