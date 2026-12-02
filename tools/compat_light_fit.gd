extends Node3D
## Fits each stage's Compatibility-renderer light correction (ArenaTuning
## compat_shadowed / compat_unshadowed: sun energy, ambient energy, tonemap
## exposure multipliers; why in Arena's header) to the Forward+ look. Two
## runs, both need a real window (no --headless), same resolution:
##   godot res://tools/compat_light_fit.tscn --resolution 1280x720 -- mode=ref out=<dir>
##   godot --rendering-method gl_compatibility res://tools/compat_light_fit.tscn \
##       --resolution 1280x720 -- mode=fit out=<dir> [only=<id>,<id>]
## `ref` saves Forward+ shots of every stage (ArenaCatalog.IDS) from a few
## cameras; `fit` lights the stage on Compatibility with the sun's shadows
## on, then off, searches the multipliers that come closest to those shots
## (mean squared difference in linear RGB, on a downscaled copy) and prints
## COMPAT_FIT lines: the factors for the stage's tuning file and the error
## with none, with the current tuning and with the fit. Put the factors in
## data/tuning/<file>.tres by hand (values there are hand-tuned).

const SETTLE_FRAMES := 30
## Frames for a light change to show (the sky's radiance follows the sun).
const LIGHT_FRAMES := 4
## Comparison image size (keeps the per-try cost low; 16:9).
const CMP_SIZE := Vector2i(160, 90)
## Coordinate search: starting step, steps halved this many times, bounds.
const START_STEP := 0.2
const REFINES := 4
const MIN_FACTOR := 0.05
const MAX_FACTOR := 2.5

var _cam: Camera3D


func _ready() -> void:
	var mode := "ref"
	var out := "user://compat_fit"
	var only: PackedStringArray = []
	for pair in ToolArgs.pairs():
		var kv := pair.split("=", true, 1)
		if kv.size() != 2:
			continue
		match kv[0]:
			"mode": mode = kv[1]
			"out": out = kv[1]
			"only": only = kv[1].split(",", false)
	DirAccess.make_dir_recursive_absolute(out)
	print("COMPAT_FIT start mode=%s renderer=%s" % [mode, RenderingServer.get_current_rendering_method()])
	if mode == "fit" and not Arena.compatibility():
		print("COMPAT_FIT fit needs --rendering-method gl_compatibility")
		get_tree().quit(1)
		return
	_cam = Camera3D.new()
	_cam.fov = Tuning.camera.fov_single
	_cam.far = Tuning.camera.far
	add_child(_cam)
	_cam.make_current()
	for id: StringName in ArenaCatalog.IDS:
		if not only.is_empty() and not String(id) in only:
			continue
		var arena := Arena.create(id)
		add_child(arena)
		await _frames(SETTLE_FRAMES)
		if mode == "ref":
			var shots := await _capture(arena)
			for i in shots.size():
				shots[i].save_png("%s/%s_%d.png" % [out, id, i])
			print("COMPAT_FIT ref %s %d shots" % [id, shots.size()])
		else:
			await _fit(arena, id, out)
		arena.queue_free()
		await _frames(2)
	print("COMPAT_FIT DONE")
	get_tree().quit()


## The stage's picker shot and the two fighters' opening views.
func _views(arena: Arena) -> Array:
	return [
		arena.preview_shot(),
		[Vector3(0.0, 2.2, 6.0), Vector3(0.0, 1.2, -4.0)],
		[Vector3(0.0, 2.2, -6.0), Vector3(0.0, 1.2, 4.0)],
	]


## One downscaled shot per view, as drawn now.
func _capture(arena: Arena) -> Array[Image]:
	var shots: Array[Image] = []
	for v: Array in _views(arena):
		_cam.global_position = v[0]
		_cam.look_at(v[1])
		await _frames(LIGHT_FRAMES)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.resize(CMP_SIZE.x, CMP_SIZE.y, Image.INTERPOLATE_BILINEAR)
		shots.append(img)
	return shots


func _fit(arena: Arena, id: StringName, dir: String) -> void:
	var refs: Array[PackedFloat32Array] = []
	for i in _views(arena).size():
		var img := Image.load_from_file("%s/%s_%d.png" % [dir, id, i])
		if img == null:
			print("COMPAT_FIT %s: no reference shot %d in %s (run mode=ref first)" % [id, i, dir])
			return
		refs.append(_linear(img))
	var look := arena.look()
	var sun := arena.find_child("Sun", false, false) as DirectionalLight3D
	var line := "COMPAT_FIT %s (%s)" % [id, look.resource_path.get_file()]
	for shadowed: bool in [true, false]:
		sun.shadow_enabled = shadowed
		var current := look.compat_shadowed if shadowed else look.compat_unshadowed
		var err_none := await _error(arena, Vector3.ONE, refs)
		var err_current := await _error(arena, current, refs)
		var best := current if err_current < err_none else Vector3.ONE
		var best_err := minf(err_current, err_none)
		var step := START_STEP
		for r in REFINES:
			var improved := true
			while improved:
				improved = false
				for axis in 3:
					for sgn: float in [1.0, -1.0]:
						var k := best
						k[axis] = clampf(k[axis] + sgn * step, MIN_FACTOR, MAX_FACTOR)
						var e := await _error(arena, k, refs)
						if e < best_err:
							best_err = e
							best = k
							improved = true
			step *= 0.5
		line += " %s=Vector3(%.3f, %.3f, %.3f) err none=%.5f current=%.5f fit=%.5f" % [
				"compat_shadowed" if shadowed else "compat_unshadowed", best.x, best.y, best.z,
				err_none, err_current, best_err]
	print(line)


## Mean squared linear-RGB difference from `refs` with the stage lit at `k`.
func _error(arena: Arena, k: Vector3, refs: Array[PackedFloat32Array]) -> float:
	arena.set_light_factors(k)
	var shots := await _capture(arena)
	var total := 0.0
	for i in shots.size():
		var a := _linear(shots[i])
		var b := refs[i]
		var s := 0.0
		for j in a.size():
			var d := a[j] - b[j]
			s += d * d
		total += s / a.size()
	return total / shots.size()


## The image's pixels as linear RGB floats.
func _linear(img: Image) -> PackedFloat32Array:
	if img.get_size() != CMP_SIZE:
		img.resize(CMP_SIZE.x, CMP_SIZE.y, Image.INTERPOLATE_BILINEAR)
	var out := PackedFloat32Array()
	out.resize(CMP_SIZE.x * CMP_SIZE.y * 3)
	var n := 0
	for y in CMP_SIZE.y:
		for x in CMP_SIZE.x:
			var c := img.get_pixel(x, y).srgb_to_linear()
			out[n] = c.r
			out[n + 1] = c.g
			out[n + 2] = c.b
			n += 3
	return out


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
