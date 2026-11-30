class_name EiffelTowerArenaTuning
extends ArenaTuning
## The Eiffel Tower stage (presentation only, like ArenaTuning, whose sky and
## light values it overrides in _init): sunset on the tower's first-floor
## deck, 57 m over Paris. The four legs pass through the deck's corners, the
## Seine and the palace across it are at +Z, the long park lawn at -Z, the
## sun sets at -X. The deck and the whole tower are measured from the play
## radius (tower_scale), so co-op's bigger arenas get a bigger tower; the city
## below stays the same. Keep anything taller than a bench beyond
## Tuning.camera.radius_margin, or the camera walks through it.
## Tower heights are metres above the deck at the default play radius.
## Edit data/tuning/arena_eiffel_tower.tres.

@export_group("Deck")
## Distance from the play circle to the inner face of the railings.
@export var deck_margin: float = 14.0
## The glass floor in the middle, as a share of the play radius.
@export_range(0.1, 0.95) var glass_share: float = 0.62
@export var glass_pane: float = 1.6
@export var railing_height: float = 1.25
## Iron joists under the deck and the glass, this far apart.
@export var joist_spacing: float = 4.0
@export var joist_depth: float = 0.9
## The play boundary: short cast-iron bollards with a chain between them.
@export var post_height: float = 0.5
@export var post_spacing: float = 3.0

@export_group("Deck props")
## One ring of low props (benches, planters) per entry, at this distance
## from the play circle.
@export var prop_row_gaps: PackedFloat32Array = PackedFloat32Array([2.4, 4.8])
@export var prop_spacing: float = 6.0
@export_range(0.0, 1.0) var prop_skip_chance: float = 0.4
## Coin telescopes along the railings facing the river and the park.
@export var telescope_spacing: float = 6.5
## Lamp posts along the railings.
@export var lamp_spacing: float = 9.0
@export var lamp_height: float = 3.6
## Glass café pavilions on the +X and -X sides: depth from the railing,
## length along it (scaled with the tower), height.
@export var pavilion_depth: float = 5.0
@export var pavilion_length: float = 28.0
@export var pavilion_height: float = 4.2

@export_group("Tower")
## Each leg: (height, outer half width of the tower, leg width) from the
## ground up to the second floor, where the legs meet the shaft.
@export var leg_profile: PackedVector3Array = PackedVector3Array([
	Vector3(-57.0, 52.0, 22.0), Vector3(-40.0, 46.0, 19.5), Vector3(-20.0, 39.5, 16.5),
	Vector3(0.0, 33.5, 12.5), Vector3(20.0, 28.0, 11.0), Vector3(40.0, 23.0, 10.0),
	Vector3(58.0, 18.5, 9.0),
])
## The shaft above the second floor: (height, half width).
@export var shaft_profile: PackedVector2Array = PackedVector2Array([
	Vector2(58.0, 11.0), Vector2(90.0, 9.0), Vector2(130.0, 7.0), Vector2(170.0, 5.0),
	Vector2(200.0, 3.8), Vector2(219.0, 3.2),
])
## Lattice panels are this tall per metre of face width, and their members
## this thick per metre of face width.
@export var panel_aspect: float = 0.85
@export var member_share: float = 0.075
## The outer belt of the first floor, below the deck.
@export var belt_height: float = 5.0
## The arches under the first floor: spring and apex height, ribbon depth.
@export var arch_spring: float = -40.0
@export var arch_apex: float = -7.0
@export var arch_depth: float = 2.6
## The second floor's slab, and the top: cabin, lantern, antenna.
@export var second_floor_half: float = 21.0
@export var second_floor_thickness: float = 4.0
@export var cabin_size: Vector3 = Vector3(11.0, 6.0, 11.0)
@export var lantern_height: float = 18.0
@export var antenna_height: float = 26.0

@export_group("City")
## Ground level is -tower ground depth (the first leg_profile height).
## The plaza under the tower reaches this far past the legs' feet.
@export var plaza_margin: float = 14.0
## The quay road between the plaza and the river.
@export var quay_width: float = 16.0
@export var river_width: float = 110.0
## How far below the quays the water lies.
@export var river_drop: float = 4.0
## The river bends: amplitude and wavelength along X.
@export var river_bend: float = 40.0
@export var river_wavelength: float = 900.0
## Bridges across the river at these x.
@export var bridge_xs: PackedFloat32Array = PackedFloat32Array([0.0, -300.0, 290.0])
@export var bridge_width: float = 28.0
## Across the river: terraced gardens rising to a crescent palace.
@export var garden_depth: float = 130.0
@export var garden_rise: float = 16.0
@export var garden_half_width: float = 120.0
@export var palace_radius: float = 150.0
@export var palace_height: float = 20.0
@export var palace_depth: float = 22.0
## Half the open esplanade between the palace's two wings.
@export var palace_gap: float = 42.0
## The park lawn on the other side, its half width, and its trees' rows.
@export var park_half_width: float = 62.0
@export var park_tree_rows: int = 2
## The academy closing the park's far end: distance from the tower, size.
@export var academy_distance: float = 440.0
@export var academy_size: Vector3 = Vector3(210.0, 20.0, 38.0)
## A gilded dome among the roofs: where, and its drum's radius.
@export var dome_position: Vector2 = Vector2(230.0, -270.0)
@export var dome_radius: float = 13.0
## City blocks: lot size including the street, the street, how far the city
## reaches, building height range and their mansard roofs.
@export var lot_size: float = 38.0
## The basin's hills: from hills_start from the tower the ground climbs, up
## to hills_crest (metres relative to the deck, whatever the tower's scale)
## at hills_end, so the city shows over the deck's edge. The river, the
## plaza, the park and the gardens stay flat, the hills easing in over
## flat_fade around them.
@export var hills_start: float = 220.0
@export var hills_end: float = 460.0
@export var hills_crest: float = -21.0
@export var flat_fade: float = 45.0
@export var street_width: float = 11.0
@export var city_reach: float = 450.0
@export var building_min_height: float = 16.0
@export var building_max_height: float = 24.0
@export var roof_height: float = 6.0
## Trees along the quays, the park, the gardens, the plaza.
@export var tree_spacing: float = 11.0
@export var tree_min_height: float = 9.0
@export var tree_max_height: float = 14.0
## People strolling on the plaza and the esplanade.
@export var people_count: int = 420
@export var boat_count: int = 3

@export_group("Colors")
@export var iron_color: Color = Color(0.3, 0.22, 0.17)
@export var iron_top_color: Color = Color(0.43, 0.33, 0.25)
@export var plank_light: Color = Color(0.62, 0.44, 0.28)
@export var plank_dark: Color = Color(0.47, 0.32, 0.2)
@export var plate_color: Color = Color(0.36, 0.3, 0.26)
@export var brass_color: Color = Color(0.86, 0.66, 0.3)
@export var glass_tint: Color = Color(0.7, 0.84, 0.88, 0.1)
@export var frame_color: Color = Color(0.2, 0.17, 0.15)
@export var post_color: Color = Color(0.13, 0.16, 0.13)
@export var bench_wood: Color = Color(0.55, 0.36, 0.2)
@export var planter_color: Color = Color(0.24, 0.3, 0.24)
@export var flower_colors: PackedColorArray = PackedColorArray([
	Color(0.85, 0.14, 0.12), Color(0.95, 0.82, 0.86), Color(0.92, 0.52, 0.12),
])
@export var leaf_color: Color = Color(0.24, 0.4, 0.16)
@export var pavilion_glass: Color = Color(0.5, 0.6, 0.62)
@export var pavilion_light: Color = Color(1.0, 0.8, 0.5)
@export var facade_color: Color = Color(0.86, 0.8, 0.68)
@export var window_color: Color = Color(0.26, 0.27, 0.3)
@export var zinc_color: Color = Color(0.43, 0.48, 0.53)
@export var chimney_color: Color = Color(0.62, 0.38, 0.27)
@export var street_color: Color = Color(0.36, 0.35, 0.34)
@export var gravel_color: Color = Color(0.76, 0.67, 0.52)
@export var lawn_color: Color = Color(0.36, 0.5, 0.2)
@export var quay_color: Color = Color(0.72, 0.66, 0.56)
@export var water_color: Color = Color(0.2, 0.3, 0.32)
@export var gold_color: Color = Color(0.9, 0.7, 0.24)
@export var tree_colors: PackedColorArray = PackedColorArray([
	Color(0.27, 0.42, 0.17), Color(0.33, 0.47, 0.18), Color(0.22, 0.36, 0.16), Color(0.4, 0.5, 0.2),
])
@export var people_colors: PackedColorArray = PackedColorArray([
	Color(0.12, 0.13, 0.18), Color(0.8, 0.78, 0.72), Color(0.65, 0.18, 0.14), Color(0.2, 0.32, 0.5),
	Color(0.85, 0.66, 0.3), Color(0.35, 0.42, 0.3),
])

@export_group("Sun")
## Sunset light colour (the default stages keep a white sun).
@export var sun_color: Color = Color(1.0, 0.82, 0.64)

@export_group("Haze")
## Depth fog (in place of ArenaTuning's fog_density): from this distance
## on, total just inside the camera's far plane, so the city's cut-off edge
## melts into the horizon. A curve above 1 keeps the middle distance clear.
@export var fog_depth_begin: float = 160.0
@export var fog_depth_curve: float = 2.6

@export_group("Renderer")
## Sun and ambient multiplier on the Compatibility renderer (the web build).
@export var compatibility_light_scale: float = 0.7

@export_group("Clouds")
@export var cloud_lit: Color = Color(1.0, 0.72, 0.55)
@export var cloud_shade: Color = Color(0.55, 0.42, 0.55)
@export_range(0.0, 1.0) var cloud_cover: float = 0.58
@export var cloud_scale: float = 2.0
@export var sun_glow: Color = Color(1.0, 0.55, 0.28)


func _init() -> void:
	sky_top_color = Color(0.3, 0.36, 0.62)
	sky_horizon_color = Color(1.0, 0.7, 0.5)
	sun_energy = 1.15
	# Setting over the city at -X, low enough to rake the deck.
	sun_pitch_deg = -11.0
	sun_yaw_deg = -76.0
	ambient_energy = 0.6
	tonemap_mode = Environment.TONE_MAPPER_ACES
	tonemap_exposure = 0.95
	glow_enabled = false
	shadow_max_distance = 80.0
	outer_ground_size = 1100.0
	scenery_seed = 1889
