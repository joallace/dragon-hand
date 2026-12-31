# scenes/menus/

Main menu, unified lobby (`Lobby`, local and online: mode tabs on LB/RB, a
card per slot holding that player's own rows, X hops to other seats (CPUs,
the co-op ally), rules on the Y options overlay (pages on LB/RB while it is
open, `Lobby.option_pages`: co-op Run / Enemies / Ally, versus Match, then
Room for the room actions; a new rule row goes in a page list); rules/data in
`core/match/LobbyModel`: `rows_for` / `rule_rows` / `seat_rows`; one top
bar = room status + rules summary + Options / room buttons; character
preview: `LobbyLineup` strip of FighterVisuals in preview mode over the
cards, a `CharacterStrip` of roster portraits on each card (one row
scrolling to keep the pick centred, the stage picker's chevrons and
fades; baked by
`tools/character_portraits.tscn`), card stat pips from `CharacterSheet` (derived, roster-relative) +
CharacterDef tagline/difficulty/traits written by `generate_moves.gd`;
by touch: tap a free card joins `Kind.TOUCH`, card rows step by their
arrow buttons or a tap (`touch_row_for`, `row_arrows`), Ready / Leave / Add
CPU under the touch player's card, `ui_cancel` = `touch_back()`;
`tests/touch_menus_test`; upright (`_apply_orientation`): stacked top bar,
cards two to a row keeping to their content, Ready / Leave stacked, the
lineup taking the height left with its columns ordered to the cards'
halves (`lineup_columns` / `lineup_column_of`)),
join-online screen (recent hosts), main menu (a saved solo run puts Continue
Story first; web: a fullscreen button in its top-right corner), settings hub (`SettingsScreen`: LB/RB
tabs Graphics / Audio / Controls / Online, pages in
`scenes/menus/settings/`; display changes are debounced then confirmed with
a revert countdown; web: Graphics' Fullscreen row instead, live through
`Settings.set_fullscreen`; also a pause-menu overlay with the Online page locked),
controls rebinding (`ControlsScreen`, embedded as the Controls tab; on web
also "Controller setup" and how each pad is read; on a touch screen the
"Upright touch screen" Deck / Overlay row), controller setup
(`PadSetupScreen`, web: a modal overlay under the root that swallows every
key / pad event, mutes the pad, asks each control with its glyph in all
three styles, then a live test view: hold Start saves, hold Back starts
over; the browser side behind a `Backend` the tests fake; the panel caps
at the screen's width, its buttons stack upright: `_fit_panel`),
results (the match's fighters in a `LobbyLineup` with its own framing play
their victory or defeat once and hold it, `StateTracks.result_key`; one
sting (`results_victory` / `results_defeat`) as they start, and each
track's "sfx" beat cues via `FighterVisual.preview_cue`, once per frame; versus
under the headline in tally order, a `ResultsPlate` under each fighter
(tag, character, win pips, `RunStats.VERSUS_ROWS`; winners lit with a WINNER tab), co-op inside the stats card over each
player's column, the table taking the room left; online: rematch votes,
lobby, save replay; `tools/results_shot.tscn` screenshots each outcome),
story (`StoryScreen`: with no run the `StoryFighterSelect` fills the
screen: menu column (its Difficulty button hidden until a run uses the
pick: `Tuning.ui.story_difficulty_shown`), a one-slot `LobbyLineup` as the big preview, the stat card
(`StatBars` with `font_size` / `pip_scale`), a sideways-scrolling portrait
strip; with a run the world map: `StoryMapView`, a low-poly globe
(one shader over a map baked from `StoryGlobeLand`:
`tools/generate_story_globe.tscn`; `dimmed` under the shop) with the nodes at their real lat / lon and
the miniature walking great-circle arcs (`FighterVisual.own_floor`: its
floor is the globe, not world y = 0), spun by drag / right stick
(`spin_by`, `recenter`) and swung in on by a new run (`play_intro`), behind
the `MapPanel` (`StoryCard`: picture of the stage under the cursor,
portrait, health bar, coin; Fight / Shop / Give / Go per exit; the panel
waits while the miniature walks);
or the shop (`StoryShopPanel`: a grid of picture tiles, item icons in
`assets/ui/shop/<item id>.svg`, portraits for moves and the ally; beside it
one live preview of the tile under the cursor: `BoonDemo` for a move,
`PassiveDemo` for a passive, `LobbyLineup` for the ally, `UpgradeGauge` for
an upgrade; by touch the first tap looks, the second buys; a new item needs
its icon, a new passive its `PassiveDemo` scene: `story_shop_demo_test`;
`menu_shot only=story_shop pick=<item id>`); a general just beaten: `StoryBoonPanel` first, a card per
power with a `BoonDemo` (a private `MatchDirector` in a SubViewport looping
that move on a sparring partner), then its choir celebration;
`menu_shot only=story_select,story_boon,story_boon_taken`; a party (2-4
players from the lobby's Story tab) shares the screen in turns: `acting()`
says whose, `may_act` drops the others' input, `_turn_at` goes round for
shop / give, `_readying` = everyone confirms the fight; shots with
`party=4`, `story_ready`).

Widgets, skin, fonts and button legends: `ui/CLAUDE.md`.
