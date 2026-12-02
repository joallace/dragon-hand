#!/usr/bin/env python3
"""Which layer makes a song feel the way the mood models say?

    tools/music/py tools/music/ablate.py <take dir>

Reads <take>/ours.json (the full mix's moods, from analyze.py) and
<take>/muted/NN.wav (the mix with `$:` block NN muted, rendered by
pipeline.sh ABLATE=1), and prints how each mood moves without each layer.
A big drop in "happy" when a layer is gone means that layer carries the
cheer (on Eiffel Tower it was the handclap backbeat); a drop in
"aggressive" means it carries the bite (the bass ostinato).
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import analyze  # noqa: E402

KEYS = ["aggressive", "happy", "party", "relaxed", "arousal"]


def main():
    take = sys.argv[1]
    with open(os.path.join(take, "ours.json")) as f:
        full = json.load(f)["mood"]
    layers = {}
    for line in open(os.path.join(take, "render.txt")):
        if line.startswith("MUSIC_RENDER layer "):
            number, text = line[len("MUSIC_RENDER layer "):].split(":", 1)
            layers[int(number)] = text.strip()
    muted_dir = os.path.join(take, "muted")
    print("without layer".ljust(16) + "".join(k.ljust(12) for k in KEYS) + "top style")
    print("(full mix)".ljust(16) + "".join(f"{full[k]:.2f}".ljust(12) for k in KEYS) + full["styles"][0][0])
    for name in sorted(os.listdir(muted_dir)):
        if not name.endswith(".wav"):
            continue
        n = int(name[:-4])
        mood = analyze.mood_features(os.path.join(muted_dir, name))
        cells = "".join(f"{mood[k] - full[k]:+.2f}".ljust(12) for k in KEYS)
        print(f"{n:02d}".ljust(16) + cells + mood["styles"][0][0])
    print()
    for n, text in sorted(layers.items()):
        print(f"{n:02d}: {text}")


if __name__ == "__main__":
    main()
