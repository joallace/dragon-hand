# ui/

Widgets: `OptionSelector`, `NumberStepper`, `ConfirmPrompt`, `ResultsPlate`
(versus results: a fighter's tag, character and win pips). Screens live in
`scenes/menus/` (`scenes/menus/CLAUDE.md`).

Skin "Jade Lacquer" (lacquer black, jade focus, gold frames, ember danger):
`UiTheme` from `Tuning.ui` with `LacquerBox` styleboxes (pointed buttons,
framed cards), `AnimatedBackground` scale shader, `DragonEmblem` ("Coiled
Fist": art in `assets/ui/dragon_emblem.svg`, "keep" import, recoloured from
the palette; `icon.svg` embeds the same `<g>`, then rerun
`tools/render_boot_splash.gd` for `assets/boot_splash.png`); fonts Dela
Gothic One (Latin subset) + Saira Semi Condensed (OFL, `assets/fonts/`),
via `UiTheme.display_font()` etc., HUD included.

Button legends (never button names in UI text, see root Rules): a
`PromptLabel` template (`{accept}`, `{back}`, `{@LIGHT}`... tokens in
`ui/input_prompts.gd`, the `Prompts` autoload: shared legends follow the
last device used, a lobby card its player's) drawn with Promptfont glyphs
(`ui/prompt_glyphs.gd`, `assets/fonts/promptfont/`, OFL; Xbox /
PlayStation / Nintendo styles, keycaps). Overrides: Settings > Controls
(`Bindings.prompt_device` / `pad_style`, saved in controls.cfg).
