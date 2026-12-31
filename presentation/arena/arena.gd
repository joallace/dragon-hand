class_name Arena
extends Node3D
## Stylized circular arena: tiled stone floor of radius `radius` (set it to
## MatchDirector.arena_radius_for(config) before adding; 0 =
## Tuning.match_rules.arena_radius), rocky ring edge, translucent energy wall at
## the boundary, boulders/pillars outside the ring, distant mountains, a bright
## procedural sky and a shadowed sun. Visual only, plus a flat static floor
## collider (top at y = 0) for any physics-based movement.
## Look is driven by Tuning.arena (data/tuning/arena.tres); the sun's shadows
## follow Settings > Graphics > Shadows.
##
## Light is tuned for Forward+ (desktop). The Compatibility renderer (always
## the web build's) draws a shadowed light in extra passes blended in sRGB
## rather than linear space (Godot issue #90259, documented, not a bug to
## them), so a shadowed sun plus sky ambient comes out far brighter and
## flatter, and differently with shadows off. There the sun energy, ambient
## energy and tonemap exposure are multiplied by look().compat_shadowed /
## compat_unshadowed (picked by the shadow setting, re-applied when it
## changes), fitted to Forward+ by tools/compat_light_fit.tscn.

## The ground, the props and the plain surfaces of every stage draw with the
## shared stage shader (StageShader): one compile on the web build for all
## of them.

const WALL_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;
uniform vec4 wall_color : source_color;
uniform float scroll = 0.6;
void fragment() {
	float v = UV.y; // 0 top .. 1 bottom on CylinderMesh
	float fade = pow(v, 2.2);
	float bands = 0.6 + 0.4 * sin((UV.y * 10.0 + TIME * scroll * 6.0) + sin(UV.x * 40.0) * 0.4);
	float bottom_glow = smoothstep(0.85, 1.0, v) * 1.5;
	ALBEDO = wall_color.rgb;
	ALPHA = clamp(wall_color.a * (fade * bands + bottom_glow), 0.0, 1.0);
}
"""

## Height (m) of the ringside seats (ringside_chairs).
const SEAT_HEIGHT := 0.45
## Steps (radians) of the way along the ringside lane.
const RINGSIDE_LANE_STEP := 0.05

var radius: float = 0.0
var _sun: DirectionalLight3D
var _env: Environment
## Sun energy, ambient energy and exposure as built (the Forward+ look),
## before any renderer correction.
var _sun_energy := 0.0
var _ambient_energy := 0.0
var _exposure := 1.0
## Build parts still to run (build_next).
var _build_todo: Array[Callable] = []
var _build_started := false
var _build_done := 0


func _init() -> void:
	name = "Arena"


## The stage for a MatchConfig.arena_id (ArenaCatalog); unknown ids play on
## the default one.
static func create(id: StringName) -> Arena:
	match id:
		ArenaCatalog.BEACH_BAR:
			return BeachArena.new()
		ArenaCatalog.TIMES_SQUARE:
			return TimesSquareArena.new()
		ArenaCatalog.GREAT_WALL:
			return GreatWallArena.new()
		ArenaCatalog.EIFFEL_TOWER:
			return EiffelTowerArena.new()
		ArenaCatalog.CRISTO_REDENTOR:
			return CristoRedentorArena.new()
		ArenaCatalog.TAJ_MAHAL:
			return TajMahalArena.new()
		ArenaCatalog.GIZA:
			return GizaArena.new()
		ArenaCatalog.DRAGON_HQ:
			return DragonHqArena.new()
	return Arena.new()


## Whatever build_next() hasn't built yet is built here, then the renderer's
## light correction applied (a shader global: only for a stage in the tree).
func _ready() -> void:
	while build_next():
		pass
	_apply_renderer_light()


## Build the stage's next part (set `radius` first); false once it is all
## built (then this does nothing). The loading curtain calls it once per
## frame before the arena enters the tree, so a big stage never builds in
## one frame; _ready builds whatever is left, so adding a fresh arena to the
## tree still builds it whole.
func build_next() -> bool:
	if not _build_started:
		_build_started = true
		if radius <= 0.0:
			radius = Tuning.match_rules.arena_radius
		_build_todo = build_parts()
	if _build_todo.is_empty():
		return false
	var part: Callable = _build_todo.pop_front()
	part.call()
	_build_done += 1
	return not _build_todo.is_empty()


## 0..1: the share of the build parts run so far (a part can split into
## more while it runs, so this can step back a little).
func build_progress() -> float:
	if not _build_started:
		return 0.0
	return float(_build_done) / float(_build_done + _build_todo.size())


## The build parts in order, each run in one go (seeded layouts depend on
## the order): light, ground, ring, scenery, ringside seats. A stage overrides the builders,
## adds its own setup in front, or splits a heavy part with _then().
func build_parts() -> Array[Callable]:
	return [_build_light, _build_ground, _build_ring, _build_scenery, _build_ringside]


## Run `parts` (Callables) right after the part now building, in this
## order, each as its own build step: the same order as calling them at the
## end of that part, so put only a part's last calls here.
func _then(parts: Array) -> void:
	var next: Array[Callable] = []
	next.assign(parts)
	next.append_array(_build_todo)
	_build_todo = next


## Sky, sun and environment; the Forward+ look kept before any renderer
## correction (applied in _ready).
func _build_light() -> void:
	_build_environment()
	_sun_energy = _sun.light_energy
	_ambient_energy = _env.ambient_light_energy
	_exposure = _env.tonemap_exposure


## Camera for this stage's picker thumbnail (tools/stage_thumbnails.tscn):
## [position, look-at target], from the stage's tuning (look():
## preview_camera_factor / preview_look_factor, in radii). Default: a low
## three-quarter view across the ring; a stage tunes it (or overrides this)
## to show off its best side.
func preview_shot() -> Array[Vector3]:
	var r := radius if radius > 0.0 else Tuning.match_rules.arena_radius
	return [look().preview_camera_factor * r, look().preview_look_factor * r]


## Running on the Compatibility renderer (the web build's; see the header).
static func compatibility() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


## (sun energy, ambient energy, exposure) multipliers this renderer and the
## sun's shadow setting call for (ONE on Forward+ / Mobile).
func light_factors() -> Vector3:
	if not compatibility():
		return Vector3.ONE
	return look().compat_shadowed if _sun.shadow_enabled else look().compat_unshadowed


## Light the stage at `k` x its built sun / ambient / exposure
## (tools/compat_light_fit.tscn tries factors through this).
## Fighters (toon.gdshader) take no ambient, so they keep the built sun:
## the `toon_sun_scale` shader global undoes the sun factor for them.
func set_light_factors(k: Vector3) -> void:
	_sun.light_energy = _sun_energy * k.x
	_env.ambient_light_energy = _ambient_energy * k.y
	_env.tonemap_exposure = _exposure * k.z
	RenderingServer.global_shader_parameter_set(&"toon_sun_scale",
			1.0 / k.x if k.x > 0.0 else 1.0)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"toon_sun_scale", 1.0)


## Back in the tree after a stay out of it (the match parked behind the
## results screen, Game.finish_match): the shader global again.
func _enter_tree() -> void:
	if is_node_ready():
		_apply_renderer_light()


func _apply_renderer_light() -> void:
	set_light_factors(light_factors())


## The tuning this stage's sky and light read.
func look() -> ArenaTuning:
	return Tuning.arena


func _make_sky_material() -> Material:
	var a := look()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = a.sky_top_color
	sky_mat.sky_horizon_color = a.sky_horizon_color
	sky_mat.ground_bottom_color = a.ground_bottom_color
	sky_mat.ground_horizon_color = a.ground_horizon_color
	sky_mat.sun_angle_max = 20.0
	return sky_mat


func _build_environment() -> void:
	var a := look()
	var sky := Sky.new()
	sky.sky_material = _make_sky_material()
	sky.radiance_size = Sky.RADIANCE_SIZE_64

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = a.ambient_energy
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = a.tonemap_mode
	env.tonemap_exposure = a.tonemap_exposure
	env.glow_enabled = a.glow_enabled
	env.glow_intensity = 0.5
	env.glow_bloom = 0.05
	env.fog_enabled = true
	env.fog_light_color = a.sky_horizon_color
	env.fog_density = a.fog_density
	env.fog_sky_affect = 0.0

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)
	_env = env

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(a.sun_pitch_deg, a.sun_yaw_deg, 0.0)
	sun.light_energy = a.sun_energy
	sun.light_color = Color(1.0, 0.97, 0.9)
	sun.shadow_enabled = Settings.shadows_enabled()
	_sun = sun
	Settings.video_applied.connect(_on_video_applied)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = a.shadow_max_distance
	sun.shadow_blur = 1.0
	add_child(sun)


func _on_video_applied() -> void:
	_sun.shadow_enabled = Settings.shadows_enabled()
	if is_inside_tree():  # parked: _enter_tree applies it
		_apply_renderer_light()


func _build_ground() -> void:
	var a := Tuning.arena
	var mat := StageShader.material(StageShader.Kind.GROUND)
	mat.set_shader_parameter("color_a", a.tile_color_a)
	mat.set_shader_parameter("color_b", a.tile_color_b)
	mat.set_shader_parameter("grout", a.grout_color)
	mat.set_shader_parameter("mark", a.center_mark_color)
	mat.set_shader_parameter("tile_size", a.tile_size)
	mat.set_shader_parameter("radius", radius)

	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius + 0.4
	disc.height = 0.6
	disc.radial_segments = 96
	disc.rings = 1
	disc.material = mat
	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "Floor"
	floor_mi.mesh = disc
	floor_mi.position.y = -0.3
	add_child(floor_mi)

	var outer := PlaneMesh.new()
	outer.size = Vector2.ONE * a.outer_ground_size
	outer.material = _flat_mat(a.outer_ground_color, 1.0)
	var outer_mi := MeshInstance3D.new()
	outer_mi.name = "OuterGround"
	outer_mi.mesh = outer
	outer_mi.position.y = -0.55
	outer_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(outer_mi)
	_build_floor_body()


## Flat floor collider (top surface at y = 0).
func _build_floor_body() -> void:
	var a := look()
	var body := StaticBody3D.new()
	body.name = "FloorBody"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(a.outer_ground_size, 1.0, a.outer_ground_size)
	shape.shape = box
	shape.position.y = -0.5
	body.add_child(shape)
	add_child(body)


func _build_ring() -> void:
	var a := Tuning.arena
	var torus := TorusMesh.new()
	torus.inner_radius = radius
	torus.outer_radius = radius + a.edge_thickness * 2.0
	torus.rings = 96
	torus.ring_segments = 8
	torus.material = _flat_mat(a.edge_color, 0.95)
	var ring := MeshInstance3D.new()
	ring.name = "RingEdge"
	ring.mesh = torus
	ring.position.y = 0.0
	ring.scale = Vector3(1.0, 0.6, 1.0)
	add_child(ring)

	var wall_mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = WALL_SHADER
	wall_mat.shader = sh
	wall_mat.set_shader_parameter("wall_color", a.wall_color)
	wall_mat.set_shader_parameter("scroll", a.wall_scroll_speed)
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius + 0.05
	cyl.bottom_radius = radius + 0.05
	cyl.height = a.wall_height
	cyl.cap_top = false
	cyl.cap_bottom = false
	cyl.radial_segments = 96
	cyl.rings = 1
	cyl.material = wall_mat
	var wall := MeshInstance3D.new()
	wall.name = "BoundaryWall"
	wall.mesh = cyl
	wall.position.y = a.wall_height * 0.5
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wall)


## Where someone watching from bearing `dir` (unit, ground plane) stands: the
## feet, just outside the rope (story mode's waiting fighters). A stage with
## places of its own overrides it.
func ringside_spot(dir: Vector3) -> Vector3:
	return dir * (radius + look().ringside_gap)


## Free chairs of the stage (on the ground, facing +z), for fighters who
## wait their turn seated. A wave there are none for shows up when it is next.
## Here: arcs of the stage's own seat (_ringside_seat_mesh) behind the general.
func ringside_chairs() -> Array[Transform3D]:
	return ringside_seats(look(), radius)


## Height (m) of those chairs' seats.
func ringside_seat_height() -> float:
	return SEAT_HEIGHT


## The way on foot to a ringside_spot, around the props, `from` in front of a
## chair, just up from it (-z = off the chair). Here: straight to the lane
## behind the rope, between the seats in front, and along it.
func ringside_path(from: Transform3D, to: Vector3) -> PackedVector3Array:
	var lane := Vector2(to.x, to.z).length() + look().ringside_lane
	var start := atan2(from.origin.x, from.origin.z)
	var turn := angle_difference(start, atan2(to.x, to.z))
	var out := PackedVector3Array([from.origin])
	var steps := maxi(ceili(absf(turn) / RINGSIDE_LANE_STEP), 1)
	for i in steps + 1:
		var a := start + turn * i / steps
		out.append(Vector3(sin(a), 0.0, cos(a)) * lane)
	out.append(to)
	return out


## The arcs of seats around the general's bearing, facing the ring (+z).
static func ringside_seats(a: ArenaTuning, play_radius: float) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	if a.ringside_row_gaps.is_empty():
		return out
	var middle := deg_to_rad(Tuning.story.general_seat_degrees)
	# One angular step for every arc: the seats line up toward the ring.
	var step := a.ringside_seat_spacing / (play_radius + a.ringside_row_gaps[0])
	for row in a.ringside_row_gaps.size():
		var count := a.ringside_seats - row % 2
		for i in count:
			var bearing := middle + step * (i - (count - 1) * 0.5)
			out.append(Transform3D(Basis(Vector3.UP, bearing + PI),
					Vector3(sin(bearing), 0.0, cos(bearing)) * (play_radius + a.ringside_row_gaps[row])))
	return out


## How far (m) from the centre the ringside's clear sector reaches at `at`
## (0 = `at` is off to the side of it), for a prop `reach` m around.
static func ringside_depth(a: ArenaTuning, play_radius: float, at: Vector3, reach: float) -> float:
	if a.ringside_row_gaps.is_empty():
		return 0.0
	var off := absf(angle_difference(deg_to_rad(Tuning.story.general_seat_degrees), atan2(at.x, at.z)))
	var side := (off - deg_to_rad(a.ringside_clear_degrees)) * Vector2(at.x, at.z).length()
	if side > reach:
		return 0.0
	return play_radius + a.ringside_row_gaps[-1] + a.ringside_clear_gap + reach


## `items` ([Transform3D, ...] each) without the ones standing where the
## ringside crowd sits, stands and walks. Filtered after the layout's random
## draws, so the rest of the stage stays as it was.
func _off_ringside(items: Array) -> Array:
	return items.filter(func(item: Array) -> bool:
		var at: Vector3 = (item[0] as Transform3D).origin
		return Vector2(at.x, at.z).length() > ringside_depth(look(), radius, at, 0.0))


## What the ringside crowd sits on, SEAT_HEIGHT up and low enough for the
## camera to pass over, tinted by _ringside_seat_color; null = the stage has
## chairs of its own (BeachArena). Default: a drum of rock.
func _ringside_seat_mesh() -> ArrayMesh:
	var m := PropMesh.new()
	m.rod(Vector3.ZERO, Vector3.UP * SEAT_HEIGHT, 0.3, 0.26, 9, Color.WHITE)
	return m.commit()


func _ringside_seat_color(index: int) -> Color:
	return look().rock_color.lightened(0.12 * (index % 3))


## The seat of honour the story's boss waits on (its feet's floor, facing +z
## off the seat, as ringside_chairs), or null: it stands at the rope.
## A stage with one also gives its height (throne_seat_height).
func throne_chair() -> Variant:
	return null


## Height (m) of that seat above throne_chair()'s floor.
func throne_seat_height() -> float:
	return SEAT_HEIGHT


## How far (m) in front of that seat the boss stands up.
func throne_rise_step() -> float:
	return Tuning.anim.spectator_rise_step


## Where the final boss leaps into the stage's gold for his last change and
## bursts out of it (world, on its surface; BossChange), or null without any.
func boss_dive_spot() -> Variant:
	return null


func _build_ringside() -> void:
	var mesh := _ringside_seat_mesh()
	if mesh == null:
		return
	var seats := ringside_chairs()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = seats.size()
	for i in seats.size():
		mm.set_instance_transform(i, seats[i])
		mm.set_instance_color(i, _ringside_seat_color(i))
	var mi := MultiMeshInstance3D.new()
	mi.name = "RingsideSeats"
	mi.multimesh = mm
	mi.material_override = PropMesh.material()
	add_child(mi)


func _build_scenery() -> void:
	var a := Tuning.arena
	var rng := RandomNumberGenerator.new()
	rng.seed = a.scenery_seed
	var scenery := Node3D.new()
	scenery.name = "Scenery"
	add_child(scenery)
	var rock_mat := _flat_mat(a.rock_color, 1.0)

	for i in a.boulder_count:
		var ang := TAU * (i + rng.randf_range(-0.3, 0.3)) / maxf(a.boulder_count, 1)
		var dist := radius + rng.randf_range(a.scenery_min_gap, a.scenery_max_gap)
		var s := rng.randf_range(0.8, 2.6)
		var m := SphereMesh.new()
		m.radius = 1.0
		m.height = 2.0
		m.radial_segments = 10
		m.rings = 6
		m.material = rock_mat
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.position = _behind_ringside(Vector3(cos(ang) * dist, s * 0.25, sin(ang) * dist), s * 1.5)
		mi.scale = Vector3(s * rng.randf_range(0.9, 1.5), s * rng.randf_range(0.5, 0.8), s)
		mi.rotation.y = rng.randf() * TAU
		scenery.add_child(mi)

	for i in a.pillar_count:
		var ang := TAU * (i + 0.5 + rng.randf_range(-0.2, 0.2)) / maxf(a.pillar_count, 1)
		var dist := radius + rng.randf_range(a.scenery_min_gap + 2.0, a.scenery_max_gap)
		var h := rng.randf_range(4.0, 12.0)
		var m := CylinderMesh.new()
		m.top_radius = rng.randf_range(0.6, 1.4)
		m.bottom_radius = m.top_radius * rng.randf_range(1.2, 1.8)
		m.height = h
		m.radial_segments = 7
		m.material = rock_mat
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.position = _behind_ringside(Vector3(cos(ang) * dist, h * 0.5 - 0.5, sin(ang) * dist), m.bottom_radius)
		mi.rotation = Vector3(rng.randf_range(-0.12, 0.12), rng.randf() * TAU, rng.randf_range(-0.12, 0.12))
		scenery.add_child(mi)

	var mount_mat := _flat_mat(a.mountain_color, 1.0)
	for i in a.mountain_count:
		var ang := TAU * (i + rng.randf_range(-0.35, 0.35)) / maxf(a.mountain_count, 1)
		var dist := a.mountain_distance * rng.randf_range(0.8, 1.2)
		var h := rng.randf_range(25.0, 60.0)
		var m := CylinderMesh.new()
		m.top_radius = rng.randf_range(0.0, 4.0)
		m.bottom_radius = h * rng.randf_range(0.7, 1.1)
		m.height = h
		m.radial_segments = 8
		m.rings = 1
		m.material = mount_mat
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.position = Vector3(cos(ang) * dist, h * 0.5 - 1.0, sin(ang) * dist)
		mi.rotation.y = rng.randf() * TAU
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scenery.add_child(mi)


## `at` moved straight out behind the ringside seats if a rock `reach` m
## around would stand in them.
func _behind_ringside(at: Vector3, reach: float) -> Vector3:
	var flat := Vector3(at.x, 0.0, at.z)
	var out := maxf(flat.length(), ringside_depth(look(), radius, at, reach))
	return flat.normalized() * out + Vector3.UP * at.y


## A plain coloured material: the prop look (StageShader.Kind.PROP) with
## its colour and roughness set. A primitive mesh has no vertex colours
## (read as white), so it draws `color`, and it compiles nothing new (each
## distinct shader is a blocking compile on web, docs/web_performance.md).
static func _flat_mat(color: Color, roughness: float) -> ShaderMaterial:
	return StageShader.prop_material(color, roughness)
