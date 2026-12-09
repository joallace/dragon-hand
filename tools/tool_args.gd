class_name ToolArgs
extends RefCounted
## `key=value` arguments for the tools/ scenes: `-- key=value ...` after the
## command line on desktop, the page's `?key=value&...` query on web (the
## "Web Tools" export, tools/web_tools.tscn).


static func pairs() -> PackedStringArray:
	if OS.has_feature("web"):
		var q: Variant = JavaScriptBridge.eval("window.location.search")
		if q is String:
			return (q as String).trim_prefix("?").uri_decode().split("&", false)
		return PackedStringArray()
	return OS.get_cmdline_user_args()


## `pixel=<n>`: the pixel look at size n (1 = off) for this run only (never
## saved: user://video.cfg is shared by every worktree), UI included.
static func set_pixel_look(n: int) -> void:
	Settings.video.set_pixel_size(n)
	Settings.video_applied.emit()
	UiTheme.set_pixel_look(Settings.video.pixel_size > 1)
