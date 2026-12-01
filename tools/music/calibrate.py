#!/usr/bin/env python3
"""Turns reference tracks into targets for docs/music/style.md.

    tools/music/py tools/music/calibrate.py ~/music_refs [--seconds 60]

Expects one folder per group (e.g. ~/music_refs/fight, ~/music_refs/platformer)
of audio files (anything ffmpeg reads). Each track's first --seconds (after
--skip) is analysed with analyze.py's measurements and the mood models; the
script prints each group's mean / min / max per metric and a suggested
threshold halfway between the groups. Reference audio stays outside the
repo: only the numbers go into the style guide. The tracks are measured,
never copied.
"""
import argparse
import os
import subprocess
import sys
import tempfile

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import analyze  # noqa: E402

AUDIO = (".mp3", ".ogg", ".flac", ".wav", ".m4a", ".opus")
METRICS = [("lufs",), ("crest_db",), ("centroid_hz",), ("onsets_per_second",), ("minor_minus_major",),
           ("arc_range_db",), ("bands", "sub"), ("bands", "bass"), ("bands", "presence"),
           ("mood", "aggressive"), ("mood", "happy"), ("mood", "party"), ("mood", "relaxed"),
           ("mood", "arousal"), ("mood", "valence")]


def measure(path, seconds, skip):
    with tempfile.TemporaryDirectory() as tmp:
        wav = os.path.join(tmp, "clip.wav")
        subprocess.run(["ffmpeg", "-v", "error", "-ss", str(skip), "-t", str(seconds), "-i", path,
                        "-ac", "2", "-ar", "44100", wav], check=True)
        result, _ = analyze.signal_features(wav, 0.0, 4)
        result["mood"] = analyze.mood_features(wav)
    return result


def pick(result, key):
    value = result
    for k in key:
        value = value[k]
    return float(value)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("root")
    parser.add_argument("--seconds", type=float, default=60.0)
    parser.add_argument("--skip", type=float, default=15.0, help="seconds skipped (intros)")
    args = parser.parse_args()
    groups = {}
    for group in sorted(os.listdir(args.root)):
        folder = os.path.join(args.root, group)
        if not os.path.isdir(folder):
            continue
        tracks = [os.path.join(folder, f) for f in sorted(os.listdir(folder)) if f.lower().endswith(AUDIO)]
        groups[group] = []
        for track in tracks:
            print(f"measuring {group}/{os.path.basename(track)}", file=sys.stderr)
            groups[group].append(measure(track, args.seconds, args.skip))
    names = list(groups)
    print("metric".ljust(22) + "".join(f"{g} mean (min..max)".ljust(30) for g in names) + "midpoint")
    for key in METRICS:
        cells, means = [], []
        for g in names:
            values = np.array([pick(r, key) for r in groups[g]]) if groups[g] else np.array([np.nan])
            means.append(float(np.mean(values)))
            cells.append(f"{np.mean(values):.3f} ({np.min(values):.2f}..{np.max(values):.2f})".ljust(30))
        mid = f"{np.mean(means):.3f}" if len(means) == 2 else ""
        print(".".join(key).ljust(22) + "".join(cells) + mid)


if __name__ == "__main__":
    main()
