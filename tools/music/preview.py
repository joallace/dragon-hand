#!/usr/bin/env python3
"""Builds the listening page for rendered takes.

    tools/music/py tools/music/preview.py builds/music_preview

Every take folder (<root>/<song>/<take>/, written by pipeline.sh) gets a
section: our render and the rustel reference side by side, the analysis
images, the metric table, the harmony report and a notes box. Notes stay in
the browser (localStorage) until "Copy notes" puts them on the clipboard as
Markdown, ready for docs/music/feedback.md or the chat. Open
<root>/index.html straight from disk; nothing is uploaded.
"""
import html
import json
import os
import sys

PAGE = """<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Music Takes</title>
<style>
:root {{ --bg: #f6f5f2; --fg: #1d1d1f; --muted: #66666b; --card: #fff; --line: #dcdad4; --accent: #b3261e; }}
@media (prefers-color-scheme: dark) {{ :root {{ --bg: #141416; --fg: #ececec; --muted: #9a9aa0; --card: #1e1e22; --line: #34343a; --accent: #ff6b5f; }} }}
body {{ background: var(--bg); color: var(--fg); font: 15px/1.5 system-ui, sans-serif; margin: 0; padding: 16px; }}
main {{ max-width: 1100px; margin: 0 auto; }}
h1 {{ font-size: 22px; }} h2 {{ font-size: 18px; margin-top: 32px; border-bottom: 1px solid var(--line); }}
section {{ background: var(--card); border: 1px solid var(--line); border-radius: 8px; padding: 12px 16px; margin: 12px 0; }}
.pair {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(300px, 1fr)); gap: 12px; }}
audio {{ width: 100%; }} img {{ width: 100%; border-radius: 4px; }}
pre {{ white-space: pre-wrap; font-size: 12px; color: var(--muted); max-height: 320px; overflow: auto; }}
textarea {{ width: 100%; min-height: 70px; background: var(--bg); color: var(--fg); border: 1px solid var(--line); border-radius: 4px; font: inherit; box-sizing: border-box; }}
button {{ background: var(--accent); color: #fff; border: 0; border-radius: 4px; padding: 6px 12px; cursor: pointer; }}
.muted {{ color: var(--muted); font-size: 13px; }}
details summary {{ cursor: pointer; color: var(--muted); }}
</style></head><body><main>
<h1>Music takes</h1>
<p class="muted">Ours = the game's synth. Reference = rustel (closer to strudel.cc), to tell a composition
problem from a synth problem. Write what you feel per take, then <button id="copy">Copy notes</button></p>
{body}
</main>
<script>
const KEY = 'music-notes:';
document.querySelectorAll('textarea[data-take]').forEach((box) => {{
  try {{ box.value = localStorage.getItem(KEY + box.dataset.take) || ''; }} catch (e) {{}}
  box.addEventListener('input', () => {{ try {{ localStorage.setItem(KEY + box.dataset.take, box.value); }} catch (e) {{}} }});
}});
document.getElementById('copy').addEventListener('click', async () => {{
  const lines = [];
  document.querySelectorAll('textarea[data-take]').forEach((box) => {{
    if (box.value.trim()) lines.push(`- **${{box.dataset.take}}**: ${{box.value.trim().replace(/\\n+/g, ' ')}}`);
  }});
  const text = lines.join('\\n') || '(no notes)';
  try {{ await navigator.clipboard.writeText(text); }} catch (e) {{ prompt('Copy these notes:', text); }}
}});
</script></body></html>
"""


def read(path):
    try:
        with open(path) as f:
            return f.read()
    except OSError:
        return ""


def take_section(root, song, take):
    folder = os.path.join(root, song, take)
    rel = f"{song}/{take}"
    parts = [f"<section><h3>{html.escape(take)}</h3><div class='pair'>"]
    for label, stem in (("Ours", "ours"), ("Reference (rustel)", "ref")):
        if not os.path.exists(os.path.join(folder, stem + ".wav")):
            continue
        summary = ""
        data = read(os.path.join(folder, stem + ".json"))
        if data:
            m = json.loads(data)
            mood = m.get("mood", {})
            summary = (f"{m['lufs']} LUFS, {m['key']}, arc {m['arc_range_db']} dB"
                       + (f" | aggressive {mood['aggressive']}, happy {mood['happy']}, arousal {mood['arousal']}"
                          f" | {mood['styles'][0][0]}" if mood else ""))
        parts.append(f"<div><strong>{label}</strong><audio controls preload='none' src='{rel}/{stem}.wav'></audio>"
                     f"<div class='muted'>{html.escape(summary)}</div>"
                     + (f"<img loading='lazy' src='{rel}/{stem}.png' alt='{label} spectrogram'>"
                        if os.path.exists(os.path.join(folder, stem + ".png")) else "") + "</div>")
    parts.append("</div>")
    layers = sorted(f for f in os.listdir(os.path.join(folder, "layers"))) if os.path.isdir(
        os.path.join(folder, "layers")) else []
    if layers:
        parts.append("<details><summary>Layers alone</summary>" + "".join(
            f"<div class='muted'>{html.escape(f)}</div><audio controls preload='none' src='{rel}/layers/{f}'></audio>"
            for f in layers if f.endswith(".wav")) + "</details>")
    for title, name in (("Analysis", "analysis.txt"), ("Harmony", "harmony.txt"), ("Ablation", "ablation.txt"),
                        ("Song", "song.strudel")):
        text = read(os.path.join(folder, name))
        if text:
            parts.append(f"<details><summary>{title}</summary><pre>{html.escape(text)}</pre></details>")
    parts.append(f"<p><textarea data-take='{html.escape(rel)}' placeholder='How does it feel? Tense, flat, cheerful, "
                 f"too busy... what moment works, what doesn&#39;t?'></textarea></p></section>")
    return "".join(parts)


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else "builds/music_preview"
    body = []
    for song in sorted(d for d in os.listdir(root) if os.path.isdir(os.path.join(root, d))):
        takes = sorted((t for t in os.listdir(os.path.join(root, song)) if os.path.isdir(os.path.join(root, song, t))),
                       reverse=True)
        body.append(f"<h2>{html.escape(song)}</h2>" + "".join(take_section(root, song, t) for t in takes))
    out = os.path.join(root, "index.html")
    with open(out, "w") as f:
        f.write(PAGE.format(body="".join(body)))
    print(f"preview: {os.path.abspath(out)}")


if __name__ == "__main__":
    main()
