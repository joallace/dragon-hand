extends CpuBrain
## CpuBrain with a stopwatch on the stages of think() (tools/native_sim/
## profile.gd). Only `active` is timed at any moment (the profiler rotates it),
## so stopwatches never nest: a stage's time includes the stages it calls.
## Decisions and RNG draws are the original's.

const STAGES: Array[StringName] = [
	&"empty", &"think", &"resolve target", &"perceive target", &"perceive side attacker", &"track my state",
	&"perceive downed mates", &"wake on token", &"decide", &"choose target", &"emit frame",
	&"- revive wanted", &"- read habit", &"- keep wary", &"- air smash opening", &"- defend",
	&"- clear partner beam", &"- press followup", &"- punish", &"- follow up own move", &"- neutral",
	&"frozen / idle frame",
]
static var active: StringName = &""
static var us := {}
static var calls := {}
static var _at := 0


static func clear() -> void:
	us.clear()
	calls.clear()


static func _in(key: StringName) -> void:
	if key == active:
		_at = Time.get_ticks_usec()


static func _out(key: StringName) -> void:
	if key == active:
		us[key] = us.get(key, 0) + Time.get_ticks_usec() - _at
		calls[key] = calls.get(key, 0) + 1


## Timed as "empty": what the stopwatch itself costs.
func _nothing() -> void:
	pass


func think() -> InputFrame:
	_in(&"empty")
	_nothing()
	_out(&"empty")
	_in(&"think")
	var f := super.think()
	_out(&"think")
	return f


func _resolve() -> bool:
	_in(&"resolve target")
	var r := super._resolve()
	_out(&"resolve target")
	return r


func _perceive() -> void:
	_in(&"perceive target")
	super._perceive()
	_out(&"perceive target")


func _perceive_side() -> void:
	_in(&"perceive side attacker")
	super._perceive_side()
	_out(&"perceive side attacker")


func _track_my_state() -> void:
	_in(&"track my state")
	super._track_my_state()
	_out(&"track my state")


func _perceive_downed() -> void:
	_in(&"perceive downed mates")
	super._perceive_downed()
	_out(&"perceive downed mates")


func _wake_on_token() -> void:
	_in(&"wake on token")
	super._wake_on_token()
	_out(&"wake on token")


func _decide() -> void:
	_in(&"decide")
	super._decide()
	_out(&"decide")


func _choose_target() -> int:
	_in(&"choose target")
	var r := super._choose_target()
	_out(&"choose target")
	return r


func _emit() -> InputFrame:
	_in(&"emit frame")
	var f := super._emit()
	_out(&"emit frame")
	return f


func _revive_wanted() -> Fighter:
	_in(&"- revive wanted")
	var r := super._revive_wanted()
	_out(&"- revive wanted")
	return r


func _read_habit() -> bool:
	_in(&"- read habit")
	var r := super._read_habit()
	_out(&"- read habit")
	return r


func _keep_wary(blocked: bool) -> void:
	_in(&"- keep wary")
	super._keep_wary(blocked)
	_out(&"- keep wary")


func _air_smash_opening() -> bool:
	_in(&"- air smash opening")
	var r := super._air_smash_opening()
	_out(&"- air smash opening")
	return r


func _defend() -> bool:
	_in(&"- defend")
	var r := super._defend()
	_out(&"- defend")
	return r


func _clear_partner_beam() -> bool:
	_in(&"- clear partner beam")
	var r := super._clear_partner_beam()
	_out(&"- clear partner beam")
	return r


func _press_followup() -> bool:
	_in(&"- press followup")
	var r := super._press_followup()
	_out(&"- press followup")
	return r


func _punish() -> bool:
	_in(&"- punish")
	var r := super._punish()
	_out(&"- punish")
	return r


func _follow_up() -> void:
	_in(&"- follow up own move")
	super._follow_up()
	_out(&"- follow up own move")


func _neutral() -> void:
	_in(&"- neutral")
	super._neutral()
	_out(&"- neutral")


func _frozen_frame() -> InputFrame:
	_in(&"frozen / idle frame")
	var f := super._frozen_frame()
	_out(&"frozen / idle frame")
	return f


func _idle_frame() -> InputFrame:
	_in(&"frozen / idle frame")
	var f := super._idle_frame()
	_out(&"frozen / idle frame")
	return f
