class_name CameraModeBadge
extends Control
## Per-view camera mode icon (every mode, one per local view), in the view's
## bottom-right corner:
##   - lock-on: a reticle (centre dot filled while a TARGET tap holds a
##     manual lock)
##   - free roam (Fighter.is_free_roaming): a forward arrow
##   - while TARGET is held past mode_hold_ring_delay_frames, a ring round
##     the badge fills toward targeting.free_roam_hold_frames (the toggle);
##     the icon pops when the mode flips.
## Reads the fighter's public state each frame; never writes it. No button
## names (the legend is the icon itself).

## Icon geometry, as fractions of the badge radius.
const RETICLE_RING := 0.5
const RETICLE_TICK_IN := 0.3
const RETICLE_TICK_OUT := 0.75
const RETICLE_DOT := 0.16
const ARROW_TIP := 0.65
const ARROW_HALF_WIDTH := 0.45
const ARROW_BASE := 0.05
const ARROW_STEM_TOP := 0.1
const ARROW_STEM_BOTTOM := 0.6
const ARROW_STEM_WIDTH := 1.3  # x line width
const BORDER_WIDTH := 0.67  # x line width

var fighter: Fighter
## Where the badge's centre goes, in canvas units; INF = the view's
## bottom-right corner. The touch controls move their player's beside
## the Target chip (the corner is under their Light button) when that
## is inside the view (draw_center).
var screen_center := Vector2.INF

var _free := false
var _locked := false
var _ratio := 0.0
var _pop := 0.0  # seconds left of the flip pop
var _have_mode := false
## Antialiased lines (off with the pixel look); set each _draw.
var _aa := true


func _init() -> void:
	name = "CameraModeBadge"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(p_fighter: Fighter) -> void:
	fighter = p_fighter


## The badge's reach from its centre, hold ring included.
static func outer_radius() -> float:
	var t := Tuning.hud
	return t.mode_badge_radius + t.mode_hold_ring_gap + t.mode_hold_ring_width


## The badge's centre in its own coordinates: `screen_center` when that
## lies inside this view (split screen: the Target chip may sit over the
## other player's view, which would clip it away), else the bottom-right
## corner.
func draw_center() -> Vector2:
	var outer := outer_radius()
	var corner := size - Vector2.ONE * (Tuning.hud.mode_badge_margin + outer)
	if not screen_center.is_finite():
		return corner
	var c := screen_center - get_global_rect().position
	return c if Rect2(Vector2.ZERO, size).grow(-outer).has_point(c) else corner


## Hold ring fill shown, 0..1 (0 = hidden).
func hold_ratio() -> float:
	return _ratio


## True when the badge shows free roam (false = lock-on).
func shows_free_roam() -> bool:
	return _free


## Ring fill for `hold` frames held of `need`: hidden (0) for a tap (under
## `delay` frames) and once the toggle has fired (hold reached need).
static func ring_ratio(hold: int, need: int, delay: int) -> float:
	if hold <= delay or hold >= need or need <= 0:
		return 0.0
	return clampf(float(hold) / need, 0.0, 1.0)


func _process(delta: float) -> void:
	if fighter == null or not is_instance_valid(fighter):
		return
	var t := Tuning.hud
	var free := fighter.is_free_roaming()
	if _have_mode and free != _free:
		_pop = t.mode_badge_pop_time
	_have_mode = true
	_free = free
	_locked = fighter.is_target_locked()
	_ratio = ring_ratio(fighter.target_hold_frames(), Tuning.targeting.free_roam_hold_frames,
		t.mode_hold_ring_delay_frames)
	_pop = maxf(_pop - delta, 0.0)
	queue_redraw()


func _draw() -> void:
	if fighter == null:
		return
	var t := Tuning.hud
	var r := t.mode_badge_radius
	var c := draw_center()
	# Pixel look: hard edges like the rest of the pixel UI.
	_aa = not UiTheme.pixel_look()
	if _ratio > 0.0:
		var rr := r + t.mode_hold_ring_gap + t.mode_hold_ring_width * 0.5
		draw_arc(c, rr, 0.0, TAU, t.mode_badge_arc_points, t.mode_hold_ring_bg_color, t.mode_hold_ring_width, _aa)
		draw_arc(c, rr, -PI * 0.5, -PI * 0.5 + TAU * _ratio, t.mode_badge_arc_points,
			t.mode_badge_lock_color if _free else t.mode_badge_free_color, t.mode_hold_ring_width, _aa)
	var k := 1.0
	if _pop > 0.0 and t.mode_badge_pop_time > 0.0:
		var p := 1.0 - _pop / t.mode_badge_pop_time  # 0 -> 1
		k = 1.0 + (t.mode_badge_pop_scale - 1.0) * sin(p * PI)
	r *= k
	var w := t.mode_badge_line_width
	draw_circle(c, r, t.mode_badge_bg_color)
	draw_arc(c, r, 0.0, TAU, t.mode_badge_arc_points, t.mode_badge_border_color, w * BORDER_WIDTH, _aa)
	if _free:
		_draw_arrow(c, r, t.mode_badge_free_color, w)
	else:
		_draw_reticle(c, r, t.mode_badge_lock_color, w)


func _draw_reticle(c: Vector2, r: float, col: Color, w: float) -> void:
	draw_arc(c, r * RETICLE_RING, 0.0, TAU, Tuning.hud.mode_badge_arc_points, col, w, _aa)
	for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(c + d * r * RETICLE_TICK_IN, c + d * r * RETICLE_TICK_OUT, col, w, _aa)
	if _locked:
		draw_circle(c, r * RETICLE_DOT, col)


func _draw_arrow(c: Vector2, r: float, col: Color, w: float) -> void:
	var head := PackedVector2Array([
		c + Vector2(0.0, -r * ARROW_TIP), c + Vector2(r * ARROW_HALF_WIDTH, -r * ARROW_BASE),
		c + Vector2(-r * ARROW_HALF_WIDTH, -r * ARROW_BASE),
	])
	draw_colored_polygon(head, col)
	draw_line(c + Vector2(0.0, -r * ARROW_STEM_TOP), c + Vector2(0.0, r * ARROW_STEM_BOTTOM), col, w * ARROW_STEM_WIDTH, _aa)
