class_name TajMahalArenaTuning
extends ArenaTuning
## The Taj Mahal stage (presentation only, like ArenaTuning, whose sky and
## light values it overrides in _init): golden hour on a white marble dais in
## the middle of the charbagh garden. Looking at -Z: the long canal with its
## fountains and cypresses, the riverfront terrace, the mausoleum on its
## plinth between its four minarets, the mosque and its twin either side.
## Looking at +Z: the red sandstone great gate. Along +X and -X: the cross
## canal and the garden walls' pavilions. Every gap near the fight is
## measured from the play radius, so the layout follows co-op's bigger
## arenas. Keep anything taller than a marigold urn beyond
## Tuning.camera.radius_margin, or the camera walks through it.
## Edit data/tuning/arena_taj_mahal.tres.

@export_group("Dais")
## Distance from the play circle to the dais's edge, on every side.
@export var platform_margin: float = 10.0
## Height of the dais above the garden.
@export var platform_height: float = 1.4
## Marble balustrade along the edge, open in the middle of each side where
## steps lead down.
@export var balustrade_height: float = 0.9
@export var baluster_spacing: float = 1.4
@export var opening_width: float = 8.0
@export var step_count: int = 6
@export var step_run: float = 0.42
## Marble landing at the foot of the steps, before the canal starts.
@export var landing_depth: float = 4.0
## The play boundary: short marble posts with a brass chain between them.
@export var post_height: float = 0.5
@export var post_spacing: float = 2.4

@export_group("Props")
## One ring of low props (marigold urns, oil lamps) per entry, at this
## distance from the play circle.
@export var prop_row_gaps: PackedFloat32Array = PackedFloat32Array([2.3, 4.8])
@export var prop_spacing: float = 5.0
@export_range(0.0, 1.0) var prop_skip_chance: float = 0.3
## Lamp posts along the balustrade.
@export var lamp_spacing: float = 7.0
@export var lamp_height: float = 3.2
## Kiosks on the dais's four corners.
@export var kiosk_radius: float = 1.6
@export var kiosk_height: float = 3.4

@export_group("Garden")
## The walled garden is a square of this half size around the dais.
@export var garden_half: float = 115.0
## Canals along Z (to the mausoleum and the gate) and along X.
@export var canal_width: float = 6.0
## Marble lip either side of the water.
@export var canal_edge: float = 1.0
## Sandstone walk either side of a canal, and the paths splitting each
## quadrant in four.
@export var walk_width: float = 7.0
@export var path_width: float = 4.0
## Fountain jets along the Z canal.
@export var fountain_spacing: float = 7.0
@export var fountain_height: float = 1.8
## Cypress rows along both canals.
@export var cypress_spacing: float = 8.0
@export var cypress_height: Vector2 = Vector2(8.0, 11.0)
## Shade trees on the lawns, and the belt of trees outside the walls.
@export var garden_tree_count: int = 90
@export var belt_tree_count: int = 600
@export var belt_depth: float = 140.0
@export var tree_height: Vector2 = Vector2(7.0, 13.0)
@export var garden_wall_height: float = 7.0
@export var wall_thickness: float = 2.0
## Blind arches along the walls' inner faces.
@export var arcade_spacing: float = 6.0

@export_group("Mausoleum")
## The riverfront terrace behind the garden's -Z edge.
@export var terrace_depth: float = 125.0
@export var terrace_height: float = 1.6
## The plinth, set back from the terrace's front.
@export var plinth_setback: float = 8.0
@export var plinth_size: float = 72.0
@export var plinth_height: float = 6.5
## The body: a square with chamfered corners.
@export var body_half: float = 24.0
@export var body_chamfer: float = 7.0
@export var body_height: float = 26.0
@export var drum_radius: float = 9.5
@export var drum_height: float = 6.0
@export var dome_radius: float = 12.5
@export var dome_height: float = 24.0
@export var finial_height: float = 7.0
@export var minaret_height: float = 40.0
@export var minaret_radius: float = 2.4
## The river past the terrace's back.
@export var river_width: float = 130.0

@export_group("Mosque and gate")
## The mosque (-X) and its twin (+X): depth along X, height, length along Z.
@export var mosque_size: Vector3 = Vector3(20.0, 14.0, 56.0)
## Gap between the plinth's side and a mosque's face.
@export var mosque_gap: float = 30.0
@export var mosque_dome_radius: float = 5.0
## The great gate on the +Z wall: width, height, depth.
@export var gate_size: Vector3 = Vector3(42.0, 26.0, 22.0)
@export var gate_kiosk_count: int = 11

@export_group("Colors")
@export var marble: Color = Color(0.95, 0.93, 0.88)
## Marble in an arch's recess.
@export var marble_shade: Color = Color(0.7, 0.7, 0.74)
@export var marble_vein: Color = Color(0.74, 0.74, 0.76)
@export var inlay_dark: Color = Color(0.16, 0.15, 0.15)
@export var inlay_red: Color = Color(0.6, 0.14, 0.09)
@export var inlay_green: Color = Color(0.16, 0.42, 0.3)
@export var gold_color: Color = Color(0.86, 0.66, 0.28)
@export var sandstone: Color = Color(0.64, 0.29, 0.19)
@export var sandstone_dark: Color = Color(0.44, 0.19, 0.13)
@export var sandstone_light: Color = Color(0.76, 0.52, 0.4)
@export var path_color: Color = Color(0.62, 0.36, 0.27)
@export var lawn_color: Color = Color(0.3, 0.47, 0.17)
@export var lawn_dark: Color = Color(0.22, 0.36, 0.13)
@export var hedge_color: Color = Color(0.14, 0.27, 0.1)
@export var water_shallow: Color = Color(0.16, 0.3, 0.33)
@export var water_deep: Color = Color(0.06, 0.13, 0.17)
@export var river_color: Color = Color(0.36, 0.4, 0.38)
@export var fountain_color: Color = Color(0.9, 0.95, 1.0, 0.55)
@export var cypress_color: Color = Color(0.12, 0.25, 0.12)
@export var tree_colors: PackedColorArray = PackedColorArray([
	Color(0.2, 0.36, 0.14), Color(0.26, 0.42, 0.16), Color(0.18, 0.32, 0.16), Color(0.32, 0.44, 0.18),
])
@export var marigold: Color = Color(0.98, 0.55, 0.08)
@export var flame_color: Color = Color(1.0, 0.82, 0.4)

@export_group("Renderer")
## Screen-space reflections: the mausoleum in the canal (Forward+ / Mobile).
@export var ssr_enabled: bool = true
## Sun and ambient multiplier on the Compatibility renderer (the web build).
@export var compatibility_light_scale: float = 0.6
## Exposure multiplier there too: white marble clips sooner on that renderer.
@export var compatibility_exposure_scale: float = 0.7

@export_group("Clouds")
@export var cloud_lit: Color = Color(1.0, 0.84, 0.7)
@export var cloud_shade: Color = Color(0.66, 0.54, 0.6)
@export_range(0.0, 1.0) var cloud_cover: float = 0.64
@export var cloud_scale: float = 2.0
@export var sun_glow: Color = Color(1.0, 0.66, 0.38)


func _init() -> void:
	sky_top_color = Color(0.3, 0.48, 0.76)
	sky_horizon_color = Color(1.0, 0.8, 0.62)
	sun_energy = 1.15
	# Low behind the gate (+Z), so it lights the mausoleum's face.
	sun_pitch_deg = -22.0
	sun_yaw_deg = -28.0
	ambient_energy = 0.6
	tonemap_mode = Environment.TONE_MAPPER_ACES
	tonemap_exposure = 0.92
	glow_enabled = false
	shadow_max_distance = 70.0
	fog_density = 0.0014
	outer_ground_size = 1000.0
	outer_ground_color = Color(0.5, 0.44, 0.34)
	scenery_seed = 1632
	rock_color = Color(0.5, 0.44, 0.36)
