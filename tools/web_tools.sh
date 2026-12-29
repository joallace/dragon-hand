#!/usr/bin/env bash
# Runs a headless tool (tools/web_tools.tscn) in the web build, in Chrome,
# and prints its console lines:
#   tools/web_tools.sh tool=replay                # cross-runtime determinism:
#       plays tools/replays/*.ghr (recorded on desktop), REPLAY_HASH lines
#   tools/web_tools.sh tool=bench mode=coop humans=2 enemies=4 driver=0
#       tools/net_bench in WASM, NET_BENCH lines
#   tools/web_tools.sh tool=net_peer role=guest code=ABCDEF signal=ws://127.0.0.1:18765
#       one peer of a WebRTC match, NET_PEER lines (tools/crossplay_e2e.sh
#       runs both peers and compares them)
#   HEADLESS=0 tools/web_tools.sh tool=vfx [only=beam,fx]
#       tools/vfx_preview in WebGL, shots to builds/web-tools/shots/ (SHOTS=)
#   tools/web_tools.sh tool=music [seconds=4]
#       tools/music_check: the web music engine end to end, MUSIC_CHECK lines
#   tools/web_tools.sh tool=pads [seconds=60 setup=1]
#       tools/pad_probe: how the game reads the gamepads, PAD_PROBE lines
#   tool=native_sim: through tools/native_sim/web_bench.sh (needs a GDExtension)
#   NO_EXPORT=1 tools/web_tools.sh ...            # reuse builds/web-tools/
#   CHROME=firefox tools/web_tools.sh ...         # headless Firefox instead
# Exports the "Web Tools" preset (feature tag web_tools makes web_tools.tscn
# the main scene; tools/ and tools/replays/*.ghr included) to
# builds/web-tools/, serves it over HTTP on 127.0.0.1:$PORT (default 18000;
# localhost is a secure context) and opens it in headless Chrome with a
# throwaway profile (HEADLESS=0: a normal window on $DISPLAY). Neither tool
# renders anything, so headless Chrome's software WebGL is fine; the sim
# cost it measures is WASM GDScript on this CPU.
set -u
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
CHROME="${CHROME:-google-chrome}"
PORT="${PORT:-18000}"
LIMIT="${LIMIT:-900}"  # seconds before giving up
OUT=builds/web-tools
LOG="${LOG:-$OUT/chrome.log}"

if [[ -z "${NO_EXPORT:-}" ]]; then
	mkdir -p "$OUT"
	# DEBUG=1: a debug export (script errors and warnings reach the console).
	EXPORT_MODE=--export-release
	[[ -n "${DEBUG:-}" ]] && EXPORT_MODE=--export-debug
	timeout 300 "$GODOT" --headless "$EXPORT_MODE" "Web Tools" "$OUT/index.html" >"$OUT/export.log" 2>&1 \
		|| { echo "export failed, see $OUT/export.log"; exit 1; }
fi
# Engine command line for the page (GODOT_CONFIG.args). tool=vfx defaults to
# --fixed-fps 60: a screenshot stalls the browser for a while, and real time
# would then run the sim and the effects past what the shot was meant to catch.
ENGINE_ARGS="${ENGINE_ARGS-}"
[[ -z "$ENGINE_ARGS" && "$*" == *tool=vfx* ]] && ENGINE_ARGS="--fixed-fps 60"
# tool=stages too: TIME-driven stage shaders (water) then match between runs.
[[ -z "$ENGINE_ARGS" && "$*" == *tool=stages* ]] && ENGINE_ARGS="--fixed-fps 60"
ARGS_JSON="$(printf '%s\n' $ENGINE_ARGS | sed '/^$/d; s/.*/"&"/' | paste -sd, -)"
sed -i -E "s/\"args\":\[[^]]*\]/\"args\":[$ARGS_JSON]/" "$OUT/index.html"
QUERY="$(IFS='&'; echo "$*")"
PROFILE="$(mktemp -d)"
# Cross-origin isolation headers (COOP/COEP), so a threaded export
# (variant/thread_support) runs too; the single-threaded one ignores them.
python3 -c '
import functools, http.server, sys
class H(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        super().end_headers()
http.server.ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), functools.partial(H, directory=sys.argv[2])).serve_forever()
' "$PORT" "$OUT" >"$OUT/serve.log" 2>&1 &
SRV=$!
trap 'kill "$SRV" 2>/dev/null; pkill -f "user-data-dir=$PROFILE" 2>/dev/null; sleep 1; rm -rf "$PROFILE"' EXIT
sleep 1
if [[ "$(basename "$CHROME")" == firefox* ]]; then
	# Firefox: page console to stdout, audio allowed without a click.
	cat >"$PROFILE/user.js" <<'PREFS'
user_pref("devtools.console.stdout.content", true);
user_pref("media.autoplay.default", 0);
user_pref("media.autoplay.blocking_policy", 0);
PREFS
	HEADLESS_ARGS=(--headless)
	[[ "${HEADLESS:-1}" == "0" ]] && HEADLESS_ARGS=()
	"$CHROME" "${HEADLESS_ARGS[@]}" --no-remote --profile "$PROFILE" \
		"http://127.0.0.1:$PORT/index.html?$QUERY" >"$LOG" 2>&1 &
	trap 'kill "$SRV" 2>/dev/null; pkill -f -- "--profile $PROFILE" 2>/dev/null; sleep 1; rm -rf "$PROFILE"' EXIT
else
	HEADLESS_ARGS=(--headless=new --use-angle=swiftshader --enable-unsafe-swiftshader --autoplay-policy=no-user-gesture-required)
	[[ "${HEADLESS:-1}" == "0" ]] && HEADLESS_ARGS=()
	"$CHROME" "${HEADLESS_ARGS[@]}" --user-data-dir="$PROFILE" --no-first-run --no-default-browser-check \
		--disable-background-timer-throttling --disable-renderer-backgrounding \
		--enable-logging=stderr --v=0 --window-size=1280,720 \
		"http://127.0.0.1:$PORT/index.html?$QUERY" >"$LOG" 2>&1 &
fi
DONE_RE='(REPLAY_HASH|NET_BENCH|NET_PEER|MUSIC_CHECK|VFX_PREVIEW|PAD_PROBE|STAGE_SHOTS|SIM_BENCH) DONE|WEB_TOOLS unknown'
for _ in $(seq "$LIMIT"); do
	grep -qE "$DONE_RE" "$LOG" && break
	sleep 1
done
# net_peer keeps feeding the far peer for a few seconds after DONE.
[[ "$*" == *tool=net_peer* ]] && sleep 5
grep -oE '(WEB_TOOLS|REPLAY_HASH|NET_BENCH|NET_PEER|MUSIC_CHECK|VFX_PREVIEW|PAD_PROBE|STAGE_SHOTS|SIM_BENCH|SHADER ERROR|SCRIPT ERROR|ERROR:).*' "$LOG" | sed 's/", source: .*//; s/"$//'
# tool=vfx: each VFX_SHOT <name> <base64 jpeg> line -> $SHOTS/<name>.jpg.
SHOTS="${SHOTS:-$OUT/shots}"
if grep -q "VFX_SHOT " "$LOG"; then
	mkdir -p "$SHOTS"
	grep -oE 'VFX_SHOT [^ ]+ [A-Za-z0-9+/=]+' "$LOG" | while read -r _ name data; do
		echo "$data" | base64 -d >"$SHOTS/$name.jpg"
	done
	echo "VFX_SHOT $(ls "$SHOTS" | wc -l) shots in $SHOTS"
fi
# tool=stages: each STAGE_SHOT <name> <base64 png> line -> $SHOTS/<name>.png.
if grep -q "STAGE_SHOT " "$LOG"; then
	mkdir -p "$SHOTS"
	grep -oE 'STAGE_SHOT [^ ]+ [A-Za-z0-9+/=]+' "$LOG" | while read -r _ name data; do
		echo "$data" | base64 -d >"$SHOTS/$name.png"
	done
	echo "STAGE_SHOT $(ls "$SHOTS"/*.png | wc -l) shots in $SHOTS"
fi
grep -q "REPLAY_HASH DONE MISMATCH\|NET_BENCH DONE FAIL\|NET_PEER DONE FAIL\|MUSIC_CHECK DONE FAIL\|SIM_BENCH DONE FAIL" "$LOG" && exit 1
grep -qE "$DONE_RE" "$LOG" || { echo "no DONE line within ${LIMIT}s, see $LOG"; exit 1; }
exit 0
