class_name StorySave
extends RefCounted
## The story run's suspend file (docs/SPEC_story.md §11): StoryRun.to_dict()
## with the content hash, written between stages and when a stage starts
## (in_stage, so quitting mid-stage loses the run), deleted when the run
## ends. Never sim state. var_to_bytes data, never objects.

##
## Two files, so neither run overwrites the other: a solo run's and a party's
## (StoryRun.is_party: resumed from the lobby's Story tab).

const DEFAULT_PATH := "user://story/suspend.dat"
const DEFAULT_PARTY_PATH := "user://story/suspend_party.dat"

enum Status { NONE, OK, OTHER_VERSION, BROKEN }

## Where the files live (tests point them at their own temp files).
static var path := DEFAULT_PATH
static var party_path := DEFAULT_PARTY_PATH
static var _hash := ""


static func _path_of(party: bool) -> String:
	return party_path if party else path


## The build's content hash (cached: ~70 ms to compute).
static func content_hash() -> String:
	if _hash.is_empty():
		_hash = ContentHash.compute()
	return _hash


## Write `run` to its file (an ended run deletes it instead). True on success.
static func save(run: StoryRun) -> bool:
	if run == null or run.is_over():
		clear(run != null and run.is_party())
		return true
	var to := _path_of(run.is_party())
	DirAccess.make_dir_recursive_absolute(to.get_base_dir())
	var f := FileAccess.open(to, FileAccess.WRITE)
	if f == null:
		push_warning("StorySave: can't write %s" % to)
		return false
	f.store_buffer(var_to_bytes({"content_hash": content_hash(), "run": run.to_dict()}))
	return true


## {"status": Status, "run": StoryRun or null}, of the solo run or the
## `party`'s. A run saved mid-stage comes back abandoned (lost).
static func load_run(party := false) -> Dictionary:
	if not exists(party):
		return {"status": Status.NONE, "run": null}
	var data: Variant = bytes_to_var(FileAccess.get_file_as_bytes(_path_of(party)))
	if not data is Dictionary:
		return {"status": Status.BROKEN, "run": null}
	if data.get("content_hash") != content_hash():
		return {"status": Status.OTHER_VERSION, "run": null}
	var run := StoryRun.from_dict(data.get("run"))
	if run == null or (party and not run.is_party()):
		return {"status": Status.BROKEN, "run": null}
	if run.in_stage:
		run.abandon()
	return {"status": Status.OK, "run": run}


static func exists(party := false) -> bool:
	return FileAccess.file_exists(_path_of(party))


static func clear(party := false) -> void:
	if exists(party):
		DirAccess.remove_absolute(_path_of(party))
