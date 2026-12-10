class_name MusicCue
extends Resource
## A named on/off condition over the music signals (MusicState), listed in
## MusicTuning.cues. Songs read it with cue("<name>"): docs/music_hooks.md.
## Conditions are Godot expressions with the signal names as variables, e.g.
## "fighting > 0.5 and health_min < 0.3".

@export var name: StringName = &""
## Turns the cue on.
@export var on_when: String = ""
## Turns it off again; empty = as soon as `on_when` stops being true. A
## looser condition than `on_when` keeps the cue from flickering around a
## threshold.
@export var off_when: String = ""
## Once on, it stays on at least this long (seconds).
@export var min_seconds: float = 0.0


static func make(p_name: StringName, p_on_when: String, p_off_when: String = "", p_min_seconds: float = 0.0) -> MusicCue:
	var cue := MusicCue.new()
	cue.name = p_name
	cue.on_when = p_on_when
	cue.off_when = p_off_when
	cue.min_seconds = p_min_seconds
	return cue
