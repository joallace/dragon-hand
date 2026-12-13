# scenes/menus/

Main menu, unified lobby (`Lobby`, local and online: mode tabs on LB/RB, a
card per slot holding that player's own rows, X hops to other seats (CPUs,
the co-op ally), rules on the Y options overlay (pages on LB/RB while it is
open, `Lobby.option_pages`: co-op Run / Enemies / Ally, versus Match, then
Room for the room actions; a new rule row goes in a page list); rules/data in
`core/match/LobbyModel`: `rows_for` / `rule_rows` / `seat_rows`; one top
bar = room status + rules summary + Options / room buttons; character
preview: `LobbyLineup` strip of FighterVisuals in preview mode over the
cards, a `CharacterStrip` of roster portraits on each card (baked by
`tools/character_portraits.tscn`), card stat pips from `CharacterSheet` (derived, roster-relative) +
CharacterDef tagline/difficulty/traits written by `generate_moves.gd`;
by touch: tap a free card joins `Kind.TOUCH`, card rows step by tap
(`touch_row_for`), Ready / Leave / Add CPU under the touch player's card,
`ui_cancel` = `touch_back()`; `tests/touch_menus_test`),
join-online screen (recent hosts), settings hub (`SettingsScreen`: LB/RB
tabs Graphics / Audio / Controls / Online, pages in
`scenes/menus/settings/`; display changes are debounced then confirmed with
a revert countdown; also a pause-menu overlay with the Online page locked),
controls rebinding (`ControlsScreen`, embedded as the Controls tab; on web
also "Controller setup" and how each pad is read; on a touch screen the
"Upright touch screen" Deck / Overlay row), controller setup
(`PadSetupScreen`, web: a modal overlay under the root that swallows every
key / pad event, mutes the pad, asks each control with its glyph in all
three styles, then a live test view: hold Start saves, hold Back starts
over; the browser side behind a `Backend` the tests fake),
results (the match's fighters in a `LobbyLineup` with its own framing play
their victory or defeat once and hold it, `StateTracks.result_key`; one
sting (`results_victory` / `results_defeat`) as they start, and each
track's "sfx" beat cues via `FighterVisual.preview_cue`, once per frame; versus
under the headline in tally order, a `ResultsPlate` under each fighter
(tag, character, win pips; winners lit with a WINNER tab), co-op inside the stats card over each
player's column, the table taking the room left; online: rematch votes,
lobby, save replay; `tools/results_shot.tscn` screenshots each outcome).

Widgets, skin, fonts and button legends: `ui/CLAUDE.md`.
