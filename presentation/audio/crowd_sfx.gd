class_name CrowdSfx
extends Node
## The sound of a story stage's ringside crowd (docs/SPEC_story.md §6.1): its
## reactions to the fight, as the bodies make them (StorySpectators.reacted),
## and between them somebody mumbling, coughing or clapping now and then (no
## constant murmur: under the music it is hiss). Each sound has a few takes
## (tools/generate_crowd_sfx.gd). Who is
## waiting is read from CoopRun every frame, never written. Once the last
## wave is in, only the general is left out there: silence.

## Every sound this plays, as it plays it (tests).
signal played(id: StringName)

const CHEER := &"crowd_cheer"
const ROAR := &"crowd_roar"
const GROAN := &"crowd_groan"
const APPLAUSE := &"crowd_applause"
## What one of them does while nothing happens.
const IDLE: Array[StringName] = [&"crowd_mumble", &"crowd_mumble", &"crowd_cough", &"crowd_clap"]
## What each of the crowd's reactions sounds like.
const SOUNDS := {
	StorySpectators.React.CHEER: CHEER,
	StorySpectators.React.ROAR: ROAR,
	StorySpectators.React.GROAN: GROAN,
	StorySpectators.React.WELCOME: APPLAUSE,
	StorySpectators.React.WAVE_LOST: GROAN,
}

var director: MatchDirector
## Sound -> seconds until it may play again.
var _cooldown: Dictionary[StringName, float] = {}
## Seconds until the next IDLE sound.
var _idle_in := 0.0


func _init() -> void:
	name = "CrowdSfx"
	_wait_idle()


func setup(p_director: MatchDirector, spectators: StorySpectators) -> void:
	director = p_director
	spectators.reacted.connect(_on_reacted)


## The match starts over (MatchScene.restart).
func reset() -> void:
	_cooldown.clear()
	_wait_idle()


func _process(delta: float) -> void:
	for id in _cooldown:
		_cooldown[id] -= delta
	if not is_idling():
		return
	_idle_in -= delta
	if _idle_in <= 0.0:
		_play(IDLE.pick_random())


## Minions are still waiting ringside.
func has_crowd() -> bool:
	var coop := director.coop
	return coop != null and coop.is_ringside() and coop.front_wave() < coop.wave_total()


## They wait and the fight is on: somebody makes a sound now and then.
func is_idling() -> bool:
	return has_crowd() and director.phase in [MatchDirector.Phase.INTRO, MatchDirector.Phase.FIGHT]


## Sound the crowd's reaction `r`, unless nobody is there or it just did.
func _on_reacted(r: StorySpectators.React) -> void:
	var id: StringName = SOUNDS[r]
	if not has_crowd() or _cooldown.get(id, 0.0) > 0.0:
		return
	_cooldown[id] = Tuning.sfx.crowd_react_gap
	_play(id)


func _play(id: StringName) -> void:
	Sfx.play_take(id)
	_wait_idle()
	played.emit(id)


func _wait_idle() -> void:
	var gap := Tuning.sfx.crowd_idle_gap
	_idle_in = randf_range(gap.x, gap.y)
