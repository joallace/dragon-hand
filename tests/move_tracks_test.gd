extends Node
## Keyframed move tracks (MoveTracks), pose springs (PoseSprings) and their
## use by FighterVisual. Visual only, so what this checks is geometry and
## timing, not feel:
## - every contact pose puts its fist/foot on its move's hitbox center;
## - every key pose keeps the feet planted like the idle stance;
## - tracks are well formed and land the contact pose on the first active
##   frame; the timeline maps frames to phases;
## - springs converge, overshoot only when underdamped, and don't depend on
##   the frame rate;
## - in a real match the rendered jab fist reaches the hitbox while it is
##   live, and a hit taken kicks the victim back.
##   godot --headless res://tests/move_tracks_test.tscn

const B := InputFrame.Btn
## Max distance (m) between a contact pose's fist/foot and the hitbox center
## (hitbox radii are 0.45-0.55).
const CONTACT_TOLERANCE := 0.1
## Max difference (m) between a key pose's lowest point and idle's.
const FLOOR_TOLERANCE := 0.03
## Live match: the fist must come this close to the hitbox center during the
## active frames (springs + one tick of clock lag).
const LIVE_TOLERANCE := 0.2
## Ki blast: frames after the spawn the shot pose is still held (u 2.0 of a
## 16-frame recovery keyed back at 2.45: ~7 frames).
const BLAST_HOLD_FRAMES := 6
## Live air specials: frames after the jump press the special is pressed
## (well off the floor), and the most steps one case runs (the ultimate's
## world freeze + 150 frames is the longest).
const LIVE_AIR_PRESS := 6
const LIVE_SPECIAL_STEPS := 400
const MOVES_DIR := "res://data/moves/"
## Claw slashes: the least the hand travels into the contact and on past it
## (m, as played between u 0.6, 1.0 and 1.6).
const CLAW_ARC_MIN := 0.3
## Wind-ups: the most-moving joint turns at least this (deg) in every tenth
## of the hold (a held load was one frozen pose).
const WINDUP_MIN_DEG := 0.4
## The least two strikes' loads differ by, summed over the torso, shoulders
## and elbows (deg): each reads as its own.
const LOAD_APART_DEG := 90.0
## Follow-through: a strike that hit stays this close (m) to its contact; one
## that missed turns its body at least this much further (deg).
const HIT_STOP_REACH := LIVE_TOLERANCE
const WHIFF_TURN_DEG := 8.0
## The least a jab's and a cross' reel differ in head yaw (deg).
const REEL_APART_DEG := 20.0
## The hit flash lasts at most this many frames.
const FLASH_FRAMES := 4
## Held smash: frames LIGHT is held (short of a full charge), and the one the
## stick is pointed on (already charging).
const SMASH_HOLD := 50
const SMASH_AIM_AT := 30

var _failures := 0
var _visual: FighterVisual


func _ready() -> void:
	_visual = FighterVisual.new()
	add_child(_visual)
	_test_contacts()
	_test_feet()
	_test_track_shape()
	_test_all_moves_tracked()
	_test_claw_arcs()
	_test_windups()
	_test_follow_through()
	_test_blows()
	_test_state_tracks()
	_test_taunts()
	_test_result_tracks()
	_test_timeline()
	_test_springs()
	_visual.queue_free()
	_test_live_jab()
	_test_live_air_blast()
	_test_live_smash_aim()
	_test_live_taunts([&"sprite", &"bulk"])
	_test_live_taunts([&"dragon_clawer", &"dragon_bulwark"])
	print("MOVE TRACKS TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _apply(pose: Dictionary) -> void:
	_visual.snap_to_pose(pose)


static func _effector(joints: Dictionary, j: StringName) -> Vector3:
	return MoveTracks.effector(joints, j)


## Hitbox center in the visual's space (fighter space +z = visual -Z).
static func _hitbox_local(m: MoveData) -> Vector3:
	return Vector3(m.hitbox_offset.x, m.hitbox_offset.y, -m.hitbox_offset.z)


func _lowest() -> float:
	if _visual._skeleton == null:
		var low := INF
		for j in [&"kn_l", &"kn_r"]:
			low = minf(low, _effector(_visual._joints, j).y)
		return low
	var all := PackedInt32Array()
	for i in _visual._rig.size():
		all.append(i)
	var lo := INF
	for p in FighterModel.posed_points(_visual._skeleton, all):
		lo = minf(lo, p.y)
	return lo


func _test_contacts() -> void:
	for id: StringName in MoveTracks.CONTACTS:
		var c: Array = MoveTracks.CONTACTS[id]
		var m := load(MOVES_DIR + String(c[1]) + ".tres") as MoveData
		if not _check(m != null, "contact move %s exists" % c[1]):
			continue
		if m.pose != &"":  # projectile shots: posed by the move that spawns them
			_check(MoveTracks.has_track(m.pose), "%s's pose %s has a track" % [m.id, m.pose])
		_apply(MoveTracks.KEY_POSES[id])
		var d := _effector(_visual._joints, c[0]).distance_to(_hitbox_local(m))
		_check(d <= CONTACT_TOLERANCE, "%s: %s on %s's hitbox (%.3f m off)" % [id, c[0], m.id, d])
		# As played: every track keying this pose on its first active frame,
		# sampled there (what the visual shows, not the raw key).
		for track: StringName in MoveTracks.TRACKS:
			for k: Array in MoveTracks.TRACKS[track]:
				if k[1] != id or not is_equal_approx(float(k[0]), 1.0):
					continue
				_apply(MoveTracks.sample(track, 1.0, FighterVisual.POSES[&"idle"]))
				var dp := _effector(_visual._joints, c[0]).distance_to(_hitbox_local(m))
				_check(dp <= CONTACT_TOLERANCE, "track %s as played reaches %s's hitbox (%.3f m off)"
					% [track, m.id, dp])


func _test_feet() -> void:
	_apply(FighterVisual.POSES[&"idle"])
	var ref := _lowest()
	for id: StringName in MoveTracks.KEY_POSES:
		if _airborne(id):
			continue
		_apply(MoveTracks.KEY_POSES[id])
		var low := _lowest()
		_check(absf(low - ref) <= FLOOR_TOLERANCE, "%s feet planted (lowest %.3f, idle %.3f)" % [id, low, ref])


## Key pose of an airborne track ("<track>_<key>").
static func _airborne(id: StringName) -> bool:
	for t in MoveTracks.AIRBORNE:
		if String(id).begins_with(String(t) + "_"):
			return true
	return false


## State tracks: keys ordered in 0..1 on defined poses, a real tuning length,
## and the right key per state.
func _test_state_tracks() -> void:
	for key: StringName in StateTracks.TRACKS:
		var tr: Dictionary = StateTracks.TRACKS[key]
		var f: Variant = tr["frames"]
		_check(f is int or f in Tuning.fighter or f in Tuning.anim, "state track %s: length %s exists" % [key, f])
		var prev := -1.0
		var ok := true
		for k: Array in tr["keys"]:
			ok = ok and float(k[0]) >= prev and float(k[0]) <= 1.0
			ok = ok and (MoveTracks.KEY_POSES.has(k[1]) or FighterVisual.POSES.has(k[1]) or CrowdPoses.POSES.has(k[1]))
			prev = float(k[0])
		_check(ok, "state track %s: keys ordered in 0..1, poses defined" % key)
		var s := StateTracks.sample(key, 1e6, Tuning.fighter, FighterVisual.POSES[&"idle"])
		_check(s.size() == FighterVisual.rest_pose().size(), "state track %s holds a full pose past its end" % key)
	_check(StateTracks.key_for(&"dodge", &"sway_l") == &"sway_l", "a sway dodge plays its track")
	_check(StateTracks.key_for(&"dodge", &"backflip", Fighter.DodgeKind.ROLL) == &"backflip",
		"a get-up roll plays the dodge's track")
	_check(StateTracks.key_for(&"dodge", &"duck") == &"", "ducks keep their variant poses")
	_check(StateTracks.key_for(&"dodge", &"backflip", Fighter.DodgeKind.AIR_TECH) == StateTracks.AIR_FLIP,
		"an air tech plays its own flip track")
	_check(StateTracks.key_for(&"charge", &"charge") == &"charge", "the ki charge plays its track")
	_check(StateTracks.key_for(&"idle", &"idle") == &"", "idle has no state track")


## Taunts: every character, the story's generals too, plays a taunt of its own
## (no two share a track), unknown characters the plain one, and no frame of
## any taunt sinks the body into the floor (grounded keys stay planted like
## idle).
func _test_taunts() -> void:
	var seen := {}  # keys array -> character
	for id in CharacterRegistry.all_ids():
		var key := StateTracks.key_for(&"taunt", &"taunt", Fighter.DodgeKind.DODGE, id)
		if not _check(key != &"" and StateTracks.TRACKS.has(key), "%s has a taunt track (%s)" % [id, key]):
			continue
		var keys: Array = StateTracks.TRACKS[key]["keys"]
		var s := str(keys)
		_check(not seen.has(s), "%s's taunt is its own (not %s's)" % [id, seen.get(s, "")])
		seen[s] = id
	_check(StateTracks.key_for(&"taunt", &"taunt", Fighter.DodgeKind.DODGE, &"nobody") == &"taunt",
		"a character without its own taunt plays the plain one")
	_check(StateTracks.key_for(&"taunt", &"taunt") == &"taunt", "no character: the plain taunt")
	_apply(FighterVisual.POSES[&"idle"])
	var ref := _lowest()
	for key in StateTracks.taunt_tracks():
		_check(StateTracks.TRACKS[key]["frames"] == &"taunt_frames", "%s lasts the taunt" % key)
		var lowest := INF
		var n := 50
		for i in n + 1:
			_apply(StateTracks.sample(key, float(i) / n * Tuning.fighter.taunt_frames, Tuning.fighter,
				FighterVisual.POSES[&"idle"]))
			lowest = minf(lowest, _lowest())
		_check(lowest >= ref - FLOOR_TOLERANCE, "%s never sinks into the floor (lowest %.3f, idle %.3f)"
			% [key, lowest, ref])
		for k: Array in StateTracks.TRACKS[key]["keys"]:
			if k[1] in FighterVisual.TAUNT_AIRBORNE:
				continue
			_apply(FighterVisual.POSES[k[1]])
			var low := _lowest()
			_check(absf(low - ref) <= FLOOR_TOLERANCE, "%s key %s feet planted (lowest %.3f)" % [key, k[1], low])


## Results screen tracks: every roster character has a victory of its own
## (no two share one), everyone the shared defeat, unknown characters the
## plain ones; no frame of any sinks under idle's floor with the boots
## grounded as the preview plays them (FighterVisual.ground_feet: the
## defeat's knees fold through the floor otherwise; its kneeling keys touch
## it, tests/visual_pose_test), the standing keys keep the feet planted, and
## each ends held on its last pose.
func _test_result_tracks() -> void:
	var seen := {}  # keys array -> character
	for id in CharacterRegistry.ids():
		var key := StateTracks.result_key(true, id)
		if not _check(StateTracks.TRACKS.has(key), "%s has a victory track (%s)" % [id, key]):
			continue
		var s := str(StateTracks.TRACKS[key]["keys"])
		_check(not seen.has(s), "%s's victory is its own (not %s's)" % [id, seen.get(s, "")])
		seen[s] = id
		_check(StateTracks.result_key(false, id) == StateTracks.DEFEAT, "%s plays the shared defeat" % id)
	_check(StateTracks.result_key(true, &"nobody") == StateTracks.VICTORY,
		"a character without its own victory plays the plain one")
	_check(StateTracks.result_key(false) == StateTracks.DEFEAT, "no character: the plain defeat")
	_check(StateTracks.result_tracks().size() == CharacterRegistry.ids().size() + 1,
		"result tracks: one victory per character + the defeat (%s)" % [StateTracks.result_tracks()])
	_apply(FighterVisual.POSES[&"idle"])
	var ref := _lowest()
	for key in StateTracks.result_tracks():
		var frames := StateTracks.frames_of(key, Tuning.fighter)
		var lowest := INF
		var n := 60
		for i in n + 1:
			_apply(StateTracks.sample(key, float(i) / n * frames, Tuning.fighter, FighterVisual.POSES[&"idle"]))
			_visual.ground_feet(false)
			if _visual._skeleton != null:
				FighterModel.sync_pose(_visual._skeleton, _visual._rig)
			lowest = minf(lowest, _lowest())
		_check(lowest >= ref - FLOOR_TOLERANCE, "%s never sinks into the floor (lowest %.3f, idle %.3f)"
			% [key, lowest, ref])
		var keys: Array = StateTracks.TRACKS[key]["keys"]
		for k: Array in keys:
			if k[1] in FighterVisual.RESULT_AIRBORNE or k[1] in FighterVisual.RESULT_KNEELING:
				continue
			_apply(MoveTracks.pose_of(k[1]))
			var low := _lowest()
			_check(absf(low - ref) <= FLOOR_TOLERANCE, "%s key %s feet planted (lowest %.3f)" % [key, k[1], low])
		_check(float(keys[-1][0]) == 1.0 and keys[-2][1] == keys[-1][1],
			"%s ends held on its last pose (%s)" % [key, keys[-1][1]])


## Real match: each fighter's visual plays its own character's taunt.
func _test_live_taunts(chars: Array[StringName]) -> void:
	var cfg := MatchConfig.from_defaults()
	cfg.round_time_seconds = 0
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		p.character_id = chars[i]
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	d.setup(cfg)
	for i in 2:
		d.sources[i] = ScriptedInput.new()
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	for i in 2:
		(d.sources[i] as ScriptedInput).start_tick = d.tick + 1
		(d.sources[i] as ScriptedInput).press(0, B.TAUNT)
	var played := [&"", &""]
	for t in 20:
		d.step()
		for i in 2:
			var v := _visual_of(d.fighters[i])
			v.record()
			v._process(1.0 / 60.0)
			if d.fighters[i].current_state_name() == &"taunt":
				played[i] = v._state_key
	for i in 2:
		_check(played[i] == StringName("taunt_" + String(chars[i])),
			"%s's visual plays its own taunt (%s)" % [chars[i], played[i]])
	d.queue_free()


## Every attack pose any move uses has a track (no static fallbacks left).
## Claw slashes (the dragon generals) swing through the hitbox: the hand
## comes from far (wind-up), meets the hitbox on the contact key and goes on
## past it to the other side (follow-through), unlike the punch it replaces,
## which snaps back. Measured as played (sampled tracks), on the default body.
func _test_claw_arcs() -> void:
	var idle: Dictionary = FighterVisual.POSES[&"idle"]
	for track: StringName in MoveTracks.CLAW_SWINGS:
		var claw := MoveTracks.claw_pose(track)
		if not _check(MoveTracks.has_track(claw), "punch %s has claw track %s" % [track, claw]):
			continue
		var limb: StringName = &""
		for k: Array in MoveTracks.TRACKS[claw]:
			if MoveTracks.CONTACTS.has(k[1]):
				limb = MoveTracks.CONTACTS[k[1]][0]
				break
		var at := {}
		for u in [0.6, 1.0, 1.6]:  # wound up, contact, follow-through
			_apply(MoveTracks.sample(claw, u, idle))
			at[u] = _effector(_visual._joints, limb)
		var into: Vector3 = at[1.0] - at[0.6]
		var past: Vector3 = at[1.6] - at[1.0]
		# Same way across the front (x, y): a slash curves round the body, so
		# its depth comes back in on the follow-through.
		var across := Vector2(into.x, into.y).dot(Vector2(past.x, past.y))
		_check(into.length() >= CLAW_ARC_MIN and past.length() >= CLAW_ARC_MIN and across > 0.0,
			"%s rakes through the hitbox: %.2f m in, %.2f m on past it, the same way across (hand %s -> %s -> %s)"
			% [claw, into.length(), past.length(), at[0.6], at[1.0], at[1.6]])
		_apply(MoveTracks.sample(track, 1.6, idle))
		var punch_past := _effector(_visual._joints, limb).distance_to(at[1.0])
		_check(past.length() > punch_past, "%s follows through farther than %s (%.2f vs %.2f m)"
			% [claw, track, past.length(), punch_past])
		# The wind-up and the contact key of a claw track keep the punch's body
		# and legs: only the arms (and wrists) differ.
		for k: Array in MoveTracks.TRACKS[claw]:
			var id := k[1] as StringName
			if not String(id).begins_with(MoveTracks.CLAW_PREFIX):
				continue
			var base: Dictionary = MoveTracks.BASE_KEY_POSES[StringName(String(id).trim_prefix(
				MoveTracks.CLAW_PREFIX))]
			var same := true
			for j: StringName in base:
				if not (String(j).begins_with("sh_") or String(j).begins_with("el_") or String(j).begins_with("wr_")):
					same = same and MoveTracks.KEY_POSES[id][j] == base[j]
			_check(same, "%s keeps its punch pose's body and legs" % id)


## Wind-ups never freeze, let go waist first, and the punches' differ.
func _test_windups() -> void:
	var idle: Dictionary = FighterVisual.POSES[&"idle"]
	var wound := 0
	for track: StringName in MoveTracks.TRACKS:
		var w := StrikeMotion.windup_of(track)
		if w.is_empty():
			continue
		wound += 1
		var stillest := INF
		var was := MoveTracks.sample(track, 0.0, idle)
		for i in range(1, 11):
			var now := MoveTracks.sample(track, float(w["hold"]) * i / 10.0, idle)
			var most := 0.0
			for j: StringName in now:
				most = maxf(most, (now[j] as Vector3).distance_to(was[j]))
			stillest = minf(stillest, most)
			was = now
		_check(stillest >= WINDUP_MIN_DEG, "track %s keeps winding up (%.2f deg in its stillest tenth)" % [track, stillest])
		# No jump from the wind-up into the strike, nor into the contact key.
		var at: float = w["contact"]
		var before := MoveTracks.sample(track, at - 1e-5, idle)
		var on := MoveTracks.sample(track, at, idle)
		var jump := 0.0
		for j: StringName in on:
			jump = maxf(jump, (on[j] as Vector3).distance_to(before[j]))
		_check(jump < 0.1, "track %s arrives on its contact key (%.3f deg off)" % [track, jump])
	_check(wound >= 40, "held loads wind up (%d tracks)" % wound)
	for track: StringName in [&"jab", &"jab2", &"hook", &"heavy", &"finisher"]:
		var w := StrikeMotion.windup_of(track)
		var mid := MoveTracks.sample(track, (float(w["hold"]) + 1.0) * 0.5, idle)
		var limb: StringName = MoveTracks.CONTACTS[StringName(track + "_hit")][0]
		var done := {}
		for j: StringName in [&"torso", limb]:
			var from: Vector3 = w["deep"][j]
			var to: Vector3 = w["hit"][j]
			done[j] = (mid[j] as Vector3).distance_to(from) / maxf(from.distance_to(to), 0.001)
		_check(done[&"torso"] > done[limb] + 0.05, "%s: the waist leads the fist (%.2f vs %.2f of the way)"
			% [track, done[&"torso"], done[limb]])
	# A charge strike waits at its charge frame wound all the way up.
	var charged := 0
	for file in DirAccess.get_files_at(MOVES_DIR):
		var m := load(MOVES_DIR + file) as MoveData if file.get_extension() == "tres" else null
		if m == null or not m.is_charge_strike() or StrikeMotion.windup_of(m.pose).is_empty():
			continue
		charged += 1
		var at := MoveTracks.timeline_u(m, m.charge_frame)
		var held := StrikeMotion.charge_u(m.pose, at, at)
		var hold: float = StrikeMotion.windup_of(m.pose)["hold"]
		if held < hold - 1e-4:
			_check(false, "%s charges wound up (u %.2f of %.2f)" % [m.id, held, hold])
	_check(charged > 0, "%d charge strikes wait wound up" % charged)
	for ki: StringName in [&"fault_line", &"judgement"]:
		var p := MoveTracks.sample(ki, 2.1, idle)
		var q := p.duplicate()
		StrikeMotion.follow_through(ki, 2.1, q, false, true)
		_check(p == q, "%s, whose ring does the hitting, never stumbles" % ki)
	var loads: Array[StringName] = [&"idle", &"jab_load", &"jab2_load", &"hook_load", &"heavy_load", &"finisher_load"]
	for i in loads.size():
		for k in range(i + 1, loads.size()):
			var a := MoveTracks.pose_of(loads[i])
			var b := MoveTracks.pose_of(loads[k])
			var apart := 0.0
			for j: StringName in [&"torso", &"sh_l", &"sh_r", &"el_l", &"el_r"]:
				apart += (a[j] as Vector3).distance_to(b[j])
			# (The jab stays the quick, small one.)
			var least := LOAD_APART_DEG if i > 0 else LOAD_APART_DEG * 0.5
			_check(apart >= least, "%s and %s read apart (%.0f deg >= %.0f)" % [loads[i], loads[k], apart, least])


## A strike that connected stops on its contact, one that missed turns on
## past it; before the contact neither changes a thing.
func _test_follow_through() -> void:
	var idle: Dictionary = FighterVisual.POSES[&"idle"]
	for track: StringName in [&"jab", &"jab2", &"hook", &"heavy", &"finisher", &"kick_mid"]:
		var limb: StringName = MoveTracks.CONTACTS[StringName(track + "_hit")][0]
		_apply(MoveTracks.sample(track, 1.0, idle))
		var contact := _effector(_visual._joints, limb)
		var early := MoveTracks.sample(track, 0.9, idle)
		var kept := early.duplicate()
		StrikeMotion.follow_through(track, 0.9, kept, false, true)
		_check(kept == early, "%s: the way in is the same, hit or miss" % track)
		var hit := MoveTracks.sample(track, 1.7, idle)
		StrikeMotion.follow_through(track, 1.7, hit, true, true)
		_apply(hit)
		var off := _effector(_visual._joints, limb).distance_to(contact)
		_check(off <= HIT_STOP_REACH, "%s that hit stops on its target (%.2f m off)" % [track, off])
		var stood := MoveTracks.sample(track, 2.2, idle)
		StrikeMotion.follow_through(track, 2.2, stood, true, true)
		var missed := MoveTracks.sample(track, 2.2, idle)
		StrikeMotion.follow_through(track, 2.2, missed, false, true)
		var turn := absf(_twist(missed)) - absf(_twist(stood))
		_check(turn >= WHIFF_TURN_DEG, "%s that missed turns on (%.0f deg further)" % [track, turn])
		var end := MoveTracks.sample(track, 3.0, idle)
		var end_missed := end.duplicate()
		StrikeMotion.follow_through(track, 3.0, end_missed, false, true)
		_check(end_missed == end, "%s: back in stance by the end either way" % track)


static func _twist(pose: Dictionary) -> float:
	return (pose[&"torso"] as Vector3).y + (pose[&"chest"] as Vector3).y


## Each blow has a way to travel, on poses that exist.
func _test_blows() -> void:
	for pose: StringName in StrikeMotion.BLOWS:
		_check(MoveTracks.has_track(pose), "blow %s is a track" % pose)
		_check(is_equal_approx(StrikeMotion.blow_of(pose).length(), 1.0), "blow %s has a direction" % pose)
	_check(StrikeMotion.blow_of(&"claw_hook") == StrikeMotion.blow_of(&"hook"), "a claw hits like its punch")
	_check(StrikeMotion.blow_of(&"belly_bump") == Vector3.BACK, "an unlisted strike goes straight ahead")


func _test_all_moves_tracked() -> void:
	for file in DirAccess.get_files_at(MOVES_DIR):
		if file.get_extension() != "tres":
			continue
		var m := load(MOVES_DIR + file) as MoveData
		if m != null and m.pose != &"":
			_check(MoveTracks.has_track(m.pose), "move %s pose %s has a track" % [m.id, m.pose])


func _test_track_shape() -> void:
	for pose: StringName in MoveTracks.TRACKS:
		var keys: Array = MoveTracks.TRACKS[pose]
		var prev := -1.0
		var ok := true
		var contact_at := -1.0
		for k: Array in keys:
			var u := float(k[0])
			ok = ok and u >= prev and u >= 0.0 and u <= 3.0
			ok = ok and (MoveTracks.KEY_POSES.has(k[1]) or FighterVisual.POSES.has(k[1]))
			if MoveTracks.CONTACTS.has(k[1]) and contact_at < 0.0:
				contact_at = u
			prev = u
		_check(ok, "track %s: keys ordered in 0..3, poses defined" % pose)
		if pose in MoveTracks.NO_CONTACT:
			_check(contact_at < 0.0, "track %s: listed without contact, has none" % pose)
		else:
			_check(is_equal_approx(contact_at, 1.0), "track %s: contact pose on the first active frame" % pose)
		# An air variant (track_for) hands over to the fall: it may end on the jump tuck.
		var air_variant := String(pose).begins_with(MoveTracks.AIR_PREFIX)
		_check(keys[-1][1] == &"idle" or (air_variant and keys[-1][1] == &"jump"),
			"track %s ends in idle%s" % [pose, " or jump" if air_variant else ""])
		if air_variant:
			var ground := StringName(String(pose).trim_prefix(MoveTracks.AIR_PREFIX))
			_check(MoveTracks.has_track(ground) and pose in MoveTracks.AIRBORNE,
				"air track %s varies %s and is airborne" % [pose, ground])
		var s := MoveTracks.sample(pose, 1.0, FighterVisual.POSES[&"idle"])
		_check(s.size() == FighterVisual.rest_pose().size(), "track %s samples a full pose" % pose)


func _test_timeline() -> void:
	var m := MoveData.new()
	m.startup = 5
	m.active = 3
	m.recovery = 12
	_check(is_equal_approx(MoveTracks.timeline_u(m, 0), 0.0), "frame 0 -> u 0")
	_check(is_equal_approx(MoveTracks.timeline_u(m, 2.5), 0.5), "mid startup -> u 0.5")
	_check(is_equal_approx(MoveTracks.timeline_u(m, 5), 1.0), "first active frame -> u 1")
	_check(is_equal_approx(MoveTracks.timeline_u(m, 8), 2.0), "first recovery frame -> u 2")
	_check(is_equal_approx(MoveTracks.timeline_u(m, 14), 2.5), "mid recovery -> u 2.5")
	_check(is_equal_approx(MoveTracks.timeline_u(m, 40), 3.0), "past the end -> u 3")
	m.active = 0
	_check(is_equal_approx(MoveTracks.timeline_u(m, 5), 2.0), "no active frames: skipped")


func _spring_run(dt: float, seconds: float, zeta: float) -> Array:
	var sp := PoseSprings.new()
	sp.reset(&"a", Vector3.ZERO)
	var target := {&"a": Vector3(100, 0, 0)}
	var peak := 0.0
	var t := 0.0
	while t < seconds - 0.00001:
		sp.step(target, target, dt, 8.0, zeta, 1.0 / 240.0, 24)
		peak = maxf(peak, sp.value(&"a").x)
		t += dt
	return [sp.value(&"a").x, peak]


func _test_springs() -> void:
	var under := _spring_run(1.0 / 60.0, 1.0, 0.5)
	_check(absf(under[0] - 100.0) < 1.0, "underdamped spring settles on target (%.2f)" % under[0])
	_check(under[1] > 105.0, "underdamped spring overshoots (peak %.1f)" % under[1])
	var crit := _spring_run(1.0 / 60.0, 1.0, 1.0)
	_check(crit[1] <= 100.01, "critically damped spring never overshoots (peak %.2f)" % crit[1])
	var slow := _spring_run(1.0 / 30.0, 0.2, 0.5)
	var fast := _spring_run(1.0 / 144.0, 0.2, 0.5)
	_check(absf(slow[0] - fast[0]) < 2.0, "springs independent of frame rate (30 fps %.1f vs 144 fps %.1f)"
		% [slow[0], fast[0]])
	var stiff := PoseSprings.new()
	stiff.reset(&"a", Vector3.ZERO)
	for i in 60:
		stiff.step({&"a": Vector3(100, 0, 0)}, {}, 1.0 / 60.0, 120.0, 0.3, 1.0 / 240.0, 200)
	_check(stiff.value(&"a").is_finite() and absf(stiff.value(&"a").x - 100.0) < 1.0,
		"a very stiff spring stays stable (%s)" % stiff.value(&"a"))
	var sp := PoseSprings.new()
	sp.reset(&"a", Vector3.ZERO)
	sp.step({&"a": Vector3(50, 0, 0)}, {}, 1.0, 8.0, 0.5, 1.0 / 240.0, 24)
	_check(sp.value(&"a") == Vector3(50, 0, 0), "a long stall snaps to the target")


## Real match: P1 jabs P2; render the visual once per tick.
func _test_live_jab() -> void:
	var cfg := MatchConfig.from_defaults()
	cfg.round_time_seconds = 0
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	d.setup(cfg)
	for i in 2:
		d.sources[i] = ScriptedInput.new()
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	for i in 2:
		var pos := Vector3(0, 0, 0.7 if i == 0 else -0.7)
		d.fighters[i].reset_for_round(Transform3D(Basis.looking_at(-pos.normalized()), pos))
		(d.sources[i] as ScriptedInput).start_tick = d.tick + 1
	var p1 := d.fighters[0]
	var p2 := d.fighters[1]
	var v1 := _visual_of(p1)
	var v2 := _visual_of(p2)
	if not _check(v1 != null and v2 != null, "fighters have visuals"):
		return
	var hit := [false]
	p2.event.connect(func(kind: StringName, data: Dictionary) -> void:
		if kind == &"hit" and data.get("slot", -1) == p2.slot:
			hit[0] = true)
	v2._hit_zone = FighterVisual.HitZone.LOW  # the jab must set it
	(d.sources[0] as ScriptedInput).press(0, B.LIGHT)
	var best := INF
	var move: MoveData = null
	var kicked := false
	var finite := true
	var connected := false
	for t in 40:
		d.step()
		for v in [v1, v2]:
			v.record()  # no _physics_process when stepping by hand
			v._process(1.0 / 60.0)
		if hit[0] and not kicked:
			kicked = v2._springs.velocity(&"torso").x > 0.0
		for j in FighterVisual.JOINTS:
			finite = finite and v1._springs.value(j).is_finite() and v2._springs.value(j).is_finite()
		var m := p1.current_move()
		if m == null:
			continue
		move = m
		_check(not p1.move_connected() or hit[0], "frame %d: connected only once it hit" % t)
		connected = connected or p1.move_connected()
		if p1.attack_phase() != 1:
			continue
		var fist := _effector(v1._joints, &"el_l")
		var local := v1.global_transform.affine_inverse() * fist
		best = minf(best, local.distance_to(_hitbox_local(m)))
	_check(move != null and move.pose == &"jab", "P1 threw the jab (%s)" % (move.id if move else "none"))
	_check(best <= LIVE_TOLERANCE, "rendered jab fist reaches the live hitbox (%.3f m)" % best)
	_check(hit[0] and kicked, "the hit kicks the victim's torso back")
	_check(connected, "the jab knows it connected")
	# Facing each other: a jab (left hand) sends the head one way, a cross the other.
	var jabbed := v2._reel_pose(FighterVisual.POSES[&"hitstun"])
	_check(v2._blow != Vector3.ZERO, "the victim knows which way the jab went (%s)" % v2._blow)
	v2._blow = v2._blow_way({"attacker_slot": p1.slot, "pose": &"jab2"})
	var crossed := v2._reel_pose(FighterVisual.POSES[&"hitstun"])
	var apart := (jabbed[&"head"] as Vector3).y - (crossed[&"head"] as Vector3).y
	_check(apart >= REEL_APART_DEG, "a jab and a cross leave different reels (head %.0f deg apart)" % apart)
	_check(v2._blow_way({"attacker_slot": p1.slot, "pose": &""}) == Vector3.ZERO, "a projectile's way is not known")
	# The flash: short, and never a negative glow (it drew the body black).
	v2._flash_left = Tuning.anim.hit_flash_time
	var lit := 0
	while v2._flash_left > 0.0 and lit < 60:
		v2._update_flash(1.0 / 60.0)
		_check(v2._mat.get_shader_parameter(&"glow_energy") == null
			or float(v2._mat.get_shader_parameter(&"glow_energy")) >= 0.0, "flash frame %d never glows below zero" % lit)
		lit += 1
	_check(lit <= FLASH_FRAMES, "the hit flash is over in %d frames (<= %d)" % [lit, FLASH_FRAMES])
	_check(v2._hit_zone == FighterVisual.HitZone.HEAD, "a jab lands in the head zone (%d)" % v2._hit_zone)
	# A kick's hit point (hitbox at 1.0 m) is a body blow, a sweep's a low hit.
	var kick := load(MOVES_DIR + "brawler_kick.tres") as MoveData
	var sweep := load(MOVES_DIR + "brawler_sweep.tres") as MoveData
	v2._hit_reaction(p2.global_transform * Vector3(0, kick.hitbox_offset.y, 0), false, false)
	_check(v2._hit_zone == FighterVisual.HitZone.BODY, "a kick lands in the body zone (%d)" % v2._hit_zone)
	v2._hit_reaction(p2.global_transform * Vector3(0, sweep.hitbox_offset.y, 0), false, false)
	_check(v2._hit_zone == FighterVisual.HitZone.LOW, "a sweep lands in the low zone (%d)" % v2._hit_zone)
	_check(FighterVisual.pose_id_for(&"hitstun", &"hitstun", 0, Tuning.fighter) == &"hitstun"
		and FighterVisual.HITSTUN_POSES.size() == FighterVisual.HitZone.size(), "one hitstun pose per zone")
	_check(finite, "spring values stay finite")
	d.queue_free()


## Real match: each ki special fired standing plays its ground track, fired
## mid-jump its air variant, and the hand is on the shot as it spawns (on
## the hitbox for the rush).
func _test_live_air_blast() -> void:
	_check(MoveTracks.track_for(&"ki_blast", true) == &"air_ki_blast", "airborne ki blast picks air_ki_blast")
	_check(MoveTracks.track_for(&"ki_blast", false) == &"ki_blast", "grounded ki blast keeps ki_blast")
	_check(MoveTracks.track_for(&"beam", true) == &"air_beam", "airborne beam picks air_beam")
	_check(MoveTracks.track_for(&"dash_punch", true) == &"air_dash_punch", "airborne rush picks air_dash_punch")
	_check(MoveTracks.track_for(&"jab", true) == &"jab", "a move without an air variant keeps its track")
	# [label, button, stick y (SPECIAL: 0 beam, -1 ultimate, 1 rush), move id,
	# ground track, whole move held in the air when fired from a jump]
	var cases := [
		["ki blast", B.BLAST, 0.0, &"brawler_ki_blast", &"ki_blast", false],
		["beam", B.SPECIAL, 0.0, &"brawler_beam", &"beam", true],
		["ultimate", B.SPECIAL, -1.0, &"brawler_ultimate", &"beam", true],
		["rush", B.SPECIAL, 1.0, &"brawler_rush", &"dash_punch", false],
	]
	for c: Array in cases:
		for airborne in [false, true]:
			_live_air_case(c, airborne)


func _live_air_case(c: Array, airborne: bool) -> void:
	var label := "%s %s" % ["jumping" if airborne else "standing", c[0]]
	var btn: int = c[1]
	var stick_y: float = c[2]
	var move_id: StringName = c[3]
	var ground: StringName = c[4]
	var held_aloft: bool = c[5]
	var cfg := MatchConfig.from_defaults()
	cfg.round_time_seconds = 0
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	d.setup(cfg)
	for i in 2:
		d.sources[i] = ScriptedInput.new()
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	for i in 2:
		var pos := Vector3(0, 0, 3.0 if i == 0 else -3.0)  # out of close range
		d.fighters[i].reset_for_round(Transform3D(Basis.looking_at(-pos.normalized()), pos))
		d.fighters[i].ki = d.fighters[i].ki_max()
		(d.sources[i] as ScriptedInput).start_tick = d.tick + 1
	var p1 := d.fighters[0]
	var v1 := _visual_of(p1)
	var src := d.sources[0] as ScriptedInput
	var at := LIVE_AIR_PRESS if airborne else 0
	if airborne:
		src.press(0, B.JUMP)
	src.stick(at, at + 2, Vector2(0, stick_y)).press(at, btn)
	var played := {}
	var hand := INF
	var air_at_contact := false
	var seen := false
	for t in LIVE_SPECIAL_STEPS:
		d.step()
		v1.record()
		v1._process(1.0 / 60.0)
		var m := p1.current_move()
		if m == null or m.id != move_id:
			if seen:
				break  # the move (and its air variant) is over
			continue
		seen = true
		played[v1._move_track] = true
		# Projectiles: the palm on the shot as it spawns, held a few frames;
		# strikes (the rush): the fist on the hitbox over the active frames.
		var shot := m.spawn_move != null
		var contact := m.spawn_frame if shot else m.startup
		var last := contact + (BLAST_HOLD_FRAMES if shot else m.active - 1)
		var f := p1.state_frame()
		if f == contact:
			air_at_contact = p1.is_airborne()
		# Springs lag the thrust: best over the frames the contact pose is held.
		if f >= contact and f <= last:
			var local := v1.global_transform.affine_inverse() * _effector(v1._joints, &"el_r")
			hand = minf(hand, local.distance_to(_hitbox_local(m.spawn_move if shot else m)))
	var want := MoveTracks.track_for(ground, airborne)
	_check(seen, "%s starts" % label)
	if airborne:
		_check(want != ground, "%s has an air track" % label)
	# The ki blast (stall) and rush (dive) may land before they end; the beams
	# hang in the air the whole move. A standing one never leaves the floor.
	var only_want := not airborne or held_aloft
	_check(played.has(want) and (not only_want or played.size() == 1),
		"%s plays %s (%s)" % [label, want, played.keys()])
	if move_id != &"brawler_rush":
		_check(air_at_contact == airborne, "%s fires %s" % [label, "in the air" if airborne else "grounded"])
	_check(hand <= LIVE_TOLERANCE, "%s hand on the shot / hitbox (%.3f m)" % [label, hand])
	d.queue_free()


## A held smash winds up for the way the stick points, follows it when it
## moves, and the release strikes with the load that was showing.
func _test_live_smash_aim() -> void:
	var loads := {}
	for c: Array in [
		["neutral", Vector2.ZERO, 0], ["forward", Vector2(0, 1), 1], ["back", Vector2(0, -1), 2],
		["left", Vector2(-1, 0), 3], ["right", Vector2(1, 0), 4],
	]:
		var cfg := MatchConfig.from_defaults()
		cfg.round_time_seconds = 0
		for i in 2:
			var p := PlayerSlotConfig.new()
			p.slot = i
			p.input_kind = PlayerSlotConfig.InputKind.CPU
			cfg.players.append(p)
		var d := MatchDirector.new()
		d.auto_step = false
		add_child(d)
		d.setup(cfg)
		for i in 2:
			d.sources[i] = ScriptedInput.new()
		while d.phase != MatchDirector.Phase.FIGHT:
			d.step()
		for i in 2:
			var pos := Vector3(0, 0, 3.0 if i == 0 else -3.0)
			d.fighters[i].reset_for_round(Transform3D(Basis.looking_at(-pos.normalized()), pos))
			(d.sources[i] as ScriptedInput).start_tick = d.tick + 1
		var f := d.fighters[0]
		var v := _visual_of(f)
		var src := d.sources[0] as ScriptedInput
		src.press(0, B.LIGHT, SMASH_HOLD)
		if c[1] != Vector2.ZERO:
			src.stick(SMASH_AIM_AT, SMASH_HOLD + 10, c[1])
		var base := f.def.move(f.def.move(&"brawler_jab1").charge_move)
		var ids: Array[StringName] = [base.id]
		ids.append_array(base.smash_variants)
		var want := f.def.move(ids[c[2]])
		var before := &""
		var held := &""
		var struck: MoveData = null
		for t in SMASH_HOLD + 10:
			d.step()
			v.record()
			v._process(1.0 / 60.0)
			if f.is_charging_strike():
				if t < SMASH_AIM_AT:
					before = v._move_track
				held = v._move_track
				loads[c[0]] = v._target_pose()
			elif held != &"" and struck == null:
				struck = f.current_move()
		_check(before == base.pose, "smash %s: neutral load until aimed (%s)" % [c[0], before])
		_check(held == want.pose, "smash %s: held in its own load (%s, want %s)" % [c[0], held, want.pose])
		_check(struck == want, "smash %s: releases %s" % [c[0], want.id])
		d.queue_free()
	var names := loads.keys()
	for i in names.size():
		for k in range(i + 1, names.size()):
			var apart := 0.0
			for j: StringName in [&"torso", &"sh_l", &"sh_r", &"el_l", &"el_r"]:
				apart += (loads[names[i]][j] as Vector3).distance_to(loads[names[k]][j])
			_check(apart >= LOAD_APART_DEG, "held %s and %s smashes read apart (%.0f deg)" % [names[i], names[k], apart])


func _visual_of(f: Fighter) -> FighterVisual:
	var found := f.find_children("*", "FighterVisual", true, false)
	return found[0] as FighterVisual if not found.is_empty() else null
