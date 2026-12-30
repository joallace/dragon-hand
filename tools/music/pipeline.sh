#!/usr/bin/env bash
# One take of a song through the music pipeline (docs/music/pipeline.md):
# renders it with the game's synth (+ note events), through a scripted match
# (the match story: how it reacts to the game), a story boss's entrance and
# fight if it has a boss section (boss_story.json), and with rustel as a
# reference, measures both, checks the harmony, and rebuilds the listening
# page builds/music_preview/index.html.
#   tools/music/pipeline.sh <song> [take-label]     # song = data/music/<song>.strudel or a path
# Env: SECONDS_LONG (default: one LOOP_BARS=32 loop at the song's tempo), LAYERS=1 (also each $: block alone),
#      ABLATE=1 (the mix without each block, and how the moods move: slow,
#      about 40 s per block), NO_REF=1 (skip rustel), NO_MOOD=1 (skip the
#      mood models), NO_STORY=1 (skip the match story), STORY (default
#      tools/music/match_story.json), GODOT, RUSTEL.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GODOT="${GODOT:-godot}"
RUSTEL="${RUSTEL:-$(command -v rustel || echo "$HOME/.rustel/bin/rustel")}"
SONG="$1"
[[ -f "$SONG" ]] || SONG="$ROOT/data/music/$1.strudel"
# Default length: one whole loop (LOOP_BARS cycles, from the song's setcpm /
# setcps), so the analysis reaches A'; 48 s when the tempo can't be read.
LENGTH="${SECONDS_LONG:-$(python3 - "$SONG" "${LOOP_BARS:-32}" <<'PY'
import re, sys
text, bars = open(sys.argv[1]).read(), float(sys.argv[2])
m = re.search(r"^\s*setcp([ms])\(([\d\s.+\-*/()]+)\)", text, re.M)
if not m:
    print(48)
else:
    rate = eval(m.group(2), {"__builtins__": {}})  # arithmetic only (regex above)
    print(round(bars * 60.0 / rate if m.group(1) == "m" else bars / rate, 2))
PY
)}"
NAME="$(basename "$SONG" .strudel)"
TAKE="${2:-$(date +%m%d-%H%M)}"
OUT="$ROOT/builds/music_preview/$NAME/$TAKE"
mkdir -p "$OUT"
cp "$SONG" "$OUT/song.strudel"
cd "$ROOT"

render() {  # <song file> <wav> [extra args]
	local song="$1" wav="$2"
	shift 2
	timeout 600 "$GODOT" --headless res://tools/music_render.tscn -- "song=$song" "seconds=$LENGTH" "out=$wav" "$@" 2>&1 \
		| grep '^MUSIC_RENDER' || true
}

echo "== $NAME / $TAKE: rendering"
render "$OUT/song.strudel" "$OUT/ours.wav" "events=$OUT/ours.events.json" | tee "$OUT/render.txt"
[[ -s "$OUT/ours.wav" ]] || { echo "render failed"; exit 1; }
CPS="$(tools/music/py -c "import json,sys; print(json.load(open(sys.argv[1]))['cps'])" "$OUT/ours.events.json")"

if [[ "${NO_STORY:-0}" != 1 ]]; then
	echo "== match story"
	timeout 600 "$GODOT" --headless res://tools/music_render.tscn -- "song=$OUT/song.strudel" \
		"story=${STORY:-$ROOT/tools/music/match_story.json}" "out=$OUT/story.wav" "marks=$OUT/story.marks.json" 2>&1 \
		| grep '^MUSIC_RENDER' | grep -v ' layer ' || true
	if grep -q 'cue("boss"' "$SONG"; then
		echo "== boss story"
		timeout 600 "$GODOT" --headless res://tools/music_render.tscn -- "song=$OUT/song.strudel" \
			"story=$ROOT/tools/music/boss_story.json" "out=$OUT/boss.wav" "marks=$OUT/boss.marks.json" 2>&1 \
			| grep '^MUSIC_RENDER' | grep -v ' layer ' || true
	fi
fi

if [[ "${NO_REF:-0}" != 1 && -x "$RUSTEL" ]]; then
	# rustel leaves session files next to the score: give it its own copy,
	# under the game hooks as "nothing happening" (rustel doesn't have them).
	mkdir -p "$OUT/rustel"
	cat "$ROOT/tools/music/strudel_prelude.js" "$SONG" >"$OUT/rustel/song.strudel"
	timeout 600 "$RUSTEL" export "$OUT/rustel/song.strudel" -o "$OUT/ref.wav" --duration "${LENGTH}s" >/dev/null 2>&1 \
		|| echo "rustel reference failed (continuing without it)"
fi

count="$(grep -c -E '^\s*_?\$:' "$SONG" || true)"
if [[ "${LAYERS:-0}" == 1 ]]; then
	mkdir -p "$OUT/layers"
	for ((n = 1; n <= count; n++)); do
		render "$OUT/song.strudel" "$OUT/layers/$(printf '%02d' "$n").wav" "solo=$n" | grep 'seconds=' \
			| sed "s/^/layer $n: /"
	done
fi

echo "== analysis"
WAVS=("$OUT/ours.wav")
LABELS="ours"
if [[ -s "$OUT/ref.wav" ]]; then
	WAVS+=("$OUT/ref.wav")
	LABELS="ours,ref"
fi
MOOD_FLAG=()
[[ "${NO_MOOD:-0}" == 1 ]] && MOOD_FLAG=(--no-mood)
tools/music/py tools/music/analyze.py "${WAVS[@]}" --labels "$LABELS" --cps "$CPS" --out "$OUT" "${MOOD_FLAG[@]}" 2>/dev/null \
	| tee "$OUT/analysis.txt"
echo "== harmony"
tools/music/py tools/music/harmony.py "$OUT/ours.events.json" | tee "$OUT/harmony.txt"

if [[ "${ABLATE:-0}" == 1 && "${NO_MOOD:-0}" != 1 ]]; then
	echo "== ablation (mood change without each layer)"
	mkdir -p "$OUT/muted"
	for ((n = 1; n <= count; n++)); do
		render "$OUT/song.strudel" "$OUT/muted/$(printf '%02d' "$n").wav" "mute=$n" >/dev/null
	done
	tools/music/py tools/music/ablate.py "$OUT" 2>/dev/null | tee "$OUT/ablation.txt"
fi
tools/music/py tools/music/preview.py "$ROOT/builds/music_preview"
