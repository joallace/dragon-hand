extends "res://tools/net_bench.gd"
## Where MatchDirector.step(), the CPU brains and save_state() / load_state()
## spend their time, by part, and what cheaper snapshot layouts would cost.
##   godot --headless res://tools/native_sim/profile.tscn -- mode=coop humans=2 enemies=4
##   tools/web_tools.sh tool=profile mode=coop humans=2 enemies=4     # in Chrome
## The humans are CPU stand-ins: online their brains don't run, so read the
## enemies' rows for a real co-op match.

const ProfileDirector := preload("res://tools/native_sim/profile_director.gd")
const ProfileBrain := preload("res://tools/native_sim/profile_brain.gd")
const SnapshotVariants := preload("res://tools/native_sim/snapshot_variants.gd")
## Ticks between two samples of the snapshot variants, and calls per sample.
const VARIANT_EVERY := 20
const VARIANT_REPS := 20


func _bench() -> bool:
	_args["driver"] = 0
	var plain := _steps(false)
	var staged := _steps(true)
	_print_brains(plain, staged)
	var same: bool = plain["hash"] == staged["hash"]
	print("NET_BENCH stopwatch brains play the same match: %s" % ("OK" if same else "MISMATCH"))
	return _snapshots() and same


func _fight() -> ProfileDirector:
	var d := ProfileDirector.new()
	d.auto_step = false
	add_child(d)
	d.setup(_config())
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	for i in _args["warmup"]:
		d.step()
	return d


## One run of the match; `staged` swaps in the brains with a stopwatch.
func _steps(staged: bool) -> Dictionary:
	var d := _fight()
	var warm := d.save_state()
	for k: String in d.us:
		d.us[k] = 0
	ProfileBrain.clear()
	var n: int = _args["ticks"]
	var polls := {"humans": 0, "enemies": 0}
	for i in n:
		if d.phase != MatchDirector.Phase.FIGHT:
			d.load_state(warm)
		if staged:
			_swap_brains(d)
			ProfileBrain.active = ProfileBrain.STAGES[i % ProfileBrain.STAGES.size()]
		for f in d.fighters:
			polls["humans" if f.team == 0 else "enemies"] += 1
		d.step()
	var out := {"us": d.us.duplicate(), "polls": polls, "hash": hash(var_to_bytes(d.save_state()))}
	d.free()
	return out


func _swap_brains(d: MatchDirector) -> void:
	for i in d.sources.size():
		var src := d.sources[i] as CpuInput
		if src == null or src.brain is ProfileBrain:
			continue
		var b := ProfileBrain.new(src.brain.level)
		b.allow_specials = src.brain.allow_specials
		b.attach(d, d.fighters[i].slot)
		b.load_state(src.brain.save_state())
		src.brain = b


func _print_brains(plain: Dictionary, staged: Dictionary) -> void:
	var n: int = _args["ticks"]
	var us: Dictionary = plain["us"]
	var total := 0
	for k: String in us:
		total += us[k]
	for k: String in us:
		print("NET_BENCH STEP %-14s %7.1f us %5.1f %%" % [k, float(us[k]) / n, 100.0 * us[k] / total])
	print("NET_BENCH STEP %-14s %7.1f us" % ["total", float(total) / n])
	for k: String in ["humans", "enemies"]:
		print("NET_BENCH BRAIN one of the %s: %.1f us per tick" % [k, float(us["brains " + k]) / maxi(plain["polls"][k], 1)])
	# Each stage was timed on its share of the ticks; the empty stage comes off.
	var ticks := float(n) / ProfileBrain.STAGES.size()
	var empty: float = float(ProfileBrain.us[&"empty"]) / ProfileBrain.calls[&"empty"]
	print("NET_BENCH BRAIN stages, us per tick for all brains (%.1f without stopwatches; %.2f us a call taken off; \"-\" = part of decide)" % [
		float(us["brains humans"] + us["brains enemies"]) / n, empty])
	for k in ProfileBrain.STAGES:
		var calls: int = ProfileBrain.calls.get(k, 0)
		var t: float = ProfileBrain.us.get(k, 0) - empty * calls
		print("NET_BENCH BRAIN %-24s %6.1f us a tick, %5.2f us a call, %.2f calls a tick" % [
			k, t / ticks, t / maxi(calls, 1), calls / ticks])


func _snapshots() -> bool:
	var d := _fight()
	var warm := d.save_state()
	var save := {"fighters": 0, "brains": 0, "whole": 0}
	var load_us := {"fighters": 0, "brains": 0, "whole": 0}
	var v := SnapshotVariants.new()
	var ready := v.setup(self, d.fighters[0], (d.sources[0] as CpuInput).brain)
	var n: int = _args["ticks"]
	for i in n:
		if d.phase != MatchDirector.Phase.FIGHT:
			d.load_state(warm)
		var fs: Array[Dictionary] = []
		var ss: Array[Dictionary] = []
		var t := Time.get_ticks_usec()
		for f in d.fighters:
			fs.append(f.save_state())
		save["fighters"] += Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		for s in d.sources:
			ss.append(s.save_state())
		save["brains"] += Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		var whole := d.save_state()
		save["whole"] += Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		for k in fs.size():
			d.fighters[k].load_state(fs[k])
		load_us["fighters"] += Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		for k in ss.size():
			d.sources[k].load_state(ss[k])
		load_us["brains"] += Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		d.load_state(whole)
		load_us["whole"] += Time.get_ticks_usec() - t
		if ready and i % VARIANT_EVERY == 0:
			var k := (i / VARIANT_EVERY) % d.fighters.size()
			var src := d.sources[k] as CpuInput
			if src != null:
				v.sample(d.fighters[k], src.brain, VARIANT_REPS)
		d.step()
	for k: String in save:
		print("NET_BENCH SAVE %-10s %7.1f us" % [k, float(save[k]) / n])
	for k: String in load_us:
		print("NET_BENCH LOAD %-10s %7.1f us" % [k, float(load_us[k]) / n])
	for k: String in v.us:
		print("NET_BENCH VARIANT %-32s %6.2f us each" % [k, v.us[k] / maxi(v.samples, 1)])
	print("NET_BENCH VARIANT same values as today: %s (%d samples)" % ["OK" if v.wrong.is_empty() and v.samples > 0 else "MISMATCH", v.samples])
	for w in v.wrong:
		print("NET_BENCH VARIANT ", w)
	d.free()
	return v.wrong.is_empty() and v.samples > 0
