extends "res://tools/dodge_sheet.gd"
## Strike sheets (needs a window): a real Fighter in a match attacks a
## standing Brawler `gap` m off, lunge included (anim_viewer plays moves in
## place), drawn every `every` frames from a camera travelling beside it: a
## grid of cells to see the legs through the lunge (WalkGait STRIKE).
##   godot res://tools/strike_sheet.tscn -- case=jabs|heavy|walk|dash
##       [char=titan gap=3 out=<dir> every=2 frames=40 distance=4]
## case=smash [aim=neutral|forward|back|left|right view=side|front]: a held
## smash, aimed once it is charging (frames=76 every=4).
## case=lasso: the Grappler's Belt lasso in its Heel turn, both fighters in a
## fixed view (gap=4.5 distance=7 frames=66 every=4; miss=1: off its line).
## case=deflect: the Brawler fires two ki blasts, `char` bats both away with a
## timed guard (gap=6 distance=5 frames=80 every=3; view=front too).
## case=throw [move=<id> back=1 phase=1 jump=1]: `char`'s throw (or any grab) on the
## foe next to it, both drawn from a fixed view; back=1 = the stick held back;
## phase=1 = a general in its turn; jump=1 = the foe jumps into it (anti-air).
## case=move move=<id>: any move of any fighter, bosses included, started as
## is (char=dragon_emperor move=dragon_emperor_cleave gap=3.5 frames=90
## every=4); view=foe looks over the victim's shoulder, as its player does.

## Per case: [[frame, button(, frames held)]...], the stick held forward
## until this frame.
const CASES := {
	"jabs": [[[1, InputFrame.Btn.LIGHT], [9, InputFrame.Btn.LIGHT], [17, InputFrame.Btn.LIGHT]], 0],
	"heavy": [[[1, InputFrame.Btn.HEAVY]], 0],
	"walk": [[[16, InputFrame.Btn.LIGHT]], 16],
	"dash": [[[1, InputFrame.Btn.DASH, 6], [10, InputFrame.Btn.LIGHT]], 0],
	"lasso": [[[1, InputFrame.Btn.BLAST]], 0],
	"deflect": [[], 0],
	"smash": [[[1, InputFrame.Btn.LIGHT, SMASH_HOLD]], 0],
	"move": [[], 0],
	"throw": [[], 0],
}
## case=deflect: the foe's shots, and how near (m) one is when GUARD goes down.
const DEFLECT_SHOTS: Array[int] = [1, 31]
const DEFLECT_PRESS_AT := 2.4
const DEFLECT_HOLD := 6
## view=foe: the camera's place behind the victim (m: right, up, back).
const FOE_VIEW := Vector3(0.9, 2.3, 3.6)
## case=smash: LIGHT held this long, the stick pointed `aim` from SMASH_AIM_AT.
const SMASH_HOLD := 50
const SMASH_AIM_AT := 26
const SMASH_AIM_PAST := 6  # held on past the release, which reads it
const AIMS := {
	"neutral": Vector2.ZERO, "forward": Vector2(0, 1), "back": Vector2(0, -1),
	"left": Vector2(-1, 0), "right": Vector2(1, 0),
}


func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	var which: String = args.get("case", "jabs")
	var char_id := StringName(args.get("char", "brawler"))
	var lasso := which == "lasso"
	if lasso:
		char_id = &"dragon_grappler"
		args.merge({"gap": "4.5", "distance": "7", "frames": "66", "every": "4"})
	var grab := which == "throw"
	if grab:
		args.merge({"gap": "1.2", "distance": "7.5", "frames": "76", "every": "3"})
	if which == "deflect":
		args.merge({"gap": "6", "distance": "5", "frames": "80", "every": "3"})
	var aim: String = args.get("aim", "neutral")
	if which == "smash":
		args.merge({"frames": "76", "every": "4"})
	if not AIMS.has(aim):
		printerr("strike_sheet: unknown aim=%s (have %s)" % [aim, AIMS.keys()])
		get_tree().quit(1)
		return
	if not CASES.has(which) or (not CharacterRegistry.is_known(char_id) and not lasso):
		printerr("strike_sheet: unknown case=%s (have %s) or char=%s (have %s)"
			% [which, CASES.keys(), char_id, CharacterRegistry.ids()])
		get_tree().quit(1)
		return
	var out: String = args.get("out", "user://strike_sheet")
	DirAccess.make_dir_recursive_absolute(out)
	SmoothedVisual.enabled = false
	_build_stage()
	_new_match(char_id)
	var foe := _director.fighters[1]
	var at := Vector3(0, 0, -float(args.get("gap", "3")))
	foe.reset_for_round(Transform3D(Basis.looking_at(-at), at))
	_visual(foe).snap()
	_visual(foe).visible = true
	_step(WARMUP_TICKS)
	if lasso:
		_director.fighters[0].boss_phase = 1
	var src := _director.sources[0] as ScriptedInput
	var now := _director.tick - src.start_tick
	for p: Array in CASES[which][0]:
		src.press(now + (p[0] as int), p[1] as int, p[2] if p.size() > 2 else 1)
	if which == "deflect":
		for at_frame in DEFLECT_SHOTS:
			(_director.sources[1] as ScriptedInput).press(
				_director.tick - (_director.sources[1] as ScriptedInput).start_tick + at_frame, InputFrame.Btn.BLAST)
	var guard_until := 0
	if which == "move":
		_director.fighters[0]._start_move_id(StringName(args.get("move", "")))
	if grab:
		var thrower := _director.fighters[0]
		thrower.boss_phase = int(args.get("phase", "0"))
		if args.has("move"):
			thrower._start_move_id(StringName(args["move"]))
			thrower._throw_back = args.has("back")
			if args.has("jump"):
				(_director.sources[1] as ScriptedInput).press_at_tick(_director.tick + 1, InputFrame.Btn.JUMP, 2)
		else:
			src.press(now + 1, InputFrame.Btn.THROW)
			if args.has("back"):
				src.stick(now + 1, now + 2, Vector2(0, -1))
	var walk: int = CASES[which][1]
	if walk > 0:
		src.stick(now + 1, now + 1 + walk, Vector2(0, 1))
	if which == "smash" and AIMS[aim] != Vector2.ZERO:
		src.stick(now + SMASH_AIM_AT, now + SMASH_HOLD + SMASH_AIM_PAST, AIMS[aim])
	var from := Vector3.FORWARD if args.get("view", "side") == "front" else Vector3.RIGHT
	if from == Vector3.FORWARD:
		_visual(foe).visible = false  # it stands between the camera and the strike
	var every := maxi(int(args.get("every", "2")), 1)
	var distance := float(args.get("distance", "4"))
	var v := _visual(_director.fighters[0])
	var shots: Array[Image] = []
	var floor_y := 0
	for i in int(args.get("frames", "40")):
		if which == "deflect" and i > guard_until:
			for e in _director.entities:
				if e is KiBlast and not (e as KiBlast).is_spent() \
						and absf(e.global_position.z - v.global_position.z) < DEFLECT_PRESS_AT:
					src.press_at_tick(_director.tick + 1, InputFrame.Btn.GUARD, DEFLECT_HOLD)
					guard_until = i + DEFLECT_HOLD * 2
		_step(1)
		var m := _director.fighters[0].current_move()
		if args.has("miss") and m != null and _director.fighters[0].state_frame() == m.startup - 2:
			foe.global_position.x = -1.5  # off its line as it is thrown, too late to re-aim
		if i % every != 0:
			continue
		var centre := at * 0.5 if lasso else Vector3.ZERO if grab else Vector3(0, 0, v.global_position.z)
		_cam.position = centre + from * distance + Vector3.UP * CAMERA_HEIGHT
		if args.get("view", "") == "foe":
			_cam.position = at + Vector3(-FOE_VIEW.x, FOE_VIEW.y, -FOE_VIEW.z)
			centre = at * 0.3
			_cam.look_at(centre + Vector3.UP * FOE_VIEW.y * 0.6)
		else:
			_cam.look_at(centre + Vector3.UP * LOOK_HEIGHT)
		floor_y = int(_cam.unproject_position(centre).y)
		shots.append(await _shot())
	var stem := "smash_%s_%s" % [aim, args.get("view", "side")] if which == "smash" else which
	if which == "move":
		stem = "%s_%s" % [args.get("move", ""), args.get("view", "side")]
	if grab:
		stem = "%s%s" % [args.get("move", "throw"), "_back" if args.has("back") else ""]
	var path := "%s/%s_%s_strike.png" % [out, char_id, stem]
	_grid(shots, floor_y).save_png(path)
	print("STRIKE_SHEET_OUT ", ProjectSettings.globalize_path(path))
	get_tree().quit()
