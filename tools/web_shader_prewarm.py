#!/usr/bin/env python3
"""Records and checks the web build's shader prewarm list
(addons/web_shader_prewarm/shader_prewarm.json; docs/web_performance.md).

  python3 tools/web_shader_prewarm.py record
      Plays the web build through the main menu, the lobby, story mode and
      every stage in headless Chrome, notes every WebGL program the engine
      links and how long each takes, and writes the list. Rerun it after
      changing a shader or the engine (the web export warns, naming this
      command).
  python3 tools/web_shader_prewarm.py check [mbps=<n>] [prewarm=<n>] [key=value...]
      One first visit (empty browser and driver caches) of the probe's
      mode=load: programs the engine linked that the list misses, how long
      its links took, the FRAME_PROBE summaries and how far the prewarm had
      come when the engine started. `mbps=` holds the download to that speed
      (gzip sizes); without it the files are local and arrive at once.
      `prewarm=` is how many compile at once (0 = off; default: the script's).
      `visits=2` reports a second visit instead (caches kept). Other pairs go to the page (arena=cristo_redentor frames=60 ...).

Both export the "Web Probe" preset to builds/web-probe/ first (NO_EXPORT=1
reuses it) and need google-chrome (or CHROME=<binary>; check takes `firefox`
too) and a GPU; ANGLE=gl (default, needs an X display) or vulkan. Each run gets its own Chrome
profile and Mesa cache, so it never finds shaders of an earlier one.
"""

import functools
import gzip
import http.server
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "builds" / "web-probe"
LIST = ROOT / "addons" / "web_shader_prewarm" / "shader_prewarm.json"
STAGES = ["cristo_redentor", "default", "beach_bar", "times_square", "great_wall", "eiffel_tower",
          "taj_mahal", "giza", "dragon_hq"]
RECORD_QUERY = {"mode": "load", "story": "1", "frames": "30", "arena": STAGES[0], "next": ",".join(STAGES[1:])}
RUN_LIMIT = 240  # seconds before giving up on a page
BREAK = "\n\n"  # between a source's blocks; shader_prewarm.js joins with the same
THROTTLED = (".wasm", ".pck")
THROTTLE_CHUNK = 65536
KEEP = re.compile(r"FRAME_PROBE (main menu open|lobby open|story|curtain: curtain total|match first|curtain spike)")

# Runs in the page before everything else: notes each program linked, and
# sends the notes when the probe is done.
RECORDER = """
(() => {
  const P = WebGL2RenderingContext.prototype, o = {}, programs = [];
  const own = new WeakSet(), text = new WeakMap(), kind = new WeakMap(), parts = new WeakMap(), feedback = new WeakMap();
  let context = null, contextMs = 0, firstMatch = 0;
  const marks = {}, lines = [];
  const getContext = HTMLCanvasElement.prototype.getContext;
  const wrap = function (type, attrs) {
    const gl = getContext.apply(this, arguments);
    if (gl && type === 'webgl2') {
      if (this.isConnected) { context = context || attrs || {}; contextMs = contextMs || performance.now(); }
      else own.add(gl);
    }
    return gl;
  };
  HTMLCanvasElement.prototype.getContext = wrap;
  for (const k of ['createShader', 'shaderSource', 'attachShader', 'transformFeedbackVaryings', 'linkProgram']) o[k] = P[k];
  P.createShader = function (t) { const s = o.createShader.call(this, t); kind.set(s, t); return s; };
  P.shaderSource = function (s, t) { text.set(s, t); return o.shaderSource.call(this, s, t); };
  P.attachShader = function (p, s) {
    if (!parts.has(p)) parts.set(p, {});
    parts.get(p)[kind.get(s) === this.VERTEX_SHADER ? 'v' : 'f'] = text.get(s);
    return o.attachShader.call(this, p, s);
  };
  P.transformFeedbackVaryings = function (p, v, m) { feedback.set(p, [v, m]); return o.transformFeedbackVaryings.call(this, p, v, m); };
  P.linkProgram = function (p) {
    if (own.has(this)) return o.linkProgram.call(this, p);
    const t = performance.now();
    o.linkProgram.call(this, p);
    const ok = this.getProgramParameter(p, this.LINK_STATUS);
    programs.push({ ...parts.get(p), t: feedback.get(p) || null, ok, at: t, ms: performance.now() - t });
  };
  const log = console.log;
  console.log = function (...a) {
    log.apply(console, a);
    if (String(a[0]).startsWith('FRAME_PROBE')) lines.push(String(a[0]).trim());
    for (const m of ['main menu open', 'curtain total', 'match first'])
      if (!(m in marks) && String(a[0]).includes(m)) marks[m] = Math.round(performance.now());
    if (!firstMatch && String(a[0]).includes('FRAME_PROBE match first')) firstMatch = programs.length;
    if (String(a[0]).includes('FRAME_PROBE DONE'))
      fetch('/recorded', { method: 'POST', body: JSON.stringify({ programs, firstMatch, marks, lines, context, contextMs, prewarm: window.shaderPrewarm || null }) });
  };
})();
"""


def pack(sources: list[str]) -> tuple[list[str], list[list[int]]]:
    """The sources as shared blocks of text: (blocks, block indices of each
    source). Paragraphs that always follow each other are one block; joining
    a source's blocks with BREAK gives it back exactly."""
    ids: dict[str, int] = {}
    seqs = [[ids.setdefault(part, len(ids)) for part in s.split(BREAK)] for s in sources]
    after: dict[int, set] = {}
    before: dict[int, set] = {}
    for seq in seqs:
        for a, b in zip([None] + seq, seq + [None]):
            after.setdefault(a, set()).add(b)
            before.setdefault(b, set()).add(a)
    parts = list(ids)

    def joined(a: int, b: int) -> bool:
        return len(after[a]) == 1 and len(before[b]) == 1

    blocks: dict[str, int] = {}
    packed = []
    for seq in seqs:
        out, run = [], [seq[0]]
        for a, b in zip(seq, seq[1:]):
            if joined(a, b):
                run.append(b)
            else:
                out.append(run)
                run = [b]
        out.append(run)
        packed.append([blocks.setdefault(BREAK.join(parts[i] for i in r), len(blocks)) for r in out])
    return list(blocks), packed


def unpack(data: dict) -> set[tuple[str, str]]:
    text = lambda seq: BREAK.join(data["blocks"][i] for i in seq)
    return {(text(p["v"]), text(p["f"])) for p in data["programs"]}


class Handler(http.server.SimpleHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def __init__(self, *args, run: "Run", **kwargs):
        self.run = run
        super().__init__(*args, directory=str(OUT), **kwargs)

    def log_message(self, *args) -> None:
        pass

    def _send(self, body: bytes, kind: str, encoding: str = "", mbps: float = 0.0) -> None:
        self.send_response(200)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        if encoding:
            self.send_header("Content-Encoding", encoding)
        self.end_headers()
        if not mbps:
            self.wfile.write(body)
            return
        for i in range(0, len(body), THROTTLE_CHUNK):
            part = body[i:i + THROTTLE_CHUNK]
            with self.run.wire:  # one link for every file
                time.sleep(len(part) * 8 / (mbps * 1e6))
            self.wfile.write(part)

    def do_POST(self) -> None:
        self.run.result = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        self._send(b"", "text/plain")
        self.run.done.set()

    def do_GET(self) -> None:
        name = self.path.split("?")[0].lstrip("/")
        if name == "index.html":
            html = (OUT / name).read_text().replace("<head>", f"<head><script>{RECORDER}</script>", 1)
            self._send(html.encode(), "text/html")
        elif name.endswith(THROTTLED) and self.run.mbps:
            kind = "application/wasm" if name.endswith(".wasm") else "application/octet-stream"
            self._send(self.run.gzipped[name], kind, "gzip", self.run.mbps)
        else:
            super().do_GET()


class Run:
    """One page of the exported build in a fresh browser, to FRAME_PROBE DONE;
    the last of `visits` is the one kept."""

    def __init__(self, query: dict, mbps: float = 0.0, visits: int = 1) -> None:
        self.mbps = mbps
        self.wire = threading.Lock()
        self.done = threading.Event()
        self.result: dict = {}
        self.lines: list[str] = []
        self.gzipped = {n: gzip.compress((OUT / n).read_bytes(), 6) for n in ("index.wasm", "index.pck")} if mbps else {}
        server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Handler, run=self))
        threading.Thread(target=server.serve_forever, daemon=True).start()
        temp = Path(tempfile.mkdtemp(prefix="shader-prewarm-"))
        (temp / "mesa").mkdir()
        angle = os.environ.get("ANGLE", "gl")
        browser = os.environ.get("CHROME", "google-chrome")
        profile = temp / "profile"
        if Path(browser).name.startswith("firefox"):
            profile.mkdir()
            args = [browser, "--headless", "--no-remote", "--profile", str(profile)]
        else:
            args = [browser, "--headless=new", f"--use-angle={angle}",
                    "--ignore-gpu-blocklist", f"--user-data-dir={profile}", "--no-first-run",
                    "--no-default-browser-check", "--autoplay-policy=no-user-gesture-required",
                    "--enable-logging=stderr", "--v=0", "--window-size=1280,720"]
            if angle == "vulkan":
                args.append("--enable-features=Vulkan")
        args.append(f"http://127.0.0.1:{server.server_port}/index.html?" + "&".join(f"{k}={v}" for k, v in query.items()))
        log = temp / "chrome.log"
        for _ in range(visits):
            self.done.clear()
            with log.open("w") as f:
                chrome = subprocess.Popen(args, stdout=f, stderr=f, env={**os.environ, "MESA_SHADER_CACHE_DIR": str(temp / "mesa")})
                finished = self.done.wait(RUN_LIMIT)
                chrome.terminate()
                chrome.wait()
            if not finished:
                break
        server.shutdown()
        self.lines = self.result.get("lines", [])
        if not finished:
            sys.exit(f"no FRAME_PROBE DONE within {RUN_LIMIT} s, see {log}")
        shutil.rmtree(temp, ignore_errors=True)


def export() -> None:
    if os.environ.get("NO_EXPORT"):
        return
    OUT.mkdir(parents=True, exist_ok=True)
    log = OUT / "export.log"
    with log.open("w") as f:
        code = subprocess.run(["timeout", "300", os.environ.get("GODOT", "godot"), "--headless", "--path", str(ROOT),
                               "--export-release", "Web Probe", str(OUT / "index.html")], stdout=f, stderr=f).returncode
    if code != 0:
        sys.exit(f"export failed, see {log}")


def info() -> dict:
    out = subprocess.run(["timeout", "60", os.environ.get("GODOT", "godot"), "--headless", "--path", str(ROOT),
                          "--script", "res://tools/web_shader_prewarm_info.gd"], stdout=subprocess.PIPE,
                         stderr=subprocess.STDOUT, text=True).stdout
    found = re.search(r"PREWARM_INFO (.*)", out)
    if not found:
        sys.exit(f"web_shader_prewarm_info.gd printed no info:\n{out}")
    return json.loads(found.group(1))


def record() -> None:
    export()
    source = info()
    run = Run({**RECORD_QUERY, "prewarm": "0"})
    # The prewarm stops when the download ends: first what a first match
    # needs, then the other stages and story mode, the slowest first in each.
    linked, first = run.result["programs"], run.result["firstMatch"]
    slowest = lambda ps: sorted(ps, key=lambda p: -p["ms"])
    seen, programs = set(), []
    for p in slowest(linked[:first]) + slowest(linked[first:]):
        key = (p.get("v"), p.get("f"), json.dumps(p["t"]))
        if p["ok"] and key not in seen:
            seen.add(key)
            programs.append(p)
    # shader_prewarm.js derives the other browsers' text from this one.
    if not any("GL_OVR_multiview2" in p["v"] for p in programs):
        sys.exit("this browser has no multiview (software rendering?): list not written")
    blocks, packed = pack([s for p in programs for s in (p["v"], p["f"])])
    entries = []
    for i, p in enumerate(programs):
        e = {"v": packed[2 * i], "f": packed[2 * i + 1]}
        if p["t"]:
            e["t"] = p["t"]
        entries.append(e)
    data = {**source, "context": run.result["context"], "blocks": blocks, "programs": entries}
    if unpack(data) != {(p["v"], p["f"]) for p in programs}:
        sys.exit("packing lost something: list not written")
    # One entry per line, so a diff shows what changed.
    head = {k: data[k] for k in ("engine", "shaders", "context")}
    rows = lambda items: ",\n".join(json.dumps(i, separators=(",", ":")) for i in items)
    LIST.write_text(json.dumps(head)[:-1] + ',\n"blocks": [\n' + rows(blocks) + '\n],\n"programs": [\n' + rows(entries) + "\n]}\n")
    shutil.copy(LIST, OUT / LIST.name)  # for NO_EXPORT=1 check
    raw = LIST.read_bytes()
    print(f"{LIST.relative_to(ROOT)}: {len(entries)} programs, {len(raw) // 1024} KB, {len(gzip.compress(raw, 9)) // 1024} KB gzipped")


def check(pairs: dict) -> None:
    mbps = float(pairs.pop("mbps", 0))
    visits = int(pairs.pop("visits", 1))
    export()
    run = Run({"mode": "load", "arena": "cristo_redentor", "chars": "1", "frames": "60", **pairs}, mbps, visits)
    listed = unpack(json.loads(LIST.read_text()))
    linked = run.result["programs"]
    missing = [p for p in linked if (p.get("v"), p.get("f")) not in listed]
    for line in run.lines:
        if KEEP.match(line):
            print(line[:200])
    print(f"engine: context at {run.result['contextMs']:.0f} ms, {len(linked)} programs linked in "
          f"{sum(p['ms'] for p in linked):.0f} ms (worst {max(p['ms'] for p in linked):.0f}), {len(missing)} not in the list")
    print("ms since the page opened, end of:", json.dumps(run.result["marks"]))
    print("prewarm:", json.dumps(run.result["prewarm"]))


def main() -> None:
    args = sys.argv[1:]
    if args[:1] == ["record"]:
        record()
    elif args[:1] == ["check"]:
        check(dict(a.split("=", 1) for a in args[1:]))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
