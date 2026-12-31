class_name UiTuning
extends Resource
## Menu look & feel (data/tuning/ui.tres when present). Read by UiTheme and the
## menu screens in scenes/menus/. Change colors/sizes/timeouts here.

@export_group("Palette")
## Jade Lacquer: black lacquer ground, jade selection, gold frames, ember alarms.
@export var color_lacquer: Color = Color("0b1412")
@export var color_panel: Color = Color(0.078, 0.137, 0.122, 0.94)
## Idle button fill (a step above the panel).
@export var color_panel_raised: Color = Color("1a2e28")
@export var color_jade: Color = Color("2fbf8f")
@export var color_jade_dark: Color = Color("1d6e55")
@export var color_gold: Color = Color("e9b949")
@export var color_gold_light: Color = Color("f5d88a")
@export var color_ember: Color = Color("e0644b")
@export var color_text: Color = Color("ede6d6")
@export var color_text_dim: Color = Color("9fb3aa")
## Text on a jade (focused) fill.
@export var color_text_on_jade: Color = Color("0b1412")
@export var color_outline: Color = Color("050a09")
## Cursor / selected text on dark panels.
@export var color_focus: Color = Color("f5d88a")
@export var color_disabled: Color = Color("4a5c55")
@export var color_ready: Color = Color("4fe0a8")

@export_group("Fonts")
## Titles, names, timer, banners (Dela Gothic One, OFL, Latin subset).
@export var font_display_path: String = "res://assets/fonts/dela_gothic_one/DelaGothicOne-Regular.ttf"
## Buttons, rows, body (Saira Semi Condensed, OFL).
@export var font_body_path: String = "res://assets/fonts/saira_semi_condensed/SairaSemiCondensed-SemiBold.ttf"
@export var font_bold_path: String = "res://assets/fonts/saira_semi_condensed/SairaSemiCondensed-Bold.ttf"
## Extra letter spacing (px) of button and header text.
@export var font_button_spacing: int = 3
@export var font_title_spacing: int = 6
## Trims the display face's tall (CJK-sized) line box on titles (px, <= 0).
@export var font_title_trim_top: int = -10
@export var font_title_trim_bottom: int = -6
## Trims Saira's line box for tight stacks of short lines (lobby cards; px, <= 0).
@export var font_tight_trim_top: int = -4
@export var font_tight_trim_bottom: int = -4

@export_group("Sizes")
@export var font_title: int = 56
@export var font_header: int = 34
@export var font_button: int = 26
@export var font_body: int = 22
@export var font_hint: int = 18
## Title depth: a jade then a lacquer drop shadow (px down).
@export var title_shadow_offset: int = 4
@export var outline_text: int = 4
@export var button_min_size: Vector2 = Vector2(420, 48)
@export var corner_radius: int = 3
@export var border_width: int = 2
@export var focus_border_width: int = 2
## Depth (px) of the pointed ends of buttons.
@export var button_point: float = 14.0
## Glow around the focused button.
@export var focus_glow_size: float = 12.0
@export var focus_glow_alpha: float = 0.45
## Panels: thin gold line this far inside the border.
@export var panel_inner_line_inset: float = 6.0
@export var panel_inner_line_alpha: float = 0.35
@export var list_separation: int = 8

@export_group("Pixel look")
## With the pixel look on (Settings > Graphics), the UI goes pixel art too:
## these faces replace the ones above (same sizes; both have a ~0.7 em cap
## height like Saira / Dela Gothic, so layouts keep fitting), drawn without
## antialiasing (their .import), and LacquerBox plates step to a grid.
## Display face (titles, headers, HUD names / timer): Silkscreen Bold (OFL).
@export var pixel_font_display_path: String = "res://assets/fonts/silkscreen/Silkscreen-Bold.ttf"
## Body / button face: Pixelify Sans (OFL, variable weight 400..700).
@export var pixel_font_body_path: String = "res://assets/fonts/pixelify_sans/PixelifySans-Variable.ttf"
## Pixelify weights standing in for Saira SemiBold / Bold (its masters are
## 400 and 700: in-between weights put edges between font pixels).
@export var pixel_font_body_weight: int = 400
@export var pixel_font_bold_weight: int = 700
## Letter spacing (px) of buttons / the title (the pixel faces are wider).
@export var pixel_font_button_spacing: int = 1
@export var pixel_font_title_spacing: int = 2
## Size of one UI pixel (canvas px): plates, borders, glows and the emblem
## snap to this grid.
@export var pixel_unit: float = 2.0
## The focus glow as this many hard bands (fading out) instead of a blur.
@export var pixel_glow_bands: int = 2
## Animated background cell (canvas px), colour levels per channel
## (Bayer-dithered) and scale rim half-width (scale cell units; wider than
## the smooth 0.08 so the rims stay unbroken lines at this cell size).
@export var pixel_background_unit: float = 3.0
@export var pixel_background_levels: float = 32.0
@export var pixel_background_rim: float = 0.14
## Pictures (stage thumbnails / preview) in blocks of this many 3D pixels:
## they are smooth renders shown about 1:1, so 3D-sized blocks barely show.
@export var pixel_picture_scale: float = 2.0

@export_group("Button prompts")
## Glyph size relative to the text around it (Promptfont glyphs are 1 em).
@export var prompt_glyph_scale: float = 1.3
## A stick pushed past this switches the legends to the gamepad (Prompts).
@export var prompt_pad_axis_threshold: float = 0.5
## Keyboard keycaps, and the text keycap of keys without a glyph.
@export var prompt_key_color: Color = Color(1.0, 0.98, 0.92)
@export var prompt_keycap_text_color: Color = Color(0.05, 0.02, 0.0)
## Text keycap size relative to a glyph.
@export var prompt_keycap_text_scale: float = 0.6
## Pad buttons without a brand colour (shoulders, triggers, sticks, d-pad).
@export var prompt_pad_color: Color = Color(1.0, 0.98, 0.92)
## Face buttons per style, ordered bottom, right, left, top (Xbox A, B, X,
## Y). An empty array draws that style's face buttons in prompt_pad_color.
@export var prompt_xbox_face_colors: PackedColorArray = PackedColorArray([
	Color(0.38, 0.78, 0.25), Color(0.93, 0.25, 0.22), Color(0.2, 0.52, 0.95), Color(1.0, 0.78, 0.1)])
@export var prompt_playstation_face_colors: PackedColorArray = PackedColorArray([
	Color(0.49, 0.7, 0.95), Color(1.0, 0.4, 0.4), Color(0.9, 0.6, 0.79), Color(0.25, 0.89, 0.63)])
@export var prompt_nintendo_face_colors: PackedColorArray = PackedColorArray()

@export_group("Feel")
## Scale punch on button press.
@export var press_punch_scale: float = 0.92
@export var press_punch_time: float = 0.12
@export var background_speed: float = 0.25
## Backdrop dragon scales across the screen height, and their rim brightness.
@export var background_scale_count: float = 18.0
@export var background_rim_alpha: float = 0.22

@export_group("Controls screen")
## Seconds before an unanswered "Press a button..." prompt cancels.
@export var rebind_timeout_seconds: float = 5.0
## Minimum seconds after entering listening before input is accepted
## (plus the confirm press must have been released).
@export var rebind_arm_delay: float = 0.15
## Controller setup (PadSetupScreen, web): the panel's width, the size of
## the glyphs of the control asked for, and how long Start / Back are held
## to save / start over in its test view (a tap only tests the button).
@export var pad_setup_width: int = 1000
@export var pad_setup_glyph_size: int = 64
@export var pad_setup_hold_seconds: float = 1.0
## Its test view: rows per column (upright; sideways, where the height is
## short), and a stick counts as pushed past this.
@export var pad_setup_test_rows: int = 10
@export var pad_setup_test_rows_landscape: int = 7
@export var pad_setup_stick_threshold: float = 0.5
## Its panel's padding and the gap between its lines; its buttons' least
## width side by side (upright they stack at the panel's width).
@export var pad_setup_padding: int = 20
@export var pad_setup_separation: int = 8
@export var pad_setup_button_width: float = 200.0
## Its CanvasLayer: over menus, overlays and the loading curtain
## (Tuning.loading.layer).
@export var pad_setup_layer: int = 110

@export_group("Layout")
## Vertical gap between the main menu's title, subtitle, buttons and hint.
@export var main_menu_separation: int = 8
## Main menu emblem side (px) and the extra gap between tagline and buttons.
@export var main_menu_emblem_size: float = 124.0
@export var main_menu_title_gap: float = 4.0
## The fighter's portrait on Continue Story (px wide).
@export var main_menu_icon: int = 32
## Space (px) kept free above and below the main menu.
@export var main_menu_vertical_margin: float = 40.0
## When the menu is taller than that leaves (16:9: 1152x648), its buttons turn
## compact ("CompactButton": font size, plate padding, height)...
@export var compact_button_font: int = 22
@export var compact_button_padding_y: float = 3.0
@export var compact_button_height: float = 42.0
## ...then the emblem shrinks (px), down to this.
@export var main_menu_emblem_min_size: float = 56.0
## Minimum side margin (px) around the main menu on narrow / upright screens,
## and the smallest font size the title steps down to when fitting the width.
@export var main_menu_side_margin: float = 32.0
@export var main_menu_title_min_font: int = 24
## Tagline rules: length and thickness of the gold lines either side,
## shortest line before hiding them on narrow screens, and minimum font size.
@export var ruled_line_size: Vector2 = Vector2(56, 2)
@export var ruled_line_min_width: float = 12.0
@export var ruled_label_min_font: int = 12
## How-to-play overlay: space kept free around the panel (x: sides, y: top/bottom),
## sideways and upright.
@export var how_to_margin: Vector2 = Vector2(48, 20)
@export var how_to_margin_portrait: Vector2 = Vector2(12, 20)
## How-to-play grid gaps (x: between columns, y: between rows).
@export var how_to_grid_separation: Vector2i = Vector2i(40, 6)
## Pixels scrolled per ui_up / ui_down press (held keys repeat).
@export var how_to_scroll_step: float = 64.0
## Right-stick scroll speed (pixels per second at full deflection).
@export var how_to_stick_scroll_speed: float = 900.0
## Right-stick deflection below which the how-to-play list doesn't scroll.
@export var how_to_stick_deadzone: float = 0.3

@export_group("Join screen")
## Space kept free around the join screen (x: sides, y: top/bottom).
@export var join_margin: Vector2 = Vector2(24, 12)
## Gap between the mode tabs, the room bar, the cards, the rules line, the
## status and the hint lines.
@export var join_root_separation: int = 4
## Gap between the slot cards (and between the room bar's items).
@export var join_column_separation: int = 16
## Game mode tabs (LB / RB) at the top of the lobby, and the gap between them.
@export var join_tab_font: int = 26
@export var join_tab_separation: int = 24
## Player panel: "CHOOSE!" / "READY!" state line and the fighter name.
@export var join_state_font: int = 24
@export var join_character_font: int = 20
## Rows of a card under the fighter name (colour, team, CPU level) and the
## top bar's room status and rules summary.
@export var join_row_font: int = 17
## Opacity of a card nobody sits in.
@export var join_empty_card_alpha: float = 0.6
## "PRESS START" prompt of an empty card: lowest opacity and pulse speed.
@export var join_blink_min_alpha: float = 0.55
@export var join_blink_speed: float = 3.0
## Seconds a notice stays in the room bar (copied, port in use...).
@export var join_notice_seconds: float = 4.0
## Match options overlay: panel width, rule row font and gap, and the width
## of a row's "<" / ">" buttons (mouse / touch).
@export var join_options_width: float = 620.0
@export var join_options_row_font: int = 22
@export var join_row_separation: int = 2
@export var join_options_arrow_width: float = 56.0
## Border width of the P1/P2-coloured player panels.
@export var join_panel_border: int = 3
## More than two cards: they share the row with these smaller fonts and a
## thinner inner padding.
@export var join_compact_header_font: int = 20
@export var join_compact_state_font: int = 18
@export var join_compact_character_font: int = 17
@export var join_compact_panel_margin: int = 6
## Seconds between "all ready" and the match starting (cancel by un-readying).
@export var join_start_delay: float = 1.0
## Gap between a card's lines.
@export var join_card_separation: int = 2
## Top bar buttons (Options, Copy, Room code, Direct IP): font size and the
## plate's inner padding (x: each side, y: top / bottom).
@export var join_bar_font: int = 16
@export var join_bar_button_margin: Vector2 = Vector2(14, 3)

@export_group("Lobby character preview")
## Lineup strip above the cards (LobbyLineup): its height as a share of the
## screen (min px), the world height its orthographic camera frames (m: the
## tallest body + room for the aura), the camera's tilt down, the height
## it looks at (the strip's middle; the floor sits half a view below) and
## how far back it stands.
@export var lineup_height_ratio: float = 0.115
@export var lineup_min_height: float = 72.0
@export var lineup_view_height: float = 3.15
@export var lineup_camera_pitch_deg: float = 6.0
@export var lineup_look_y: float = 1.45
@export var lineup_camera_distance: float = 10.0
## Each fighter turns this far from the camera toward the lineup's centre
## (a VS stance); alone, it faces the camera.
@export var lineup_turn_deg: float = 28.0
## Key light (pitch, yaw in degrees) and ambient light of the strip.
@export var lineup_light_angles: Vector2 = Vector2(-45, -35)
@export var lineup_light_energy: float = 1.1
@export var lineup_ambient: Color = Color(0.55, 0.6, 0.58)
@export var lineup_ambient_energy: float = 0.6
## CharacterDef move roles a fighter shows off when picked, the first one
## with a move (an animated MoveTracks track reads best).
@export var lineup_showcase_roles: Array[StringName] = [&"heavy_high", &"finisher", &"heavy"]
## Boot warm-up (LobbyLineup.warm_up, on the main menu's first frames,
## behind the boot splash): an unseen lineup this many pixels square shows
## the base roster powered up for this many frames, so the lobby's first
## fighter and first ki aura don't compile their shaders (about a second
## each on the web build) or load their character then. The generals follow
## one at a time, for as many frames each, with a gap of this many frames
## before each step of a general's load (def, model, body).
@export var lineup_warmup_frames: int = 3
@export var lineup_warmup_gap_frames: int = 4
@export var lineup_warmup_size: float = 8.0
## Card info under the fighter's name: tagline, traits and stat bar fonts.
@export var lobby_info_font: int = 15
@export var lobby_compact_info_font: int = 13
## Character picker on a card: one row of portrait frames, one per
## character (px; the art: CharacterRegistry.portrait), scrolling sideways
## to keep the pick centred (eased over stage_scroll_seconds, like the stage
## picker); the gap between frames, the frame's border (the picked one: in
## the card's colour, one px thicker while the player's cursor is on it) and
## the opacity of the frames not picked. Compact (3-4 cards) keeps the
## 4-card upright lobby inside 648x1152 (tests/ui_layout_test).
@export var lobby_portrait_size: float = 64.0
@export var lobby_compact_portrait_size: float = 50.0
@export var lobby_portrait_gap: int = 6
@export var lobby_portrait_border: int = 2
@export var lobby_portrait_dim_alpha: float = 0.4
## The strip's "more this way" cues: chevrons beside it (stage_arrow_*
## look and bob, this size, this gap to the strip) and a lacquer fade this
## wide over the portraits cut off at an edge (stage_edge_fade_alpha).
@export var lobby_portrait_arrow_size: Vector2 = Vector2(12, 30)
@export var lobby_portrait_arrow_gap: int = 2
@export var lobby_portrait_fade_width: float = 28.0
## Stat bars side by side (POWER | SPEED, ...): fewer rows on the card.
@export var lobby_stat_columns: int = 2
## Stat bars: pips per bar (the roster's best = all lit), the most
## difficulty pips, a pip's size (px; compact cards: scaled), the gap
## between pips and rows, and the label column's share of the width.
@export var lobby_stat_pips: int = 5
@export var lobby_difficulty_max: int = 3
@export var lobby_pip_size: Vector2 = Vector2(12, 8)
@export var lobby_compact_pip_scale: float = 0.75
@export var lobby_pip_gap: float = 2.0
@export var lobby_stat_row_gap: float = 2.0
## Gap between two stat columns (px) and a label's room before its pips.
@export var lobby_stat_column_gap: float = 10.0
@export var lobby_stat_label_gap: float = 4.0
## An unlit pip's opacity (of the lit colour).
@export var lobby_pip_off_alpha: float = 0.18

## Stick deflection that counts as a menu direction on the join screen.
@export var stick_nav_threshold: float = 0.6

@export_group("Stage select")
## Outer margin (x, y) and the gap between the header, preview and grid.
@export var stage_margin: Vector2 = Vector2(40, 16)
@export var stage_margin_portrait: Vector2 = Vector2(16, 12)
@export var stage_separation: int = 10
## The cards sit in one strip that scrolls sideways (eased over this many
## seconds) to keep the focused card centred; past an edge cards are cut
## off under a fade this wide (lacquer, this opaque at the very edge).
@export var stage_scroll_seconds: float = 0.18
@export var stage_edge_fade_width: float = 72.0
@export var stage_edge_fade_alpha: float = 0.9
## The chevrons beside the strip (shown only while more cards lie that
## way): size, band thickness (share of the width), drop shadow offset, and
## a nudge of stage_arrow_bob pixels the way they point, stage_arrow_bob_hz
## times a second.
@export var stage_arrow_size: Vector2 = Vector2(22, 44)
@export var stage_arrow_thickness: float = 0.45
@export var stage_arrow_shadow: float = 2.0
@export var stage_arrow_bob: float = 5.0
@export var stage_arrow_bob_hz: float = 1.1
## Gap between a chevron and the strip.
@export var stage_arrow_gap: int = 8
## The pips under the strip (one per card, the focused one lit): size,
## gap, the unlit ones' opacity and size.
@export var stage_pip_size: float = 12.0
@export var stage_pip_separation: int = 10
@export var stage_pip_dim_alpha: float = 0.6
@export var stage_pip_dim_scale: float = 0.7
## A card's thumbnail size and the gap between cards.
@export var stage_card_size: Vector2 = Vector2(192, 108)
@export var stage_card_separation: int = 14
@export var stage_card_font: int = 18
## Unfocused cards are drawn this opaque, their gold border this opaque.
@export var stage_card_dim_alpha: float = 0.62
@export var stage_card_border_alpha: float = 0.35
## Gap between the big preview and the name / blurb column (sideways / upright).
@export var stage_body_separation: int = 28
@export var stage_body_separation_portrait: int = 12
## The focused stage: name / blurb font sizes, the info column's width, and
## the preview's aspect ratio (upright height bounds).
@export var stage_name_font: int = 46
@export var stage_name_font_portrait: int = 34
@export var stage_name_min_font: int = 20
@export var stage_blurb_font: int = 20
@export var stage_info_width: float = 340.0
@export var stage_preview_aspect: float = 1.7778
@export var stage_preview_max_height_ratio: float = 0.45
@export var stage_preview_min_height: float = 160.0
## The "?" on the Random card and on its preview, and how opaque the
## stages flipping past behind it are drawn.
@export var stage_random_glyph_font: int = 72
@export var stage_random_preview_glyph_font: int = 160
@export var stage_random_preview_alpha: float = 0.45
## Random's preview flips through the stages this often (0 = it doesn't).
@export var stage_random_cycle_seconds: float = 0.5
## A stage without a thumbnail yet (tools/stage_thumbnails): its card's fill.
@export var stage_missing_color: Color = Color("14231f")

@export_group("Story fighter select")
## Story mode's new-run screen (StoryFighterSelect): outer margin (x, y),
## the gap between the title, body, strip and prompt, and between the
## body's three columns (menu, big preview, info card).
@export var story_select_margin: Vector2 = Vector2(28, 14)
@export var story_select_separation: int = 4
@export var story_select_body_separation: int = 16
## Width of the side columns (menu on the left, info card on the right).
@export var story_select_side_width: float = 340.0
## The big preview: never shorter than this; framing (world height the
## camera shows, m, and the height it looks at) for one fighter.
@export var story_select_preview_min_height: float = 200.0
@export var story_select_view_height: float = 2.15
@export var story_select_look_y: float = 1.0
## The framing above fits a fighter up to this body_scale.y (CharacterDef);
## the preview scales once to the roster's tallest fighter (occupying 1.0 of
## the preview, feet pinned at the bottom) so shorter fighters stand at their
## true fraction ([0, 1]) without zooming per pick; horned / crested generals
## add this headroom ratio.
@export var story_select_fit_body_scale: float = 1.05
@export var story_select_fit_headroom: float = 0.08
## Info card: name (steps down to min for long names), tagline and strength /
## weakness font sizes, the stat bars' label size and pip scale (over
## lobby_pip_size), and the gaps between its sections and paired lines.
@export var story_select_name_font: int = 32
@export var story_select_name_min_font: int = 14
@export var story_select_tagline_font: int = 16
@export var story_select_trait_font: int = 16
@export var story_select_stat_font: int = 16
@export var story_select_pip_scale: float = 1.3
@export var story_select_info_separation: int = 10
@export var story_select_info_group_separation: int = 3
## The portrait strip: card picture size, gap between cards, picture-to-name
## gap, name font (steps down to min for long names), and how opaque the
## cards not picked are drawn.
@export var story_select_portrait_size: Vector2 = Vector2(104, 88)
@export var story_select_card_separation: int = 10
@export var story_select_card_label_gap: int = 3
@export var story_select_card_font: int = 15
@export var story_select_card_min_font: int = 10
@export var story_select_card_dim_alpha: float = 0.55
## A fighter without a portrait yet shows its initial, this share of the
## picture's height.
@export var story_select_initial_ratio: float = 0.5
## The difficulty button's choices and the one picked at first (the
## difficulty system itself is not in yet: the button stays hidden until a
## run uses the pick).
@export var story_difficulty_shown: bool = false
@export var story_difficulties: PackedStringArray = ["Easy", "Normal", "Hard"]
@export var story_difficulty_default: int = 1

@export_group("Results screen")
## Vertical gap between the headline, tally and button list (versus).
@export var results_separation: int = 30
## Tighter gap used by the co-op layout (headline, team line, table, buttons).
@export var results_coop_separation: int = 8
## Headline scale pulse: amplitude (fraction of size) and speed (rad/s).
@export var results_pulse_amount: float = 0.04
@export var results_pulse_speed: float = 4.0
## Versus headline when the winning team has 2+ fighters (their tags joined
## by Tuning.hud.text_team_join): "P1 & P3 WIN!".
@export var results_text_team_winner: String = "%s WIN!"
## Co-op stats table: min width of the row-label column / each player column,
## gaps between cells, and the tallest it may get before it scrolls (less
## when the screen has no room left for it, down to the min).
@export var results_label_col_width: int = 230
@export var results_player_col_width: int = 190
## Upright: the row labels' column, and the least a player's column gets
## when they share the screen's width (narrow: scaled upright canvases).
@export var results_label_col_width_portrait: int = 150
@export var results_player_col_min_width: int = 70
@export var results_player_col_min_width_narrow: int = 48
@export var results_table_h_gap_narrow: int = 8
## Room kept at the screen's sides by the headline (and, upright, the stats
## table: panel frame and padding included); the headline's font steps
## down to this size when a long name would not fit.
@export var results_side_margin: float = 40.0
@export var results_headline_min_font: int = 16
@export var results_table_h_gap: int = 18
@export var results_table_v_gap: int = 0
@export var results_table_max_height: int = 260
@export var results_table_min_height: int = 120
## Inner padding of the stats panel.
@export var results_panel_padding: int = 10
## Online (co-op and versus): the Rematch or Retry / Lobby / Save replay /
## Leave buttons go in a grid this many columns wide (under the stats table
## or the fighters' plates).
@export var results_online_coop_button_columns: int = 2
## Fighter lineup (a LobbyLineup: each fighter of the match plays its
## victory or defeat, StateTracks.result_key). Versus: a strip between the
## headline and the score line, its height a share of the screen's (min px),
## a column per fighter this wide (px). Co-op: inside the stats card, each
## fighter over its own column (height share, min px).
@export var results_lineup_height_ratio: float = 0.34
@export var results_lineup_min_height: float = 140.0
@export var results_lineup_slot_width: float = 360.0
@export var results_coop_lineup_height_ratio: float = 0.2
@export var results_coop_lineup_min_height: float = 100.0
## Lineup camera: the world height it shows and the height it looks at (m;
## the tallest victory pose fits, no ki aura to leave room for), and each
## fighter's turn toward the centre (deg).
@export var results_lineup_view_height: float = 2.75
@export var results_lineup_look_y: float = 1.25
@export var results_lineup_turn_deg: float = 20.0
## Seconds after the screen opens before the animations start (past the
## first frames' load hitch, so they play from their first frame).
@export var results_lineup_delay: float = 0.35
## Local co-op: Retry / Change Setup / Main Menu side by side (one row under
## the stats, leaving room for the fighters), each this wide (px).
@export var results_row_button_width: float = 300.0
## Versus plates (ResultsPlate), one under each fighter of the lineup: at
## most this wide (px), and this much narrower than its lineup column.
@export var results_plate_width: float = 210.0
@export var results_plate_gap: float = 16.0
## Inner padding (px) and the gap between its lines; the plates sit this
## far under the lineup (px; its floor leaves room).
@export var results_plate_padding: Vector2 = Vector2(14, 4)
@export var results_plate_line_gap: int = 2
@export var results_plate_lineup_gap: int = 0
## Tag (display font) / character name font sizes (tag steps down on narrow plates).
@export var results_plate_tag_font: int = 28
@export var results_plate_tag_min_font: int = 16
@export var results_plate_name_font: int = 16
## Versus stats under the pips (RunStats.VERSUS_ROWS): font, gap over them.
@export var results_plate_stat_font: int = 15
@export var results_plate_stat_gap: float = 4.0
## Win pips: one diamond per round needed to win (filled per round won), this
## big (px, the diamond's width and height) and this far apart; past
## max_pips rounds the plate shows the wins as a number instead.
@export var results_plate_pip_size: float = 20.0
@export var results_plate_min_pip_size: float = 10.0
@export var results_plate_pip_gap: float = 8.0
@export var results_plate_pip_border: float = 2.0
@export var results_plate_max_pips: int = 5
## A winner's pips glow this far past their edge (px), at this alpha.
@export var results_plate_pip_glow: float = 5.0
@export var results_plate_pip_glow_alpha: float = 0.3
## The winning team's plates: lit (the panel mixed this much toward the
## slot colour) with a glow (alpha, px) and a tab on the top edge.
@export var results_plate_win_fill_mix: float = 0.3
@export var results_plate_glow_alpha: float = 0.6
@export var results_plate_glow_size: float = 12.0
@export var results_text_winner: String = "WINNER"
@export var results_plate_tab_font: int = 15
## The tab's point depth and side padding (px); it reaches this far down
## into the plate (every plate's top and bottom padding grow by it, so the
## lines stay centred), the rest above it.
@export var results_plate_tab_point: float = 8.0
@export var results_plate_tab_padding: float = 16.0
@export var results_plate_tab_overlap: float = 8.0
## The losing plates (not in a draw) are tinted by this (dimmed).
@export var results_plate_dim: Color = Color(0.6, 0.6, 0.6, 1.0)

@export_group("Online screens")
## Settings and join-online screens: gap between the title, rows and footer.
@export var online_separation: int = 14
## Width of the text fields (profile name, port, address).
@export var online_field_width: int = 420
## Label column width on the settings screen's text-field rows.
@export var online_label_width: int = 220
## Recent hosts list: tallest it gets before it scrolls, row height, and the
## size of each row's delete ("x") button.
@export var online_recent_max_height: int = 260
@export var online_recent_row_height: int = 46
@export var online_delete_button_size: Vector2 = Vector2(56, 46)
## Width of the story screen's notices and prompts, at most (px).
@export var story_text_width: float = 820.0
## Story shop (StoryShopPanel): the picture tiles and the preview beside them
## (landscape) or over them (upright), at most this big together (px); the
## preview's share of the width / the height, and the gap between things.
@export var shop_body_size: Vector2 = Vector2(1040, 470)
@export var shop_body_size_portrait: Vector2 = Vector2(620, 960)
@export var shop_body_min_height: float = 260.0
@export var shop_preview_share: float = 0.49
@export var shop_preview_share_portrait: float = 0.48
@export var shop_gap: int = 14
## Room kept for the button legend under it.
@export var shop_prompt_height: float = 34.0
## A tile: size, room round its picture, its price's font and coin, the
## fighter badge in its corner, how opaque one that can't be bought is, and
## the count pips (px).
@export var shop_tile_size: Vector2 = Vector2(104, 92)
@export var shop_tile_gap: int = 8
@export var shop_tile_padding: float = 7.0
@export var shop_price_font: int = 19
@export var shop_price_height: float = 24.0
## The role over a move's portrait ("Super 1").
@export var shop_role_font: int = 13
@export var shop_badge_size: float = 26.0
@export var shop_blocked_alpha: float = 0.42
@export var shop_pip_size: float = 8.0
@export var shop_pip_gap: float = 4.0
## The header's portrait, health gauge and purse font.
@export var shop_portrait_size: float = 52.0
@export var shop_health_size: Vector2 = Vector2(180, 16)
@export var shop_purse_font: int = 28
## The preview: its picture's share of the stage's height, the picture in the
## corner while the live preview plays, fonts, and how long the cursor rests
## on a tile before the live preview starts (s; building one costs a hitch).
@export var shop_picture_share: float = 0.72
@export var shop_corner_size: float = 60.0
@export var shop_name_font: int = 26
@export var shop_name_min_font: int = 15
@export var shop_text_font: int = 18
@export var shop_live_delay: float = 0.22
## Before / after gauge: height, slant (of its height), gap between parts,
## empty part's opacity, pulse of what a purchase adds.
@export var shop_gauge_height: float = 18.0
@export var shop_gauge_skew: float = 0.45
@export var shop_gauge_gap: float = 5.0
@export var shop_gauge_empty_alpha: float = 0.75
@export var shop_gauge_pulse_hz: float = 1.1
## The passives' demos (PassiveDemo): health before Second Wind's
## blow (share of its damage),
## where Gold Sense's coin lands (0 = the usual magnet's edge, 1 = the
## passive's) and from how high, frames between Ki Thief's presses.
@export var shop_demo_low_health: float = 0.6
@export var shop_demo_coin_reach: float = 0.7
@export var shop_demo_coin_height: float = 1.6
@export var shop_demo_press_frames: int = 14
## A beaten general's powers (StoryBoonPanel): cards side by side, stacked
## upright (px); the gap between them, the general's portrait over them and
## the fonts of a power's name (at most / at least) and its input.
@export var boon_card_size: Vector2 = Vector2(420, 400)
@export var boon_card_size_portrait: Vector2 = Vector2(520, 380)
@export var boon_card_gap: int = 28
@export var boon_card_padding: float = 6.0
@export var boon_portrait_size: float = 72.0
@export var boon_owner_size: float = 52.0
@export var boon_name_font: int = 26
@export var boon_name_min_font: int = 16
@export var boon_input_font: int = 24
## Light in the giving general's colour behind the demo, and how dark the
## card without the focus is.
@export var boon_glow_alpha: float = 0.5
@export var boon_unfocused_tint: Color = Color(0.5, 0.54, 0.52)
@export var boon_focus_scale: float = 1.04
## The focused card's border and glow, times the other widgets'.
@export var boon_focus_border: float = 2.0
@export var boon_focus_glow: float = 1.5
@export var boon_focus_seconds: float = 0.15
## Cards rise in one after the other (s, px); no pick before the last is in.
@export var boon_in_seconds: float = 0.45
@export var boon_in_stagger: float = 0.12
@export var boon_in_rise: float = 70.0
## The pick: the others leave, the card moves to the middle and grows, a
## flash, rays turning behind it (deg/s), sparks; after boon_hold_seconds (or
## a press, from boon_skip_seconds on) it all fades out to the map.
@export var boon_pick_seconds: float = 0.55
@export var boon_pick_scale: float = 1.12
@export var boon_flash_alpha: float = 0.75
@export var boon_flash_seconds: float = 0.7
@export var boon_ray_count: int = 14
@export var boon_ray_alpha: float = 0.42
@export var boon_ray_speed_deg: float = 14.0
## A ray's half width (share of its slice: thinnest, and more per step of 3).
@export var boon_ray_width: Vector2 = Vector2(0.16, 0.1)
## Sparks: how many, size (px), speed (least / most) and half the area they
## start in (shares of the screen), spread (deg).
@export var boon_spark_count: int = 60
@export var boon_spark_size: float = 5.0
@export var boon_spark_speed: Vector2 = Vector2(0.06, 0.2)
@export var boon_spark_area: Vector2 = Vector2(0.4, 0.35)
@export var boon_spark_spread_deg: float = 20.0
@export var boon_hold_seconds: float = 3.8
@export var boon_skip_seconds: float = 1.0
@export var boon_out_seconds: float = 0.4
## The demo in a card (BoonDemo): the fighters start this far apart (m), plus
## this share of the move's lunge; a leap starts at this share of its range;
## a ki or fire move this far away; never farther than the last.
@export var boon_demo_gap: float = 1.2
@export var boon_demo_lunge_share: float = 0.8
@export var boon_demo_leap_share: float = 0.6
@export var boon_demo_spawn_gap: float = 2.6
@export var boon_demo_max_gap: float = 4.5
## Its loop (frames): stance, the move, a hold on the outcome, at most this
## long in all; the cut back to the start hides in a fade.
@export var boon_demo_wait_frames: int = 36
@export var boon_demo_hold_frames: int = 40
@export var boon_demo_max_frames: int = 260
@export var boon_demo_fade_frames: int = 9
## Its camera: around the pair (deg: 90 = straight from the side, 180 = the
## fighter's front), tilt down, field of view, height shown (m, scaled with
## the body), room beside the pair (m), how far apart it still frames both (m), how fast
## it follows (per second).
@export var boon_demo_camera_yaw_deg: float = 105.0
@export var boon_demo_camera_pitch_deg: float = 9.0
@export var boon_demo_fov: float = 32.0
@export var boon_demo_view_height: float = 2.5
@export var boon_demo_view_margin: float = 1.9
@export var boon_demo_view_gap: float = 6.5
@export var boon_demo_camera_follow: float = 9.0
@export var boon_demo_floor_radius: float = 6.0
@export var boon_demo_floor_rim: float = 0.12
@export var boon_demo_floor_rim_darken: float = 0.35
## Story world map (StoryMapView): a globe the miniature walks over. Its
## radius (m), the miniature's (and the generals') scale on it, and the
## globe's facets (longitude x latitude cells).
@export var story_map_globe_radius: float = 10.0
@export var story_map_miniature_scale: float = 0.55
@export var story_map_globe_cells: Vector2i = Vector2i(200, 100)
## The camera following the miniature: height above the surface (m), how
## far it leans back south (deg, 0 = straight down), field of view, how fast
## it catches up (per second).
@export var story_map_camera_distance: float = 15.0
@export var story_map_camera_tilt_deg: float = 22.0
@export var story_map_camera_fov: float = 40.0
@export var story_map_camera_follow: float = 3.0
## Landscape: how far west of the miniature the camera aims (m on the
## surface, x), so it stands clear of the side panel; upright: how far
## south (y).
@export var story_map_camera_offset: Vector2 = Vector2(3.2, 2.4)
## Spinning the globe (mouse / finger drag, right stick): stick speed at full
## tilt (deg/s) and its dead zone, how far north / south the view may go
## (deg of latitude), how fast a flicked globe slows down (per second), how
## fast the view returns to the miniature (per second), and how much farther
## the camera stands while the view is away from it (ratio of its distance).
@export var story_map_spin_stick_speed: float = 110.0
@export var story_map_spin_deadzone: float = 0.2
@export var story_map_spin_max_lat: float = 72.0
@export var story_map_spin_friction: float = 4.0
@export var story_map_spin_max_flick: float = 360.0
@export var story_map_spin_return: float = 4.0
@export var story_map_spin_zoom_out: float = 1.35
## A new run's opening: the camera starts story_map_intro_distance times as
## far, story_map_intro_turn_deg of longitude away and over the equator, and
## swings in on the miniature; then the panel slides in from its edge (s, px).
@export var story_map_intro_seconds: float = 2.8
@export var story_map_intro_distance: float = 3.2
@export var story_map_intro_turn_deg: float = 200.0
@export var story_map_panel_in_seconds: float = 0.35
@export var story_map_panel_in_slide: float = 60.0
## Walking speed of the miniature (m/s on the globe) and how fast it turns
## (deg/s).
@export var story_map_walk_speed: float = 3.0
@export var story_map_turn_speed: float = 540.0
## Globe colours: land by climate (grass, wet forest, desert, cold tundra),
## bare rock up the mountains, the sand of the shores, open sea and the
## shallows by the coast, ice (around story_map_ice_lat).
@export var story_map_land_color: Color = Color("4f8a4a")
@export var story_map_land_dark: Color = Color("2c6240")
@export var story_map_desert_color: Color = Color("c2a05e")
@export var story_map_tundra_color: Color = Color("7d8b72")
@export var story_map_rock_color: Color = Color("7a6e62")
@export var story_map_sand_color: Color = Color("d8c48c")
@export var story_map_sea_color: Color = Color("174a70")
@export var story_map_shallows_color: Color = Color("2f94a0")
@export var story_map_ice_color: Color = Color("d8e6ea")
@export var story_map_ice_lat: float = 70.0
## How far the sea lies under the land and the highest peak stands over it (m).
@export var story_map_sea_depth: float = 0.1
@export var story_map_relief: float = 0.6
## The sea's moving ripples: share of its brightness each of the three waves
## that cross on it adds or takes.
@export var story_map_shimmer: float = 0.05
## The air around the globe: its colour, how far it reaches (ratio of the
## globe's radius), its glow around the edge and over the globe's own rim.
@export var story_map_air_color: Color = Color("4fc3c0")
@export var story_map_air_reach: float = 1.16
@export var story_map_air_glow: float = 0.5
@export var story_map_air_rim: float = 0.45
## The sky behind it: night, a band of dust, the stars; how far off (m).
@export var story_map_sky_color: Color = Color("060d16")
@export var story_map_nebula_color: Color = Color("12383f")
@export var story_map_star_color: Color = Color("f4ead2")
@export var story_map_sky_radius: float = 200.0
## The map while the shop is over it (multiplies its colours), and how fast
## it gets there (per second).
@export var story_map_dimmed: Color = Color(0.35, 0.38, 0.42)
@export var story_map_dim_speed: float = 8.0
## Path dots along the arcs: walked, open (can be walked), not taken; dot
## size and spacing (m).
@export var story_map_path_walked: Color = Color("e9b949")
@export var story_map_path_open: Color = Color("ede6d6")
@export var story_map_path_closed: Color = Color("4a5c55")
@export var story_map_path_dot: float = 0.14
@export var story_map_path_spacing: float = 0.32
## Node plinths: radius (m), height (m); the label above (m, Label3D font
## size and pixel size); the picked exit's ring pulse (Hz).
@export var story_map_node_radius: float = 0.45
@export var story_map_node_height: float = 0.12
@export var story_map_label_height: float = 1.25
@export var story_map_label_font: int = 40
@export var story_map_label_pixel: float = 0.0065
## Labels keep off each other, the fighters and the panel (StoryMapView
## tries spots around the node): gap kept between them (share of the label's
## line height), distance from the node of the spots beside and under it (m),
## and how fast a label slides to its spot and fades (per second).
@export var story_map_label_gap: float = 0.15
@export var story_map_label_reach: float = 0.65
@export var story_map_label_ease: float = 10.0
## The dark plate behind a label: its colour and its margin around the text
## (share of the font size).
@export var story_map_label_plate: Color = Color(0.03, 0.07, 0.08, 0.72)
@export var story_map_label_pad: Vector2 = Vector2(0.3, 0.04)
## Room a fighter on the globe takes up (m, at its scale 1): width, height.
@export var story_map_fighter_room: Vector2 = Vector2(1.1, 2.0)
@export var story_map_pulse_hz: float = 1.5
## Generals waiting on the next fights are drawn as dark silhouettes.
@export var story_map_silhouette: Color = Color(0.05, 0.05, 0.06)
## At a fight still to win the miniature and the general face each other
## across the node: distance between them (m), and a fight plinth's stretch
## to hold both (ratio, east-west and height: a hair lower than the others,
## which it may overlap where two stops are close).
@export var story_map_face_off_gap: float = 1.05
@export var story_map_face_off_plinth: Vector2 = Vector2(1.6, 0.93)
## The map screen's side panel: width (landscape), its margin from the
## screen edge, and the share of an upright screen's height it may take.
@export var story_map_panel_width: float = 440.0
@export var story_map_panel_margin: Vector2 = Vector2(28, 24)
@export var story_map_panel_portrait_ratio: float = 0.5
## The panel's card: the stage picture's height (landscape / upright), its
## name (shrinks to fit) and the small line over it, the portrait's side, the
## health bar's height, the coin and its number, and the portrait on a
## fight / go button.
@export var story_map_banner_height: float = 120.0
@export var story_map_banner_height_portrait: float = 112.0
## Which part of the picture a banner too low for it keeps (0 top .. 1 bottom).
@export var story_map_banner_crop: float = 0.3
@export var story_map_banner_shade: float = 0.85
@export var story_map_banner_emblem: float = 52.0
@export var story_map_name_font: int = 26
@export var story_map_name_min_font: int = 14
@export var story_map_kicker_font: int = 16
@export var story_map_portrait_size: float = 76.0
## A party's card: a shorter picture and a slim row per player.
@export var story_map_party_banner_height: float = 84.0
@export var story_map_party_portrait_size: float = 40.0
@export var story_map_party_health_height: float = 12.0
@export var story_map_party_font: int = 16
@export var story_map_health_height: float = 18.0
@export var story_map_coin_size: float = 24.0
@export var story_map_button_icon: int = 44
@export var story_map_button_font: int = 18
@export var story_map_button_line_spacing: int = -6
@export var story_map_button_separation: int = 5
@export var story_map_text_outline: int = 6
@export var story_map_card_separation: int = 8
## Inner padding on each side of the panel.
@export var story_map_panel_padding: float = 18.0
## Status / error line colours.
@export var color_error: Color = Color(1.0, 0.4, 0.35)
@export var color_ok: Color = Color(0.35, 1.0, 0.4)
## Web, online: a tab hidden (or unfocused) at least this long shows the
## "keep this tab in front" warning when the player comes back, for
## background_tab_warning_seconds (any key / click dismisses it).
@export var background_tab_min_hidden_seconds: float = 1.0
@export var background_tab_warning_seconds: float = 8.0
## Its distance from the top of the screen, max width and upright font size.
@export var background_tab_warning_margin: int = 24
@export var background_tab_warning_max_width: float = 760.0
@export var background_tab_warning_font_portrait: int = 22

@export_group("Settings screen")
## Gap between the title, tab bar, page and footer; outer margin (x, y).
@export var settings_separation: int = 8
@export var settings_margin: Vector2 = Vector2(80, 16)
## Tab bar: gap between tabs, tab font size.
@export var settings_tab_separation: int = 28
@export var settings_tab_font: int = 30
## Width of the option rows on the Graphics / Audio / Online pages.
@export var settings_row_width: int = 640
## Controls screen: gap between the controls of a pair (Player / Device...)
## side by side (upright they stack, list_separation apart).
@export var controls_pair_separation: int = 40
## Frame of the focused fixed row (px).
@export var controls_info_focus_width: int = 2
## Number steppers: held repeats before the fast step kicks in.
@export var stepper_fast_after_repeats: int = 6
## Host port stepper: fast (held) step.
@export var port_step_fast: int = 100
## Confirm prompts (reset, keep display settings): panel padding and width.
@export var confirm_padding: int = 28
@export var confirm_width: int = 620

@export_group("Step arrows")
## The "<" / ">" buttons of a value row (StepArrow: a small plate with a
## chevron): size on settings / options rows, inset from the row's ends,
## and the chevron's share of the plate (width, height).
@export var step_arrow_size: Vector2 = Vector2(40, 40)
@export var step_arrow_inset: float = 6.0
@export var step_arrow_chevron: Vector2 = Vector2(0.32, 0.5)
## A value row's text that doesn't fit between its arrows steps its font
## down to this size (then trims with an ellipsis).
@export var step_row_min_font: int = 16
## Gap between a value row's arrows and its label / value (px).
@export var step_row_text_gap: float = 12.0
## On a lobby card's rows (fighter, colour, team, level): upright a thumb's
## target that keeps the card short; sideways as tall as the row (y 0: four
## cards across must keep to the screen; the row itself takes taps too).
@export var join_step_arrow_size: Vector2 = Vector2(40, 34)
@export var join_step_arrow_size_landscape: Vector2 = Vector2(28, 0)
## Gap between the touch player's Ready / Leave buttons under their card
## (side by side, or stacked on a narrow card).
@export var join_touch_button_gap: int = 8

@export_group("Fullscreen button")
## The main menu's corner toggle (web, FullscreenButton): size, gap from the
## screen's corner, and its glyph: margin inside the plate and arm length /
## thickness of the corner marks (fractions of the glyph's side).
@export var fullscreen_button_size: Vector2 = Vector2(56, 56)
@export var fullscreen_button_margin: Vector2 = Vector2(14, 12)
@export var fullscreen_glyph_margin: float = 0.22
@export var fullscreen_glyph_arm: float = 0.34
@export var fullscreen_glyph_thickness: float = 0.1

@export_group("Upright")
## Upright screens (MenuHelpers.is_portrait: a phone held upright, 648
## canvas units across). Settings: outer margin and tab font; the rows take
## the page's width up to settings_row_width, less this gutter (the scroll
## bar's room).
@export var settings_margin_portrait: Vector2 = Vector2(16, 16)
## Settings / Controls title size upright (clear of TouchUi's Back).
@export var title_font_portrait: int = 34
@export var settings_tab_font_portrait: int = 20
@export var settings_tab_separation_portrait: int = 14
@export var settings_row_gutter: int = 16
## Lobby: the stacked top bar's line gap (room status, rules, buttons), and
## the status line's font (it wraps on the narrow screen).
@export var join_bar_stack_separation: int = 4
@export var join_status_font_portrait: int = 24
## Lobby upright: the fighters' strip takes the height the cards leave, at
## least this (a 16:9 phone with four cards leaves little), and draws the
## fighters no taller than this many column widths (LobbyLineup
## max_height_per_column: open sky above them on a tall phone).
@export var lineup_min_height_portrait: float = 64.0
@export var lineup_portrait_height_per_column: float = 2.6
## Upright tab buttons (settings tabs, the lobby's options pages) drop
## their plate's padding for this much a side (MenuHelpers.set_slim_tab).
@export var tab_slim_padding: float = 6.0
## Breathing room (px) kept between TouchUi's Back button and adjacent
## headers / tabs / panels upright.
@export var back_clearance_gap: float = 8.0
## Upright canvases narrower than this (e.g. 125%+ UI scale on a phone) use
## tighter margins, row arrows and column gaps.
@export var portrait_narrow_width: float = 600.0
@export var join_step_arrow_height_narrow: float = 24.0
## Lobby mode tabs upright: font size (down to the min to stay beside Back)
## and separation.
@export var join_tab_font_portrait: int = 24
@export var join_tab_min_font_portrait: int = 17
@export var join_tab_separation_portrait: int = 16
## Smallest tab font size when fitting narrow upright screens (125%+ UI scale).
@export var settings_tab_min_font: int = 14
## Controls screen row horizontal padding upright (extra right room for scrollbar),
## and fixed combo font size on narrow scaled portrait screens.
@export var controls_row_padding_portrait: float = 12.0
@export var controls_row_right_padding_portrait: float = 18.0
@export var controls_combo_font_narrow: int = 15
## Pause menu button width (capped to the screen width upright).
@export var pause_button_width: float = 380.0
