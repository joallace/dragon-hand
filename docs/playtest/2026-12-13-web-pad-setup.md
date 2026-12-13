# Web gamepads: browser layouts + controller setup (2026-12-13)

Branch `worktree-web-pad-layouts` @ f3d5bd8. Web only (the desktop build
reads pads through SDL and never shows any of this). Launch: in
`/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/web-pad-layouts`,
`builds/web/` is already exported from this branch (redo with `timeout 300
godot --headless --export-release "Web" builds/web/index.html`); put it
where your friends play it from, or serve it here with `python3
tools/serve_web.py` (https://<this PC>:8443 on the LAN, accept the
certificate warning once). On the friend's PC: open the page, plug in the
pad, press any button. Settings → Controls has "Controller setup" and a
line per pad saying how the game reads it.
Screenshots: `builds/playtest/web-pad-setup/` (in that worktree, not
committed): the setup's three views on a made-up pad. A virtual 8BitDo
went through the whole setup in headless Chromium and Firefox before the
last change to how presses are read (slow, held and odd-resting controls);
that change is covered by `tests/pad_calibration_test` only.

## Try
- [ ] The 8BitDo that read X as Y and RT as Start, on a friend's Windows
      PC in Chrome or Edge, in the mode it was in then: Settings →
      Controls lists it as "built-in layout" (or, in a mode with another
      product id, the setup opens by itself on its first button press). In
      a match X, Y, RT and Start do what their glyphs say.
- [ ] The setup on a pad that needs it (or any pad: Settings → Controls →
      Controller setup, then press a button on it): each step shows the
      control asked for in all three glyph styles, every press says "Got
      it.", the right face button pressed again skips a step (stick steps
      too: try it on a pad without sticks). The test view then lights each
      control as you press it, sticks with their direction; hold Start
      1 s to save, hold Back 1 s to start over.
- [ ] After saving: menus and a match read the pad as the test view
      showed. Reload the page: Controls lists it as "your setup" and the
      setup doesn't open again.
- [ ] Careful hands: read each prompt a few seconds, then squeeze a
      trigger slowly (a second or two to full) and push a stick slowly on
      their steps: still "Got it.", and the test view reads them the right
      way round. Hold a press a few seconds before letting go: it counts
      once let go (nothing shows while held). Hold a stick or a trigger
      while the setup opens, then let go: no message, and the first step
      still takes the face button.
- [ ] Cancel the setup it opened by itself (Cancel, Esc, or B on another
      pad): it doesn't ask again for that pad until the page reloads.
      Unplug the pad in the middle instead: closes, nothing saved, and it
      asks again on its next press.
- [ ] Firefox on the same PC: its own setup (setups are per browser and
      pad model); a pad Firefox maps itself never asks.
- [ ] Still holds: a pad the browser knows (Xbox, DualSense on Chrome) is
      listed "recognized by the browser", never asked, reads as before,
      and the button glyphs follow its style (Xbox / PlayStation /
      Nintendo). Starting a match from the stage picker with a new pad's
      first press: the match starts, no setup over it.

## Not verified by the agent
- Real Windows and macOS browsers (Chrome, Edge, Firefox, Safari): only
  headless Chromium and Firefox on Linux, with a virtual pad numbered the
  way Windows numbers the 8BitDo.
- Real 8BitDo hardware in each of its modes (X-input, D-input, Switch,
  Bluetooth, the 2.4 GHz dongle): only 2dc8:6012 has a built-in layout;
  other ids go through the setup.
- Safari: no built-in layouts there, so any pad Safari doesn't map itself
  needs the setup.
- How the overlay reads in the web renderer at real sizes, and whether
  friends follow the prompts without help. In the desktop captures the
  main menu shows faintly through the panel (the skin's card): judge
  whether it distracts from the step text.
- Moving through the overlay's buttons with the keyboard or another pad
  (tested headless, not by hand).
- Known rough edges in the setup (the test view shows them; Previous
  redoes a step): a D-pad direction pressed within ~0.1 s of letting go of
  the previous one is missed, or after a very short tap taken for the
  previous step; on a pad with both triggers on one axis, the right trigger
  pulled within ~0.1 s of the left one's let go makes the left read as a
  whole axis (Previous and redo it).

## Notes
