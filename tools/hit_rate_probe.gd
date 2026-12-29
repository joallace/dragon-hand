extends Node
## Can a player land this character's attacks on the CPU? A scripted attacker
## (no reads, no reactions: a bound, not a good player) starts one plain attack
## at a CPU opponent from close range, many times over, each in a fresh match.
## Per character and pattern: share of tries with a clean hit, only blocked,
## nothing (dodged, or stopped before it hit), perfect dodges, and
## the damage dealt / taken until the exchange is over (% of the victim's health).
##   godot --headless res://tools/hit_rate_probe.tscn -- chars=titan,brawler
##     [foes=brawler,sprite,bulk level=7 runs=40 only=string,heavy gap=1.9 seed=1]
## Try a number without editing data: `<character>.<stat>=<n>` (its stat_overrides).

const B := InputFrame.Btn
## Frames an exchange is followed for, from the first press.
const EXCHANGE := 150
## Pattern -> [[frame, button, stick y], ...]; "string" mashes LIGHT.
const PATTERNS := {
	"string": [],
	"string_heavy": [[0, B.LIGHT, 0.0], [8, B.LIGHT, 0.0], [20, B.HEAVY, 0.0]],
	"heavy": [[0, B.HEAVY, 0.0]],
	"upper": [[0, B.HEAVY, 1.0]],
	"sweep": [[0, B.HEAVY, -1.0]],
	"throw": [[0, B.LIGHT | B.GUARD, 0.0]],
}
const MASH_EVERY := 6
const MASH_FOR := 60

var _args := {"chars": "titan,brawler", "foes": "brawler,sprite,bulk", "level": "7", "runs": "40",
	"only": "", "gap": "1.9", "seed": "1"}
var _r := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2 and _args.has(kv[0]):
			_args[kv[0]] = kv[1]
		elif kv.size() == 2 and "." in kv[0]:
			var path := kv[0].split(".")
			CharacterRegistry.load_def(StringName(path[0])).stat_overrides[path[1]] = float(kv[1])
	print("hit_rate_probe ", _args)
	for c in String(_args["chars"]).split(",", false):
		for p: String in PATTERNS:
			if _args["only"] != "" and not p in String(_args["only"]).split(","):
				continue
			_r = {"n": 0, "hit": 0, "block": 0, "none": 0, "perfect": 0, "dealt": 0.0, "taken": 0.0}
			for foe in String(_args["foes"]).split(",", false):
				for i in int(_args["runs"]):
					_try(StringName(c), StringName(foe), p, int(_args["seed"]) * 10000 + i)
			var n: float = maxf(_r["n"], 1.0)
			print("HIT_RATE %-8s %-12s hit %3.0f%%  blocked %3.0f%%  nothing %3.0f%%  perfect dodged %3.0f%%  dealt %.2f%%  taken %.2f%%  (%d tries)" % [
				c, p, 100.0 * _r["hit"] / n, 100.0 * _r["block"] / n, 100.0 * _r["none"] / n,
				100.0 * _r["perfect"] / n, 100.0 * _r["dealt"] / n, 100.0 * _r["taken"] / n, _r["n"]])
	get_tree().quit(0)


func _try(who: StringName, foe: StringName, pattern: String, seed_value: int) -> void:
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.LOCAL_VERSUS)
	cfg.round_time_seconds = 0
	cfg.rng_seed = seed_value
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.character_id = who if i == 0 else foe
		cfg.players.append(p)
	var script := ScriptedInput.new()
	var d := MatchDirector.new()
	d.auto_step = false
	d.source_factory = func(p: PlayerSlotConfig) -> InputSource:
		return script if p.slot == 0 else CpuInput.new(int(_args["level"]))
	add_child(d)
	d.setup(cfg)
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	var me := d.fighter_for_slot(0)
	var opp := d.fighter_for_slot(1)
	var half := float(_args["gap"]) * 0.5
	me.global_position = Vector3(0.0, 0.0, half)
	opp.global_position = Vector3(0.0, 0.0, -half)
	var got := {"hit": false, "block": false, "perfect": false}
	for f in d.fighters:
		f.event.connect(func(kind: StringName, data: Dictionary) -> void:
			if kind == &"hit" and data["slot"] == 1:
				got["block" if data["blocked"] else "hit"] = true
			elif kind == &"perfect_dodge" and data.get("attacker_slot", -1) == 0:
				got["perfect"] = true)
	var t0 := d.tick + 2
	if pattern == "string":
		for i in range(0, MASH_FOR, MASH_EVERY):
			script.press_at_tick(t0 + i, B.LIGHT, 2)
	for k: Array in PATTERNS[pattern]:
		script.press_at_tick(t0 + k[0], k[1], 2)
		if k[2] != 0.0:
			script.stick_at_tick(t0 + k[0] - 1, t0 + k[0] + 2, Vector2(0.0, k[2]))
	var hp := [me.health, opp.health]
	for i in EXCHANGE:
		d.step()
	_r["n"] += 1
	_r["hit" if got["hit"] else ("block" if got["block"] else "none")] += 1
	_r["perfect"] += int(got["perfect"])
	_r["dealt"] += (hp[1] - opp.health) / opp.tuning.max_health
	_r["taken"] += (hp[0] - me.health) / me.tuning.max_health
	remove_child(d)
	d.free()
