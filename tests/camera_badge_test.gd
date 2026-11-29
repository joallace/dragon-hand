extends Node
## Headless test for CameraModeBadge (per-view camera mode icon + TARGET hold
## ring): one badge per local view in a 2-player match, the ring formula, and
## the badge following the fighter's free roam / hold state.
##   godot --headless res://tests/camera_badge_test.tscn

const SETTLE_FRAMES := 30

var _match: MatchScene
var _frame := 0
var _fails := 0


func _ready() -> void:
	var cfg := MatchConfig.from_defaults()
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.device_kind = Bindings.Kind.KEYBOARD
		cfg.players.append(p)
	Game.current_config = cfg
	_match = (load(Game.SCENE_MATCH) as PackedScene).instantiate()
	add_child(_match)
	_test_ring_ratio()


func _check(cond: bool, what: String) -> void:
	print("%s: %s" % ["PASS" if cond else "FAIL", what])
	if not cond:
		_fails += 1


func _test_ring_ratio() -> void:
	var need := Tuning.targeting.free_roam_hold_frames
	var delay := Tuning.hud.mode_hold_ring_delay_frames
	_check(CameraModeBadge.ring_ratio(0, need, delay) == 0.0, "ring hidden when TARGET isn't held")
	_check(CameraModeBadge.ring_ratio(delay, need, delay) == 0.0, "ring hidden for a tap-length hold")
	var half := CameraModeBadge.ring_ratio(need / 2, need, delay)
	_check(absf(half - 0.5) < 0.02, "ring half full at half the hold (%.2f)" % half)
	_check(CameraModeBadge.ring_ratio(need, need, delay) == 0.0, "ring gone once the toggle fired")


func _process(_delta: float) -> void:
	_frame += 1
	var d := _match.director
	if d == null or d.fighters.size() < 2:
		return
	var f := d.fighters[0]
	var badge: CameraModeBadge = _match.mode_badges.get(0)
	match _frame:
		SETTLE_FRAMES:
			_check(_match.mode_badges.size() == 2, "one badge per local view (%d)" % _match.mode_badges.size())
			_check(badge != null and not badge.shows_free_roam() and badge.hold_ratio() == 0.0,
				"badge starts on lock-on with no ring")
			d.auto_step = false  # freeze the sim so the poked state stays
			f._target_hold = Tuning.targeting.free_roam_hold_frames / 2
		SETTLE_FRAMES + 2:
			_check(badge.hold_ratio() > 0.4 and badge.hold_ratio() < 0.6,
				"holding TARGET fills the ring (%.2f)" % badge.hold_ratio())
			f._target_hold = 0
			f._free_roam = true
		SETTLE_FRAMES + 4:
			_check(badge.shows_free_roam() and badge.hold_ratio() == 0.0, "badge switches to free roam")
			_check(badge._pop > 0.0, "the icon pops on a mode flip")
			print("CAMERA_BADGE %s (%d failures)" % ["OK" if _fails == 0 else "FAIL", _fails])
			get_tree().quit(0 if _fails == 0 else 1)
