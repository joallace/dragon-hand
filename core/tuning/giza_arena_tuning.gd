class_name GizaArenaTuning
extends ArenaTuning
## The Pyramids of Giza stage (presentation only, like ArenaTuning, whose sky
## and light values it overrides in _init): a golden afternoon on a paved
## excavation court in the desert. Looking at -Z: the Sphinx, facing the
## court, and behind it on the plateau the three pyramids in their diagonal
## with their small queens' pyramids. Around the court: dunes, palm groves,
## a camel caravan. Every near gap is measured from the play radius, so the
## layout follows co-op's bigger arenas. Keep anything taller than an amphora
## beyond Tuning.camera.radius_margin, or the camera walks through it.
## Edit data/tuning/arena_giza.tres.

@export_group("Court")
## Distance from the play circle to the paved court's edge.
@export var court_margin: float = 10.0
## How far the court stands above the sand around it, and how deep its
## kerb goes below the sand.
@export var kerb_height: float = 0.35
@export var kerb_depth: float = 2.0
## The play boundary: wooden stakes with a rope between them.
@export var stake_height: float = 0.6
@export var stake_spacing: float = 3.0

@export_group("Props")
## One ring of low props (fallen blocks, amphorae, baskets) per entry, at this
## distance from the play circle.
@export var prop_row_gaps: PackedFloat32Array = PackedFloat32Array([2.2, 4.6])
@export var prop_spacing: float = 5.0
@export_range(0.0, 1.0) var prop_skip_chance: float = 0.35
## Braziers along the court's edge, from the corners inward.
@export var brazier_spacing: float = 24.0
@export var brazier_height: float = 2.2

@export_group("Sphinx")
## Faces +Z on the court's axis; this far from the court's -Z edge to its paws.
@export var sphinx_gap: float = 16.0
## Paws to haunches, and the head's crown above the sand.
@export var sphinx_length: float = 46.0
@export var sphinx_height: float = 18.0

@export_group("Pyramids")
## One per pyramid: (x, z, base width, height). The first three are the
## great ones, the rest the queens' pyramids.
@export var pyramids: PackedVector4Array = PackedVector4Array([
	Vector4(95.0, -228.0, 150.0, 96.0),
	Vector4(-45.0, -298.0, 140.0, 92.0),
	Vector4(-165.0, -352.0, 72.0, 46.0),
	Vector4(-222.0, -318.0, 22.0, 14.0),
	Vector4(-220.0, -346.0, 22.0, 14.0),
	Vector4(-218.0, -374.0, 22.0, 14.0),
	Vector4(190.0, -182.0, 30.0, 19.0),
	Vector4(190.0, -217.0, 30.0, 19.0),
	Vector4(190.0, -252.0, 30.0, 19.0),
])
## Share of each pyramid's height (from the top) still in its smooth casing;
## a missing entry = none.
@export var pyramid_casing: PackedFloat32Array = PackedFloat32Array([0.0, 0.22, 0.0])
## Height of one stepped course.
@export var course_height: float = 2.4
## How far each pyramid's bottom course goes below its base, into the sand.
@export var pyramid_footing: float = 4.0
## The plateau the pyramids stand on: how much higher than the court's
## sand, how far behind the Sphinx's haunches its escarpment starts rising,
## and over what distance. The Sphinx sits below it, as the real one sits in
## its quarry.
@export var plateau_height: float = 9.0
@export var plateau_gap: float = 6.0
@export var plateau_ramp: float = 24.0

@export_group("Desert")
## Square heightfield of terrain_size metres, terrain_cells per side.
@export var terrain_size: float = 1000.0
@export var terrain_cells: int = 110
## Dunes rise from this far off the court, in full over dune_ramp.
@export var dune_start: float = 14.0
@export var dune_ramp: float = 60.0
@export var dune_amplitude: float = 9.0
@export var dune_scale: float = 0.009
## Kept flat this far around each pyramid's and the Sphinx's footprint, then
## the dunes come back over flat_blend.
@export var flat_margin: float = 12.0
@export var flat_blend: float = 40.0
## Big dunes on the horizon.
@export var far_amplitude: float = 40.0
@export var far_start: float = 260.0
@export var far_end: float = 460.0
## Palm groves: groups of palms in the sand off the court (never toward the
## Sphinx), this far beyond the court's edge.
@export var grove_count: int = 7
@export var palms_per_grove: Vector2i = Vector2i(4, 9)
@export var grove_min_gap: float = 8.0
@export var grove_max_gap: float = 70.0
@export var grove_spread: float = 9.0
## The caravan: camels in a line across the dunes on +X.
@export var camel_count: int = 6
@export var caravan_gap: float = 22.0
@export var camel_spacing: float = 4.5

@export_group("Colors")
@export var paving_light: Color = Color(0.86, 0.76, 0.58)
@export var paving_dark: Color = Color(0.7, 0.58, 0.42)
@export var granite_color: Color = Color(0.48, 0.28, 0.24)
@export var inlay_gold: Color = Color(0.86, 0.62, 0.2)
@export var sand_color: Color = Color(0.9, 0.72, 0.46)
@export var sand_shade: Color = Color(0.78, 0.55, 0.32)
@export var far_color: Color = Color(0.92, 0.76, 0.58)
@export var limestone: Color = Color(0.82, 0.68, 0.48)
@export var casing_color: Color = Color(0.95, 0.88, 0.72)
@export var sphinx_color: Color = Color(0.8, 0.62, 0.4)
@export var wood_color: Color = Color(0.42, 0.28, 0.16)
@export var rope_color: Color = Color(0.72, 0.6, 0.38)
@export var bronze_color: Color = Color(0.55, 0.36, 0.16)
@export var clay_color: Color = Color(0.66, 0.36, 0.2)
@export var basket_color: Color = Color(0.7, 0.55, 0.3)
@export var camel_color: Color = Color(0.72, 0.54, 0.34)
@export var saddle_colors: PackedColorArray = PackedColorArray([
	Color(0.7, 0.14, 0.1), Color(0.14, 0.3, 0.55), Color(0.85, 0.6, 0.16),
])
@export var flame_core: Color = Color(1.0, 0.86, 0.4)
@export var flame_tip: Color = Color(1.0, 0.34, 0.08)

@export_group("Renderer")
## Sun and ambient multiplier on the Compatibility renderer (the web build).
@export var compatibility_light_scale: float = 0.7

@export_group("Clouds")
@export var cloud_lit: Color = Color(1.0, 0.94, 0.84)
@export var cloud_shade: Color = Color(0.8, 0.7, 0.64)
@export_range(0.0, 1.0) var cloud_cover: float = 0.7
@export var cloud_scale: float = 1.6
@export var sun_glow: Color = Color(1.0, 0.78, 0.46)


func _init() -> void:
	sky_top_color = Color(0.18, 0.4, 0.78)
	sky_horizon_color = Color(0.96, 0.84, 0.66)
	sun_energy = 1.25
	# Behind the court (+Z, a little +X): it lights the Sphinx's face and the
	# pyramids' sides that face the court.
	sun_pitch_deg = -30.0
	sun_yaw_deg = 28.0
	ambient_energy = 0.6
	tonemap_mode = Environment.TONE_MAPPER_ACES
	tonemap_exposure = 0.95
	glow_enabled = false
	shadow_max_distance = 70.0
	fog_density = 0.0016
	outer_ground_size = 1000.0
	scenery_seed = 2560
	rock_color = Color(0.7, 0.56, 0.4)
