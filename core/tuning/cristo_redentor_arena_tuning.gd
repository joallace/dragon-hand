class_name CristoRedentorArenaTuning
extends ArenaTuning
## The Cristo Redentor stage (presentation only, like ArenaTuning, whose sky
## and light values it overrides in _init): late afternoon on the summit of
## Corcovado. The fight is on an octagonal terrace paved in the wave mosaic;
## on its -Z side a stair notch climbs to the upper terrace where the statue
## stands on its pedestal, facing +Z, arms open over the fight. At +Z the
## mountain drops to the city, the beach and the bay, with Sugarloaf rising
## from the water. Every gap is measured from the play radius, so the layout
## follows co-op's bigger arenas. Keep anything taller than a bench beyond
## Tuning.camera.radius_margin, or the camera walks through it. The landscape
## is scaled down (summit_height, distances) so it fits inside
## Tuning.camera.far and stays in frame.
## From fighting height the terrace's edge hides everything below the
## horizon: what shows over the balustrade is the far ranges, Sugarloaf's top
## and the sky, so those stand above the summit; the city and the bay show
## from near the edge.
## Edit data/tuning/arena_cristo_redentor.tres.

@export_group("Terrace")
## Distance from the play circle to the inner face of the balustrade (the
## octagon's apothem minus the play radius).
@export var terrace_margin: float = 10.0
## Thickness of the terrace's edge wall under the balustrade.
@export var terrace_wall: float = 0.45
## Height of the terrace above the rock it stands on.
@export var terrace_height: float = 8.0
@export var balustrade_height: float = 1.05
@export var baluster_spacing: float = 0.36
## The play boundary: a low granite curb just outside the circle.
@export var curb_height: float = 0.16
@export var curb_width: float = 0.35
## The floor mosaic's waves: stripe period, wave length and amplitude (in
## stripe periods), and the small stones' size.
@export var wave_period: float = 1.7
@export var wave_length: float = 3.4
@export var wave_amplitude: float = 0.42
@export var stone_size: float = 0.16

@export_group("Statue terrace")
## The stair notch in the -Z side, rising to the upper terrace.
@export var stairs_width: float = 9.0
@export var stairs_depth: float = 8.0
@export var step_rise: float = 0.3
## The upper terrace behind it (half width at least the octagon's side).
@export var upper_height: float = 4.8
@export var upper_half_width: float = 12.0
@export var upper_depth: float = 22.0
## The pedestal (with its chapel door) and the statue on it: height to the
## top of the head, and the span from hand to hand.
@export var pedestal_size: Vector3 = Vector3(9.5, 8.0, 9.5)
@export var statue_height: float = 30.0
@export var arm_span: float = 28.0

@export_group("Props")
## One ring of low props (benches, planters, coconuts) per entry, at this
## distance from the play circle.
@export var prop_row_gaps: PackedFloat32Array = PackedFloat32Array([2.4, 5.6])
@export var prop_spacing: float = 5.2
@export_range(0.0, 1.0) var prop_skip_chance: float = 0.3
## Coin binoculars along the balustrade, lamps in the octagon's corners,
## imperial palms flanking the stairs.
@export var viewer_spacing: float = 8.0
@export var lamp_height: float = 4.2
@export var palm_height: float = 10.0

@export_group("Landscape")
## Square heightfield of terrain_size metres, terrain_cells per side.
@export var terrain_size: float = 960.0
@export var terrain_cells: int = 112
## The terrace stands summit_height above the sea. The mountain falls off
## over mountain_radius from the terraces' footprint (plus plateau_margin),
## steepest at the top, to a plain lowland_height above the sea.
@export var summit_height: float = 75.0
@export var mountain_radius: float = 105.0
@export var mountain_steepness: float = 2.3
@export var plateau_margin: float = 3.0
@export var lowland_height: float = 3.0
## Forested hills (morros) rising from the plain.
@export var hill_amplitude: float = 55.0
@export var hill_scale: float = 0.0065
## The bay on +Z: the shore's z at x = 0, how it curves away (z grows by
## coast_curve * x^2), the beach's half width and the sea floor's depth.
@export var coast_z: float = 180.0
@export var coast_curve: float = 0.0016
@export var beach_width: float = 14.0
@export var sea_floor: float = 26.0
## Far ranges on the horizon (also across the bay).
@export var far_amplitude: float = 140.0
@export var far_start: float = 330.0
@export var far_end: float = 460.0

@export_group("Sugarloaf")
## Positions (x, z) in the bay, heights above the sea, base radii.
## Sugarloaf's top stands a little above the summit, to show over the edge.
@export var sugarloaf_pos: Vector2 = Vector2(80.0, 290.0)
@export var sugarloaf_height: float = 92.0
@export var sugarloaf_radius: float = 34.0
@export var urca_pos: Vector2 = Vector2(40.0, 243.0)
@export var urca_height: float = 38.0
@export var urca_radius: float = 36.0
## The cable car: cable thickness, car size (both oversized to read at range).
@export var cable_radius: float = 0.45
@export var cable_car_size: Vector3 = Vector3(4.0, 3.2, 4.0)

@export_group("City")
## Buildings on the plain, on a grid of city_spacing, at most city_max.
@export var city_spacing: float = 9.0
@export var city_max: int = 1700
@export var city_min_height: float = 6.0
@export var city_max_height: float = 30.0
## Taller towers along the beachfront, within this distance of the shore.
@export var beachfront_band: float = 40.0
@export var beachfront_height: float = 42.0
## Houses climbing the hillsides, between these heights above the sea.
@export var house_count: int = 900
@export var house_band: Vector2 = Vector2(6.0, 42.0)
## Trees on every slope, palms along the beach, boats in the bay.
@export var tree_count: int = 1600
@export var tree_min_height: float = 6.0
@export var tree_max_height: float = 12.0
@export var beach_palm_spacing: float = 11.0
@export var boat_count: int = 16
## Clouds drifting below the summit, this far below the terrace.
@export var cloud_height: float = -32.0
@export var cloud_color: Color = Color(1.0, 0.95, 0.9, 0.75)

@export_group("Colors")
@export var paving_light: Color = Color(0.88, 0.85, 0.78)
@export var paving_dark: Color = Color(0.33, 0.31, 0.3)
@export var band_color: Color = Color(0.2, 0.19, 0.18)
@export var granite_color: Color = Color(0.62, 0.6, 0.57)
@export var concrete_color: Color = Color(0.86, 0.83, 0.76)
@export var statue_color: Color = Color(0.86, 0.87, 0.82)
@export var statue_shade: Color = Color(0.7, 0.72, 0.68)
@export var iron_color: Color = Color(0.12, 0.13, 0.13)
@export var glass_color: Color = Color(1.0, 0.92, 0.7)
@export var forest_color: Color = Color(0.17, 0.33, 0.14)
@export var forest_dark: Color = Color(0.1, 0.24, 0.11)
@export var sand_color: Color = Color(0.93, 0.85, 0.66)
@export var city_ground: Color = Color(0.6, 0.58, 0.54)
@export var far_color: Color = Color(0.42, 0.55, 0.55)
@export var sea_deep: Color = Color(0.05, 0.25, 0.38)
@export var sea_light: Color = Color(0.12, 0.45, 0.52)
@export var window_color: Color = Color(0.2, 0.25, 0.3)
@export var window_lit: Color = Color(1.0, 0.82, 0.5)
@export var building_colors: PackedColorArray = PackedColorArray([
	Color(0.95, 0.94, 0.9), Color(0.92, 0.88, 0.8), Color(0.85, 0.86, 0.85),
	Color(0.95, 0.9, 0.78), Color(0.78, 0.8, 0.82), Color(0.9, 0.84, 0.76),
])
@export var house_colors: PackedColorArray = PackedColorArray([
	Color(0.75, 0.42, 0.3), Color(0.9, 0.8, 0.55), Color(0.55, 0.7, 0.8), Color(0.85, 0.55, 0.55),
	Color(0.7, 0.8, 0.55), Color(0.7, 0.36, 0.25), Color(0.92, 0.9, 0.85),
])
@export var tree_colors: PackedColorArray = PackedColorArray([
	Color(0.2, 0.38, 0.15), Color(0.16, 0.32, 0.13), Color(0.26, 0.42, 0.17),
	Color(0.14, 0.28, 0.14), Color(0.3, 0.44, 0.2),
])
@export var palm_color: Color = Color(0.3, 0.48, 0.2)
## Bromeliads in the planters: the bracts' colours.
@export var flower_colors: PackedColorArray = PackedColorArray([
	Color(0.85, 0.15, 0.2), Color(0.95, 0.45, 0.15), Color(0.85, 0.25, 0.5), Color(0.95, 0.75, 0.2),
])
## The ringside's plastic stools, in turn.
@export var stool_colors: PackedColorArray = PackedColorArray([
	Color(0.95, 0.76, 0.12), Color(0.1, 0.5, 0.25), Color(0.93, 0.93, 0.9),
])
@export var coconut_color: Color = Color(0.42, 0.6, 0.2)

@export_group("Clouds")
@export var cloud_lit: Color = Color(1.0, 0.93, 0.82)
@export var cloud_shade: Color = Color(0.66, 0.66, 0.74)
@export_range(0.0, 1.0) var cloud_cover: float = 0.62
@export var cloud_scale: float = 2.0
@export var sun_glow: Color = Color(1.0, 0.7, 0.4)


func _init() -> void:
	sky_top_color = Color(0.18, 0.42, 0.8)
	sky_horizon_color = Color(0.93, 0.85, 0.74)
	sun_energy = 1.15
	# Low over the bay (+Z), so it lights the statue's face.
	sun_pitch_deg = -21.0
	sun_yaw_deg = 34.0
	ambient_energy = 0.6
	tonemap_mode = Environment.TONE_MAPPER_ACES
	tonemap_exposure = 0.92
	glow_enabled = false
	shadow_max_distance = 70.0
	fog_density = 0.0008
	outer_ground_size = 1000.0
	scenery_seed = 1931
	rock_color = Color(0.55, 0.52, 0.48)
