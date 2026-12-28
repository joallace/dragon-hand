extends Node
## The story generals' specials are worth their ki: landed near a standing
## Brawler (`DIST`, or the move's own `DIST_OF`), every 2-bar super and every ultimate does damage inside
## one shared band (docs/story_generals_kits.md "Damage and balance").
##   godot --headless res://tests/general_specials_test.tscn

const GENERALS: Array[StringName] = [&"dragon_grappler", &"dragon_zoner", &"dragon_clawer",
	&"dragon_warden", &"dragon_phantom", &"dragon_bulwark"]
## Point blank, and near enough for the grabs.
const DIST := 2.0
## Out of the victim's 1000 health.
const SUPER_BAND := Vector2(40.0, 80.0)
const ULTIMATE_BAND := Vector2(70.0, 115.0)
## Phantom's wisps circle in: up close only one of three connects.
const DIST_OF := {&"dragon_phantom:super2": 6.0}

var _failures := 0


func _ready() -> void:
	var tool: Node = load("res://tools/special_damage.tscn").instantiate()
	add_child(tool)
	for id in GENERALS:
		for role: String in ["super1", "super2", "ultimate"]:
			var band := ULTIMATE_BAND if role == "ultimate" else SUPER_BAND
			var dist: float = DIST_OF.get(StringName("%s:%s" % [id, role]), DIST)
			var dmg: float = tool.measure(id, role, dist)
			_check(dmg >= band.x and dmg <= band.y,
					"%s %s does %.1f, in %.0f-%.0f" % [id, role, dmg, band.x, band.y])
	print("GENERAL SPECIALS TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> void:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
