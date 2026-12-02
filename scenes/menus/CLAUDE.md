# scenes/menus/

Main menu, unified lobby (`Lobby`, local and online: mode tabs on LB/RB, a
card per slot holding that player's own rows, X hops to other seats (CPUs,
the co-op ally), rules on the Y options overlay; rules/data in
`core/match/LobbyModel`: `rows_for` / `rule_rows` / `seat_rows`; one top
bar = room status + rules summary + Options / room buttons; character
preview: `LobbyLineup` strip of FighterVisuals in preview mode over the
cards, a `CharacterStrip` of roster portraits on each card (baked by
`tools/character_portraits.tscn`), card stat pips from `CharacterSheet` (derived, roster-relative) +
CharacterDef tagline/difficulty/traits written by `generate_moves.gd`),
join-online screen (recent hosts), settings hub (`SettingsScreen`: LB/RB
tabs Graphics / Audio / Controls / Online, pages in
`scenes/menus/settings/`; display changes are debounced then confirmed with
a revert countdown; also a pause-menu overlay with the Online page locked),
controls rebinding (`ControlsScreen`, embedded as the Controls tab),
results (online: rematch votes, lobby, save replay).

Widgets, skin, fonts and button legends: `ui/CLAUDE.md`.
