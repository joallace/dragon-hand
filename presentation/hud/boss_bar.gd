class_name HudBossBar
extends Control
## The story boss's health, fixed at the bottom of the screen (one for every
## view) instead of the pip minions carry over their heads: its name over a
## wide layered health bar and a ki strip, on a gold-framed plate with
## pointed ends. MatchHud feeds it from sim state every frame (follow), so
## it is right after a rollback or a restart.

var health: HudHealthBar
var ki: HudKiGauge
var name_label: Label
var _slot := -1
var _def: CharacterDef


func _init() -> void:
	name = "BossBar"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func setup(p_name_label: Label) -> void:
	name_label = p_name_label
	name_label.name = "BossName"
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	health = HudHealthBar.new()
	health.name = "BossHealth"
	ki = HudKiGauge.new()
	ki.name = "BossKi"
	for c: Control in [health, ki, name_label]:
		add_child(c)
	resized.connect(_layout)


## Show `f` (null = hide). `fill` 0..1: the bar filling up as it comes in.
func follow(f: Fighter, fill: float = 1.0) -> void:
	visible = f != null
	if f == null:
		_slot = -1
		return
	var first := _slot != f.slot
	if first:
		_slot = f.slot
		health.bars = HudHealthBar.bars_of(f)
		ki.bars = Tuning.fighter.ki_bars
	if first or f.def != _def:  # (the final boss's last form has a name of its own)
		_def = f.def
		name_label.text = CharacterRegistry.display_name(f.def.id).to_upper() if f.def != null else ""
	var r := f.health_ratio() * clampf(fill, 0.0, 1.0)
	if r != health.ratio:
		health.set_ratio(r, first or fill < 1.0 or r > health.ratio)
	if ki.ki != f.ki or ki.ki_max != f.ki_max():
		ki.set_ki(f.ki, f.ki_max())


func _layout() -> void:
	var t := Tuning.hud
	var pad := t.boss_bar_padding
	name_label.size = Vector2(size.x, t.boss_name_font_size + 8.0)
	name_label.position = Vector2(0.0, -name_label.size.y)
	health.position = Vector2(pad.x, pad.y)
	health.size = Vector2(size.x - pad.x * 2.0, t.boss_bar_height)
	ki.size = Vector2(health.size.x * t.boss_ki_width_ratio, t.boss_ki_height)
	ki.position = Vector2((size.x - ki.size.x) * 0.5, health.position.y + health.size.y + t.boss_bar_gap)
	queue_redraw()


## Plate height for the current tuning.
static func plate_height() -> float:
	var t := Tuning.hud
	return t.boss_bar_padding.y * 2.0 + t.boss_bar_height + t.boss_bar_gap + t.boss_ki_height


func _draw() -> void:
	var t := Tuning.hud
	var tip := t.boss_bar_tip
	var h := size.y
	var plate := PackedVector2Array([Vector2(-tip, h * 0.5), Vector2(0, 0), Vector2(size.x, 0),
			Vector2(size.x + tip, h * 0.5), Vector2(size.x, h), Vector2(0, h)])
	draw_colored_polygon(plate, t.boss_plate_color)
	plate.append(plate[0])
	draw_polyline(plate, t.boss_frame_color, t.boss_frame_width, true)
	# A stud on each point.
	for x: float in [-tip, size.x + tip]:
		var s := t.boss_stud_size
		draw_colored_polygon(PackedVector2Array([Vector2(x - s, h * 0.5), Vector2(x, h * 0.5 - s),
				Vector2(x + s, h * 0.5), Vector2(x, h * 0.5 + s)]), t.boss_stud_color)
