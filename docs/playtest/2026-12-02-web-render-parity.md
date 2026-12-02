# Web render parity (2026-12-02)

Branch `worktree-web-render-parity` @ 83aa845. Launch the **web** build
(already exported to `builds/web/` in the worktree; re-export with
`godot --headless --export-release "Web" builds/web/index.html`):
`cd /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/web-render-parity && python3 tools/serve_web.py`,
open https://localhost:8443 (accept the cert warning). Side by side, the
desktop build for comparison:
`godot --path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/web-render-parity`.
In both: Play → Versus tab → you: Brawler, CPU 1: Brawler → Stage: Beach Bar.
Screenshots: `builds/playtest/web-render-parity/` (in that worktree, not
committed): Forward+ vs Compatibility before vs after, fighters, effect
probe grid (all cells green = every shader feature the effects use works).

## Try
- [ ] Charge ki and fire the ki special / ki blast: the core is bright, in
      your colour, not black; the beam's rings and flare match desktop.
- [ ] Vanish / teleport: the puff and streaks show at both ends, as on
      desktop.
- [ ] Land heavy hits and a counter: sparks, flash sphere and rings look
      like desktop (same colours, nothing stuck at full size or invisible).
- [ ] Hold ki charge: the aura flames and motes draw around the fighter.
- [ ] Ultimate start: the rings around the user show.
- [ ] Every stage (8) on web vs desktop: overall brightness and contrast
      close; no washed-out sand / marble. Then Settings > Graphics >
      Shadows off and check one bright stage (Beach, Giza) again: it should
      still be close (separate correction for each setting).
- [ ] Fighters: not darker than desktop on any stage (they get their own
      sun back on web).
- [ ] Still holds: Times Square at night (no screen spill lights on web, as
      before), Taj Mahal (no canal reflection on web, as before).

## Not verified by the agent
- The real WebGL build for the stage lighting: fitted and checked on
  desktop Compatibility (same GLES3 shaders), effects were checked in the
  real WebGL build (`HEADLESS=0 tools/web_tools.sh tool=vfx`).
- Known leftovers on Compatibility: blue sky more saturated (top-of-sky red
  is crushed: 0 vs 79 on desktop, not a light setting), sand slightly
  greener and grainier (no TAA there, sRGB light passes). Note if they
  bother you.
- Mobile browsers / other GPUs; frame rate cost of per-mesh effect
  materials (one material per pooled mesh, built up front).

## Notes
