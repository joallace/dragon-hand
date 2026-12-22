#!/usr/bin/env bash
# tools/native_sim/bench.tscn in Chrome: GDScript against the C++ and Rust
# cores, all in WASM (SIM_BENCH lines). Args as for bench.tscn:
#   native/sim_bench/build.sh web
#   tools/native_sim/web_bench.sh [fighters=6 ticks=3000 ...]
#   NO_EXPORT=1 tools/native_sim/web_bench.sh ...   # reuse the last export
# The game's web export can't load a GDExtension and native/sim_bench/ is
# hidden from Godot, so this exports a copy of the project (builds/native-sim-web/,
# gitignored) with extension support on (Godot's dlink template), the
# benchmark visible and the other extensions, which have no web build, left out.
set -euo pipefail
cd "$(dirname "$0")/../.."
STAGE="$PWD/builds/native-sim-web"
if [[ -z "${NO_EXPORT:-}" ]]; then
	[[ -f native/sim_bench/bin/libsim_bench.wasm ]] || { echo "run native/sim_bench/build.sh web first"; exit 1; }
	mkdir -p "$STAGE"
	rsync -a --delete --exclude=/.git --exclude=/.claude --exclude=/.godot --exclude=/builds \
		--exclude=/tests --exclude=/docs --exclude=/native/strudel --exclude=/addons/webrtc_native \
		--exclude=/native/sim_bench/.build --exclude=/native/sim_bench/.gdignore ./ "$STAGE/"
	sed -i -e 's|^variant/extensions_support=false|variant/extensions_support=true|' -e 's|, native/\*"|"|' "$STAGE/export_presets.cfg"
	timeout 300 "${GODOT:-godot}" --headless --path "$STAGE" --import >"$STAGE.import.log" 2>&1 \
		|| { echo "import failed, see $STAGE.import.log"; exit 1; }
fi
exec "$STAGE/tools/web_tools.sh" tool=native_sim "$@"
