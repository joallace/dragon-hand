#!/usr/bin/env bash
# One-time setup of the music pipeline's analysis tools (outside the repo):
# a Python 3.11 venv (essentia-tensorflow has no 3.14 wheels) and the
# Essentia models the mood judge uses. Needs `uv` (https://docs.astral.sh/uv/).
#   tools/music/setup.sh
set -euo pipefail
VENV="${MUSIC_VENV:-$HOME/.local/share/dragon-hand-music}"
MODELS="${MUSIC_MODELS:-$VENV/models}"
UV="$(command -v uv || echo "$HOME/.local/bin/uv")"
"$UV" venv --allow-existing --python 3.11 "$VENV"
VIRTUAL_ENV="$VENV" "$UV" pip install numpy scipy librosa pyloudnorm music21 mido matplotlib soundfile \
	essentia-tensorflow
mkdir -p "$MODELS"
BASE=https://essentia.upf.edu/models
for model in \
	feature-extractors/discogs-effnet/discogs-effnet-bs64-1 \
	feature-extractors/musicnn/msd-musicnn-1 \
	classification-heads/mood_aggressive/mood_aggressive-discogs-effnet-1 \
	classification-heads/mood_happy/mood_happy-discogs-effnet-1 \
	classification-heads/mood_party/mood_party-discogs-effnet-1 \
	classification-heads/mood_relaxed/mood_relaxed-discogs-effnet-1 \
	classification-heads/mood_sad/mood_sad-discogs-effnet-1 \
	classification-heads/emomusic/emomusic-msd-musicnn-2; do
	for ext in pb json; do
		file="$MODELS/$(basename "$model").$ext"
		[[ -s "$file" ]] || curl -sfL -o "$file" "$BASE/$model.$ext"
	done
done
echo "music pipeline ready: $VENV (models in $MODELS)"
