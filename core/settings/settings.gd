extends Node
## Autoload "Settings": owns the per-user video and audio settings
## (VideoSettings in user://video.cfg, AudioSettings in user://audio.cfg),
## loads them at boot and applies them. Online settings stay in
## Net.settings and control bindings in Bindings; the Settings screen edits
## all four. Presentation only: nothing here is read by the sim.
##
## apply_video() pushes the video settings to the window (mode, size clamped
## to the current screen, vsync, FPS cap, UI scale), the renderer (shadow
## atlas) and SmoothedVisual, then emits `video_applied`. Per-viewport bits
## (3D render scale + upscaler) are pulled by whoever owns the 3D viewports
## via configure_viewport() (ViewLayout), shadows-on by the Arena.
##
## Headless (tests, tools) the window-level bits are skipped unless
## `apply_display` is set, so a user's video.cfg can't change test layouts.
## On web the browser owns the window: mode, size and vsync are never set
## (PlatformCaps.window_control), the FPS cap and UI scale still apply, and
## the upscaler is always bilinear (PlatformCaps.fsr).
##
## Upright window (a phone held upright, a tall desktop window): the canvas
## base turns (canvas_base_for: 1152x648 -> 648x1152), so with the
## canvas_items / expand stretch the canvas is the sideways one turned on
## its side and everything keeps its size; the screens reflow for the
## narrow width (MenuHelpers.is_portrait). Re-checked on every resize.
##
## Web fullscreen (PlatformCaps.fullscreen_toggle: the main menu's corner
## button, Settings > Graphics): set_fullscreen() is the player's choice,
## saved (video.web_fullscreen) and requested at once. Browsers grant it
## only to a tap / click (as it lifts) or a key (not Esc), never a pad's
## button, and the player can leave through the browser (Esc, the back
## swipe): the state shown is always the page's (is_fullscreen,
## `fullscreen_changed`). The player's request refused, or a fullscreen
## left through the browser, turns the choice off; a grant that comes late
## turns it back on. Saved on, the first tap / click / key of a session
## asks again (refused, the choice stays for the next session).
## Headless (tests) the fullscreen is a flag in memory.

signal video_applied
## The page went fullscreen or left it (or a request was answered).
signal fullscreen_changed(on: bool)

var video: VideoSettings
var audio: AudioSettings
## Apply window/display settings (off headless; tests may turn it on).
var apply_display := DisplayServer.get_name() != "headless"

## This session already asked for fullscreen (on the player's word or the
## first tap of a session saved on).
var _fullscreen_asked := false
## The last request: the player's (set_fullscreen: a refusal is their
## answer too) or the session's first tap's (a refusal changes nothing),
## and whether it was for fullscreen.
var _asked_by_player := false
var _asked_on := false
## The fullscreen state last seen (_sync_fullscreen).
var _was_fullscreen := false
## Headless stand-in for the window's fullscreen (no window to ask).
var _headless_fullscreen := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	video = VideoSettings.load_from()
	audio = AudioSettings.load_from()
	apply_video()
	audio.apply()
	_was_fullscreen = is_fullscreen()
	if apply_display:
		get_window().size_changed.connect(_apply_canvas_base)
		get_window().size_changed.connect(_sync_fullscreen)


## The page (the window) is fullscreen.
func is_fullscreen() -> bool:
	if not apply_display:
		return _headless_fullscreen
	var m := DisplayServer.window_get_mode()
	return m == DisplayServer.WINDOW_MODE_FULLSCREEN or m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


## The player's fullscreen choice (web): saved, and asked of the browser now.
## Call it from a tap / click / key handler (a Button's `pressed` is one).
func set_fullscreen(on: bool) -> void:
	video.web_fullscreen = on
	_save_video()
	_fullscreen_asked = true
	_request_fullscreen(on, true)


func _request_fullscreen(on: bool, by_player: bool) -> void:
	_asked_on = on
	_asked_by_player = by_player
	if not apply_display:
		_headless_fullscreen = on
		_sync_fullscreen(true)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)
	# A refused request changes nothing (no resize): read the answer shortly.
	get_tree().create_timer(Tuning.video.fullscreen_answer_seconds, true).timeout.connect(_sync_fullscreen.bind(true))


## Saved on: the first tap / click (as it lifts) or key of the session asks
## the browser again (it allows nothing sooner).
func _input(event: InputEvent) -> void:
	if _fullscreen_asked or not video.web_fullscreen or not PlatformCaps.fullscreen_toggle():
		return
	# A wheel step is a mouse "button" too, and Esc a key, but browsers
	# honour neither as the gesture.
	var click := event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	var lift := (event is InputEventScreenTouch or click) and not event.is_pressed()
	var key := event is InputEventKey and event.is_pressed() and not event.is_echo() \
			and (event as InputEventKey).keycode != KEY_ESCAPE
	if not (lift or key):
		return
	_fullscreen_asked = true
	if not is_fullscreen():
		_request_fullscreen(true, false)


## The page's fullscreen changed (or a request was answered: `answered`);
## the menus hear the state. The saved choice follows the player: off when
## they left through the browser or their request was refused, on when
## their request was granted late (after the answer was read).
func _sync_fullscreen(answered := false) -> void:
	var now := is_fullscreen()
	var changed := now != _was_fullscreen
	if not changed and not answered:
		return
	_was_fullscreen = now
	if PlatformCaps.fullscreen_toggle():
		var want := video.web_fullscreen
		if now and _asked_on and _asked_by_player:
			want = true
		elif not now and (changed or (answered and _asked_by_player)):
			want = false
		if want != video.web_fullscreen:
			video.web_fullscreen = want
			_save_video()
	fullscreen_changed.emit(now)


func _save_video() -> void:
	if video.save() != OK:
		push_warning("Settings: could not save %s" % video.path)


func apply_video() -> void:
	SmoothedVisual.enabled = video.motion_smoothing
	var q := video.shadow_quality
	var t := Tuning.video
	if q != VideoSettings.Shadows.OFF and q < t.shadow_atlas_sizes.size():
		RenderingServer.directional_shadow_atlas_set_size(t.shadow_atlas_sizes[q], true)
		if q < t.shadow_filter_quality.size():
			RenderingServer.directional_soft_shadow_filter_set_quality(
					t.shadow_filter_quality[q] as RenderingServer.ShadowQuality)
	if apply_display:
		var win := get_window()
		Engine.max_fps = video.max_fps
		win.content_scale_factor = video.ui_scale
		if PlatformCaps.window_control():
			DisplayServer.window_set_vsync_mode(_vsync_mode(video.vsync))
			_apply_window(win)
		_apply_canvas_base()
	video_applied.emit()


## The canvas base for a window of `window_size`: `base` (the project's,
## landscape) sideways, turned (short side across) when the window is
## upright.
static func canvas_base_for(window_size: Vector2i, base: Vector2i) -> Vector2i:
	var long := maxi(base.x, base.y)
	var short := mini(base.x, base.y)
	if window_size.x > 0 and window_size.y > window_size.x * Tuning.video.portrait_aspect:
		return Vector2i(short, long)
	return Vector2i(long, short)


## The project's base canvas size (display/window/size/viewport_*).
static func project_base() -> Vector2i:
	return Vector2i(int(ProjectSettings.get_setting("display/window/size/viewport_width")),
			int(ProjectSettings.get_setting("display/window/size/viewport_height")))


func _apply_canvas_base() -> void:
	var win := get_window()
	var want := canvas_base_for(win.size, project_base())
	if win.content_scale_size != want:
		win.content_scale_size = want


func apply_audio() -> void:
	audio.apply()


## 3D render scale and upscaler for a viewport that renders the match.
## The pixel look (configure_view_container) replaces both: render scale
## 100% so its big pixels aren't filtered twice.
func configure_viewport(vp: Viewport) -> void:
	var pixel := video.pixel_size > 1
	vp.scaling_3d_mode = video.scaling_mode() if PlatformCaps.fsr() and not pixel \
			else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 1.0 if pixel else video.render_scale
	vp.fsr_sharpness = Tuning.video.fsr_sharpness


## Pixel look for a match view's container: its SubViewport renders at
## 1/pixel_size of the container's pixels and is drawn unfiltered. MSAA is
## off then (hard pixel edges are the look, and it saves the cost).
func configure_view_container(c: SubViewportContainer) -> void:
	var n := maxi(video.pixel_size, 1)
	c.stretch_shrink = n
	c.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if n > 1 else CanvasItem.TEXTURE_FILTER_PARENT_NODE
	for vp in c.get_children():
		if vp is SubViewport:
			(vp as SubViewport).msaa_3d = Viewport.MSAA_DISABLED if n > 1 else Viewport.MSAA_2X


func shadows_enabled() -> bool:
	return video.shadow_quality != VideoSettings.Shadows.OFF


## Usable area of the window's current screen (zero when unknown/headless).
func usable_screen_size() -> Vector2i:
	if DisplayServer.get_name() == "headless":
		return Vector2i.ZERO
	return DisplayServer.screen_get_usable_rect(get_window().current_screen).size


func _apply_window(win: Window) -> void:
	match video.window_mode:
		VideoSettings.WindowMode.BORDERLESS:
			win.mode = Window.MODE_FULLSCREEN
		VideoSettings.WindowMode.FULLSCREEN:
			win.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
		_:
			var was_windowed := win.mode == Window.MODE_WINDOWED
			if not was_windowed:
				win.mode = Window.MODE_WINDOWED
			var usable := DisplayServer.screen_get_usable_rect(win.current_screen)
			var size := video.fit_window_size(usable.size)
			if win.size != size or not was_windowed:
				win.size = size
				win.position = usable.position + (usable.size - size) / 2


static func _vsync_mode(v: int) -> DisplayServer.VSyncMode:
	match v:
		VideoSettings.VSync.OFF:
			return DisplayServer.VSYNC_DISABLED
		VideoSettings.VSync.ADAPTIVE:
			return DisplayServer.VSYNC_ADAPTIVE
	return DisplayServer.VSYNC_ENABLED
