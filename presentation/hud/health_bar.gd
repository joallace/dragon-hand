class_name HudHealthBar
extends Control
## Slanted, layered health bar (BT3 style): health is split into `bars`
## equal layers (count from bars_of(): the character's health_bars), drawn
## one on top of the other.
## The full width is the current layer; the next layer shows under it
## (dimmed), each layer has its own colour (Tuning.hud.health_layer_colors,
## bottom layer first) and small stock squares at the outer end count the
## layers left under the current one. A white "damage trail" lags behind
## inside the current layer; breaking a layer flashes the bar. `mirrored`
## flips it for the right-hand player (drains toward the outer screen edge).
## With one bar it is a single bar shading low -> mid -> high.

## Rings the low-health halo is drawn with (softness, not a tuning knob).
const GLOW_RINGS := 4

var mirrored := false
var ratio := 1.0
var trail := 1.0
## Health layers (>= 1); set from the fighter's max health with bar_count().
var bars := 1:
	set(v):
		bars = maxi(v, 1)
		queue_redraw()
var _trail_wait := 0.0
var _flash := 0.0
## Clock of the low-health pulse (s); restarts each time the bar turns low
## so the glow fades in from nothing.
var _glow_time := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Layers for fighter `f`: its character's CharacterDef.health_bars, else
## from its max health (bar_count()). A playable general in Balanced mode
## derives its bars from its balanced max health instead of the 5-bar boss count.
static func bars_of(f: Fighter) -> int:
	if f.balanced_general:
		return bar_count(f.tuning.max_health)
	return bars_for(f.def, f.tuning.max_health)


## Layers for character `def` (may be null) with `max_health`.
static func bars_for(def: CharacterDef, max_health: float) -> int:
	if def != null and def.health_bars > 0:
		return clampi(def.health_bars, 1, Tuning.hud.health_max_bars)
	return bar_count(max_health)


## Layers for a fighter with `max_health` and no set count (a fixed amount
## per bar, so tougher fighters show more bars). health_per_bar <= 0 means
## one bar.
static func bar_count(max_health: float) -> int:
	var per := Tuning.hud.health_per_bar
	if per <= 0.0:
		return 1
	return clampi(roundi(max_health / per), 1, Tuning.hud.health_max_bars)


## Index of the layer `r` (health ratio) is in: 0 = the last layer,
## bars - 1 = the top one. A layer that is exactly full counts as that layer
## (r = 0.5 with 2 bars is layer 0, full), so a fresh fighter is on the top.
static func layer_at(r: float, n: int) -> int:
	n = maxi(n, 1)
	return clampi(ceili(clampf(r, 0.0, 1.0) * n - 0.0001) - 1, 0, n - 1)


## How full layer_at(r, n) is, 0..1.
static func layer_fill(r: float, n: int) -> float:
	n = maxi(n, 1)
	return clampf(clampf(r, 0.0, 1.0) * n - layer_at(r, n), 0.0, 1.0)


## Low health: alive and on the last of `n` layers (one bar: at or under
## Tuning.hud.health_one_bar_low_ratio). The bar glows, the fighter plays
## its hurt idle (FighterVisual).
static func is_low_health(r: float, n: int) -> bool:
	if r <= 0.0:
		return false
	if n <= 1:
		return r <= Tuning.hud.health_one_bar_low_ratio
	return layer_at(r, n) == 0


## is_low_health for fighter `f`.
static func fighter_low_health(f: Fighter) -> bool:
	return is_low_health(f.health_ratio(), bars_of(f))


## Low-health glow strength at `time` (s): 0 when not low, else a sine pulse
## at health_low_glow_hz between 0 and 1 (tests read it).
func glow_strength() -> float:
	if not is_low_health(ratio, bars):
		return 0.0
	return 0.5 - 0.5 * cos(_glow_time * TAU * Tuning.hud.health_low_glow_hz)


## Colour of layer `layer` (0 = the last one), cycling the palette.
static func layer_color(layer: int) -> Color:
	var cols := Tuning.hud.health_layer_colors
	if cols.is_empty():
		return Tuning.hud.health_high_color
	return cols[posmod(layer, cols.size())]


## Colour drawn under layer `layer`: the next layer down, dimmed, or the
## empty bar under the last one.
static func under_color(layer: int) -> Color:
	var t := Tuning.hud
	if layer <= 0:
		return t.bar_bg_color
	var c := layer_color(layer - 1)
	return Color(c.r * t.health_under_dim, c.g * t.health_under_dim, c.b * t.health_under_dim, c.a)


func set_ratio(r: float, instant: bool = false) -> void:
	r = clampf(r, 0.0, 1.0)
	if instant or r > trail:
		trail = r
	elif r < ratio:
		_trail_wait = Tuning.hud.health_trail_delay
	if not instant and bars > 1 and r < ratio and layer_at(r, bars) < layer_at(ratio, bars):
		_flash = Tuning.hud.health_break_flash
	ratio = r
	queue_redraw()


## Seconds left of the layer-break flash (tests).
func flash_left() -> float:
	return _flash


func _process(delta: float) -> void:
	if is_low_health(ratio, bars):
		_glow_time += delta
		queue_redraw()
	elif _glow_time > 0.0:
		_glow_time = 0.0
		queue_redraw()
	if _flash > 0.0:
		_flash = maxf(_flash - delta, 0.0)
		queue_redraw()
	if trail > ratio:
		if _trail_wait > 0.0:
			_trail_wait -= delta
		else:
			trail = maxf(ratio, trail - Tuning.hud.health_trail_speed * delta)
			queue_redraw()


static func slanted(x0: float, x1: float, h: float, skew: float) -> PackedVector2Array:
	# Left edge vertical (outer), right edge slanted (inner end).
	if x1 - x0 < 0.5:
		return PackedVector2Array()
	var x1b := maxf(x1 - skew, x0)
	return PackedVector2Array([Vector2(x0, 0), Vector2(x1, 0), Vector2(x1b, h), Vector2(x0, h)])


func _draw() -> void:
	var t := Tuning.hud
	var w := size.x
	var h := size.y
	if mirrored:
		draw_set_transform(Vector2(w, 0), 0.0, Vector2(-1, 1))
	var s := t.bar_skew
	var layer := layer_at(ratio, bars)
	var fill := layer_fill(ratio, bars) if ratio > 0.0 else 0.0
	var glow := glow_strength()
	if glow > 0.0:
		_draw_glow(w, h, s, glow)
	_poly(slanted(-3, w + 3, h + 3, s), t.outline_color)
	_poly(slanted(0, w, h, s), under_color(layer))
	# Trail: the whole width while it is still in a layer above this one.
	if trail > ratio:
		var trail_w := 1.0 if layer_at(trail, bars) > layer else layer_fill(trail, bars)
		_poly(slanted(0, w * trail_w, h, s), t.health_trail_color)
	if fill > 0.0:
		var c := _fill_color(layer)
		if glow > 0.0:
			c = c.lerp(Color(t.health_low_glow_fill_color, c.a), glow * t.health_low_glow_fill)
		_poly(slanted(0, w * fill, h, s), c)
		# glossy highlight
		_poly(slanted(0, maxf(w * fill - s * 0.6, 0.0), h * 0.35, s * 0.35), Color(1, 1, 1, 0.18))
	if _flash > 0.0 and t.health_break_flash > 0.0:
		var a := t.health_break_flash_color.a * _flash / t.health_break_flash
		_poly(slanted(0, w, h, s), Color(t.health_break_flash_color, a))
	_draw_stocks(layer, h)
	var border := slanted(0, w, h, s)
	if border.size() >= 3:
		border.append(border[0])
		draw_polyline(border, t.bar_border_color.lerp(t.health_low_glow_fill_color, glow * t.health_low_glow_fill), 2.0)
	draw_set_transform(Vector2.ZERO)


## Soft halo around the whole bar: a few widening slanted rings, fainter
## outward, at `glow` (0..1) of the pulse.
func _draw_glow(w: float, h: float, s: float, glow: float) -> void:
	var t := Tuning.hud
	var a := lerpf(t.health_low_glow_min, t.health_low_glow_max, glow)
	var rings := GLOW_RINGS
	for i in rings:
		var k := float(rings - i) / rings  # outermost first
		var g := t.health_low_glow_width * k
		var pts := slanted(-3.0 - g, w + 3.0 + g, h + 3.0 + g, s)
		for p in pts.size():
			pts[p].y -= g * 0.5 if pts[p].y == 0.0 else -g * 0.5
		# Stacked rings: ~0.1 a at the outer edge, ~0.75 a next to the bar.
		_poly(pts, Color(t.health_low_glow_color, a * 0.45 * (1.0 - k * 0.8)))


func _fill_color(layer: int) -> Color:
	var t := Tuning.hud
	if bars > 1:
		return layer_color(layer)
	var k := clampf(ratio * 1.6 - 0.3, 0.0, 1.0)
	return t.health_low_color.lerp(t.health_mid_color, k * 2.0) if k < 0.5 \
			else t.health_mid_color.lerp(t.health_high_color, k * 2.0 - 1.0)


## One square per layer left under the current one, at the outer bottom
## corner (drawn over the fill, or the dimmed layer under it once the fill
## is shorter than the squares), outermost = the last layer.
func _draw_stocks(layer: int, h: float) -> void:
	var t := Tuning.hud
	var side := floorf(h * t.health_stock_ratio)
	if layer <= 0 or side < 2.0:
		return
	var step := side + t.health_stock_gap
	for i in layer:
		var r := Rect2(Vector2(t.health_stock_gap + i * step, h - side - t.health_stock_gap), Vector2(side, side))
		draw_rect(r.grow(1.0), t.outline_color)
		draw_rect(r, layer_color(i))


func _poly(pts: PackedVector2Array, c: Color) -> void:
	if pts.size() >= 3:
		draw_colored_polygon(pts, c)
