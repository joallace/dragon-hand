# Touch controls on the web build (2026-12-13)

Branch `worktree-touch-controls` @ 2aff428 (+ review fixes after it). Web
on a phone or tablet; the desktop build doesn't change. Launch: in
`/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/touch-controls`,
export with `timeout 300 godot --headless --export-release "Web"
builds/web/index.html`, serve it with `python3 tools/serve_web.py`, open
https://<this PC>:8443 on the phone (same Wi-Fi, accept the certificate
warning once), phone sideways. Main menu → Play → tap the PLAYER 1 card
(joins on the touch screen) → Ready → Add CPU → Ready → tap a stage twice.
Quick look without a phone (one finger only): Chrome DevTools → device
toolbar → a phone, on the served page.
Screenshots: `builds/playtest/touch-controls/` (in that worktree, not
committed; `portrait/` = a 640x1060 window, squatter than a phone):
landscape match with the stick pushed and a finger slid Guard → Light,
upright deck / overlay, the lobby joined by tap, How to Play's touch
column, the upright "turn your phone" card.

## Try
- [ ] Dodge by swiping in the open space right of the buttons: a quick
      flick (about 6% of the screen's short side within 0.25 s) dodges at
      once, up = duck, sideways = sway, down = backflip; keep swiping to
      chain. A swipe that starts on a button never dodges; a slow drag
      doesn't either.
- [ ] Floating stick: it appears under your left thumb wherever it lands
      (left half, below the HUD) and walks proportionally. Push past the
      rim toward the enemy: one dash per push (bring the thumb back inside
      the ring to dash again); forward twice also dashes; past the rim
      sideways doesn't.
- [ ] Slides: hold Ki, slide onto Heavy = special; hold Guard, slide onto
      Light with the stick forward = counter stance. Guard and Ki stay
      held while you slide; any other button lets go when the finger
      leaves it. A quick tap always registers (taps between frames latch).
- [ ] Targeting: tap the enemy to lock (even high up near the HUD, and on
      the left half: a quick tap there that stays put, under 0.25 s, locks
      instead of walking); Target chip tap cycles, hold toggles free roam.
      The camera mode badge is now left of the Target chip (it used to sit
      under Light).
- [ ] Upright: turn the phone mid-match. Deck (default): HUD strip on top,
      the fight in a band, controls on a panel below, all within thumb
      reach. Pause chip → Settings → Controls → "Upright touch screen" →
      Overlay: the fight goes full height under the controls at once.
      Back from there resumes.
- [ ] Menus by touch only, start to finish: the Back button (top left) on
      every screen that has nothing else to go back with; "<  value  >"
      rows step back on their left third, forward elsewhere, when the
      finger lifts (lobby card rows, Options, Settings); scrolling a
      Settings page with a thumb on a row doesn't change it; text fields
      (room code) bring up the
      keyboard; results screen buttons; the menus upright show "turn your
      phone sideways" until "Continue anyway".
- [ ] Haptics (Android Chrome; iOS Safari ignores vibration): a short buzz
      per press, a longer one on a perfect dodge.
- [ ] Still holds, on desktop with a mouse and a pad: no Back button, no
      touch text in legends, selector rows click as before, the lobby joins
      pads / keyboard as before, the badge in the view's bottom-right
      corner.

## Not verified by the agent
- Everything on a real phone: size and reach of the buttons, the stick's
  feel, swipe thresholds, two thumbs at once (the tests feed touch events
  directly), frame rate of the overlay on a phone GPU.
- The browser's own gestures (pull to refresh, edge back-swipe, double-tap
  zoom, long-press menus) getting in the way; safe areas (notch, home bar)
  and the address bar resizing the page.
- Haptics, iOS Safari in general, the on-screen keyboard over the join
  screen.
- Upright on a true 19.5:9 phone: the captures are a 640x1060 window (the
  deck shrinks its controls when capped, tablets too).

## Notes
