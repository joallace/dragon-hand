class_name UiTheme
extends RefCounted
## The Jade Lacquer Theme (Dragon Hand), built in code from Tuning.ui:
## LacquerBox plates and cards, Dela Gothic One titles, Saira body text.
## Use: `control.theme = UiTheme.get_theme()` on a screen root.
## Type variations: "TitleLabel", "HeaderLabel", "HintLabel", "PanelBox",
## "RowButton", "BarButton"; for PromptLabel (a RichTextLabel) "PromptText", "HintPrompt"
## and "HeaderPrompt", which look like Label, "HintLabel" and "HeaderLabel".
##
## Pixel look (Settings > Graphics "Pixel look" on): the same skin as pixel
## art: the pixel faces of Tuning.ui (no antialiasing), LacquerBox plates on
## a grid. It follows Settings.video live: the Theme and every font this
## class hands out are kept and re-pointed in place, so screens already up
## (and HUD labels holding a font) restyle without being rebuilt.

static var _cached: Theme
static var _pixel := false
static var _watching := false


static func get_theme() -> Theme:
	_watch_settings()
	if _cached == null:
		_cached = build()
	return _cached


## Rebuild in place (e.g. after editing Tuning.ui at runtime).
static func invalidate() -> void:
	_files.clear()
	_configure_fonts()
	if _cached != null:
		var fresh := build()
		_cached.clear()
		_cached.merge_with(fresh)


## The UI is drawn as pixel art (follows Settings.video.pixel_size > 1).
## Cheap (safe in _draw). A `video_applied` handler, which may run before
## ours, calls sync_settings() first.
static func pixel_look() -> bool:
	_watch_settings()
	return _pixel


## Catch up with Settings.video now (idempotent).
static func sync_settings() -> void:
	_watch_settings()
	_sync_settings()


## Switch the pixel UI on/off: fonts, LacquerBox grid, the shared Theme,
## then a redraw of everything on screen (boxes held as overrides too).
static func set_pixel_look(on: bool) -> void:
	var u := tuning()
	LacquerBox.grid = u.pixel_unit if on else 0.0
	LacquerBox.grid_glow_bands = u.pixel_glow_bands
	if on == _pixel:
		return
	_pixel = on
	invalidate()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.propagate_call(&"queue_redraw")


## Follow Settings.video (once the Settings autoload exists).
static func _watch_settings() -> void:
	if _watching:
		return
	var tree := Engine.get_main_loop() as SceneTree
	var s: Node = tree.root.get_node_or_null(^"Settings") if tree != null and tree.root != null else null
	if s == null or s.get(&"video") == null:
		return
	_watching = true
	s.connect(&"video_applied", _sync_settings)
	_sync_settings()


static func _sync_settings() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var s: Node = tree.root.get_node_or_null(^"Settings") if tree != null and tree.root != null else null
	var v: VideoSettings = s.get(&"video") if s != null else null
	if v != null:
		_pixel_size = maxi(v.pixel_size, 1)
		if _image_material != null:
			_image_material.set_shader_parameter(&"cell", _picture_cell())
		set_pixel_look(v.pixel_size > 1)


# --- Pixel look for pictures and 3D previews -------------------------------------
static var _pixel_size := 1
static var _image_material: ShaderMaterial

const _PIXELATE_SHADER := """
shader_type canvas_item;
// Pixel look for a picture: one sample per `cell` x `cell` block of window
// pixels, on a grid fixed to the window.
uniform float cell = 1.0;

void fragment() {
	vec2 p = FRAGCOORD.xy;
	vec2 q = (floor(p / cell) + 0.5) * cell;
	vec2 uv = UV + dFdx(UV) * (q.x - p.x) + dFdy(UV) * (q.y - p.y);
	COLOR = texture(TEXTURE, uv) * COLOR;
}
"""


## Window pixels per pixel of the pixel look (1 = off).
static func pixel_size() -> int:
	_watch_settings()
	return _pixel_size if _pixel else 1


## Material that draws a TextureRect's picture in the pixel look's pixels
## (null when it's off). One shared instance, kept in step with the setting.
static func pixel_image_material() -> ShaderMaterial:
	if not pixel_look():
		return null
	if _image_material == null:
		var sh := Shader.new()
		sh.code = _PIXELATE_SHADER
		_image_material = ShaderMaterial.new()
		_image_material.shader = sh
		_image_material.set_shader_parameter(&"cell", _picture_cell())
	return _image_material


## A picture's pixel (window px): the 3D's, times pixel_picture_scale.
static func _picture_cell() -> float:
	return maxf(roundf(_pixel_size * tuning().pixel_picture_scale), 1.0)


## stretch_shrink for a stretched 3D preview (SubViewportContainer sized in
## canvas units, not window pixels) so its pixels come out about as big as
## the match's: the pixel size over the canvas -> window scale; 1 when off.
static func preview_shrink(c: CanvasItem) -> int:
	var n := pixel_size()
	if n <= 1:
		return 1
	var scale := c.get_viewport().get_final_transform().get_scale().x if c.is_inside_tree() else 1.0
	return maxi(roundi(n / maxf(scale, 0.01)), 1)


## Pixel look for a stretched 3D preview container: rendered at
## 1/preview_shrink and drawn unfiltered (its SubViewport has no MSAA).
static func configure_preview(c: SubViewportContainer) -> void:
	var shrink := preview_shrink(c)
	if c.stretch_shrink != shrink:
		c.stretch_shrink = shrink
	c.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if pixel_look() else CanvasItem.TEXTURE_FILTER_PARENT_NODE


static func tuning() -> UiTuning:
	var t: UiTuning = Tuning.ui if Tuning.get("ui") != null else null
	return t if t != null else UiTuning.new()


static func build() -> Theme:
	var u := tuning()
	var th := Theme.new()
	th.default_font = body_font()
	th.default_font_size = u.font_body

	# --- Button ---------------------------------------------------------------
	# Pointed lacquer plates: idle = raised panel, hover = dark jade, focus =
	# jade with a gold rim and glow (drawn over the state box, under the text).
	th.set_stylebox("normal", "Button", button_box(u.color_panel_raised, Color(u.color_gold, 0.35), u))
	th.set_stylebox("hover", "Button", button_box(u.color_jade_dark, u.color_gold, u))
	var pressed := button_box(u.color_gold, u.color_gold_light, u)
	pressed.content_margin_top += 3
	pressed.content_margin_bottom -= 3
	th.set_stylebox("pressed", "Button", pressed)
	th.set_stylebox("hover_pressed", "Button", pressed)
	th.set_stylebox("disabled", "Button", button_box(Color(u.color_panel_raised, 0.5), Color(u.color_disabled, 0.5), u))
	var focus := button_box(u.color_jade, u.color_gold, u)
	focus.glow_color = Color(u.color_jade, u.focus_glow_alpha)
	focus.glow_size = u.focus_glow_size
	th.set_stylebox("focus", "Button", focus)
	th.set_font("font", "Button", button_font())
	th.set_font_size("font_size", "Button", u.font_button)
	th.set_constant("outline_size", "Button", 0)
	th.set_color("font_outline_color", "Button", u.color_outline)
	th.set_color("font_color", "Button", u.color_text)
	th.set_color("font_hover_color", "Button", u.color_gold_light)
	th.set_color("font_focus_color", "Button", u.color_text_on_jade)
	th.set_color("font_pressed_color", "Button", u.color_text_on_jade)
	th.set_color("font_hover_pressed_color", "Button", u.color_text_on_jade)
	th.set_color("font_disabled_color", "Button", u.color_disabled)

	# "RowButton": square-ended full-width list rows (controls screen).
	th.set_type_variation("RowButton", "Button")
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var rb := (th.get_stylebox(st, "Button") as LacquerBox).duplicate() as LacquerBox
		rb.point = 0.0
		rb.corner_cut = u.corner_radius
		rb.glow_size = 0.0
		th.set_stylebox(st, "RowButton", rb)

	# "ArrowButton": the small square-ended plates of a value row's step
	# arrows (StepArrow; the chevron is drawn over it).
	th.set_type_variation("ArrowButton", "Button")
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var ab := (th.get_stylebox(st, "RowButton") as LacquerBox).duplicate() as LacquerBox
		ab.set_content_margin_all(0.0)
		th.set_stylebox(st, "ArrowButton", ab)

	# "BarButton": small pointed plates for a screen's top bar (lobby).
	th.set_type_variation("BarButton", "Button")
	th.set_font_size("font_size", "BarButton", u.join_bar_font)
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var bb := (th.get_stylebox(st, "Button") as LacquerBox).duplicate() as LacquerBox
		var dy := bb.content_margin_top - th.get_stylebox("normal", "Button").content_margin_top
		bb.content_margin_left = u.join_bar_button_margin.x + u.button_point
		bb.content_margin_right = u.join_bar_button_margin.x + u.button_point
		bb.content_margin_top = u.join_bar_button_margin.y + dy
		# Pressed sinks the text like a Button's (-1 would mean "default").
		bb.content_margin_bottom = maxf(u.join_bar_button_margin.y - dy, 0.0)
		bb.glow_size = 0.0
		th.set_stylebox(st, "BarButton", bb)

	# "CompactButton": a Button with less height (main menu on short screens).
	th.set_type_variation("CompactButton", "Button")
	th.set_font_size("font_size", "CompactButton", u.compact_button_font)
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var cb := (th.get_stylebox(st, "Button") as LacquerBox).duplicate() as LacquerBox
		var sink := cb.content_margin_top - th.get_stylebox("normal", "Button").content_margin_top
		cb.content_margin_top = u.compact_button_padding_y + sink
		cb.content_margin_bottom = maxf(u.compact_button_padding_y - sink, 0.0)
		th.set_stylebox(st, "CompactButton", cb)

	# --- Labels -----------------------------------------------------------------
	th.set_color("font_color", "Label", u.color_text)
	th.set_color("font_outline_color", "Label", u.color_outline)
	th.set_constant("outline_size", "Label", u.outline_text)
	th.set_font_size("font_size", "Label", u.font_body)

	# Title: bone display type on a jade drop shadow.
	th.set_type_variation("TitleLabel", "Label")
	th.set_font("font", "TitleLabel", title_font())
	th.set_font_size("font_size", "TitleLabel", u.font_title)
	th.set_constant("outline_size", "TitleLabel", 0)
	th.set_color("font_color", "TitleLabel", u.color_text)
	th.set_color("font_shadow_color", "TitleLabel", u.color_jade)
	th.set_constant("shadow_offset_x", "TitleLabel", 0)
	th.set_constant("shadow_offset_y", "TitleLabel", u.title_shadow_offset)
	th.set_constant("shadow_outline_size", "TitleLabel", 0)

	th.set_type_variation("HeaderLabel", "Label")
	th.set_font("font", "HeaderLabel", display_font())
	th.set_font_size("font_size", "HeaderLabel", u.font_header)
	th.set_constant("outline_size", "HeaderLabel", u.outline_text)
	th.set_color("font_color", "HeaderLabel", u.color_gold)

	th.set_type_variation("HintLabel", "Label")
	th.set_font_size("font_size", "HintLabel", u.font_hint)
	th.set_color("font_color", "HintLabel", u.color_text_dim)
	th.set_constant("outline_size", "HintLabel", maxi(u.outline_text - 2, 2))

	# --- Prompt labels (RichTextLabel twins of the labels above) ---------------
	for v: Array in [[&"PromptText", u.font_body, u.color_text, u.outline_text],
			[&"HintPrompt", u.font_hint, u.color_text_dim, maxi(u.outline_text - 2, 2)],
			[&"HeaderPrompt", u.font_header, u.color_gold, u.outline_text]]:
		th.set_type_variation(v[0], "RichTextLabel")
		th.set_font_size("normal_font_size", v[0], v[1])
		th.set_color("default_color", v[0], v[2])
		th.set_constant("outline_size", v[0], v[3])
		th.set_color("font_outline_color", v[0], u.color_outline)
	th.set_font("normal_font", "HeaderPrompt", display_font())

	# --- Panels -----------------------------------------------------------------
	# Lacquer card, gold frame and inner line; PanelBox frames in jade.
	var panel := panel_box(u.color_gold, u)
	th.set_stylebox("panel", "PanelContainer", panel)
	th.set_type_variation("PanelBox", "PanelContainer")
	th.set_stylebox("panel", "PanelBox", panel_box(u.color_jade, u))
	th.set_stylebox("panel", "Panel", panel)

	# --- Text fields ----------------------------------------------------------------
	var field := panel_box(Color(u.color_gold, 0.35), u)
	field.bg_color = u.color_lacquer
	field.inner_line_color = Color.TRANSPARENT
	field.content_margin_left = 14
	field.content_margin_right = 14
	field.content_margin_top = 6
	field.content_margin_bottom = 6
	th.set_stylebox("normal", "LineEdit", field)
	var field_focus := field.duplicate() as LacquerBox
	field_focus.border_color = u.color_jade
	th.set_stylebox("focus", "LineEdit", field_focus)
	var field_off := field.duplicate() as LacquerBox
	field_off.border_color = Color(u.color_disabled, 0.5)
	th.set_stylebox("read_only", "LineEdit", field_off)
	th.set_color("font_color", "LineEdit", u.color_text)
	th.set_color("font_placeholder_color", "LineEdit", Color(u.color_text_dim, 0.7))
	th.set_color("caret_color", "LineEdit", u.color_gold)
	th.set_color("selection_color", "LineEdit", Color(u.color_jade, 0.45))
	th.set_color("font_selected_color", "LineEdit", u.color_text)

	# --- Containers / scroll ------------------------------------------------------
	th.set_constant("separation", "VBoxContainer", u.list_separation)
	th.set_constant("separation", "HBoxContainer", u.list_separation)
	var grabber := StyleBoxFlat.new()
	grabber.bg_color = u.color_gold
	grabber.set_corner_radius_all(0 if _pixel else 4)
	grabber.anti_aliasing = not _pixel
	th.set_stylebox("grabber", "VScrollBar", grabber)
	th.set_stylebox("grabber_highlight", "VScrollBar", grabber)
	th.set_stylebox("grabber_pressed", "VScrollBar", grabber)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(u.color_lacquer, 0.7)
	track.content_margin_left = 3
	track.content_margin_right = 3
	th.set_stylebox("scroll", "VScrollBar", track)
	return th


## A pointed button plate.
static func button_box(bg: Color, border: Color, u: UiTuning) -> LacquerBox:
	var b := LacquerBox.new()
	b.bg_color = bg
	b.border_color = border
	b.border_width = u.border_width
	b.point = u.button_point
	b.content_margin_left = 28 + u.button_point
	b.content_margin_right = 28 + u.button_point
	b.content_margin_top = 8
	b.content_margin_bottom = 8
	return b


## A lacquer card framed in `border` with a faint gold inner line.
static func panel_box(border: Color, u: UiTuning) -> LacquerBox:
	var b := LacquerBox.new()
	b.bg_color = u.color_panel
	b.border_color = border
	b.border_width = u.border_width
	b.corner_cut = u.corner_radius
	b.inner_line_color = Color(u.color_gold, u.panel_inner_line_alpha)
	b.inner_line_inset = u.panel_inner_line_inset
	b.set_content_margin_all(20)
	return b


# --- Fonts ---------------------------------------------------------------------
# One FontVariation per role, created once and re-pointed (base face,
# weight, spacing, trims) by _configure_fonts when the pixel look toggles:
# whoever holds one (theme, overrides, LabelSettings, draw_string) follows,
# since a variation emits `changed` when its base font changes.
static var _fonts := {}
static var _files := {}


## Dela Gothic One (pixel: Silkscreen Bold): titles, headers, HUD names /
## timer / banners.
static func display_font() -> Font:
	return _font(&"display")


## Saira Semi Condensed SemiBold (pixel: Pixelify Sans): body text.
static func body_font() -> Font:
	return _font(&"body")


## Saira Bold (pixel: Pixelify Sans Bold), letter-spaced: buttons and tabs.
static func button_font() -> Font:
	return _font(&"button")


## The body face with a trimmed line box: stacks of short lines (lobby cards).
static func tight_font() -> Font:
	return _font(&"tight")


## The bold face, not letter-spaced, trimmed like tight_font: small labels in
## narrow places (lobby stat bars).
static func tight_bold_font() -> Font:
	return _font(&"tight_bold")


## The display font, letter-spaced for the title.
static func title_font() -> Font:
	return _font(&"title")


static func _font(role: StringName) -> FontVariation:
	_watch_settings()
	if not _fonts.has(role):
		var v := FontVariation.new()
		_fonts[role] = v
		_configure_font(role, v)
	return _fonts[role]


static func _configure_fonts() -> void:
	for role: StringName in _fonts:
		_configure_font(role, _fonts[role])


static func _configure_font(role: StringName, v: FontVariation) -> void:
	var u := tuning()
	var px := _pixel
	var display := role == &"display" or role == &"title"
	var bold := role == &"button" or role == &"tight_bold"
	var path := (u.pixel_font_display_path if display else u.pixel_font_body_path) if px \
			else (u.font_display_path if display else (u.font_bold_path if bold else u.font_body_path))
	# Latin-only bundled faces: the engine's font catches anything else
	# (online names may be any script). Only that one: a font's line height
	# is the tallest of its fallbacks', so the smooth faces here would give
	# the pixel ones their tall line boxes.
	v.base_font = _file(path)
	v.fallbacks = [ThemeDB.fallback_font]
	var weight := {}
	if px and not display:
		weight[TextServerManager.get_primary_interface().name_to_tag("wght")] = \
				u.pixel_font_bold_weight if bold else u.pixel_font_body_weight
	v.variation_opentype = weight
	var spacing := 0
	if role == &"button":
		spacing = u.pixel_font_button_spacing if px else u.font_button_spacing
	elif role == &"title":
		spacing = u.pixel_font_title_spacing if px else u.font_title_spacing
	v.spacing_glyph = spacing
	# Same trims in both looks: the line box is the engine fallback's
	# (or taller) either way.
	var top := 0
	var bottom := 0
	if role == &"title":
		top = u.font_title_trim_top
		bottom = u.font_title_trim_bottom
	elif role == &"tight" or role == &"tight_bold":
		top = u.font_tight_trim_top
		bottom = u.font_tight_trim_bottom
	v.spacing_top = top
	v.spacing_bottom = bottom


## The font file at `path` (cached), or the engine's font when missing.
static func _file(path: String) -> Font:
	if not _files.has(path):
		var f: Font = load(path) as Font if ResourceLoader.exists(path) else null
		_files[path] = f if f != null else ThemeDB.fallback_font
	return _files[path]
