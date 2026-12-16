# Touch controls (web on phones and tablets)

The "Arc" scheme from the mobile controls proposal (2026-12-13), the one
its decisions recommended: landscape first, portrait as a choice of Deck
(default) or Overlay, nothing else to pick. No sim change: the touch
screen is one more `InputSource` writing the same `InputFrame`s a pad does.

## How it plays

- **Move:** a floating stick. It appears where the left thumb lands (left
  half of the screen, below the HUD band; clamped so the ring stays on
  screen) and follows from there. Radial deadzone; the push is
  proportional up to the rim.
- **Dash:** push past the rim toward the enemy (a cone around "forward"),
  once per push (it re-arms when the thumb comes back inside the ring);
  forward twice still works, like the stick.
- **Buttons, right thumb:** an arc around Light (the big one). One step
  away: Guard, Heavy, Jump; two steps: Ki, Special, Throw. Hit circles are
  10% bigger than drawn. A button presses the moment the finger lands.
- **Slide:** moving a finger onto a neighbour presses that one too. Guard
  and Ki stay held while the finger slides on (Ki, then Heavy = special;
  Guard, then Light with the stick forward = counter stance); every other
  button lets go when the finger leaves it.
- **Dodge:** swipe in open space on the right half (not on a button): about
  6 units (6% of the short side) within 0.25 s fires the dodge at once.
  Up = duck, sideways = sway, down = backflip, like the right stick.
  Keep swiping to chain.
- **Special:** the Special button (= Ki + Heavy) with the stick's direction
  (forward Super 1, back Ultimate). Its ring is the ki gauge and lights up
  when a super is affordable.
- **Target:** tap the enemy to lock it (also in the HUD band), or the
  Target chip: tap cycles, hold toggles free roam. On the stick's half a
  thumb on the enemy is still the stick, but a quick tap there that stays
  put (`stick_tap_seconds`) locks too; with the stick held, another finger
  on the enemy taps it. The camera mode badge (lock-on / free roam) moves
  beside the Target chip (its usual corner is under Light), unless that
  spot is in another player's view (split screen). Taunt and Pause are
  chips too (Pause under the timer).
- **Haptics (web):** a short buzz on each press, a longer one on a perfect
  dodge (`navigator.vibrate` through `Input.vibrate_handheld`; iOS Safari
  ignores it).

## Screens

- **Upright canvas:** a window taller than wide turns the canvas base
  (`Settings.canvas_base_for`: 1152x648 -> 648x1152), so with the
  canvas_items / expand stretch an upright phone gets the sideways canvas
  on its side (648 x ~1400) and the menus and HUD keep the size they have
  sideways. Every menu lays out for it (`MenuHelpers.is_portrait` /
  `follow_orientation`), live when the phone turns; `tests/ui_layout_test`
  checks 648x1152 (16:9, the shortest) and 864x1152 (an upright tablet).
- **Landscape:** controls over the fight, HUD on top.
- **Portrait Deck** (default): HUD strip at the top, the fight in the band
  under it (`ViewLayout.set_view_margins`), the controls on a panel below.
  The camera keeps its vertical field of view, so the band shows less to
  the sides.
- **Portrait Overlay:** the fight full height, controls over its lower half.
- The toggle: Settings > Controls > "Upright touch screen" (Deck /
  Overlay), saved as `[touch] portrait` in `user://controls.cfg`
  (`Bindings.touch_portrait`); a match re-lays out at once.
- **Heavy reads "Blast"** while a press would fire a ki blast instead of
  striking (`Fighter.heavy_fires_blast`: out of close range, a ki blast in
  the moveset, the ki to pay; the label is `Tuning.touch.heavy_blast_label`).
- **Fullscreen (web):** the main menu's top-right button (`FullscreenButton`)
  and Settings > Graphics > Fullscreen, where the browser has the
  Fullscreen API (`PlatformCaps.fullscreen_toggle`: not iPhone Safari).
  `Settings.set_fullscreen` saves the choice (`video.cfg` `web_fullscreen`)
  and asks at once; browsers grant it only to a tap / click (as it lifts) or
  a key, never a pad's button, so the row shows the page's real state, and
  a refused request or a fullscreen left through the browser (Esc, the
  back swipe) turns the choice off. Saved on, the first tap / click / key
  of a session asks again.

## Menus

Every screen is a set of Godot buttons, so a tap clicks them. On top:

- **Back:** `TouchUi` (autoload) shows a Back button top left once the
  touch screen is the last device used; it sends `ui_cancel`, what every
  screen already handles. A scene hides it with `touch_back_visible()`
  (the main menu: never, How to Play has its own Back; a match: only with
  the pause menu open).
- **Value rows** (`OptionSelector`, `NumberStepper`, the lobby's options
  rows and card rows): "<" / ">" are buttons (`StepArrow`: a small plate
  with a chevron) at the row's ends; a click or tap on one steps that way.
  A tap elsewhere on the row steps back on its left third, forward
  elsewhere, as the finger lifts, and only if it didn't travel (a slide is
  a scroll or a change of mind; `MenuHelpers.tap_step`; only the engine's
  clicks from a touch, a real mouse keeps clicking as before). A row's
  text too long for the room between its arrows steps its font down
  (`MenuHelpers.fit_row_text`). Online, the lobby predicts its own cursor
  so quick taps don't count from a stale row.
- **Lobby:** tap a free card to join on the touch screen (one touch player
  per screen); tap the arrows of a row of your card (fighter, colour,
  team) or a CPU's (fighter, level, team), or the row, to step it; a pad
  player's cursor row shows its arrows too, to look at. Ready / Leave
  under your card (upright stacked, each the card's width; sideways side
  by side), Add CPU when you are ready and alone, Cancel to un-ready; tap
  an empty card for a CPU; Back walks out (picker, un-ready, leave, the
  menu). Upright: the top bar stacks (room, rules, buttons), the cards go
  two to a row and keep to their content, and the fighters take the
  height left, each over its card's half, never taller than its column
  allows (`LobbyLineup.max_height_per_column`).
- **Upright menus** otherwise: Settings with slim margins and tabs, rows
  the screen's width; Controls' pairs stacked; How to Play in one column;
  the results' buttons stacked and the co-op stats sharing the width.
- **Legends:** a `PromptLabel` naming buttons steps aside on touch, or shows
  its `touch_template` ("TAP TO JOIN"; How to Play and the loading tips
  have a touch column, `HowToPlayPanel.ROWS[3]`).

## Code

- `core/input/touch_pad.gd` (`TouchPad`): the touch screen's state, one
  shared instance; short taps between ticks latch so the tick sees them.
- `core/input/touch_input.gd` (`TouchInput`): the source; `Bindings.Kind.TOUCH`
  slots get it from `PlayerSlotConfig.local_source`.
- `presentation/hud/touch_gestures.gd` (`TouchGestures`): the rules above,
  no nodes (tests drive it with plain points).
- `presentation/hud/touch_controls.gd` (`TouchControls`): the overlay, built
  by `MatchScene` for the first local touch player; lays out, draws, feeds
  the gestures, reads ki for the ring and the foes' screen spots.
- `ui/touch_ui.gd` (`TouchUi`): the Back button.
- `ui/step_arrow.gd` (`StepArrow`), `ui/fullscreen_button.gd`
  (`FullscreenButton`); the upright canvas and fullscreen in
  `core/settings/settings.gd`.
- Numbers: `Tuning.touch` (`core/tuning/touch_tuning.gd`): layouts (per
  control: anchor, offset and size in units of 1% of the short side),
  gesture thresholds, portrait split, look, haptics. Upright menus, step
  arrows and the fullscreen button: `Tuning.ui` ("Upright", "Step arrows",
  "Fullscreen button" groups); the upright threshold and fullscreen answer
  wait: `Tuning.video`.

Tests: `tests/touch_input_test` (gestures, source, layouts at phone and
tablet sizes, Heavy's Blast label), `tests/touch_menus_test` (legends,
Back, tap rows and their arrow buttons, lobby by touch, the toggle, a
match with a touch player), `tests/ui_layout_test` (every screen upright,
the lobby by touch), `tests/settings_test` (the upright canvas, web
fullscreen). Captures: `tools/touch_shot.tscn -- canvas=648x1400` renders
each screen on a phone's upright canvas.

## Not done / not verified

- Not tried on a real phone yet: feel, thumb reach, haptics, the browser's
  own gestures (pull to refresh, edge swipes), safe areas (notch) and the
  address bar resizing the canvas.
- No layout editor (move / resize controls), no left-handed mirror.
- Fullscreen on iPhone: Safari has no Fullscreen API for pages, so the
  button and row are hidden there; "Add to Home Screen" as a PWA would
  drop the bars (the Web export's PWA option is off: its service worker
  caches builds).
- The upright layouts are checked headless and in canvas captures, not on
  a real phone (UI scale above 100% narrows the 648 canvas further).
- One touch player per screen (two players sharing a tablet would need
  split zones).
- Taunt keeps its name in co-op (it also revives a downed ally nearby).
- Online lobby, rare: a host state sent before a row tap but arriving
  after it resets the predicted cursor, and a second tap in that window
  steps from the old row (a "set row" room op would close it: protocol
  change, not made).
- In split screen the controls still cover the whole screen (the other
  players' views too).
