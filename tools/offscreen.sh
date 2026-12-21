#!/usr/bin/env bash
# Runs a screenshot tool (menu_shot, arena_preview, pose_sheet...) on the real
# GPU without a window on the desktop: a private KWin with a virtual screen.
# On the desktop, Wayland stops sending frames to a covered window and the
# tool hangs; here nothing covers it, and several can run at once.
#   tools/offscreen.sh menu_shot only=story,settings
#   tools/offscreen.sh -s 648x1400 -c menu_shot only=main_menu out=<dir>
#   tools/offscreen.sh -m arena_preview arena=giza match=1
#   tools/offscreen.sh res://tests/_tmp/shot.tscn     # any scene
# Options, before the tool:
#   -s WxH   window size, any size (default 1280x720)
#   -t SECS  time limit (default 120; exit 124 when it runs out)
#   -c       Compatibility renderer (the web build's)
#   -m       also a contact sheet of the new images, <out>/sheet.png
# Then the tool's own key=value arguments. out= defaults to
# builds/shots/<tool>; relative out= / shot= paths are from the current folder.
# ENGINE_ARGS="--fixed-fps 60" adds engine flags; GODOT=<binary> overrides godot.
# user:// is private and starts empty: the user's settings are neither read
# nor written. No sound, and real gamepads are hidden from it. Prints each new image; exits non-zero on a script
# error or when no image was written.
set -u
GODOT="${GODOT:-godot}"
usage() { sed -n '2,/^set -u/{/^set -u/d;s/^# \{0,1\}//;p}' "$0"; }
die() { echo "offscreen: $*" >&2; exit 2; }

size=1280x720 limit=120 sheet=0 engine=()
while getopts "s:t:cmh" opt; do
	case "$opt" in
		s) size="$OPTARG" ;;
		t) limit="$OPTARG" ;;
		c) engine+=(--rendering-method gl_compatibility) ;;
		m) sheet=1 ;;
		h) usage; exit 0 ;;
		*) usage >&2; exit 2 ;;
	esac
done
shift $((OPTIND - 1))
[[ $# -gt 0 ]] || { usage >&2; exit 2; }
[[ "$size" =~ ^[0-9]+x[0-9]+$ ]] || die "bad size '$size' (WxH)"
[[ "$limit" =~ ^[0-9]+$ ]] || die "bad time limit '$limit' (seconds)"
for need in kwin_wayland Xwayland dbus-run-session; do
	command -v "$need" >/dev/null || die "needs $need"
done
root="$(cd "$(dirname "$0")/.." && pwd)"

scene="$1"; shift
[[ "$scene" == res://* ]] || scene="res://tools/${scene%.tscn}.tscn"
[[ -f "$root/${scene#res://}" ]] || die "no scene $scene"
out="$root/builds/shots/$(basename "$scene" .tscn)"
absolute() {
	case "$1" in
		res://*) echo "$root/${1#res://}" ;;
		user://*) die "user:// is deleted after the run: give a folder" ;;
		/*) echo "$1" ;;
		*) echo "$PWD/$1" ;;
	esac
}
args=()
for arg in "$@"; do
	case "$arg" in
		out=*) out="$(absolute "${arg#out=}")" || exit 2 ;;
		shot=*)
			shot="$(absolute "${arg#shot=}")" || exit 2
			out="$(dirname "$shot")"
			args+=("shot=$shot") ;;
		*=*) args+=("$arg") ;;
		*) die "'$arg' is not key=value (engine flags go in ENGINE_ARGS)" ;;
	esac
done
mkdir -p "$out" || exit 2
# Not assets: keep the default folder out of the import.
[[ "$out" == "$root/builds/shots/"* ]] && touch "$root/builds/shots/.gdignore"
args+=("out=$out")
# Two runs in one folder would overwrite and report each other's images.
exec 9<"$out"
flock -n 9 || die "another run is writing to $out: give this one its own out="
rm -f "$out/sheet.png"

work="$(mktemp -d "${TMPDIR:-/tmp}/offscreen.XXXXXX")"
kwin_pid="" game_pid="" watch_pid=""
broken="SCRIPT ERROR|SHADER ERROR|Parse Error"
cleanup() {
	trap '' INT TERM
	[[ -n "$watch_pid" ]] && kill "$watch_pid" 2>/dev/null
	[[ -n "$game_pid" ]] && kill "$game_pid" 2>/dev/null
	# KWin's own session: the group also holds its D-Bus.
	if [[ -n "$kwin_pid" ]]; then
		kill -- "-$kwin_pid" 2>/dev/null
		# Gone before the rm: KWin writes its config on the way out.
		for _ in {1..60}; do
			kill -0 -- "-$kwin_pid" 2>/dev/null || break
			sleep 0.05
		done
		kill -KILL -- "-$kwin_pid" 2>/dev/null
	fi
	wait
	rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

mkdir -p "$work"/{run,config,cache,data/godot/app_userdata}
chmod 700 "$work/run"
# The window size comes from user://video.cfg, not --resolution.
name="$(sed -n 's/^config\/name="\(.*\)"/\1/p' "$root/project.godot")"
user_dir="$work/data/godot/app_userdata/$name"
mkdir -p "$user_dir"
printf '[video]\n\nwindow_size=Vector2i(%d, %d)\n' "${size%x*}" "${size#*x}" >"$user_dir/video.cfg"

# Its own D-Bus and config, so it can't touch the desktop's KWin; the time
# limit covers this script being killed outright. The screen is larger than
# the window and the project's default one: one that doesn't fit is shrunk.
# The game draws through X11 (Xwayland): Godot's Wayland driver stops for good
# after one late frame (freeze KWin for 2 s to see it), which a busy machine
# is enough to cause. KWin picks the display number and tells env.sh.
cat >"$work/env.sh" <<-'EOF'
	#!/bin/sh
	here="$(dirname "$0")"
	printf '%s\n%s\n' "$DISPLAY" "$XAUTHORITY" >"$here/x11.tmp"
	mv "$here/x11.tmp" "$here/x11"
EOF
chmod +x "$work/env.sh"
(
	unset WAYLAND_DISPLAY DISPLAY
	export XDG_RUNTIME_DIR="$work/run" XDG_CONFIG_HOME="$work/config" \
		XDG_CACHE_HOME="$work/cache" XDG_DATA_HOME="$work/data"
	exec setsid timeout $((limit + 30)) dbus-run-session -- kwin_wayland --virtual --xwayland \
		--width $((${size%x*} > 1720 ? ${size%x*} + 200 : 1920)) \
		--height $((${size#*x} > 880 ? ${size#*x} + 200 : 1080)) \
		--no-lockscreen --no-global-shortcuts --socket offscreen-0 \
		"$work/env.sh"
) >"$work/kwin.log" 2>&1 9<&- &
kwin_pid=$!
for _ in {1..200}; do
	[[ -f "$work/x11" ]] && break
	kill -0 "$kwin_pid" 2>/dev/null || break
	sleep 0.05
done
[[ -f "$work/x11" ]] || { cat "$work/kwin.log" >&2; die "KWin did not start"; }

{ read -r x_display; read -r x_auth; } <"$work/x11"
touch "$work/start"
# shellcheck disable=SC2086  # ENGINE_ARGS is a list of flags
env -u WAYLAND_DISPLAY DISPLAY="$x_display" XAUTHORITY="$x_auth" XDG_RUNTIME_DIR="$work/run" \
	SDL_GAMECONTROLLER_IGNORE_DEVICES_EXCEPT=0x0000/0x0000 \
	XDG_DATA_HOME="$work/data" timeout "$limit" "$GODOT" --path "$root" \
	--display-driver x11 --audio-driver Dummy "${engine[@]}" ${ENGINE_ARGS:-} \
	"$scene" -- "${args[@]}" >"$work/game.log" 2>&1 &
game_pid=$!
# A tool whose script broke often never quits: give it 5 s, not the full limit.
(
	while sleep 1; do
		grep -qE "$broken" "$work/game.log" 2>/dev/null && sleep 5 && kill "$game_pid" 2>/dev/null && exit
	done
) &
watch_pid=$!
wait "$game_pid"
code=$?
game_pid=""
kill "$watch_pid" 2>/dev/null

mapfile -t images < <(find "$out" -maxdepth 1 -type f \
	\( -name '*.png' -o -name '*.webp' -o -name '*.jpg' \) ! -name sheet.png \
	-newer "$work/start" | sort -V)
if grep -qE "$broken" "$work/game.log"; then
	grep -E -A4 "$broken" "$work/game.log" | head -40 >&2
	[[ $code -eq 0 ]] && code=1
fi
if [[ $code -eq 124 ]]; then
	echo "offscreen: timed out after ${limit}s" >&2
fi
if (( ${#images[@]} == 0 )); then
	echo "offscreen: no image in $out; the end of the log:" >&2
	tail -20 "$work/game.log" >&2
	[[ $code -eq 0 ]] && code=1
else
	printf '%s\n' "${images[@]}"
	if (( sheet )); then
		montage -label '%t' "${images[@]}" -tile "$(( ${#images[@]} < 4 ? ${#images[@]} : 4 ))x" \
			-geometry '480x480>+4+4' "$out/sheet.png" && echo "$out/sheet.png" ||
			{ echo "offscreen: no contact sheet (montage failed)" >&2; code=1; }
	fi
fi
exit "$code"
