class_name CoopTuning
extends Resource
## Co-op mode rules (docs/SPEC_coop_and_teams.md). Edit data/tuning/coop.tres. Frames are sim
## ticks at 60 Hz. Starting picks, not playtested.

@export_group("Field")
## Max fighters on the field at once (humans + ally + enemies); the rest queue.
@export_range(2, 16) var field_cap: int = 8
## Online cap on field_cap (rollback re-simulates every fighter; see
## tools/net_bench).
@export_range(2, 16) var online_field_cap: int = 6
## Frames a queued enemy waits after a field slot frees.
@export_range(0, 600) var refill_delay_frames: int = 45
## Frames a new enemy is intangible and can't attack after appearing.
@export_range(0, 300) var entry_frames: int = 30
## Frames a KO'd enemy lingers (KO pose, fade) before it is removed.
@export_range(0, 600) var enemy_fade_frames: int = 120
## Arena radius growth (m) per fighter on the field beyond two.
@export_range(0.0, 10.0) var arena_radius_per_extra_fighter: float = 1.5
## Distance (m) of the human team's start positions from the centre.
@export_range(0.0, 20.0) var human_spawn_radius: float = 2.0
## Enemies appear this far (m) inside the ring edge (beyond body radius).
@export_range(0.0, 10.0) var spawn_edge_inset: float = 1.0
## Angle (degrees) between enemies appearing on the same tick.
@export_range(0.0, 180.0) var spawn_spread_degrees: float = 25.0

@export_group("Attack tokens")
## Enemies that may be attacking one player in melee at the same time.
@export_range(0, 8) var melee_tokens_per_player: int = 1
## Enemies that may be firing ranged attacks (blasts, beams, supers) at one player.
@export_range(0, 8) var ranged_tokens_per_player: int = 1
## Enemies that may be attacking one player at the same time, melee and ranged
## together (God Hand: one at a time, the rest wait their turn).
@export_range(1, 16) var attackers_per_player: int = 1
## Breather: after an enemy's attack on a player ends, no new token on that
## player is granted for this many frames.
@export_range(0, 600) var token_regrant_delay_frames: int = 40
## A token returns to the pool after this many frames even if unused.
@export_range(1, 1200) var token_timeout_frames: int = 180
## A granted token whose holder hasn't started the attack within this many
## frames goes back to the pool.
@export_range(1, 600) var token_unused_frames: int = 90
## A token request that isn't renewed within this many frames is dropped
## (its wait time starts over).
@export_range(1, 600) var token_request_frames: int = 60
## Enemies outside the target's (sim-computed) view cone can't start an
## attack: no attacks from behind (on by default since 2026-12-17).
@export var offscreen_attack_rule: bool = true
## Half-angle (degrees) of that view cone around the player's facing.
@export_range(0.0, 180.0) var offscreen_cone_half_angle: float = 70.0

@export_group("Downed & revive")
## Reviver must stay within this distance (m) of the downed teammate.
@export_range(0.0, 10.0) var revive_range: float = 2.0
## Frames of the revive a TAUNT tap starts (reviver rooted; a hit cancels it).
@export_range(1, 1200) var revive_frames: int = 12
## Cuphead-style escalation: entry n is used for a fighter's (n+1)-th down
## this run (the last entry repeats; the count resets only when the run
## starts). Health ratio a revived fighter returns with, wave breaks included.
@export var revive_health_by_down: PackedFloat32Array = PackedFloat32Array([0.3, 0.2, 0.15, 0.1])
## Frames downed before bleeding out (OUT until the next wave break / run end).
@export var bleed_out_frames_by_down: PackedInt32Array = PackedInt32Array([900, 600, 360, 240])

@export_group("Waves")
## Breather between waves.
@export_range(0, 1200) var wave_break_frames: int = 180
## Health ratio (of max) restored to every standing team-0 fighter on a break.
@export_range(0.0, 1.0) var wave_heal_ratio: float = 0.25
## Ki (bars) restored on a break.
@export_range(0.0, 5.0) var wave_ki_refill: float = 1.0
## Endless: enemies in wave n (0-based) = the setup's enemy count + n * growth,
## capped by max.
@export_range(0.0, 8.0) var endless_count_growth: float = 0.5
@export_range(1, 64) var endless_max_count: int = 12
## Endless: CPU level rises one step every this many waves (from enemy_level).
@export_range(1, 50) var endless_waves_per_level: int = 3

@export_group("Setup defaults")
@export var default_structure: CoopConfig.Structure = CoopConfig.Structure.BRAWL
@export_range(1, 64) var default_enemy_count: int = 4
@export_range(1, 50) var default_wave_count: int = 3
@export_range(1, 64) var max_enemy_count: int = 30
@export_range(1, 50) var max_wave_count: int = 20
## Enemies may use supers (rush, beam, ultimate) by default.
@export var default_enemy_specials: bool = true
## Enemy max health, percent of their normal max health (lobby default).
@export_range(0, 100) var default_enemy_health_percent: int = 50
## Lobby step of the enemy health row (percent).
@export_range(1, 100) var enemy_health_step_percent: int = 10
## Floor of a scaled enemy max health (0% = this much: one hit downs it).
@export_range(0.1, 1000.0) var min_enemy_health: float = 1.0

@export_group("Cross-play (desktop <-> browser)")
## online_field_cap for a session with a browser peer (the host puts it in
## the MatchConfig, MatchConfig.apply_platform_caps). Same as
## online_field_cap for now: the browser fits 6 fighters once
## net.max_rollback_frames_web shortens the rollback (SPEC_online §12.1).
@export_range(2, 16) var online_field_cap_web: int = 6


## Bleed-out frames for a fighter downed `downs` times this run (>= 1).
func bleed_out_frames_for(downs: int) -> int:
	if bleed_out_frames_by_down.is_empty():
		return 1
	return maxi(bleed_out_frames_by_down[clampi(downs - 1, 0, bleed_out_frames_by_down.size() - 1)], 1)


## Revive health ratio for a fighter downed `downs` times this run (>= 1).
## An empty list revives at full health (never at 0 HP: that reads as KO).
func revive_health_for(downs: int) -> float:
	if revive_health_by_down.is_empty():
		return 1.0
	return clampf(revive_health_by_down[clampi(downs - 1, 0, revive_health_by_down.size() - 1)], 0.0, 1.0)
