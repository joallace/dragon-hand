class_name StoryUnlocks
extends RefCounted
## What story runs unlock for good on this machine (docs/SPEC_story.md §11),
## user://story/unlocks.cfg: moves bought once stay in every later shop
## (§7.1). Never sim state, never run state: the shop screen reads it and
## hands the list to StoryRun.shop_moves(). Generals beaten, story pieces
## and endings join it with their build steps.

const DEFAULT_PATH := "user://story/unlocks.cfg"
const SECTION := "unlocks"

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
		if (r is String or r is StringName) and StoryBuild.resolve_move(String(r)) != null and not out.has(String(r)):
			out.append(String(r))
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


static func clear() -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
