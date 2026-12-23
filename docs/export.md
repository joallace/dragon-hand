# Export

`export_presets.cfg` has "Linux" and "Windows Desktop" (x86_64, embedded pck,
excludes `tests/ tools/ docs/ *.md`) writing to `builds/` (gitignored). Needs
the 4.8 export templates (editor: Editor → Manage Export Templates →
Download, or install the 4.8 `.tpz` from godotengine.org), then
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
The export also writes `shader_prewarm.js` and `shader_prewarm.json` beside
the page (`addons/web_shader_prewarm`: shaders compile during the download):
upload them too, the .json compressed. When it warns that the list is out of
date, run `python3 tools/web_shader_prewarm.py record` and export again.
Online in the browser: `docs/web_online.md`; servers: `server/README.md`.

Gamepads in the browser: a browser maps a pad to the standard layout only
when it knows the pad; any other comes through in the browser's own order,
which differs per OS and browser (the same 8BitDo pad reads fine in Firefox
on Linux and has X and Y, RT and Start swapped in Chrome or Firefox on
Windows). The game fixes the ones it knows (`core/CLAUDE.md`, web pads); for
the rest it opens "Controller setup" at the pad's first button press (also
in Settings > Controls): press each control once, try it, hold Start to
save. Setups are kept per pad model in that browser's site storage, so a
friend's machine needs its own once. Check the whole path with
`tools/web_tools.sh tool=pads` and `tools/virtual_pad.py` (`tools/CLAUDE.md`).
