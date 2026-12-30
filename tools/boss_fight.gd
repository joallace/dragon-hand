extends Node
## Play straight against the final boss, or a general, in the real match (a
## window, you play): his story stage without its minions. Retry works; no
## story run is started, so a saved one isn't touched.
##   godot res://tools/boss_fight.tscn -- [form=1|2|3] [char=brawler]
##       [level=7] [boss=dragon_emperor] [pad=0|1]
## form: start the final boss's fight at that form. pad: 1 = first gamepad,
## 0 = keyboard (default: the gamepad when one is plugged in).

var _args := {"form": "1", "char": "brawler", "level": "", "boss": "", "pad": ""}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() == 2 and _args.has(kv[0]):
			_args[kv[0]] = kv[1]
	var chars: Array[StringName] = [StringName(_args["char"])]
	var run := StoryRun.create(randi(), chars)
	run.goto_stage(run.stage_count() - 1)
	var pads := Input.get_connected_joypads()
	var use_pad: bool = not pads.is_empty() and _args["pad"] != "0"
	var cfg := run.stage_config([{
		"device_kind": Bindings.Kind.PAD if use_pad else Bindings.Kind.KEYBOARD,
		"device_id": pads[0] if use_pad else -1,
	}])
	cfg.coop.enemy_count = 0
	var wave: WaveConfig = cfg.coop.waves[-1]
	if _args["boss"] != "":
		wave.boss = StringName(_args["boss"])
		cfg.story.general = wave.boss
	if _args["level"] != "":
		wave.boss_level = int(_args["level"])
	var skip := FormSkip.new()
	skip.form = clampi(int(_args["form"]), 1, 3)
	get_tree().root.add_child.call_deferred(skip)
	Game.start_match.call_deferred(cfg)


## Outlives the scene change: takes the boss to `form`, again after a retry.
class FormSkip extends Node:
	var form := 1

	func _physics_process(_delta: float) -> void:
		var m := get_tree().current_scene as MatchScene
		if m == null or m.director == null or m.director.phase != MatchDirector.Phase.FIGHT:
			return
		for f in m.director.fighters:
			if not f.boss or f.base_def().phase_defs.is_empty() or f.is_entering() \
					or f.boss_phase >= form - 1 or f.current_state_name() == &"phase_turn":
				continue
			# Just past the change he is waiting for (the last one is at 0).
			var at: int = Tuning.story.final_boss_phase_at[f.boss_phase]
			f._set_health(f.tuning.max_health * (at - 1) / float(StoryStageConfig.FULL_PERMILLE))
