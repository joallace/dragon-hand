# Upright menus, arrow buttons, Blast label, web fullscreen (2026-12-16)

Branch `worktree-mobile-portrait-ui` @ 9cfc40a. Web on a phone: in
`/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/mobile-portrait-ui`,
export with `timeout 300 godot --headless --export-release "Web"
builds/web/index.html`, serve it with `python3 tools/serve_web.py`, open
https://<this PC>:8443 on the phone (same Wi-Fi, accept the certificate
warning once) and hold it upright. Desktop check: `godot --path <that
worktree>` (a window resized taller than wide lays the menus out upright
too). Screenshots: `builds/playtest/mobile-portrait/` in that worktree
(`upright/` = a phone's 648x1400 canvas, `sideways/` and
`sideways_before/` = 1152x648 after / on main, `web/` = the release Web
export in headless Chrome on an emulated 390x844 phone).

Upright, the canvas now turns with the screen (648 across instead of
1152), so everything is the size it is sideways and the menus are laid
out for a narrow screen; the "turn your phone sideways" card is gone.

## Try
- [ ] Lobby upright: Play → tap PLAYER 1. The cards go two to a row and
      end under their content (no tall card with its lines bunched in the
      middle); your fighter stands over your card's half, feet on the
      cards; Ready over Leave, each the card's width; the fighter, colour
      and team rows have real "<" / ">" buttons that step them (the row
      itself still steps on a tap, left third back). Tap Ready: Add CPU /
      Cancel in the same place. Tap an empty card: a CPU.
- [ ] Fullscreen (Android Chrome; iPhone Safari has none, no button there):
      the main menu's top-right button hides the browser's bars; tap it
      again to leave. Settings > Graphics > Fullscreen shows the same
      state; the browser's back swipe out of fullscreen turns it Off. Leave
      it On and reload the page: the first tap anywhere goes fullscreen.
- [ ] Settings upright: the four tabs fit on one line, every row fits the
      width with its arrow buttons at the ends; Controls: the paired rows
      stack; the binding names trim instead of pushing off-screen.
- [ ] How to Play upright: one column, each action over how to do it on
      touch, scrolls with a thumb.
- [ ] In a fight (Deck or Overlay): Heavy reads "Blast" when you stand
      more than 3 m away (close_combat_range) with at least a blast's ki
      (10, ki_blast_cost), "Heavy" up close or short of ki; pressing it on
      "Blast" fires a ki blast. The HUD strip on top is now readable
      upright (it was drawn at about half size).
- [ ] Turn the phone in the lobby / Settings: they re-lay out at once
      (fighters move to their card's half).
- [ ] Results upright (finish a match): the headline fits, the buttons
      stack; co-op: the stats columns share the width.
- [ ] Web controller setup (a pad the browser doesn't know, or Settings >
      Controls > Controller setup): it fits the screen sideways now (the
      buttons and the test view's list ran off it before) and upright (the
      buttons stack).
- [ ] Still holds, desktop sideways: lobby as before except the cursor's
      row shows small arrow buttons in the cursor's colour instead of
      "<  >"; Settings rows have arrow buttons at their ends that a mouse
      can click (left now steps back); a pad's left / right still step.

## Not verified by the agent
- Anything on a real phone: thumb reach and size of the arrow buttons,
  readability at the new sizes, the address bar resizing the canvas.
- The browser granting fullscreen on a real Android phone. Checked only in
  headless desktop Chrome 150 with a 390x844 touch phone emulated: the
  release Web export laid the menus out upright, the corner button's tap
  went fullscreen (`document.fullscreenElement` set, the glyph turned to
  "leave") and a second tap left it; the lobby joined by tap.
- iPad Safari's fullscreen (webkit prefix), iPhone's lack of it.
- UI scale above 100% upright (the 648 canvas gets narrower still; only
  100% is checked).
- The results screen upright by eye (checked to fit headless only), split
  screen upright, the online lobby upright with remote players.
- Seen in the web build, on main too (not from this change): the card's
  strength / weakness lines ("Balanced: the place to start") don't show
  on web, though they do on desktop.

## Notes
