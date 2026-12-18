class_name StoryItems
extends RefCounted
## The story shop's items (data/story/items/*.tres, StoryItem), loaded once.
## Covered by ContentHash: a different item set is a different build.

const DIR := "res://data/story/items/"

static var _items: Array[StoryItem] = []
static var _by_id: Dictionary = {}


## Every item, in shop order (StoryItem.order, then id).
static func all() -> Array[StoryItem]:
	_load()
	return _items


## The item `id`, or null.
static func get_item(id: StringName) -> StoryItem:
	_load()
	return _by_id.get(id)


## The first item of `kind` (MOVE, ALLY, CONTINUE have one each), or null.
static func of_kind(kind: StoryItem.Kind) -> StoryItem:
	for it in all():
		if it.kind == kind:
			return it
	return null


## Every .tres in DIR, sorted (exported builds list "x.tres.remap").
static func paths() -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(DIR):
		var name := f.trim_suffix(".remap")
		if (name.ends_with(".tres") or name.ends_with(".res")) and not out.has(DIR + name):
			out.append(DIR + name)
	out.sort()
	return out


static func _load() -> void:
	if not _items.is_empty():
		return
	for path in paths():
		var it := load(path) as StoryItem
		if it == null or it.id == &"" or _by_id.has(it.id):
			push_error("StoryItems: bad or duplicate item %s" % path)
			continue
		_items.append(it)
		_by_id[it.id] = it
	_items.sort_custom(func(a: StoryItem, b: StoryItem) -> bool:
		return a.order < b.order or (a.order == b.order and String(a.id) < String(b.id)))
