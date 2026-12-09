@tool
class_name LacquerBox
extends StyleBox
## The Jade Lacquer box: a flat fill with a border, optionally pointed ends
## (`point` px deep, buttons), a thin inner line (panels) and an outer glow
## (focus). Built by UiTheme from Tuning.ui; presentation only.

@export var bg_color := Color.BLACK:
	set(v):
		bg_color = v
		emit_changed()
@export var border_color := Color.WHITE:
	set(v):
		border_color = v
		emit_changed()
@export var border_width := 2.0:
	set(v):
		border_width = v
		emit_changed()
## Depth of the left/right points; 0 = a rectangle.
@export var point := 0.0:
	set(v):
		point = v
		emit_changed()
## Corner cut of a rectangle (px); ignored when pointed.
@export var corner_cut := 0.0:
	set(v):
		corner_cut = v
		emit_changed()
@export var inner_line_color := Color.TRANSPARENT:
	set(v):
		inner_line_color = v
		emit_changed()
@export var inner_line_inset := 6.0:
	set(v):
		inner_line_inset = v
		emit_changed()
@export var glow_color := Color.TRANSPARENT:
	set(v):
		glow_color = v
		emit_changed()
@export var glow_size := 0.0:
	set(v):
		glow_size = v
		emit_changed()
## Grows the drawn shape past the control's rect (like StyleBoxFlat's).
@export var expand := Vector2.ZERO:
	set(v):
		expand = v
		emit_changed()

const GLOW_STEPS := 4

## Pixel look (UiTheme.set_pixel_look): every box draws on a grid of this
## many canvas px (stepped points and corners, hard glow bands, no
## antialiasing); 0 = smooth. Static so duplicated / hand-built boxes follow.
static var grid := 0.0
## Hard glow bands in pixel mode.
static var grid_glow_bands := 2


func _get_draw_rect(rect: Rect2) -> Rect2:
	return rect.grow_individual(expand.x, expand.y, expand.x, expand.y)


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	var r := _get_draw_rect(rect)
	if r.size.x < 1.0 or r.size.y < 1.0:
		return
	if grid > 0.0:
		_draw_pixel(to_canvas_item, r, grid)
		return
	var rs := RenderingServer
	if glow_size > 0.0 and glow_color.a > 0.0:
		for i in GLOW_STEPS:
			var k := float(GLOW_STEPS - i) / GLOW_STEPS
			var g := Color(glow_color, glow_color.a * (1.0 - k) * 0.6)
			_fill(to_canvas_item, shape(r.grow(glow_size * k), point + glow_size * k * 0.5, corner_cut), g)
	var outer := shape(r, point, corner_cut)
	# Too small for the frame (the insets would cross): a plain fill.
	var frame := 2.0 * (border_width + maxf(inner_line_inset, 0.0) + corner_cut)
	if r.size.x <= frame or r.size.y <= frame:
		_fill(to_canvas_item, outer, bg_color if bg_color.a > 0.0 else border_color)
		return
	if border_width > 0.0 and border_color.a > 0.0:
		var inner := inset(outer, border_width)
		_fill(to_canvas_item, inner, bg_color)
		# The border is a ring (one quad per edge), so a translucent fill
		# never shows the border colour through it.
		for i in outer.size():
			var j := (i + 1) % outer.size()
			_fill(to_canvas_item, PackedVector2Array([outer[i], outer[j], inner[j], inner[i]]), border_color)
		_line(to_canvas_item, outer, border_color)
	else:
		_fill(to_canvas_item, outer, bg_color)
		_line(to_canvas_item, outer, bg_color)
	if inner_line_color.a > 0.0 and inner_line_inset > 0.0:
		var line := inset(outer, inner_line_inset)
		if line.size() >= 3:
			var closed := line.duplicate()
			closed.append(line[0])
			rs.canvas_item_add_polyline(to_canvas_item, closed, PackedColorArray([inner_line_color]), 1.0, true)


## The outline of `r`: a hexagon with `p`-deep side points, else a rectangle
## with `cut` corners.
static func shape(r: Rect2, p: float, cut: float = 0.0) -> PackedVector2Array:
	var x0 := r.position.x
	var y0 := r.position.y
	var x1 := r.end.x
	var y1 := r.end.y
	var ym := (y0 + y1) * 0.5
	p = minf(p, r.size.x * 0.25)
	if p > 0.0:
		return PackedVector2Array([Vector2(x0 + p, y0), Vector2(x1 - p, y0), Vector2(x1, ym),
				Vector2(x1 - p, y1), Vector2(x0 + p, y1), Vector2(x0, ym)])
	cut = minf(cut, minf(r.size.x, r.size.y) * 0.5)
	if cut > 0.0:
		return PackedVector2Array([Vector2(x0 + cut, y0), Vector2(x1 - cut, y0), Vector2(x1, y0 + cut),
				Vector2(x1, y1 - cut), Vector2(x1 - cut, y1), Vector2(x0 + cut, y1),
				Vector2(x0, y1 - cut), Vector2(x0, y0 + cut)])
	return PackedVector2Array([r.position, Vector2(x1, y0), r.end, Vector2(x0, y1)])


## Convex polygon `pts` moved `d` px inwards, vertex for vertex (each new
## vertex is where its two offset edges meet).
static func inset(pts: PackedVector2Array, d: float) -> PackedVector2Array:
	var n := pts.size()
	var area := 0.0
	for i in n:
		area += pts[i].cross(pts[(i + 1) % n])
	var sgn := 1.0 if area > 0.0 else -1.0
	var out := PackedVector2Array()
	out.resize(n)
	for i in n:
		var a := pts[(i - 1 + n) % n]
		var b := pts[i]
		var c := pts[(i + 1) % n]
		var e1 := (b - a).normalized()
		var e2 := (c - b).normalized()
		# Inward normals (y down: a positive area runs clockwise on screen).
		var n1 := Vector2(-e1.y, e1.x) * sgn
		var n2 := Vector2(-e2.y, e2.x) * sgn
		var hit: Variant = Geometry2D.line_intersects_line(a + n1 * d, e1, b + n2 * d, e2)
		out[i] = hit if hit != null else b + n1 * d
	return out


static func _fill(ci: RID, pts: PackedVector2Array, c: Color) -> void:
	if pts.size() >= 3 and c.a > 0.0:
		RenderingServer.canvas_item_add_polygon(ci, pts, PackedColorArray([c]))


## Antialiased edge over a filled shape (polygons have hard edges).
static func _line(ci: RID, pts: PackedVector2Array, c: Color) -> void:
	if pts.size() >= 3 and c.a > 0.0:
		var closed := pts.duplicate()
		closed.append(pts[0])
		RenderingServer.canvas_item_add_polyline(ci, closed, PackedColorArray([c]), 1.0, true)


# --- Pixel look ----------------------------------------------------------------
# The same box rasterized on a `g` px grid: each shape is cut into rows (one
# grid cell tall, anchored on both the top and bottom edge so it stays
# symmetric), each row's span snapped to the grid from the shape's own left
# and right edges, and runs of equal rows drawn as one rect. Points and
# corner cuts come out as staircases; nothing overlaps, so translucent fills
# never show the border through them.

func _draw_pixel(ci: RID, r: Rect2, g: float) -> void:
	var p := snappedf(point, g)
	var cut := maxf(snappedf(corner_cut, g), g) if corner_cut > 0.0 else 0.0
	var bw := maxf(snappedf(border_width, g), g) if border_width > 0.0 else 0.0
	if glow_size > 0.0 and glow_color.a > 0.0:
		var bands := maxi(grid_glow_bands, 1)
		var step := maxf(snappedf(glow_size / bands, g), g)
		for i in range(bands, 0, -1):
			# Inner bands are stronger; each band is a ring, so none overlap.
			var k := float(bands - i + 1) / (bands + 1)
			var c := Color(glow_color, glow_color.a * k * 0.6)
			_pixel_ring(ci, shape(r.grow(step * i), p + snappedf(step * i * 0.5, g), cut),
					shape(r.grow(step * (i - 1)), p + snappedf(step * (i - 1) * 0.5, g), cut), c, g)
	var outer := shape(r, p, cut)
	var frame := 2.0 * (bw + maxf(inner_line_inset, 0.0) + cut)
	if r.size.x <= frame or r.size.y <= frame:
		_pixel_ring(ci, outer, PackedVector2Array(), bg_color if bg_color.a > 0.0 else border_color, g)
		return
	if bw > 0.0 and border_color.a > 0.0:
		var inner := inset(outer, bw)
		# The fill snaps on the outer shape's grid, like the ring's hole:
		# a pointed inset's ends sit off the grid (bw / cos of the slope).
		_pixel_ring(ci, inner, PackedVector2Array(), bg_color, g, outer)
		_pixel_ring(ci, outer, inner, border_color, g)
	else:
		_pixel_ring(ci, outer, PackedVector2Array(), bg_color, g)
	if inner_line_color.a > 0.0 and inner_line_inset > 0.0:
		var d := maxf(snappedf(inner_line_inset, g), g)
		_pixel_ring(ci, inset(outer, d), inset(outer, d + g), inner_line_color, g)


## Fills `outer` minus `hole` (empty = none) with `c`, on the `g` grid
## anchored at the bounds of `ref` (default `outer`).
static func _pixel_ring(ci: RID, outer: PackedVector2Array, hole: PackedVector2Array, c: Color, g: float,
		ref: PackedVector2Array = PackedVector2Array()) -> void:
	if c.a <= 0.0:
		return
	for r in pixel_ring_rects(outer, hole, g, ref):
		RenderingServer.canvas_item_add_rect(ci, r, c)


## The rects _pixel_ring draws.
static func pixel_ring_rects(outer: PackedVector2Array, hole: PackedVector2Array, g: float,
		ref: PackedVector2Array = PackedVector2Array()) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if outer.size() < 3:
		return out
	var bounds := ref if ref.size() >= 3 else outer
	var lo := bounds[0]
	var hi := bounds[0]
	for v in bounds:
		lo = lo.min(v)
		hi = hi.max(v)
	var rows := pixel_rows(lo.y, hi.y, g)
	var run := PackedFloat32Array()
	var run_y0 := lo.y
	var run_y1 := lo.y
	for i in range(0, rows.size(), 2):
		var yc := (rows[i] + rows[i + 1]) * 0.5
		var segs := PackedFloat32Array()
		var o := _snap_span(span_at(outer, yc), lo.x, hi.x, g)
		if o.x < o.y:
			var h := _snap_span(span_at(hole, yc), lo.x, hi.x, g) if hole.size() >= 3 else Vector2(INF, -INF)
			if h.x < h.y:
				if h.x > o.x:
					segs.append_array([o.x, h.x])
				if o.y > h.y:
					segs.append_array([h.y, o.y])
			else:
				segs.append_array([o.x, o.y])
		if segs != run:
			_flush_run(out, run, run_y0, run_y1)
			run = segs
			run_y0 = rows[i]
		run_y1 = rows[i + 1]
	_flush_run(out, run, run_y0, run_y1)
	return out


static func _flush_run(out: Array[Rect2], segs: PackedFloat32Array, y0: float, y1: float) -> void:
	for j in range(0, segs.size(), 2):
		out.append(Rect2(segs[j], y0, segs[j + 1] - segs[j], y1 - y0))


## Grid rows covering [y0, y1] as (top, bottom) pairs: whole cells from
## both edges inwards, the remainder (under two cells) in the middle.
static func pixel_rows(y0: float, y1: float, g: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var half := int(floorf((y1 - y0) / g * 0.5))
	for i in half:
		out.append_array([y0 + i * g, y0 + (i + 1) * g])
	var m0 := y0 + half * g
	var m1 := y1 - half * g
	if m1 - m0 > 0.01:
		out.append_array([m0, m1])
	for i in range(half - 1, -1, -1):
		out.append_array([y1 - (i + 1) * g, y1 - i * g])
	return out


## Where the horizontal line at `y` crosses convex polygon `pts`, as
## (left, right); left > right when it misses.
static func span_at(pts: PackedVector2Array, y: float) -> Vector2:
	var lo := INF
	var hi := -INF
	var n := pts.size()
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		if (a.y <= y and b.y >= y) or (b.y <= y and a.y >= y):
			if is_equal_approx(a.y, b.y):
				lo = minf(lo, minf(a.x, b.x))
				hi = maxf(hi, maxf(a.x, b.x))
			else:
				var x := a.x + (y - a.y) / (b.y - a.y) * (b.x - a.x)
				lo = minf(lo, x)
				hi = maxf(hi, x)
	return Vector2(lo, hi)


## A span snapped to the grid measured from x0 (left end) and x1 (right
## end), so a symmetric shape stays symmetric.
static func _snap_span(s: Vector2, x0: float, x1: float, g: float) -> Vector2:
	if s.x > s.y:
		return s
	return Vector2(x0 + roundf((s.x - x0) / g) * g, x1 - roundf((x1 - s.y) / g) * g)
