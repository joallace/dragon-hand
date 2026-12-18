class_name StorySave
extends RefCounted
## The story run's suspend file (docs/SPEC_story.md §11): StoryRun.to_dict()
## with the content hash, written between stages and when a stage starts
## (in_stage, so quitting mid-stage loses the run), deleted when the run
## ends. Never sim state. var_to_bytes data, never objects.

const DEFAULT_PATH := "user://story/suspend.dat"

enum Status { NONE, OK, OTHER_VERSION, BROKEN }

## Where the file lives (tests point it at their own temp file).
static var path := DEFAULT_PATH
static var _hash := ""


## The build's content hash (cached: ~70 ms to compute).
static func content_hash() -> String:
	if _hash.is_empty():
		_hash = ContentHash.compute()
	return _hash


## Write `run` (an ended run deletes the file instead). True on success.
static func save(run: StoryRun) -> bool:
	if run == null or run.is_over():
		clear()
		return true
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("StorySave: can't write %s" % path)
		return false
	f.store_buffer(var_to_bytes({"content_hash": content_hash(), "run": run.to_dict()}))
	return true


## {"status": Status, "run": StoryRun or null}. A run saved mid-stage comes
## back abandoned (lost).
static func load_run() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"status": Status.NONE, "run": null}
	var data: Variant = bytes_to_var(FileAccess.get_file_as_bytes(path))
	if not data is Dictionary:
		return {"status": Status.BROKEN, "run": null}
	if data.get("content_hash") != content_hash():
		return {"status": Status.OTHER_VERSION, "run": null}
	var run := StoryRun.from_dict(data.get("run"))
	if run == null:
		return {"status": Status.BROKEN, "run": null}
	if run.in_stage:
		run.abandon()
	return {"status": Status.OK, "run": run}


static func exists() -> bool:
	return FileAccess.file_exists(path)


static func clear() -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
