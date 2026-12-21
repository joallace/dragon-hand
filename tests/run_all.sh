#!/usr/bin/env bash
# Runs every headless test scene in tests/ and fails if any exits non-zero or
# prints a SCRIPT ERROR. Tests are scenes (not --script) so autoloads exist.
#   tests/run_all.sh                     # all tests, one process per core
#   tests/run_all.sh combat_test         # name filter
#   tests/run_all.sh -j 1                # serially (JOBS=1 works too)
#   GODOT=/path/to/godot tests/run_all.sh
#   TEST_TIMEOUT=600 tests/run_all.sh    # per-test limit in s (default 300)
# Tests run in parallel, each with its own user:// (a private XDG_DATA_HOME),
# so they can't clobber each other's files or read the user's settings.
# Slowest first, from the durations of the last run (.godot/test_times).
set -u
GODOT="${GODOT:-godot}"
JOBS="${JOBS:-$(nproc 2>/dev/null || echo 4)}"
filter=""
while [[ $# -gt 0 ]]; do
	case "$1" in
		-j) JOBS="$2"; shift 2 ;;
		-j*) JOBS="${1#-j}"; shift ;;
		*) filter="$1"; shift ;;
	esac
done
cd "$(dirname "$0")/.."

# Real gamepads plugged into the machine are hidden from the tests.
export SDL_GAMECONTROLLER_IGNORE_DEVICES_EXCEPT=0x0000/0x0000

# Import (~5 s even when there is nothing to do) only when something it reads
# changed since the last one here: the set of files, an asset, the engine, or
# a script's / resource's class or uid line. Script bodies don't count.
import_state() {
	stat -Lc '%n %Y %s' "$(command -v "$GODOT")"
	find . \( -path ./.git -o -path ./.godot -o -path ./builds -o -path ./.claude \) -prune -o -type f \
		\( -name '*.gd' -o -name '*.tres' -o -name '*.tscn' -o -name '*.md' -o -name '*.sh' -o -name '*.py' \) -print \
		-o -type f -printf '%p %T@ %s\n' | LC_ALL=C sort
	grep -rE '^(class_name|extends|@tool|@icon|@abstract|\[gd_)' --include='*.gd' --include='*.tres' --include='*.tscn' \
		--exclude-dir=.git --exclude-dir=.godot --exclude-dir=builds --exclude-dir=.claude . | LC_ALL=C sort
}
# What the last import left: a manual import or the editor may redo it since.
import_cache() { cat .godot/global_script_class_cache.cfg .godot/uid_cache.bin 2>/dev/null | sha256sum; }
import_file=".godot/run_all_import"
state="$(import_state | sha256sum)"
if [[ "$state $(import_cache)" != "$(cat "$import_file" 2>/dev/null)" ]]; then
	rm -f "$import_file"
	# The state from before it: a file edited meanwhile is imported next time.
	timeout 180 "$GODOT" --headless --import >/dev/null 2>&1 && echo "$state $(import_cache)" >"$import_file"
fi

work="$(mktemp -d "${TMPDIR:-/tmp}/run_all.XXXXXX")"
# Ctrl-C / abort: stop the running tests (background jobs ignore SIGINT, so
# each run_one is TERMed and passes it on to its timeout/godot), then clean up.
cleanup() {
	local pids
	pids="$(jobs -p)"
	[[ -n "$pids" ]] && kill $pids 2>/dev/null
	wait
	rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
times_file=".godot/test_times"

# One test: output to $work/<name>.out, "<exit> <ms>" to $work/<name>.res.
run_one() {
	local name="$1" start code tpid
	mkdir -p "$work/$name.data"
	start=$EPOCHREALTIME
	XDG_DATA_HOME="$work/$name.data" timeout "${TEST_TIMEOUT:-300}" "$GODOT" --headless \
		"res://tests/$name.tscn" >"$work/$name.out" 2>&1 &
	tpid=$!
	trap 'kill $tpid 2>/dev/null; exit 143' TERM
	wait $tpid
	code=$?
	local ms=$(( (${EPOCHREALTIME/[.,]/} - ${start/[.,]/}) / 1000 ))
	echo "$code $ms" >"$work/$name.res"
}

# Verdict for a finished test; prints PASS/FAIL, returns 1 on failure.
report() {
	local name="$1" code ms out
	read -r code ms <"$work/$name.res"
	out="$(grep -vi adwaita "$work/$name.out")"
	if [[ $code -ne 0 ]] || grep -qE "SCRIPT ERROR|^FAIL|[^_]FAIL\b" <<<"$out"; then
		local why="exit $code"
		[[ $code -eq 124 ]] && why="timed out after ${TEST_TIMEOUT:-300}s"
		printf 'FAIL %s (%s, %d.%ds)\n' "$name" "$why" $((ms / 1000)) $((ms % 1000 / 100))
		echo "$out" | grep -E "SCRIPT ERROR|FAIL|at: " | head -30 >"$work/$name.fail"
		return 1
	fi
	printf 'PASS %s (%d.%ds)\n' "$name" $((ms / 1000)) $((ms % 1000 / 100))
}

# Pick tests, longest known duration first (unknown ones lead: could be slow).
declare -A prev=()
if [[ -f "$times_file" ]]; then
	while read -r ms name; do prev[$name]=$ms; done <"$times_file"
fi
names=()
for scene in tests/*.tscn; do
	name="$(basename "$scene" .tscn)"
	[[ -n "$filter" && "$name" != *"$filter"* ]] && continue
	names+=("${prev[$name]:-999999} $name")
done
if (( ${#names[@]} == 0 )); then
	echo "no tests match '$filter'"
	exit 0
fi
mapfile -t names < <(printf '%s\n' "${names[@]}" | sort -rn | cut -d' ' -f2)

t0=$EPOCHREALTIME
fail=0
declare -A pid_name=()
for name in "${names[@]}"; do
	while (( ${#pid_name[@]} >= JOBS )); do
		wait -n -p done_pid
		report "${pid_name[$done_pid]}" || fail=1
		unset "pid_name[$done_pid]"
	done
	run_one "$name" &
	pid_name[$!]="$name"
done
while (( ${#pid_name[@]} > 0 )); do
	wait -n -p done_pid
	report "${pid_name[$done_pid]}" || fail=1
	unset "pid_name[$done_pid]"
done
total_ms=$(( (${EPOCHREALTIME/[.,]/} - ${t0/[.,]/}) / 1000 ))

# Remember durations (keeping entries for tests the filter skipped).
for name in "${names[@]}"; do
	read -r _ ms <"$work/$name.res" && prev[$name]=$ms
done
for name in "${!prev[@]}"; do echo "${prev[$name]} $name"; done | sort -rn >"$times_file"

for name in "${names[@]}"; do
	[[ -f "$work/$name.fail" ]] || continue
	echo
	echo "--- FAIL $name"
	cat "$work/$name.fail"
done
printf '\n%d tests, %d jobs, %d.%ds\n' "${#names[@]}" "$JOBS" $((total_ms / 1000)) $((total_ms % 1000 / 100))
exit $fail
