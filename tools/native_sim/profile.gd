extends "res://tools/net_bench.gd"
## Where MatchDirector.step() and save_state() spend their time, by part.
##   godot --headless res://tools/native_sim/profile.tscn -- mode=coop humans=2 enemies=4

const ProfileDirector := preload("res://tools/native_sim/profile_director.gd")


func _bench() -> bool:
	_args["driver"] = 0
	var d := ProfileDirector.new()
	d.auto_step = false
	add_child(d)
	d.setup(_config())
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	for i in _args["warmup"]:
		d.step()
	var warm := d.save_state()
	for k: String in d.us:
		d.us[k] = 0
	var save := {"fighters": 0, "brains": 0, "whole": 0}
	var n: int = _args["ticks"]
	for i in n:
		if d.phase != MatchDirector.Phase.FIGHT:
			d.load_state(warm)
		var t := Time.get_ticks_usec()
		for f in d.fighters:
			f.save_state()
		save["fighters"] += Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		for s in d.sources:
			s.save_state()
		save["brains"] += Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		d.save_state()
		save["whole"] += Time.get_ticks_usec() - t
		d.step()
	var total := 0
	for k: String in d.us:
		total += d.us[k]
	for k: String in d.us:
		print("STEP %-10s %7.1f us %5.1f %%" % [k, float(d.us[k]) / n, 100.0 * d.us[k] / total])
	for k: String in save:
		print("SAVE %-10s %7.1f us" % [k, float(save[k]) / n])
	d.queue_free()
	return true
