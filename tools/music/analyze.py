#!/usr/bin/env python3
"""Measures a rendered song so a model can judge it without ears.

    tools/music/py tools/music/analyze.py song.wav [more.wav ...]
        [--labels a,b] [--cps 0.6] [--bars-per-section 4] [--out dir] [--no-mood]

For each WAV: loudness (LUFS), peak, crest, stereo width, energy per band,
brightness, onset rate, tempo, key / mode (Krumhansl profiles on the
harmonic part), a loudness arc per section, and (unless --no-mood) the
Essentia models: mood heads (aggressive, happy, party, relaxed, sad),
arousal / valence (emomusic) and the top Discogs styles. Writes
<out>/<name>.json and <name>.png (mel spectrogram, chroma, arc) and prints
one table, side by side when given several files.

The thresholds that call a song "fight" or "platformer" live in
docs/music/style.md (calibrated on references); this script only measures.
Runs in the pipeline venv (tools/music/py); models in $MUSIC_MODELS or
~/.local/share/dragon-hand-music/models.
"""
import argparse
import json
import os
import sys

import numpy as np

MODELS = os.environ.get("MUSIC_MODELS", os.path.expanduser("~/.local/share/dragon-hand-music/models"))
ANALYSIS_RATE = 22050
MOOD_RATE = 16000
BANDS = [("sub", 20, 60), ("bass", 60, 250), ("lowmid", 250, 2000), ("presence", 2000, 6000), ("air", 6000, 16000)]
MOODS = ["aggressive", "happy", "party", "relaxed", "sad"]
EMOMUSIC_SCALE = (1.0, 9.0)  # DEAM / emoMusic annotations run 1..9
TOP_STYLES = 6
NOTE_NAMES = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]
# Krumhansl-Kessler key profiles.
MAJOR = np.array([6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88])
MINOR = np.array([6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17])


def db(x, floor=1e-9):
    return float(20.0 * np.log10(max(float(x), floor)))


def key_estimate(chroma_mean):
    best = []
    for mode, profile in (("major", MAJOR), ("minor", MINOR)):
        for tonic in range(12):
            r = float(np.corrcoef(chroma_mean, np.roll(profile, tonic))[0, 1])
            best.append((r, NOTE_NAMES[tonic], mode))
    best.sort(reverse=True)
    top_major = max(r for r, _, m in best if m == "major")
    top_minor = max(r for r, _, m in best if m == "minor")
    return {"key": f"{best[0][1]} {best[0][2]}", "key_confidence": round(best[0][0], 3),
            "minor_minus_major": round(top_minor - top_major, 3)}


def signal_features(path, cps, bars_per_section):
    import librosa
    import pyloudnorm
    import soundfile

    stereo, rate = soundfile.read(path, always_2d=True)
    stereo = stereo.astype(np.float64)
    meter = pyloudnorm.Meter(rate)
    lufs = float(meter.integrated_loudness(stereo))
    peak = float(np.max(np.abs(stereo)))
    rms = float(np.sqrt(np.mean(stereo ** 2)))
    left, right = stereo[:, 0], stereo[:, 1] if stereo.shape[1] > 1 else stereo[:, 0]
    mid, side = (left + right) / 2, (left - right) / 2
    width = float(np.sqrt(np.mean(side ** 2)) / max(np.sqrt(np.mean(mid ** 2)), 1e-9))

    y = librosa.resample(mid, orig_sr=rate, target_sr=ANALYSIS_RATE)
    spectrum = np.abs(librosa.stft(y, n_fft=4096, hop_length=1024)) ** 2
    freqs = librosa.fft_frequencies(sr=ANALYSIS_RATE, n_fft=4096)
    total = float(spectrum.sum()) or 1.0
    bands = {name: round(float(spectrum[(freqs >= lo) & (freqs < hi)].sum()) / total, 4) for name, lo, hi in BANDS}
    centroid = float(np.mean(librosa.feature.spectral_centroid(y=y, sr=ANALYSIS_RATE)))

    onsets = librosa.onset.onset_detect(y=y, sr=ANALYSIS_RATE, units="time")
    seconds = len(y) / ANALYSIS_RATE
    tempo = float(np.atleast_1d(librosa.beat.beat_track(y=y, sr=ANALYSIS_RATE)[0])[0])
    harmonic = librosa.effects.harmonic(y)
    chroma = librosa.feature.chroma_cqt(y=harmonic, sr=ANALYSIS_RATE)
    key = key_estimate(chroma.mean(axis=1))

    # Loudness per section (bars_per_section cycles), from the song's tempo when known.
    section = bars_per_section / cps if cps else bars_per_section * 4 * 60.0 / max(tempo, 1.0)
    hop = int(section * rate)
    arc = []
    for start in range(0, len(mid) - hop // 2, hop):
        chunk = stereo[start:start + hop]
        arc.append(round(db(np.sqrt(np.mean(chunk ** 2))), 1))
    return {
        "seconds": round(seconds, 1),
        "lufs": round(lufs, 1),
        "peak_db": round(db(peak), 1),
        "crest_db": round(db(peak) - db(rms), 1),
        "stereo_width": round(width, 3),
        "bands": bands,
        "centroid_hz": round(centroid),
        "onsets_per_second": round(len(onsets) / seconds, 2),
        "tempo_bpm": round(tempo, 1),
        **key,
        "section_seconds": round(section, 2),
        "arc_db": arc,
        "arc_range_db": round(max(arc) - min(arc), 1) if arc else 0.0,
    }, (y, chroma)


def _classes(name):
    with open(os.path.join(MODELS, name + ".json")) as f:
        return json.load(f)["classes"]


def mood_features(path):
    import essentia
    import essentia.standard as es

    essentia.log.infoActive = False
    essentia.log.warningActive = False
    audio = es.MonoLoader(filename=path, sampleRate=MOOD_RATE, resampleQuality=4)()
    effnet = os.path.join(MODELS, "discogs-effnet-bs64-1.pb")
    embeddings = es.TensorflowPredictEffnetDiscogs(graphFilename=effnet, output="PartitionedCall:1")(audio)
    styles = es.TensorflowPredictEffnetDiscogs(graphFilename=effnet, output="PartitionedCall:0")(audio).mean(axis=0)
    out = {}
    for mood in MOODS:
        name = f"mood_{mood}-discogs-effnet-1"
        head = es.TensorflowPredict2D(graphFilename=os.path.join(MODELS, name + ".pb"), output="model/Softmax")
        prediction = head(embeddings).mean(axis=0)
        out[mood] = round(float(prediction[_classes(name).index(mood)]), 3)
    musicnn = es.TensorflowPredictMusiCNN(graphFilename=os.path.join(MODELS, "msd-musicnn-1.pb"),
                                          output="model/dense/BiasAdd")(audio)
    emo = es.TensorflowPredict2D(graphFilename=os.path.join(MODELS, "emomusic-msd-musicnn-2.pb"),
                                 output="model/Identity")(musicnn).mean(axis=0)
    lo, hi = EMOMUSIC_SCALE
    out["valence"] = round((float(emo[0]) - lo) / (hi - lo), 3)
    out["arousal"] = round((float(emo[1]) - lo) / (hi - lo), 3)
    labels = _classes("discogs-effnet-bs64-1")
    order = np.argsort(styles)[::-1][:TOP_STYLES]
    out["styles"] = [[labels[i], round(float(styles[i]), 3)] for i in order]
    return out


def plot(path_png, title, y, chroma, arc):
    import librosa
    import librosa.display
    import matplotlib

    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    fig, axes = plt.subplots(3, 1, figsize=(12, 9), gridspec_kw={"height_ratios": [3, 1.4, 1]})
    mel = librosa.power_to_db(librosa.feature.melspectrogram(y=y, sr=ANALYSIS_RATE, n_mels=128), ref=np.max, top_db=70)
    librosa.display.specshow(mel, sr=ANALYSIS_RATE, x_axis="time", y_axis="mel", ax=axes[0], cmap="magma")
    axes[0].set_title(title + ": mel spectrogram (70 dB range)")
    librosa.display.specshow(chroma, sr=ANALYSIS_RATE, x_axis="time", y_axis="chroma", ax=axes[1], cmap="viridis")
    axes[1].set_title("chroma (harmonic part)")
    axes[2].plot(range(1, len(arc) + 1), arc, marker="o")
    axes[2].set_title("loudness per section (dB RMS)")
    axes[2].set_xlabel("section")
    axes[2].grid(alpha=0.3)
    fig.tight_layout()
    fig.savefig(path_png, dpi=80)
    plt.close(fig)


def table(results, labels):
    rows = [("LUFS", "lufs"), ("peak dB", "peak_db"), ("crest dB", "crest_db"), ("width", "stereo_width"),
            ("centroid Hz", "centroid_hz"), ("onsets/s", "onsets_per_second"), ("tempo", "tempo_bpm"),
            ("key", "key"), ("minor-major", "minor_minus_major"), ("arc range dB", "arc_range_db")]
    rows += [(f"band {name}", ("bands", name)) for name, _, _ in BANDS]
    rows += [(m, ("mood", m)) for m in MOODS + ["arousal", "valence"]]
    width = max(14, *(len(label) + 2 for label in labels))
    print("metric".ljust(16) + "".join(label.ljust(width) for label in labels))
    for name, key in rows:
        cells = []
        for r in results:
            value = r.get(key[0], {}).get(key[1], "-") if isinstance(key, tuple) else r.get(key, "-")
            cells.append(str(value).ljust(width))
        print(name.ljust(16) + "".join(cells))
    for label, r in zip(labels, results):
        if "mood" in r:
            print(f"styles {label}: " + ", ".join(f"{s} {p}" for s, p in r["mood"]["styles"]))
        print(f"arc {label}: {r['arc_db']}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("wavs", nargs="+")
    parser.add_argument("--labels", default="")
    parser.add_argument("--cps", type=float, default=0.0, help="song cycles per second (bars)")
    parser.add_argument("--bars-per-section", type=int, default=4)
    parser.add_argument("--out", default="")
    parser.add_argument("--no-mood", action="store_true")
    args = parser.parse_args()
    labels = args.labels.split(",") if args.labels else [os.path.splitext(os.path.basename(w))[0] for w in args.wavs]
    results = []
    for wav, label in zip(args.wavs, labels):
        result, (y, chroma) = signal_features(wav, args.cps, args.bars_per_section)
        if not args.no_mood:
            result["mood"] = mood_features(wav)
        out_dir = args.out or os.path.dirname(os.path.abspath(wav))
        os.makedirs(out_dir, exist_ok=True)
        stem = os.path.join(out_dir, label)
        with open(stem + ".json", "w") as f:
            json.dump(result, f, indent=1)
        plot(stem + ".png", label, y, chroma, result["arc_db"])
        results.append(result)
    table(results, labels)


if __name__ == "__main__":
    sys.exit(main())
