extends "res://tests/music_reactions_test.gd"
## Headless test for the boss section of every story stage's song
## (docs/music_hooks.md, "The boss"): the boss changes the song, its section
## starts the same way whatever the fight was doing when it came in, and a
## restarted stage plays the plain song again.
##   godot --headless res://tests/music_boss_test.tscn
## Skips (PASS) when the extension library isn't built for this platform.

## Seconds as heard. The boss comes in 3 s after FIGHT!, on top of an
## ultimate and of danger when asked. Its section is compared from FROM (over
## 4 s later: the slowest track's entrance has ended) to the run's end.
## Then the stage starts again.
const BOSS_ULTIMATE := 2.0
const BOSS_DANGER := 3.0
const BOSS := 4.0
const BOSS_FROM := 8.5
const RUN_END := 11.5
const FIGHT_AGAIN := 12.5
const AGAIN_FROM := 15.0
const BOSS_SECONDS := 17.0
## Inside every track's entrance: the song has reacted, and the shortest
## entrance (over a bar) is not over. Only the sting and a roll sound, so
## none of what the plain songs keep time with (hat, ride, a noise shaker).
const ENTRANCE_FROM := BOSS + 0.55
const ENTRANCE_TO := BOSS + 1.2
const TIMEKEEPERS: Array[int] = [4, 18, 26]  # synth.h: SYN_SRC white, hh, rd


func _test_tracks(engine: StrudelEngine) -> void:
	for track in _story_tracks():
		var code := FileAccess.get_file_as_string(Music.track_path(track))
		if not await _run(engine, code, _stage(false, false), BOSS_SECONDS):
			continue
		var plain := _lines(BOSS_FROM, RUN_END)
		var plain_again := _lines(AGAIN_FROM, BOSS_SECONDS)
		var plain_time := _timekeeping()
		if not await _run(engine, code, _stage(true, false), BOSS_SECONDS):
			continue
		var boss := _lines(BOSS_FROM, RUN_END)
		var again := _lines(AGAIN_FROM, BOSS_SECONDS)
		_check(plain_time > 0 and _timekeeping() == 0,
				"%s: the band stops for the entrance (%d hat, ride and shaker notes, %d without a boss)" % [track, _timekeeping(), plain_time])
		var shared := 0
		for line in boss:
			if line in plain:
				shared += 1
		_check(not boss.is_empty() and shared < boss.size() / 2,
				"%s: the boss has a section of its own (%d notes, %d of them in the plain song)" % [track, boss.size(), shared])
		_check(not again.is_empty() and again == plain_again,
				"%s: a restarted stage plays the plain song (%d vs %d notes%s)"
				% [track, again.size(), plain_again.size(), _first_difference(again, plain_again)])
		if not await _run(engine, code, _stage(true, true), RUN_END):
			continue
		var busy := _lines(BOSS_FROM, RUN_END)
		_check(busy == boss, "%s: an ultimate or danger from before the boss doesn't change its section (%d vs %d notes%s)"
				% [track, busy.size(), boss.size(), _first_difference(busy, boss)])


## Hat, ride and shaker notes the last _run played during the entrance.
func _timekeeping() -> int:
	return _notes.filter(func(n: PackedFloat64Array) -> bool:
		return n[START] >= ENTRANCE_FROM and n[START] < ENTRANCE_TO and int(n[SOURCE]) in TIMEKEEPERS).size()


## A stage's last wave, its end, and the stage again.
func _stage(with_boss: bool, busy: bool) -> Array[Dictionary]:
	var moments: Array[Dictionary] = [
		{"t": 0.0, "set": START_SIGNALS},
		{"t": FIGHT_1, "set": {"fighting": 1.0}, "fire": [&"fight"]},
	]
	if busy:
		moments.append({"t": BOSS_ULTIMATE, "fire": [&"ultimate"]})
		moments.append({"t": BOSS_DANGER, "set": {"health_min": 0.2}})
	if with_boss:
		moments.append({"t": BOSS, "set": {"boss_in": 1.0}})
	moments.append({"t": RUN_END, "set": {"fighting": 0.0}, "fire": [&"run_end", &"final_ko"]})
	moments.append({"t": FIGHT_AGAIN, "set": {"fighting": 1.0, "boss_in": 0.0, "health_min": 1.0}, "fire": [&"fight"]})
	return moments


## The songs of the stages on the story's map.
func _story_tracks() -> Array[StringName]:
	var tracks: Array[StringName] = []
	var chars: Array[StringName] = [&"brawler"]
	for node: StoryMapNode in StoryRun.create(1, chars).map().nodes:
		if not node.is_fight():
			continue
		var track: StringName = Tuning.music.arena_tracks.get(node.arena_id, Tuning.music.match_track)
		if track not in tracks:
			tracks.append(track)
	_check(not tracks.is_empty(), "story stages play %s" % [tracks])
	return tracks
