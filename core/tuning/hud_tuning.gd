class_name HudTuning
extends Resource
## Match HUD look & timings (presentation only). Edit data/tuning/hud.tres.
## Sizes are in canvas pixels of the base viewport (stretch mode scales them).

@export_group("Fonts")
## Every HUD label uses the menus' display font (UiTheme.display_font()).
@export var name_font_size: int = 22
@export var timer_font_size: int = 40
## The timer with the pixel look's UI (wider digits; fits the disc).
@export var pixel_timer_font_size: int = 30
@export var combo_font_size: int = 40
## Per-player callouts (GUARD CRASH / THROW BREAK / COUNTER) under the combo.
@export var callout_font_size: int = 30
@export var announce_font_size: int = 96
@export var outline_size: int = 5

@export_group("Layout")
@export var top_margin: float = 14.0
@export var side_margin: float = 18.0
## Gap between the two health bars, where the timer sits.
@export var center_gap: float = 110.0
@export var health_bar_height: float = 24.0
@export var ki_bar_height: float = 12.0
## Furnace skill heat bar height under the ki gauge (regular / compact panels).
@export var heat_bar_height: float = 7.0
@export var stack_heat_bar_height: float = 5.0
## Ki gauge width as a fraction of the health bar width.
@export_range(0.2, 1.0) var ki_width_ratio: float = 0.62
@export var ki_segment_gap: float = 4.0
## Slant of the bar ends (px) for a dynamic look.
@export var bar_skew: float = 10.0
@export var pip_size: float = 12.0
## Round pip slant (StyleBoxFlat skew).
@export var pip_skew: float = 0.45
## Round timer: lacquer disc with a gold ring behind the seconds.
@export var timer_disc_radius: float = 34.0
@export var timer_disc_ring_width: float = 3.0
@export var divider_width: float = 4.0
## Versus with 3-4 fighters: teammates (or the 3rd / 4th FFA fighter) share
## their side in columns (one HUD row; the side's first panel at the screen
## edge). Compact panels: column gap, name font, bar heights, combo /
## callout fonts (sized so the longest callout fits a column).
@export var stack_column_gap: float = 16.0
@export var stack_name_font_size: int = 18
@export var stack_health_bar_height: float = 16.0
@export var stack_ki_bar_height: float = 8.0
@export var stack_combo_font_size: int = 30
@export var stack_callout_font_size: int = 24

@export_group("Colors")
## Jade Lacquer (Tuning.ui): lacquer ground, jade health, gold frames and ki,
## ember for danger.
@export var bar_bg_color: Color = Color(0.043, 0.078, 0.071, 0.9)
@export var bar_border_color: Color = Color(0.914, 0.725, 0.286)
@export var health_high_color: Color = Color(0.247, 0.831, 0.62)
## One-bar health (health_per_bar = 0) blends low -> mid -> high (through
## gold, not a muddy mix).
@export var health_mid_color: Color = Color(0.914, 0.725, 0.286)
@export var health_low_color: Color = Color(0.878, 0.392, 0.294)
@export var health_trail_color: Color = Color(0.929, 0.902, 0.839, 0.85)
@export var ki_full_color: Color = Color(0.914, 0.725, 0.286)
@export var ki_partial_color: Color = Color(0.54, 0.416, 0.133)
@export var ki_empty_color: Color = Color(0.043, 0.078, 0.071, 0.85)
@export var ki_denied_color: Color = Color(0.878, 0.392, 0.294)
## Furnace skill heat bar colours: warm ember -> white-hot -> vent flash.
@export var heat_low_color: Color = Color(0.95, 0.48, 0.14)
@export var heat_high_color: Color = Color(1.0, 0.88, 0.42)
@export var heat_vent_color: Color = Color(0.85, 0.92, 1.0)
@export var pip_empty_color: Color = Color(0.043, 0.078, 0.071, 0.85)
@export var pip_won_color: Color = Color(0.914, 0.725, 0.286)
@export var text_color: Color = Color(0.929, 0.902, 0.839)
@export var outline_color: Color = Color(0.02, 0.039, 0.035)
@export var announce_color: Color = Color(0.961, 0.847, 0.541)
@export var ko_color: Color = Color(0.878, 0.392, 0.294)
@export var divider_color: Color = Color(0, 0, 0)
@export var pause_dim_color: Color = Color(0.02, 0.039, 0.035, 0.75)
@export var guard_crash_color: Color = Color(0.878, 0.392, 0.294)
@export var throw_break_color: Color = Color(0.85, 0.95, 1.0)
@export var counter_color: Color = Color(0.961, 0.847, 0.541)

@export_group("Health layers")
## BT3-style stacked health. A character's bar count is its
## CharacterDef.health_bars (Sprite 2, Brawler / Titan 3, Bulk 4, 5 kept
## for bosses); one without a count gets one bar per this much max health
## (rounded). 0 = one bar shading health_low -> mid -> high.
@export var health_per_bar: float = 250.0
@export var health_max_bars: int = 8
## Layer colours, the LAST layer first (cycled past the end): ember, gold,
## jade, then cooler tones for the extra bars of tougher fighters.
@export var health_layer_colors: PackedColorArray = PackedColorArray([
	Color(0.878, 0.392, 0.294), Color(0.914, 0.725, 0.286), Color(0.247, 0.831, 0.62),
	Color(0.267, 0.639, 0.851), Color(0.663, 0.486, 0.906), Color(0.929, 0.902, 0.839)])
## The next layer shows under the current one at this brightness.
@export_range(0.0, 1.0) var health_under_dim: float = 0.5
## Flash over the bar when a layer breaks (s, colour at its start).
@export var health_break_flash: float = 0.22
@export var health_break_flash_color: Color = Color(1.0, 1.0, 1.0, 0.75)
## Stock squares (layers left under the current one): side as a fraction
## of the bar height, gap in px.
@export_range(0.0, 1.0) var health_stock_ratio: float = 0.32
@export var health_stock_gap: float = 3.0
## Low health: on its last layer (a one-bar fighter: at or under
## health_one_bar_low_ratio) the bar glows, pulsing at health_low_glow_hz:
## a halo around it (alpha health_low_glow_min..max of
## health_low_glow_color, health_low_glow_width px), and the fill and frame
## heat up toward health_low_glow_fill_color (by up to health_low_glow_fill;
## a hot pale colour, so it shows on the ember last layer). The fighter
## plays its hurt idle (AnimTuning).
@export_range(0.0, 1.0) var health_one_bar_low_ratio: float = 0.3
@export var health_low_glow_color: Color = Color(1.0, 0.42, 0.25, 1.0)
@export var health_low_glow_fill_color: Color = Color(1.0, 0.9, 0.7, 1.0)
@export var health_low_glow_hz: float = 1.6
@export_range(0.0, 1.0) var health_low_glow_min: float = 0.25
@export_range(0.0, 1.0) var health_low_glow_max: float = 1.0
@export var health_low_glow_width: float = 16.0
@export_range(0.0, 1.0) var health_low_glow_fill: float = 0.55

@export_group("Timings (seconds)")
@export var health_trail_delay: float = 0.5
## Trail drain speed in health ratio per second.
@export var health_trail_speed: float = 0.7
@export var ki_denied_flash: float = 0.4
@export var combo_min_hits: int = 2
@export var combo_linger: float = 1.2
@export var callout_hold: float = 0.9
@export var callout_fade: float = 0.25
@export var announce_in: float = 0.18
@export var announce_hold: float = 1.0
@export var announce_out: float = 0.25
## Delay between "K.O." and "P1 WINS".
@export var round_result_delay: float = 1.1
## Delay between match end and the results screen.
@export var match_end_delay: float = 3.5

@export_group("Texts")
@export var text_round: String = "ROUND %d"
@export var text_final_round: String = "FINAL ROUND"
@export var text_fight: String = "FIGHT!"
@export var text_ko: String = "K.O."
@export var text_time: String = "TIME"
@export var text_draw: String = "DRAW"
@export var text_round_winner: String = "P%d WINS"
@export var text_match_winner: String = "P%d VICTORY!"
## Winning team of 2+ fighters: their tags joined by text_team_join
## ("P1 & P3 WIN", online "ANA & BO VICTORY!"; also the results headline).
@export var text_team_round_winner: String = "%s WIN"
@export var text_team_match_winner: String = "%s VICTORY!"
@export var text_team_join: String = " & "
@export var text_combo: String = "%d HITS"
@export var text_infinite: String = "∞"
@export var text_guard_crash: String = "GUARD CRASH"
@export var text_throw_break: String = "THROW BREAK"
@export var text_counter: String = "COUNTER!"

@export_group("Co-op (per-view HUD)")
@export var coop_small_font_size: int = 18
## Teammate panels, stacked from the view's bottom-left corner.
@export var coop_partner_width: float = 200.0
@export var coop_partner_bar_height: float = 10.0
@export var coop_partner_ki_height: float = 6.0
@export var coop_partner_margin: float = 16.0
@export var coop_partner_spacing: float = 52.0
## World-space HP pips over enemies (m above the feet, px size), with a ki
## strip under the HP bar.
@export var pip_world_height: float = 2.25
@export var enemy_pip_width: float = 54.0
@export var enemy_pip_height: float = 6.0
@export var enemy_pip_ki_height: float = 3.0
## Over a Phantom (and its illusions): its ki is what saves it (Veil).
@export var enemy_pip_veil_ki_height: float = 6.0
@export var enemy_pip_ki_gap: float = 1.0
@export var enemy_pip_bg_color: Color = Color(0.043, 0.078, 0.071, 0.85)
## HP fills use the health layers (health_layer_colors); the pip of this
## view's current target gets a frame in this colour instead.
@export var enemy_pip_target_color: Color = Color(0.914, 0.725, 0.286)
## Screen-edge arrows for off-screen enemies.
@export var edge_arrow_size: float = 16.0
@export var edge_arrow_inset: float = 28.0
@export var edge_arrow_color: Color = Color(0.878, 0.392, 0.294, 0.9)
## Revive ring over a downed teammate (m above the feet, px).
@export var revive_marker_height: float = 1.2
@export var revive_ring_radius: float = 26.0
@export var revive_ring_width: float = 5.0
@export var revive_ring_bg_color: Color = Color(0.0, 0.0, 0.0, 0.55)
@export var revive_ring_color: Color = Color(0.31, 0.878, 0.659)
@export var revive_arc_points: int = 32
@export var downed_color: Color = Color(1.0, 0.55, 0.2)
@export var out_color: Color = Color(0.55, 0.55, 0.6)
## "P1 ULTIMATE" banner on the other views.
@export var banner_font_size: int = 40
## Vertical position as a fraction of the view height.
@export_range(0.0, 1.0) var banner_y_ratio: float = 0.3
@export var banner_hold: float = 1.2
@export var banner_color: Color = Color(0.961, 0.847, 0.541)
@export var enemies_left_font_size: int = 24

@export_group("Story gold and health pickups")
## Gold picked up this stage, beside each player's name (story stages).
@export var gold_font_size: int = 24
@export var gold_color: Color = Color(1.0, 0.8, 0.25)
## The coin beside the number: its side and the gap between them (px).
@export var gold_coin_size: float = 26.0
@export var gold_coin_gap: float = 6.0
## The counter pops to this scale when it rises, back over gold_pop_time (s).
@export var gold_pop_scale: float = 1.35
@export var gold_pop_time: float = 0.18
## Callout when a health orb heals (value in percent of max health).
@export var heal_color: Color = Color(0.45, 1.0, 0.6)

@export_group("Camera mode badge (per view)")
## Icon in each view's bottom-right corner: a reticle while locked on (centre
## dot filled for a manual lock), a forward arrow while free roaming; a ring
## round it fills while TARGET is held toward the free roam toggle.
@export var mode_badge_radius: float = 24.0
## Distance from the view's bottom-right corner to the badge centre's edge.
@export var mode_badge_margin: float = 22.0
@export var mode_badge_line_width: float = 3.0
@export var mode_badge_bg_color: Color = Color(0.043, 0.078, 0.071, 0.8)
@export var mode_badge_border_color: Color = Color(0.914, 0.725, 0.286)
@export var mode_badge_lock_color: Color = Color(0.247, 0.831, 0.62)
@export var mode_badge_free_color: Color = Color(0.961, 0.847, 0.541)
## Hold ring: width, gap outside the badge, track colour (the fill takes
## the colour of the mode it switches to); hidden for the first delay
## frames of a hold (a tap never shows it).
@export var mode_hold_ring_width: float = 6.0
@export var mode_hold_ring_gap: float = 4.0
@export var mode_hold_ring_bg_color: Color = Color(0.02, 0.039, 0.035, 0.85)
@export var mode_hold_ring_delay_frames: int = 10
@export var mode_badge_arc_points: int = 40
## Pop when the mode flips: scale peak and duration (s).
@export var mode_badge_pop_scale: float = 1.45
@export var mode_badge_pop_time: float = 0.3

@export_group("Co-op texts")
@export var text_downed: String = "DOWNED"
@export var text_out: String = "OUT"
## Seconds left before a downed teammate bleeds out.
@export var text_bleed_out: String = "%d"
@export var text_ultimate_banner: String = "%s ULTIMATE"
## Tag for enemy fighters (they have no player slot config).
@export var text_enemy_tag: String = "ENEMY"
@export var text_enemies_left: String = "ENEMIES  %d"
## Story: the health orb callout.
@export var text_heal: String = "+%d%% HEALTH"
@export var text_run_cleared: String = "CLEARED!"
@export var text_run_failed: String = "WIPED OUT"
## Waves: announcer on a wave's entry / clear, and the counter under the timer.
@export var text_wave: String = "WAVE %d"
@export var text_final_wave: String = "FINAL WAVE"
@export var text_wave_clear: String = "WAVE CLEAR!"
@export var text_wave_counter: String = "WAVE  %d / %d"
@export var text_wave_counter_endless: String = "WAVE  %d"

@export_group("Story boss")
## The boss's fixed bar (HudBossBar): width as a share of the screen's (px
## range), distance from the bottom, the plate around health and ki.
@export_range(0.1, 1.0) var boss_bar_width_ratio: float = 0.48
@export var boss_bar_width_range: Vector2 = Vector2(320.0, 760.0)
@export var boss_bar_bottom: float = 26.0
@export var boss_bar_height: float = 20.0
@export var boss_bar_gap: float = 7.0
@export var boss_ki_height: float = 7.0
@export_range(0.1, 1.0) var boss_ki_width_ratio: float = 0.62
@export var boss_bar_padding: Vector2 = Vector2(12.0, 9.0)
@export var boss_name_font_size: int = 26
@export var boss_name_color: Color = Color(1.0, 0.86, 0.5)
@export var boss_plate_color: Color = Color(0.09, 0.03, 0.03, 0.88)
@export var boss_frame_color: Color = Color(0.914, 0.725, 0.286)
@export var boss_frame_width: float = 2.5
## Length of the plate's pointed ends and the stud on each.
@export var boss_bar_tip: float = 22.0
@export var boss_stud_size: float = 7.0
@export var boss_stud_color: Color = Color(0.86, 0.24, 0.16)
## The bar comes in as the general lands and fills over this share of its
## entrance.
@export_range(0.01, 1.0) var boss_bar_fill_share: float = 0.25
## The Golden Emperor's own bar: frames it takes to fill once he lands.
@export_range(1.0, 200.0) var boss_change_fill_frames: float = 50.0
## Its entrance: black bands (share of the screen's height, each) and the
## name card (y as a share of the height).
@export_range(0.0, 0.4) var entrance_band_ratio: float = 0.1
@export_range(0.0, 1.0) var entrance_title_y: float = 0.62
@export var entrance_title_font_size: int = 64
@export var entrance_subtitle_font_size: int = 26
@export var text_entrance_general: String = "OF THE DRAGON CLAN"
@export var text_entrance_final_boss: String = "LEADER OF THE DRAGON CLAN"

@export_group("Online")
## "⏸ <name>" tag on a player's panel while that peer has the pause overlay open.
@export var pause_tag_font_size: int = 18
@export var pause_tag_color: Color = Color(1.0, 1.0, 1.0, 0.9)
@export var text_pause_tag: String = "⏸ %s"
## "Waiting for <name>…" while the sim is stalled on a peer.
@export var waiting_font_size: int = 32
@export var waiting_color: Color = Color(0.961, 0.847, 0.541)
## Vertical position of the waiting banner (fraction of the screen height);
## notices ("<name> disconnected") go right under it.
@export_range(0.0, 1.0) var waiting_y_ratio: float = 0.22
@export var text_waiting_for: String = "Waiting for %s…"
@export var notice_font_size: int = 26
@export var notice_color: Color = Color(1.0, 0.55, 0.4)
@export var notice_hold: float = 2.5
@export var text_disconnected: String = "%s disconnected"
## A human slot a CPU took over (co-op disconnect / Leave Run): "CPU (<name>)".
@export var text_cpu_takeover: String = "CPU (%s)"
## Winner announcements online (player names instead of P1 / P2).
@export var text_round_winner_name: String = "%s WINS"
@export var text_match_winner_name: String = "%s VICTORY!"
## Pause overlay subtitle online (the sim keeps running).
@export var text_online_paused: String = "%s paused · the match goes on"

@export_group("Net overlay (debug)")
@export var net_overlay_font_size: int = 14
@export var net_overlay_margin: float = 10.0
@export var net_overlay_padding: float = 6.0
@export var net_overlay_color: Color = Color(0.75, 1.0, 0.75)
@export var net_overlay_bg_color: Color = Color(0.0, 0.0, 0.0, 0.6)
## Window (s) for the rollbacks-per-second rate.
@export var net_overlay_rate_window: float = 1.0


