# ui/

Widgets: `OptionSelector`, `NumberStepper` (value rows: label left, value right,
between two `StepArrow` buttons, `MenuHelpers.add_step_arrows`; text too
long for the room steps its font down, `fit_row_text`), `StepArrow` (a "<"
/ ">" plate with a ScrollArrow chevron; also the lobby's options and card
rows), `FullscreenButton` (web page fullscreen, corner marks),
`ConfirmPrompt`, `ResultsPlate`
(versus results: a fighter's tag, character, win pips and match stats), `ScrollArrow` +
`PagePips` ("more this way" chevron and position pips of a scrolling strip,
the stage picker's; the chevron also on the lobby's `CharacterStrip`;
pixel-grid aware). Screens live in
`scenes/menus/` (`scenes/menus/CLAUDE.md`).

Upright screens: a window taller than wide gets a 648-wide canvas
(`Settings.canvas_base_for` turns the base), so every screen must fit
648x1152 too: `MenuHelpers.is_portrait(c)` / `follow_orientation(root,
apply)` (live on rotation) and lay out for it (stack what sits side by
side; `set_slim_tab` for flat tab buttons). `tests/ui_layout_test` checks
648x1152 and 864x1152; `tools/touch_shot.tscn -- canvas=648x1400` shows it.

Skin "Jade Lacquer" (lacquer black, jade focus, gold frames, ember danger):
`UiTheme` from `Tuning.ui` with `LacquerBox` styleboxes (pointed buttons,
framed cards), `AnimatedBackground` scale shader, `DragonEmblem` ("Coiled
Fist": art in `assets/ui/dragon_emblem.svg`, "keep" import, recoloured from
the palette; `icon.svg` embeds the same `<g>`, then rerun
`tools/render_boot_splash.gd` for `assets/boot_splash.png`); fonts Dela
Gothic One (Latin subset) + Saira Semi Condensed (OFL, `assets/fonts/`),
via `UiTheme.display_font()` etc., HUD included.

Pixel UI: with the pixel look on (`Settings.video.pixel_size > 1`) the same
skin turns pixel art, live (`UiTheme.set_pixel_look`, synced from
`Settings.video_applied`): Silkscreen Bold + Pixelify Sans (OFL, imported
without antialiasing/hinting) replace the faces at the same sizes,
`LacquerBox.grid` rasterizes every plate on a `Tuning.ui.pixel_unit` grid
(stepped points, hard glow bands), the background dithers in cells, the
emblem is rasterized per UI pixel; 3D previews (`LobbyLineup`, lobby +
results) go through `UiTheme.configure_preview` (stretch_shrink from the
pixel size over the canvas scale, nearest filter) and pictures (stage
thumbnails) take `UiTheme.pixel_image_material()` (window-pixel blocks of
pixel size x `pixel_picture_scale`); both re-apply on `video_applied`.
Keep the Theme and the fonts `UiTheme`
hands out as the same objects (they are re-pointed in place: never cache a
font's base face or build a theme of your own from them). Pixel knobs:
"Pixel look" group of `UiTuning` (+ `HudTuning.pixel_timer_font_size`).
Check by eye: `tools/menu_shot.tscn`, `lobby_shot`, `results_shot`,
`arena_preview match=1` take `pixel=<n>`; `tests/ui_pixel_test`.

`PadSetup` autoload (web): opens the controller setup (`PadSetupScreen`)
when a pad nothing recognized presses a button, outside matches / loading;
a cancel isn't asked again that session. On web the engine names every pad
"Standard Gamepad Mapping", so `Prompts` detects the glyph style from the
browser's name and vendor (`WebGamepads.joy_name` / `vendor_id`).

Button legends (never button names in UI text, see root Rules): a
`PromptLabel` template (`{accept}`, `{back}`, `{@LIGHT}`... tokens in
`ui/input_prompts.gd`, the `Prompts` autoload: shared legends follow the
last device used, a lobby card its player's) drawn with Promptfont glyphs
(`ui/prompt_glyphs.gd`, `assets/fonts/promptfont/`, OFL; Xbox /
PlayStation / Nintendo styles, keycaps). Overrides: Settings > Controls
(`Bindings.prompt_device` / `pad_style`, saved in controls.cfg).

Touch (`docs/touch_controls.md`): a finger (or the engine's click from
one, `device == DEVICE_ID_EMULATION`) makes the touch screen the last
device (`Prompts.touch_active()`); a legend naming buttons then steps
aside, or shows its `PromptLabel.touch_template`. `TouchUi` autoload: a
Back button sending `ui_cancel` (a scene hides it with
`touch_back_visible()`). Value rows step by their arrow buttons, or by a
tap on the row as the finger lifts without travelling
(`MenuHelpers.tap_step`: left third back; they swallow every touch click,
`is_touch_click`). New screens: make every action a button or a tappable
row, Back = `ui_cancel`, and lay out upright too.
