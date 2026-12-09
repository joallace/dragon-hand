extends Node
## Headless test for the pixel UI (UiTheme.set_pixel_look, LacquerBox grid):
## - it follows Settings.video.pixel_size through `video_applied`;
## - the Theme and the fonts handed out stay the same objects and are
##   re-pointed (pixel faces, no antialiasing, back again when off);
## - the pixel faces ship with antialiasing / hinting off;
## - LacquerBox rows tile the shape exactly and spans snap symmetrically;
## - a pixel box draws (and labels using the theme lay out) in both modes.
##   godot --headless res://tests/ui_pixel_test.tscn

var _ok := true


func _check(cond: bool, what: String) -> void:
	if not cond:
		_ok = false
		printerr("FAIL: ", what)


func _ready() -> void:
	var saved := Settings.video.pixel_size
	_test_imports()
	_test_follows_settings()
	_test_rows()
	_test_spans()
	_test_plate_tiles()
	await _test_draws()
	await _test_previews()
	_set_pixel(saved)
	print("PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)


## Like the Graphics page: change the setting (never saved here), apply.
func _set_pixel(n: int) -> void:
	Settings.video.set_pixel_size(n)
	Settings.video_applied.emit()


func _test_imports() -> void:
	var u := UiTheme.tuning()
	for path in [u.pixel_font_display_path, u.pixel_font_body_path]:
		var cfg := ConfigFile.new()
		_check(cfg.load(path + ".import") == OK, "%s has an .import" % path)
		_check(cfg.get_value("params", "antialiasing", -1) == 0, "%s: no antialiasing" % path)
		_check(cfg.get_value("params", "hinting", -1) == 0, "%s: no hinting" % path)
		_check(cfg.get_value("params", "subpixel_positioning", -1) == 0, "%s: no subpixel positioning" % path)
		_check(load(path) is FontFile, "%s loads" % path)


func _base_path(f: Font) -> String:
	var v := f as FontVariation
	return v.base_font.resource_path if v != null and v.base_font != null else ""


func _test_follows_settings() -> void:
	var u := UiTheme.tuning()
	_set_pixel(1)
	var theme := UiTheme.get_theme()
	var display := UiTheme.display_font()
	var body := UiTheme.body_font()
	var button := UiTheme.button_font()
	_check(not UiTheme.pixel_look(), "pixel size 1 = smooth UI")
	_check(LacquerBox.grid == 0.0, "smooth: boxes off the grid")
	_check(_base_path(display) == u.font_display_path, "smooth: display face")
	_check(_base_path(body) == u.font_body_path, "smooth: body face")
	_check(_base_path(button) == u.font_bold_path, "smooth: button face")
	_check(button.get(&"spacing_glyph") == u.font_button_spacing, "smooth: button spacing")

	_set_pixel(3)
	_check(UiTheme.pixel_look(), "pixel size 3 = pixel UI")
	_check(LacquerBox.grid == u.pixel_unit, "pixel: boxes on the UI grid")
	_check(UiTheme.get_theme() == theme, "the Theme is restyled in place")
	_check(UiTheme.display_font() == display and UiTheme.body_font() == body,
			"fonts are re-pointed in place")
	_check(_base_path(display) == u.pixel_font_display_path, "pixel: display face")
	_check(_base_path(UiTheme.title_font()) == u.pixel_font_display_path, "pixel: title face")
	_check(_base_path(body) == u.pixel_font_body_path, "pixel: body face")
	_check(_base_path(button) == u.pixel_font_body_path, "pixel: button face")
	_check(button.get(&"spacing_glyph") == u.pixel_font_button_spacing, "pixel: button spacing")
	var wght := TextServerManager.get_primary_interface().name_to_tag("wght")
	_check((button as FontVariation).variation_opentype.get(wght) == u.pixel_font_bold_weight,
			"pixel: buttons in the bold weight")
	# Only the engine font as fallback: a smooth face there would lend the
	# pixel faces its taller line box (a font's height is its fallbacks' max).
	_check((display as FontVariation).fallbacks == [ThemeDB.fallback_font],
			"pixel: engine font is the only fallback")
	_check(theme.default_font == body, "theme default font is the body font")
	_check((theme.get_stylebox("normal", "Button") as LacquerBox) != null, "theme rebuilt with plates")
	var grabber := theme.get_stylebox("grabber", "VScrollBar") as StyleBoxFlat
	_check(grabber != null and grabber.corner_radius_top_left == 0 and not grabber.anti_aliasing,
			"pixel: square scroll grabber")

	_set_pixel(1)
	_check(not UiTheme.pixel_look() and LacquerBox.grid == 0.0, "back to smooth")
	_check(_base_path(display) == u.font_display_path, "smooth face restored")
	_check((body as FontVariation).variation_opentype.is_empty(), "smooth: no weight axis")


func _test_rows() -> void:
	for h: float in [10.0, 11.0, 48.0, 49.3, 1.5, 0.0]:
		var rows := LacquerBox.pixel_rows(5.0, 5.0 + h, 2.0)
		var cont := true
		for i in range(2, rows.size(), 2):
			cont = cont and is_equal_approx(rows[i], rows[i - 1])
		if h > 0.01:
			_check(rows.size() >= 2 and is_equal_approx(rows[0], 5.0) and is_equal_approx(rows[-1], 5.0 + h)
					and cont, "rows tile [5, %s] without gaps" % (5.0 + h))
		# Symmetric: row i from the top mirrors row i from the bottom.
		var n := rows.size()
		var sym := true
		for i in range(0, n, 2):
			sym = sym and is_equal_approx(rows[i] - 5.0, 5.0 + h - rows[n - 1 - i])
		_check(sym, "rows symmetric for height %s" % h)


func _test_spans() -> void:
	var hexagon := LacquerBox.shape(Rect2(0, 0, 100, 40), 12.0)
	var s := LacquerBox.span_at(hexagon, 20.0)
	_check(is_equal_approx(s.x, 0.0) and is_equal_approx(s.y, 100.0), "span at the points' height")
	s = LacquerBox.span_at(hexagon, 0.0)
	_check(is_equal_approx(s.x, 12.0) and is_equal_approx(s.y, 88.0), "span along the top edge")
	s = LacquerBox.span_at(hexagon, 50.0)
	_check(s.x > s.y, "a line below the shape misses")


## The 3D fighter strip (lobby / results) renders at 1/n unfiltered and the
## stage pictures sample in blocks, following the setting live.
func _test_previews() -> void:
	_set_pixel(1)
	var lineup := LobbyLineup.new()
	lineup.size = Vector2(600, 200)
	add_child(lineup)
	var picker := StagePicker.new()
	add_child(picker)
	await get_tree().process_frame
	var pics := picker._pictures
	_check(pics.size() > 1, "stage picker keeps its pictures (%d)" % pics.size())
	_check(lineup.stretch_shrink == 1 and lineup.texture_filter == CanvasItem.TEXTURE_FILTER_PARENT_NODE,
			"smooth: fighter strip at full resolution, filtered")
	_check(pics.all(func(t: TextureRect) -> bool: return t.material == null), "smooth: plain stage pictures")

	_set_pixel(3)
	await get_tree().process_frame
	# Headless the canvas is the window (scale 1): shrink = the pixel size.
	var scale := get_viewport().get_final_transform().get_scale().x
	_check(lineup.stretch_shrink == maxi(roundi(3 / scale), 1), "pixel: fighter strip at 1/%d" % lineup.stretch_shrink)
	_check(lineup.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "pixel: fighter strip unfiltered")
	var m := UiTheme.pixel_image_material()
	_check(m != null and pics.all(func(t: TextureRect) -> bool: return t.material == m),
			"pixel: every stage picture pixelated")
	_check(m != null and is_equal_approx(m.get_shader_parameter(&"cell"),
			roundf(3 * UiTheme.tuning().pixel_picture_scale)), "pixel: picture blocks sized from the pixel size")
	var later := StagePicker.new()
	add_child(later)
	_check(later._pictures.all(func(t: TextureRect) -> bool: return t.material == m),
			"pixel: a picker built later starts pixelated")

	_set_pixel(1)
	await get_tree().process_frame
	_check(lineup.stretch_shrink == 1 and lineup.texture_filter == CanvasItem.TEXTURE_FILTER_PARENT_NODE,
			"back to smooth: fighter strip")
	_check(pics.all(func(t: TextureRect) -> bool: return t.material == null), "back to smooth: pictures")
	lineup.queue_free()
	picker.queue_free()
	later.queue_free()


## Fill + border of a plate tile its whole pixel shape: no overlap (a
## translucent border would mix with the fill), no gaps, every edge on the
## grid. A pointed plate's inset ends sit off the grid (bw / cos of the
## slope), so the fill must snap on the outer shape's grid like the border.
func _test_plate_tiles() -> void:
	var g := 2.0
	for p: float in [14.0, 0.0]:
		var r := Rect2(10, 10, 200, 40)
		var outer := LacquerBox.shape(r, p, 0.0 if p > 0.0 else 4.0)
		var inner := LacquerBox.inset(outer, 2.0)
		var fill := LacquerBox.pixel_ring_rects(inner, PackedVector2Array(), g, outer)
		var border := LacquerBox.pixel_ring_rects(outer, inner, g)
		var whole := LacquerBox.pixel_ring_rects(outer, PackedVector2Array(), g)
		var overlap := 0.0
		for a in fill:
			for b in border:
				overlap += a.intersection(b).get_area()
		_check(overlap < 0.001, "point %s: fill and border don't overlap (%s px²)" % [p, overlap])
		var area := func(rs: Array[Rect2]) -> float:
			var s := 0.0
			for x in rs:
				s += x.get_area()
			return s
		_check(is_equal_approx(area.call(fill) + area.call(border), area.call(whole)),
				"point %s: fill + border cover the plate without gaps" % p)
		var on_grid := true
		for x in fill + border:
			for e: float in [x.position.x - r.position.x, x.end.x - r.position.x]:
				on_grid = on_grid and absf(e / g - roundf(e / g)) < 0.001
		_check(on_grid, "point %s: every edge on the grid" % p)


## A pixel plate and themed labels/buttons draw, in both modes, and a
## button's minimum size follows the face it is drawn in.
func _test_draws() -> void:
	var root := Control.new()
	root.theme = UiTheme.get_theme()
	root.size = Vector2(800, 600)
	add_child(root)
	var b := Button.new()
	b.text = "Change Setup"
	root.add_child(b)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(200, 120)
	root.add_child(p)
	await get_tree().process_frame
	var smooth_w := b.get_combined_minimum_size().x
	_set_pixel(3)
	await get_tree().process_frame
	await get_tree().process_frame
	var pixel_w := b.get_combined_minimum_size().x
	_check(pixel_w > 0.0 and not is_equal_approx(pixel_w, smooth_w),
			"a live button re-measures in the pixel face (%s -> %s)" % [smooth_w, pixel_w])
	# Drawing a pixel box with glow, border and inner line must not error.
	var focus := root.theme.get_stylebox("focus", "Button") as LacquerBox
	_check(focus != null and focus.glow_size > 0.0, "focus plate has a glow")
	var ci := RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(ci, root.get_canvas_item())
	focus.draw(ci, Rect2(10, 10, 300, 48))
	(root.theme.get_stylebox("panel", "PanelContainer") as LacquerBox).draw(ci, Rect2(10, 80, 300, 200))
	(root.theme.get_stylebox("panel", "PanelContainer") as LacquerBox).draw(ci, Rect2(10, 300, 6, 6))
	await get_tree().process_frame
	RenderingServer.free_rid(ci)
	_set_pixel(1)
	await get_tree().process_frame
	_check(is_equal_approx(b.get_combined_minimum_size().x, smooth_w), "back to the smooth width")
	root.queue_free()
