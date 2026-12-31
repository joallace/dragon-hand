class_name DragonHqArenaTuning
extends ArenaTuning
## The Dragon Clan HQ, story mode's last stage (presentation only, like
## ArenaTuning, whose sky and light values it overrides in _init): a rocky
## island at sunset, and on it a court of marble and gold. Looking at -Z: the
## stairs to the dais, the golden throne of the clan's leader and, behind it,
## the mountain of gold he merges with (docs/SPEC_story.md §10.3). Every near
## gap is measured from the play radius, so the layout follows co-op's bigger
## arenas. Keep anything taller than a low prop beyond
## Tuning.camera.radius_margin, or the camera walks through it.
## Edit data/tuning/arena_dragon_hq.tres.

@export_group("Court")
## Distance from the play circle to the round court's edge.
@export var court_margin: float = 12.5
## How far the court stands above the rock around it.
@export var kerb_height: float = 0.6
## The play boundary: gold posts with a chain between them.
@export var post_height: float = 0.62
@export var post_spacing: float = 3.0

@export_group("Low props")
## One ring of low treasure (coins, chests, urns, ingots) per entry, at this
## distance from the play circle.
@export var prop_row_gaps: PackedFloat32Array = PackedFloat32Array([2.3, 4.8])
@export var prop_spacing: float = 5.5
@export_range(0.0, 1.0) var prop_skip_chance: float = 0.35

@export_group("Colonnade")
## Distance from the court's edge in to the columns' ring.
@export var column_inset: float = 1.6
@export var column_height: float = 9.0
@export var column_radius: float = 0.62
@export var column_spacing: float = 5.6
@export var entablature_height: float = 1.4
## Half widths (m) left open for the dais on -Z and the arch on +Z.
@export var dais_opening: float = 17.0
@export var arch_opening: float = 10.5
## Braziers stand this far in from the columns, this many degrees apart.
@export var brazier_inset: float = 1.5
@export var brazier_step_deg: float = 26.0
@export var brazier_height: float = 2.0
@export var arch_size: Vector3 = Vector3(17.0, 14.0, 3.2)

@export_group("Dais & throne")
## The first step's distance from the play circle.
@export var stairs_gap: float = 8.0
@export var step_count: int = 10
@export var step_rise: float = 0.32
@export var step_run: float = 0.5
@export var stairs_width: float = 13.0
@export var carpet_width: float = 3.4
@export var dais_width: float = 25.0
@export var dais_depth: float = 10.0
## From the dais's front edge back to the throne's seat.
@export var throne_setback: float = 5.0
## The two steps the throne itself stands on.
@export var throne_base_height: float = 0.5
@export var throne_back_height: float = 5.4
## How far (m) in front of its seat the boss stands up: clear of the solid
## seat and the arms.
@export var throne_rise_step: float = 0.95
@export var obelisk_height: float = 21.0

@export_group("Mountain of gold")
@export var hoard_radius: float = 37.0
@export var hoard_height: float = 31.0
## Share of its radius from its centre to the back of the dais (below 1 its
## foot laps against it).
@export_range(0.5, 1.2) var hoard_reach: float = 0.84
@export var hoard_steepness: float = 1.25
@export var hoard_lumps: float = 2.2
@export var hoard_rings: int = 26
@export var hoard_segments: int = 72
## Loose pieces on its slopes: big coins, and treasure of each kind.
@export var hoard_coins: int = 520
@export var hoard_treasures: int = 26
## Where the boss goes in (boss_dive_spot): this share of its radius from its
## middle, toward the ring.
@export_range(0.0, 1.0) var dive_share: float = 0.36

@export_group("Island")
## Its centre lies this far behind the ring (-Z), its mean radius is the play
## radius plus island_margin.
@export var island_shift: float = 40.0
@export var island_margin: float = 72.0
@export_range(0.0, 0.5) var coast_wobble: float = 0.16
@export var sea_drop: float = 10.0
@export var sea_floor: float = 14.0
## Share of the island's radius where the ground starts falling to the sea.
@export_range(0.1, 1.0) var cliff_start: float = 0.74
@export var crag_height: float = 17.0
@export var crag_scale: float = 0.022
## Crags rise from this far off the built ground, in full over crag_ramp.
@export var crag_gap: float = 2.0
@export var crag_ramp: float = 24.0
## On the +Z half the crags are only this share as high and the rock steps
## down by front_drop off the court, so the sea is seen from the ring.
@export_range(0.0, 1.0) var crag_front_share: float = 0.14
@export var front_drop: float = 6.0
@export var terrain_cells: int = 84
@export var boulder_total: int = 90
@export var sea_stacks: int = 15
@export var sea_stack_near: float = 24.0
@export var sea_stack_far: float = 230.0
@export var causeway_length: float = 24.0
@export var causeway_width: float = 7.0

@export_group("Temples")
## Two, facing the ring from +X and -X.
@export var temple_gap: float = 42.0
@export var temple_z: float = -8.0
@export var temple_size: Vector3 = Vector3(20.0, 9.0, 13.0)
## How high above the court's rock they stand.
@export var temple_rise: float = 3.5
@export var temple_pad: float = 14.0

@export_group("Colors")
@export var marble_color: Color = Color(0.85, 0.81, 0.75)
@export var vein_color: Color = Color(0.52, 0.47, 0.46)
@export var dark_marble: Color = Color(0.13, 0.11, 0.14)
@export var porphyry: Color = Color(0.42, 0.09, 0.12)
@export var gold_color: Color = Color(1.0, 0.76, 0.3)
@export var coin_color: Color = Color(1.0, 0.72, 0.22)
@export var coin_shade: Color = Color(0.5, 0.26, 0.06)
@export var cloth_color: Color = Color(0.45, 0.03, 0.07)
@export var gem_colors: PackedColorArray = PackedColorArray([
	Color(0.75, 0.05, 0.12), Color(0.05, 0.5, 0.35), Color(0.12, 0.25, 0.7),
])
@export var rock_dark: Color = Color(0.27, 0.23, 0.24)
@export var rock_wet: Color = Color(0.16, 0.15, 0.17)
@export var scrub_color: Color = Color(0.36, 0.36, 0.22)
@export var sea_shallow: Color = Color(0.1, 0.55, 0.58)
@export var sea_deep: Color = Color(0.04, 0.24, 0.42)
@export var sea_foam: Color = Color(0.92, 0.9, 0.86)
@export var flame_core: Color = Color(1.0, 0.86, 0.4)
@export var flame_tip: Color = Color(1.0, 0.34, 0.08)

@export_group("Clouds")
@export var cloud_lit: Color = Color(1.0, 0.76, 0.52)
@export var cloud_shade: Color = Color(0.5, 0.36, 0.46)
@export_range(0.0, 1.0) var cloud_cover: float = 0.52
@export var cloud_scale: float = 1.5
@export var sun_glow: Color = Color(1.0, 0.66, 0.34)


func _init() -> void:
	sky_top_color = Color(0.2, 0.26, 0.52)
	sky_horizon_color = Color(0.98, 0.7, 0.48)
	sun_energy = 1.1
	# Behind the arch (+Z, a little +X): it lights the throne's face and the
	# side of the gold that looks at the ring. High enough that the arch's
	# shadow stays off the middle of the ring.
	sun_pitch_deg = -52.0
	sun_yaw_deg = 26.0
	ambient_energy = 0.65
	tonemap_mode = Environment.TONE_MAPPER_ACES
	tonemap_exposure = 0.92
	glow_enabled = false
	shadow_max_distance = 75.0
	fog_density = 0.0007
	outer_ground_size = 1000.0
	scenery_seed = 777
	rock_color = Color(0.45, 0.38, 0.36)
	preview_camera_factor = Vector3(0.24, 0.17, 0.16)
	preview_look_factor = Vector3(-0.02, 0.36, -1.5)
