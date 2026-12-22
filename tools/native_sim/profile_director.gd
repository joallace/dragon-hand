extends MatchDirector
## MatchDirector.step() copied with a stopwatch around each part
## (tools/native_sim/profile.gd). Keep in step with the original when reusing.

var us := {"brains humans": 0, "brains enemies": 0, "feed": 0, "fighters": 0, "entities": 0, "combat": 0, "encounter": 0, "rest": 0}


func _lap(key: String, t: int) -> int:
	var now := Time.get_ticks_usec()
	us[key] += now - t
	return now


func step() -> void:
	var t := Time.get_ticks_usec()
	tick += 1
	_apply_commands(tick)
	var neutral := InputFrame.new()
	var slots := PackedInt32Array()
	slots.resize(fighters.size())
	var frames: Array[InputFrame] = []
	frames.resize(fighters.size())
	t = _lap("rest", t)
	for i in fighters.size():
		var frame := sources[i].poll(tick)
		slots[i] = fighters[i].slot
		frames[i] = frame
		t = _lap("brains humans" if fighters[i].team == 0 else "brains enemies", t)
		fighters[i].feed_input(_strip_pause(frame) if phase == Phase.FIGHT else neutral)
		t = _lap("feed", t)
	inputs_polled.emit(tick, slots, frames)
	t = _lap("rest", t)
	if world_freeze > 0:
		world_freeze -= 1
	else:
		for f in fighters:
			_tick_entity(f)
		t = _lap("fighters", t)
		for e in entities.duplicate():
			_tick_entity(e)
		t = _lap("entities", t)
		combat.resolve(tick)
		t = _lap("combat", t)
		encounter.sim_tick(tick)
		t = _lap("encounter", t)
		if story != null:
			story.sim_tick(tick)
		_tick_illusions()
		_reap_entities()
	phase_frames += 1
	match phase:
		Phase.INTRO:
			if phase_frames >= Tuning.match_rules.round_intro_frames:
				_set_phase(Phase.FIGHT)
				for f in fighters:
					f.set_control_enabled(true)
		Phase.FIGHT:
			_tick_fight()
		Phase.OUTRO:
			if phase_frames >= Tuning.match_rules.round_outro_frames:
				_after_round()
	tick_completed.emit(tick)
	_lap("rest", t)
