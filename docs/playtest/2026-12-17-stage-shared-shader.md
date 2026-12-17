# Shared stage shader (2026-12-17)

Branch `worktree-stage-shared-shader`. Launch:
`godot --path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/stage-shared-shader`,
then Play → Versus tab → you: any character, CPU 7: any → Stage: Giza
(the stage that changed most), then the default stage. For the web items:
a web build per `docs/export.md`, or `HEADLESS=0 tools/web_tools.sh
tool=stages` to see the shots in a window.
Captures (WebGL, SwiftShader): `builds/playtest/stage-shared-shader/` in
the worktree: `<stage>_<view>.png` before, `after_<stage>_<view>.png`
after, `diff_*.png` (before / after / difference x8).

What changed: every stage's props, plain surfaces (outer ground, rocks,
mountains, the arena rim), grounds and cities now draw with one shared
shader, so the web build compiles them once per session: a second stage
of a session loads ~0.2-0.3 s faster on a desktop GPU (Beach 1.2 → 0.93 s,
Times Square 1.7 → 1.5 s to the reveal). Grounds and cities look
pixel-identical in the captures. Props and plain surfaces lost
StandardMaterial3D's Burley diffuse for the stage shaders' default diffuse
(one shader can only have one): a slight change where light grazes, most
on Giza's dunes and the default stage's distant green ground (a little
darker, up to ~25 of 255 levels there).

## Try
- [ ] Giza, look at the dunes behind the court and the pyramids' sides:
      shading still reads as warm sand in late sun, not flatter or muddier
      (`diff_giza_thumb.png`: the dunes are where it changed).
- [ ] Default stage: the green ground past the rim and the far mountains
      at the horizon are a touch darker; still fine, or is the old Burley
      look worth a separate shader for props (that would give back ~0.3 s
      of first-load compile on every stage)?
- [ ] Every stage, the floor in the ring and the city / buildings look
      exactly as before (Times Square windows and shopfronts, Eiffel's
      facades and balconies, Cristo's city windows, Beach's towers, the
      Beach sea and its swash still moving).
- [ ] Web build: pick one stage, play, back to the lobby, pick another:
      the second stage's loading screen is shorter than its first load.
- [ ] Still holds: props keep their colours (tables, chairs, umbrellas,
      barricades, jars, lanterns, trees), nothing renders white or black.

## Not verified by the agent
- Any of it on the desktop (Forward+) renderer: the captures are WebGL
  (Compatibility) only; there was no display. The diffuse change applies
  on desktop too.
- On a phone; compile savings measured on one desktop GPU only.
- Whether the prop shading change is noticeable in play, at match camera
  distance and in motion.

## Re-check
- (none in this area)

## Notes
