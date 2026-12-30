#!/usr/bin/env python3
"""Harmony report from the notes a song schedules (no audio needed).

    tools/music/py tools/music/harmony.py events.json [--beats 4] [--max 20]

events.json comes from tools/music_render.tscn `events=`. For every strong
beat (1 and 3 of each bar) it lists pitched notes sounding together whose
interval is a minor second / major ninth or a major seventh (pitch classes
1 or 11 apart). Some are wanted (a Phrygian rub, a cluster stab): the report says where, the
composer decides. Also prints the pitch-class histogram, the bass notes per
bar and how much of the song is chromatic outside its top seven pitch
classes.
"""
import argparse
import json
from collections import Counter, defaultdict

NOTE_NAMES = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]
DRUM_SOURCES = range(16, 32)  # synth.h: SYN_SRC_BD .. before SYN_SRC_SAMPLE
NOISE_SOURCES = {4, 5, 6}  # synth.h: SYN_SRC_WHITE, PINK, BROWN (unpitched)
CLASH_CLASSES = {1, 11}
STRONG_BEATS = (0, 2)  # of 4 per bar
ONSET_TOLERANCE = 0.02  # seconds
BASS_MIDI = 52  # E3: lower notes count as the bass line
MIN_GAIN = 0.01


def name(midi):
    m = int(round(midi))
    return f"{NOTE_NAMES[m % 12]}{m // 12 - 1}"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("events")
    parser.add_argument("--beats", type=int, default=4, help="beats per bar (cycle)")
    parser.add_argument("--max", type=int, default=20, help="clashes to list")
    args = parser.parse_args()
    with open(args.events) as f:
        data = json.load(f)
    cps = float(data["cps"])
    notes = [e for e in data["events"]
             if e["src"] not in DRUM_SOURCES and e["src"] not in NOISE_SOURCES and e["midi"] > 0 and e["gain"] >= MIN_GAIN]
    if not notes:
        print("no pitched notes")
        return
    bar = 1.0 / cps
    end = max(n["t"] + n["dur"] for n in notes)
    clashes = []
    beat = bar / args.beats
    t = 0.0
    while t < end:
        index = int(round(t / beat))
        if index % args.beats in STRONG_BEATS:
            sounding = [n for n in notes if n["t"] - ONSET_TOLERANCE <= t < n["t"] + n["dur"]]
            fresh = [n for n in sounding if abs(n["t"] - t) <= ONSET_TOLERANCE]
            for a in fresh:
                for b in sounding:
                    if b is a or (b in fresh and id(b) < id(a)):
                        continue
                    if round(a["midi"]) % 12 == round(b["midi"]) % 12:
                        continue
                    if (round(a["midi"]) - round(b["midi"])) % 12 in CLASH_CLASSES:
                        low, high = sorted((a["midi"], b["midi"]))
                        clashes.append((t, index // args.beats + 1, index % args.beats + 1, name(low), name(high)))
        t = (index + 1) * beat
    histogram = Counter()
    for n in notes:
        histogram[int(round(n["midi"])) % 12] += n["dur"]
    total = sum(histogram.values()) or 1.0
    ranked = sorted(histogram.items(), key=lambda kv: -kv[1])
    outside = sum(w for _, w in ranked[7:]) / total
    bass = defaultdict(list)
    for n in sorted(notes, key=lambda n: n["t"]):
        if n["midi"] < BASS_MIDI:
            bass[int(n["t"] / bar) + 1].append(name(n["midi"]))

    print(f"tempo {cps * 60 * args.beats:.0f} BPM, {int(end / bar + 0.999)} bars, {len(notes)} pitched notes")
    print("pitch classes (share of note time): " + ", ".join(
        f"{NOTE_NAMES[pc]} {w / total:.0%}" for pc, w in ranked))
    print(f"outside the top seven: {outside:.1%}")
    per_beat = defaultdict(set)
    for t, b, beat_no, low, high in clashes:
        per_beat[(t, b, beat_no)].add(f"{low}/{high}")
    print(f"strong beats with a min 2nd / maj 7th: {len(per_beat)} (of {int(end / beat / 2)})")
    for (t, b, beat_no), pairs in sorted(per_beat.items())[:args.max]:
        print(f"  bar {b} beat {beat_no} ({t:.2f}s): {', '.join(sorted(pairs))}")
    print("bass per bar: " + " | ".join(f"{b}: {' '.join(v[:6])}" for b, v in list(bass.items())[:16]))


if __name__ == "__main__":
    main()
