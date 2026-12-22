extends RefCounted
## Cheaper ways to take the same snapshot, timed against today's on live match
## state (tools/native_sim/profile.gd). The candidates are generated from the
## real save_state() keys and compiled at run time, so they follow the code;
## `check()` says whether they hold the same values as today's.

## save_state() keys whose member isn't `_key`, `key` or `_key_slot`.
const FIGHTER_EXPR := {
	"pos": "global_position", "rot": "global_basis", "hitstop": "hitstop",
	"control": "_control_enabled", "move": "(_move.id if _move else &\"\")",
	"vanish": "(_vanish_battle.to_dict() if _vanish_battle else {})", "input": "_input.to_array()",
	"target": "(target.slot if target else -1)", "teleports": "_teleports_in_combo",
	"air_smashed": "_air_smashed_in_combo", "air_hold": "_air_hold_frames",
	"combo_reactions": "_combo_reactions_taken.duplicate()", "last_contact": "_last_contact_id",
	"contacted": "_contacted_slots.duplicate()",
}

var us := {}
var samples := 0
var wrong := PackedStringArray()
var _twin: Fighter
var _brain: CpuBrain
var _props: Array[StringName] = []


func setup(parent: Node, f: Fighter, b: CpuBrain) -> bool:
	for p in f.get_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			_props.append(StringName(p["name"]))
	var fs := _compile("Fighter", _fighter_exprs(f.save_state()), "func _ready() -> void:\n\tpass\n")
	var bs := _compile("CpuBrain", _brain_exprs(b.save_state()), _brain_loads(b.save_state()))
	if fs == null or bs == null:
		return false
	_twin = fs.new()
	parent.add_child(_twin)
	_twin.process_mode = Node.PROCESS_MODE_DISABLED
	_brain = bs.new()
	return true


func _fighter_exprs(s: Dictionary) -> Dictionary:
	var out := {}
	for k: String in s:
		if FIGHTER_EXPR.has(k):
			out[k] = FIGHTER_EXPR[k]
			continue
		for n: String in ["_" + k, k, "_" + k + "_slot"]:
			if StringName(n) in _props:
				out[k] = n + _dup(s[k])
				break
		if not out.has(k):
			wrong.append("no member for fighter key " + k)
	return out


func _brain_exprs(s: Dictionary) -> Dictionary:
	var out := {}
	for k: String in s:
		out[k] = "rng.state" if k == "rng" else k + _dup(s[k])
	return out


func _dup(v: Variant) -> String:
	if typeof(v) < TYPE_DICTIONARY:
		return ""
	return ".duplicate(true)" if v is Array or v is Dictionary else ".duplicate()"


## load_direct (Dictionary, no set()) and load_array.
func _brain_loads(s: Dictionary) -> String:
	var a := "func load_direct(s: Dictionary) -> void:\n"
	var b := "func load_array(s: Array) -> void:\n"
	var i := 0
	for k: String in s:
		for by_key: bool in [true, false]:
			var v := "s[&\"%s\"]" % k if by_key else "s[%d]" % i
			if s[k] is Array:
				v = "\t%s.assign((%s as Array).duplicate(true))\n" % [k, v]
			else:
				v = "\t%s = %s\n" % ["rng.state" if k == "rng" else k, v]
			if by_key:
				a += v
			else:
				b += v
		i += 1
	return a + b


## A subclass of `base` with save_dict (one Dictionary literal) and save_array
## (one Array literal, position = key order).
func _compile(base: String, exprs: Dictionary, extra: String) -> GDScript:
	var pairs := PackedStringArray()
	for k: String in exprs:
		pairs.append("\"%s\": %s" % [k, exprs[k]])
	var g := GDScript.new()
	g.source_code = "extends %s\n%sfunc save_dict() -> Dictionary:\n\treturn {%s}\nfunc save_array() -> Array:\n\treturn [%s]\n" % [
		base, extra, ", ".join(pairs), ", ".join(PackedStringArray(exprs.values()))]
	if g.reload() != OK:
		wrong.append("%s variants don't compile" % base)
		return null
	return g


## Times every variant on copies of `f` and `b`, `reps` calls each.
func sample(f: Fighter, b: CpuBrain, reps: int) -> void:
	for p in _props:
		_twin.set(p, f.get(p))
	_twin.global_transform = f.global_transform
	_brain.load_state(b.save_state())
	var state := _twin.save_state()
	var bstate := _brain.save_state()
	var barray: Array = _brain.call(&"save_array")
	check("fighter", state, _twin.call(&"save_dict"), _twin.call(&"save_array"))
	check("brain", bstate, _brain.call(&"save_dict"), barray)
	samples += 1
	_time("fighter save, today", _twin.save_state, reps)
	_time("fighter save, one Dictionary", Callable(_twin, &"save_dict"), reps)
	_time("fighter save, one Array", Callable(_twin, &"save_array"), reps)
	_time("brain save, today", _brain.save_state, reps)
	_time("brain save, one Dictionary", Callable(_brain, &"save_dict"), reps)
	_time("brain save, one Array", Callable(_brain, &"save_array"), reps)
	_time("brain load, today", _brain.load_state.bind(bstate), reps)
	_time("brain load, direct Dictionary", Callable(_brain, &"load_direct").bind(bstate), reps)
	_time("brain load, Array", Callable(_brain, &"load_array").bind(barray), reps)
	check("brain after load", bstate, _brain.save_state(), _brain.call(&"save_array"))


func check(what: String, today: Dictionary, dict: Dictionary, array: Array) -> void:
	for k: String in today:
		if not dict.has(k) or var_to_bytes(dict[k]) != var_to_bytes(today[k]):
			_note("%s dict differs at %s" % [what, k])
	if array.size() != today.size():
		_note("%s array has %d values, not %d" % [what, array.size(), today.size()])
	elif var_to_bytes(array) != var_to_bytes(dict.values()):
		_note("%s array differs" % what)


func _note(text: String) -> void:
	if text not in wrong:
		wrong.append(text)


func _time(key: String, c: Callable, reps: int) -> void:
	var t := Time.get_ticks_usec()
	for i in reps:
		c.call()
	us[key] = us.get(key, 0.0) + float(Time.get_ticks_usec() - t) / reps
