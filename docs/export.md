# Export

`export_presets.cfg` has "Linux" and "Windows Desktop" (x86_64, embedded pck,
excludes `tests/ tools/ docs/ *.md`) writing to `builds/` (gitignored). Needs
the 4.7.2 export templates (editor: Editor → Manage Export Templates →
Download, or install the 4.7.2 `.tpz` from godotengine.org), then
`mkdir -p builds/linux && godot --headless --export-release "Linux" builds/linux/dragon_hand.x86_64`
(or `"Windows Desktop" builds/windows/dragon_hand.exe`).

"Web" (offline only: no online/UPnP/Quit/window rows, see PlatformCaps)
exports single-threaded (`web_nothreads_*` templates, no COOP/COEP headers
needed) with the Compatibility renderer (`rendering_method.web`):
`mkdir -p builds/web && godot --headless --export-release "Web" builds/web/index.html`,
then serve `builds/web/` over HTTP (`python3 -m http.server`; `file://`
won't load) and open `http://localhost:8000/`: Godot needs a secure
context, which plain HTTP only is on `localhost`/`127.0.0.1` (not
`0.0.0.0` or a LAN IP; those need HTTPS). For other devices on the LAN:
`python3 tools/serve_web.py` (HTTPS on :8443 with a self-signed cert in
`builds/web-cert/`, accept the browser warning once; `--regen-cert` after
an IP change; also sends COOP/COEP, compresses the build in the background
into `.gz`/`.br` sidecars, serving them once ready, and forwards `/signal` to
a local signaling server, the web build's default room-code server). Any other
host must serve the wasm compressed too (first load: `docs/web_performance.md`).
Online in the browser: `docs/web_online.md`; servers: `server/README.md`.
