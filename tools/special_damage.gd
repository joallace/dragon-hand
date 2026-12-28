extends Node
## What each special (and role move) really does to a fighter who stands
## there: multi-hits, holds, chains, rings and combo scaling included, which
## the frame data sheet can't add up. Each move is fired by its input at
## several distances; the row is its best one.
##   godot --headless res://tools/special_damage.tscn -- [chars=dragon_zoner,titan
##       victim=brawler moves=1 only=ultimate]
## Full boss stats, so the numbers are the moves' own. `dmg` is out of the
## victim's 1000 health, `/bar` per ki bar spent, `lands` distance (m) : damage
## where it hit. `moves=1` adds the heavies, throw and dash attack.
## Conditions are met for the move: Flay gets its frenzy, the ward a full
## store ("ward (empty)" is without), Judgement a jab to answer.

const B := InputFrame.Btn
const DISTANCES: Array[float] = [1.3, 2.0, 3.0, 4.5, 6.0, 8.0]
## Frames watched after the press (the slowest: Fireflies, wisps).
const WATCH := 420
const STICK := {"super1": Vector2(0, 1), "super2": Vector2.ZERO, "ultimate": Vector2(0, -1),
	"heavy": Vector2.ZERO, "heavy_high": Vector2(0, 1), "heavy_low": Vector2(0, -1), "throw": Vector2.ZERO}

var _args := {"chars": "", "victim": "brawler", "moves": "0", "only": ""}


func _ready() -> void:
	if get_tree().current_scene != self:
		return  # a test borrows measure()
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2 and _args.has(kv[0]):
			_args[kv[0]] = kv[1]
	var ids: Array[StringName] = []
	for c in String(_args["chars"]).split(",", false):
		ids.append(StringName(c))
	if ids.is_empty():
		ids = CharacterRegistry.all_ids()
	var roles: Array[String] = ["super1", "super2", "ultimate"]
	if _args["moves"] == "1":
		roles.append_array(["heavy", "heavy_high", "heavy_low", "throw", "dash_attack"] as Array[String])
	print("%-16s %-11s %-28s %6s %6s %5s  lands" % ["char", "role", "move", "dmg", "/bar", "hits"])
	for id in ids:
		for role in roles:
			if _args["only"] == "" or _args["only"] == role:
				_row(id, role)
	get_tree().quit()


func _row(id: StringName, role: String) -> void:
	var def := CharacterRegistry.load_def(id)
	var m := def.move(def.get(role))
	if m == null:
		return
	_measure(id, role, m, true)
	if m.absorbs_ki:
		_measure(id, role, m, false)


func _measure(id: StringName, role: String, m: MoveData, primed: bool) -> void:
	var best := {"dmg": 0.0, "hits": 0}
	var lands: PackedStringArray = []
	for dist in DISTANCES:
		var r := _run(id, role, m, dist, primed)
		if r["dmg"] > 0.0:
			lands.append("%.1f:%.0f" % [dist, r["dmg"]])
		if r["dmg"] > best["dmg"]:
			best = r
	var t := Tuning.fighter
	var cost: float = {"super1": t.super1_cost_bars, "super2": t.super2_cost_bars,
		"ultimate": t.ultimate_cost_bars}.get(role, 0.0)
	var label := String(m.id).trim_prefix(String(id) + "_") + ("" if primed else " (empty)")
	print("%-16s %-11s %-28s %6.1f %6s %5d  %s" % [id, role, label, best["dmg"],
		"%.1f" % (best["dmg"] / cost) if cost > 0.0 else "-", best["hits"], " ".join(lands)])


## Damage of `id`'s `role` move on a standing victim `dist` m away.
func measure(id: StringName, role: String, dist: float) -> float:
	return _run(id, role, CharacterRegistry.load_def(id).move(CharacterRegistry.load_def(id).get(role)), dist, true)["dmg"]


func _run(id: StringName, role: String, m: MoveData, dist: float, primed: bool) -> Dictionary:
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.LOCAL_VERSUS)
	cfg.round_time_seconds = 0
	cfg.rng_seed = 5
	cfg.boss_stats = true
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.character_id = id if i == 0 else StringName(_args["victim"])
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	d.source_factory = func(_p: PlayerSlotConfig) -> InputSource: return ScriptedInput.new()
	add_child(d)
	d.setup(cfg)
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	var me := d.fighter_for_slot(0)
	var foe := d.fighter_for_slot(1)
	me.global_position = Vector3(0.0, 0.0, dist * 0.5)
	foe.global_position = Vector3(0.0, 0.0, -dist * 0.5)
	for i in 12:
		d.step()
	me.ki = me.ki_max()
	me._frenzy = me.frenzy_max() if m.min_frenzy > 0 else 0
	var hits := [0]
	foe.event.connect(func(k: StringName, data: Dictionary) -> void:
		if k == &"hit" and not data["blocked"]:
			hits[0] += 1)
	me.event.connect(func(k: StringName, _data: Dictionary) -> void:
		if k in [&"hold_tick", &"hold_slam"]:
			hits[0] += 1)
	var s := d.sources[0] as ScriptedInput
	var t := d.tick + 1
	if role == "dash_attack":
		s.press_at_tick(t, B.DASH, 1)
		s.press_at_tick(t + me.tuning.dash_startup_frames + 1, B.LIGHT, 2)
	else:
		s.stick_at_tick(t, t + 2, STICK[role])
		s.press_at_tick(t, B.THROW if role == "throw" else (B.HEAVY if role.begins_with("heavy") else B.SPECIAL), 2)
	var hp := foe.health
	var struck := false
	for i in WATCH:
		d.step()
		var cur := me.current_move()
		if cur != m:
			continue
		if m.absorbs_ki and primed:
			me._ward_stored = Tuning.boss.ward_max_stored
		if m.stance_move != &"" and not struck and me.state_frame() > m.stance_from:
			struck = true
			(d.sources[1] as ScriptedInput).press_at_tick(d.tick + 1, B.LIGHT, 2)
	var out := {"dmg": hp - foe.health, "hits": hits[0]}
	remove_child(d)
	d.free()
	return out
