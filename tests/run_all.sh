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

timeout 180 "$GODOT" --headless --import >/dev/null 2>&1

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
