class_name CrowdSfx
extends Node
## The sound of a story stage's ringside crowd (docs/SPEC_story.md §6.1): a
## murmur while any minion still waits outside the ring, and what it thinks of
## the fight on top (REACTIONS). It is on the enemies' side. Observes only,
## like MatchSfx: reactions come off the hub's immediate stream (muted in a
## rollback's resim), who is waiting is read from CoopRun every frame. Once
## the last wave is in, only the general is left out there: silence.

## Every sound this plays, as it plays it (tests).
signal played(id: StringName)

const MURMUR := &"crowd_loop"
const CHEER := &"crowd_cheer"
const ROAR := &"crowd_roar"
const GROAN := &"crowd_groan"
## Fighter event -> [when it happens to a player, when to one of theirs]
## (&"" = nothing).
const REACTIONS := {
	&"knockdown": [CHEER, GROAN],
	&"guard_break": [CHEER, &""],
	&"downed": [ROAR, &""],
	&"ko": [ROAR, GROAN],
}

var director: MatchDirector
## Sound -> seconds until it may play again.
var _cooldown: Dictionary[StringName, float] = {}


func _init() -> void:
	name = "CrowdSfx"


func setup(p_director: MatchDirector, hub: MatchEventHub) -> void:
	director = p_director
	hub.fighter_event.connect(_on_fighter_event)
	hub.director_event.connect(_on_director_event)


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


func _on_fighter_event(f: Fighter, kind: StringName, _data: Dictionary) -> void:
	if REACTIONS.has(kind) and not f.is_illusion():
		react(REACTIONS[kind][0 if f.team == CoopRun.HUMAN_TEAM else 1])


func _on_director_event(kind: StringName, data: Dictionary) -> void:
	match kind:
		&"round_started":
			_cooldown.clear()
		&"wave_started":
			if int(data["wave"]) > 0:
				react(CHEER)
		&"run_ended":
			if not data["cleared"]:
				react(ROAR)


## Play `id`, unless there is no crowd or it just did.
func react(id: StringName) -> void:
	if id == &"" or not has_crowd() or _cooldown.get(id, 0.0) > 0.0:
		return
	_cooldown[id] = Tuning.sfx.crowd_react_gap
	Sfx.play_varied(id)
	played.emit(id)
