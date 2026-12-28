extends "res://tools/dodge_sheet.gd"
## Strike sheets (needs a window): a real Fighter in a match attacks a
## standing Brawler `gap` m off, lunge included (anim_viewer plays moves in
## place), drawn every `every` frames from a camera travelling beside it: a
## grid of cells to see the legs through the lunge (WalkGait STRIKE).
##   godot res://tools/strike_sheet.tscn -- case=jabs|heavy|walk|dash
##       [char=titan gap=3 out=<dir> every=2 frames=40 distance=4]
## case=lasso: the Grappler's Belt lasso in its Heel turn, both fighters in a
## fixed view (gap=4.5 distance=7 frames=66 every=4; miss=1: off its line).

## Per case: [[frame, button(, frames held)]...], the stick held forward
## until this frame.
const CASES := {
	"jabs": [[[1, InputFrame.Btn.LIGHT], [9, InputFrame.Btn.LIGHT], [17, InputFrame.Btn.LIGHT]], 0],
	"heavy": [[[1, InputFrame.Btn.HEAVY]], 0],
	"walk": [[[16, InputFrame.Btn.LIGHT]], 16],
	"dash": [[[1, InputFrame.Btn.DASH, 6], [10, InputFrame.Btn.LIGHT]], 0],
	"lasso": [[[1, InputFrame.Btn.BLAST]], 0],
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
	if not CASES.has(which) or (char_id not in CharacterRegistry.ids() and not lasso):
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
	var walk: int = CASES[which][1]
	if walk > 0:
		src.stick(now + 1, now + 1 + walk, Vector2(0, 1))
	var every := maxi(int(args.get("every", "2")), 1)
	var distance := float(args.get("distance", "4"))
	var v := _visual(_director.fighters[0])
	var shots: Array[Image] = []
	var floor_y := 0
	for i in int(args.get("frames", "40")):
		_step(1)
		var m := _director.fighters[0].current_move()
		if args.has("miss") and m != null and _director.fighters[0].state_frame() == m.startup - 2:
			foe.global_position.x = -1.5  # off its line as it is thrown, too late to re-aim
		if i % every != 0:
			continue
		var centre := at * 0.5 if lasso else Vector3(0, 0, v.global_position.z)
		_cam.position = centre + Vector3(distance, CAMERA_HEIGHT, 0)
		_cam.look_at(centre + Vector3.UP * LOOK_HEIGHT)
		floor_y = int(_cam.unproject_position(centre).y)
		shots.append(await _shot())
	var path := "%s/%s_%s_strike.png" % [out, char_id, which]
	_grid(shots, floor_y).save_png(path)
	print("STRIKE_SHEET_OUT ", ProjectSettings.globalize_path(path))
	get_tree().quit()
