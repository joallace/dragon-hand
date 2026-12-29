class_name ArenaTuning
extends Resource
## Arena visuals (presentation only; the play radius itself is
## Tuning.match_rules.arena_radius). Edit data/tuning/arena.tres.

@export_group("Ground")
@export var tile_size: float = 2.0
@export var tile_color_a: Color = Color(0.82, 0.74, 0.58)
@export var tile_color_b: Color = Color(0.7, 0.6, 0.45)
@export var grout_color: Color = Color(0.4, 0.33, 0.25)
@export var center_mark_color: Color = Color(0.85, 0.3, 0.15)
@export var outer_ground_color: Color = Color(0.45, 0.62, 0.3)
@export var outer_ground_size: float = 400.0

@export_group("Ring edge & wall")
@export var edge_color: Color = Color(0.45, 0.4, 0.36)
@export var edge_thickness: float = 0.6
@export var wall_color: Color = Color(0.4, 0.8, 1.0, 0.6)
@export var wall_height: float = 4.0
## Wall pulse speed (scroll of the energy bands).
@export var wall_scroll_speed: float = 0.6

@export_group("Scenery")
@export var scenery_seed: int = 1337
@export var boulder_count: int = 10
@export var pillar_count: int = 6
## Scenery distance from the ring edge.
@export var scenery_min_gap: float = 4.0
@export var scenery_max_gap: float = 26.0
@export var rock_color: Color = Color(0.55, 0.5, 0.45)
@export var mountain_count: int = 9
@export var mountain_distance: float = 150.0
@export var mountain_color: Color = Color(0.45, 0.5, 0.6)

@export_group("Ringside")
## Distance (m) from the ring's edge to the story fighters waiting outside.
@export var ringside_gap: float = 0.9
## Their seats, on the general's side: one arc of ringside_seats per entry,
## at this distance from the ring's edge, every other arc one seat shorter so
## each seat looks (and walks) between two of the arc in front.
@export var ringside_row_gaps: PackedFloat32Array = PackedFloat32Array([3.4, 5.4])
@export_range(1, 30) var ringside_seats: int = 8
## Distance (m) between two seats of the first arc.
@export var ringside_seat_spacing: float = 1.5
## Their way to the rope passes this far (m) behind who already stands there.
@export var ringside_lane: float = 0.8
## Low props are kept off this angle on each side of the general (seats and
## the places at the rope), up to ringside_clear_gap from the last arc.
@export_range(0.0, 90.0) var ringside_clear_degrees: float = 22.0
@export var ringside_clear_gap: float = 1.2

@export_group("Sky & light")
@export var sky_top_color: Color = Color(0.15, 0.45, 0.95)
@export var sky_horizon_color: Color = Color(0.7, 0.85, 1.0)
@export var ground_bottom_color: Color = Color(0.3, 0.35, 0.3)
@export var ground_horizon_color: Color = Color(0.7, 0.8, 0.9)
@export var sun_energy: float = 1.3
@export var sun_pitch_deg: float = -50.0
@export var sun_yaw_deg: float = 35.0
@export var ambient_energy: float = 0.8
@export var fog_density: float = 0.002
@export var tonemap_mode: Environment.ToneMapper = Environment.TONE_MAPPER_FILMIC
@export var tonemap_exposure: float = 1.0
@export var shadow_max_distance: float = 60.0
@export var glow_enabled: bool = true

@export_group("Compatibility renderer (web)")
## Arena.set_light_factors on the Compatibility renderer: (sun energy,
## ambient energy, tonemap exposure) multipliers that bring it back to the
## Forward+ look, with the sun's shadows on / off (Arena header). Fitted per
## stage by tools/compat_light_fit.tscn; ONE = no correction.
@export var compat_shadowed: Vector3 = Vector3.ONE
@export var compat_unshadowed: Vector3 = Vector3.ONE

@export_group("Picker thumbnail")
## Arena.preview_shot (tools/stage_thumbnails): the camera's position and
## where it looks, in multiples of the arena radius.
@export var preview_camera_factor: Vector3 = Vector3(0.5, 0.26, 1.1)
@export var preview_look_factor: Vector3 = Vector3(0.0, 0.14, -0.7)
