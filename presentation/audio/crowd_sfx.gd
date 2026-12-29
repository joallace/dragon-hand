class_name CrowdSfx
extends Node
## The sound of a story stage's ringside crowd (docs/SPEC_story.md §6.1): a
## murmur while any minion still waits outside the ring, and its reactions to
## the fight on top, as the bodies make them (StorySpectators.reacted). Who is
## waiting is read from CoopRun every frame, never written. Once the last
## wave is in, only the general is left out there: silence.

## Every sound this plays, as it plays it (tests).
signal played(id: StringName)

const MURMUR := &"crowd_loop"
const CHEER := &"crowd_cheer"
const ROAR := &"crowd_roar"
const GROAN := &"crowd_groan"
## What each of the crowd's reactions sounds like.
const SOUNDS := {
	StorySpectators.React.CHEER: CHEER,
	StorySpectators.React.ROAR: ROAR,
	StorySpectators.React.GROAN: GROAN,
	StorySpectators.React.WELCOME: CHEER,
	StorySpectators.React.WAVE_LOST: GROAN,
}

var director: MatchDirector
## Sound -> seconds until it may play again.
var _cooldown: Dictionary[StringName, float] = {}


func _init() -> void:
	name = "CrowdSfx"


func setup(p_director: MatchDirector, spectators: StorySpectators) -> void:
	director = p_director
	spectators.reacted.connect(_on_reacted)


func _exit_tree() -> void:
	Sfx.stop_loop(self)


func _process(delta: float) -> void:
	for id in _cooldown:
		_cooldown[id] -= delta
	var on := is_murmuring()
	if on and not Sfx.is_looping(self):
		Sfx.start_loop(self, MURMUR)
	elif not on and Sfx.is_looping(self):
		Sfx.stop_loop(self)


## Minions are still waiting ringside.
func has_crowd() -> bool:
	var coop := director.coop
	return coop != null and coop.is_ringside() and coop.front_wave() < coop.wave_total()


func is_murmuring() -> bool:
	return has_crowd() and director.phase in [MatchDirector.Phase.INTRO, MatchDirector.Phase.FIGHT]


## Sound the crowd's reaction `r`, unless nobody is there or it just did.
func _on_reacted(r: StorySpectators.React) -> void:
	var id: StringName = SOUNDS[r]
	if not has_crowd() or _cooldown.get(id, 0.0) > 0.0:
		return
	_cooldown[id] = Tuning.sfx.crowd_react_gap
	Sfx.play_varied(id)
	played.emit(id)
