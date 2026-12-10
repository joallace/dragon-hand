class_name MusicState
extends RefCounted
## What the game tells the music (docs/music_hooks.md): a flat set of named
## numbers a song reads while it plays. Three kinds share the names:
##   signals  values that are followed (health_min, intensity, paused...),
##            set by whoever knows them (MatchMusic during a match)
##   events   things that happen (ko, ultimate...): a counter per name,
##            raised by fire(); songs react to the change
##   cues     on/off conditions over the signals with hysteresis and a
##            minimum hold (MusicCue, from Tuning.music.cues), published 1 / 0
## Nothing here knows about matches or songs: a new hook is a set_signal() /
## fire() call or a cue line in music.tres. Presentation only.

signal cue_changed(name: StringName, on: bool)

var cues: Array[MusicCue] = []

var _signals: Dictionary[StringName, float] = {}
var _events: Dictionary[StringName, int] = {}
var _cue_on: Dictionary[StringName, bool] = {}
var _cue_held: Dictionary[StringName, float] = {}  # seconds a cue has been on
## Parsed conditions for the current signal names: text -> Expression (null
## if it does not parse).
var _parsed: Dictionary[String, Expression] = {}
var _names := PackedStringArray()
var _names_dirty := true
var _warned: Dictionary[String, bool] = {}
## Events fired and cues changed since the last take_moments().
var _moments: Dictionary[String, bool] = {}


func _init(p_cues: Array[MusicCue] = []) -> void:
	cues = p_cues


func set_signal(name: StringName, value: float) -> void:
	if not _signals.has(name):
		_names_dirty = true
	_signals[name] = value if is_finite(value) else 0.0


func signal_value(name: StringName, fallback: float = 0.0) -> float:
	return _signals.get(name, fallback)


func has_signal_named(name: StringName) -> bool:
	return _signals.has(name)


## An event happened. Counters are never reset: a song only ever sees them
## go up.
func fire(name: StringName) -> void:
	_events[name] = _events.get(name, 0) + 1
	_moments[String(name)] = true


## The events fired and cues changed since the last call: what a song may
## have to react to at once (MusicEngine.set_state).
func take_moments() -> PackedStringArray:
	var out := PackedStringArray(_moments.keys())
	_moments.clear()
	return out


func event_count(name: StringName) -> int:
	return _events.get(name, 0)


func is_cue_on(name: StringName) -> bool:
	return _cue_on.get(name, false)


## Forgets every signal (their publisher is gone): cues go off and songs
## fall back to their defaults.
func clear() -> void:
	_signals.clear()
	_names_dirty = true
	for cue in cues:
		_set_cue(cue, false)


## Re-evaluates the cues; call once per frame.
func update(delta: float) -> void:
	if _signals.is_empty():
		return  # nobody is publishing: every cue is already off
	if _names_dirty:
		_names = PackedStringArray()
		for name in _signals:
			_names.append(String(name))
		_names.sort()
		_parsed.clear()
		_names_dirty = false
	var values: Array = []
	for name in _names:
		values.append(_signals[StringName(name)])
	for cue in cues:
		if is_cue_on(cue.name):
			_cue_held[cue.name] = _cue_held.get(cue.name, 0.0) + delta
			if _cue_held[cue.name] < cue.min_seconds:
				continue
			var off: bool = not _holds(cue.on_when, values) if cue.off_when.is_empty() \
					else _holds(cue.off_when, values)
			if off:
				_set_cue(cue, false)
		elif _holds(cue.on_when, values):
			_set_cue(cue, true)


## Everything a song can read: name -> number. Signals are rounded to
## `precision` so that noise below it is not a change.
func snapshot(precision: float) -> Dictionary:
	var out := {}
	for name in _signals:
		out[String(name)] = snappedf(_signals[name], precision) if precision > 0.0 else _signals[name]
	for name in _events:
		out[String(name)] = float(_events[name])
	for cue in cues:
		out[String(cue.name)] = 1.0 if is_cue_on(cue.name) else 0.0
	return out


func _set_cue(cue: MusicCue, on: bool) -> void:
	if is_cue_on(cue.name) == on:
		return
	_cue_on[cue.name] = on
	_cue_held[cue.name] = 0.0
	_moments[String(cue.name)] = true
	cue_changed.emit(cue.name, on)


## Whether a condition is true for the current signals. One that cannot be
## read (a typo, a signal nobody publishes) is false, with one warning.
func _holds(condition: String, values: Array) -> bool:
	if not _parsed.has(condition):
		var expression := Expression.new()
		if expression.parse(condition, _names) != OK:
			_warn(condition, expression.get_error_text())
			expression = null
		_parsed[condition] = expression
	var parsed := _parsed[condition]
	if parsed == null:
		return false
	var result: Variant = parsed.execute(values, null, false)
	if parsed.has_execute_failed():
		_warn(condition, parsed.get_error_text())
		return false
	if result is bool:
		return result
	return (result is float or result is int) and result != 0


func _warn(condition: String, error: String) -> void:
	if _warned.has(condition):
		return
	_warned[condition] = true
	push_warning("Music cue condition \"%s\" is off: %s (it may name a signal nobody publishes)" % [condition, error])
