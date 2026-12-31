class_name DragonHqArena
extends PropArena
## The Dragon Clan HQ, story mode's last stage: a rocky island at sunset, on
## it a round court of marble and gold in the manner of Rome (colonnade,
## triumphal arch, temples) and Egypt (obelisks, the throne's sun and wings).
## Visual only, like every Arena: everything stands outside the chain, so the
## fighters never meet a prop. Looking at -Z: stairs between two gold dragons
## up to the dais, the golden throne (throne_chair: the story's boss waits on
## it, StorySpectators) and right behind it the mountain of gold the boss
## merges with in his last phase (docs/SPEC_story.md §10.3: hoard_centre /
## hoard_surface / hoard_peak say where it is). On +Z: the arch and the
## causeway down to the sea.
## Reads Tuning.arena_dragon_hq (data/tuning/arena_dragon_hq.tres). Marble,
## gold, cloth and coins are one material (StageShader.Kind.HQ_LUXE), picked
## by vertex alpha (the *_ALPHA consts); the rock is PropMesh's.

## Vertex alpha -> what the HQ_LUXE look draws there.
const MARBLE_ALPHA := 1.0
const PAINT_ALPHA := 0.7
const GOLD_ALPHA := 0.4
const COIN_ALPHA := 0.1

## Footprint radius and top (m) of the low treasure around the chain.
const LOW_PROP_REACH := 1.1
const BRAZIER_REACH := 0.55
const FLAME_HEIGHT := 0.9
## A column's plinth, half its width over the shaft's radius.
const PLINTH_REACH := 1.45
## The dragons on both sides of the stairs: plinth size, and their distance
## (m) beyond the stairs' edge.
const DRAGON_PLINTH := Vector3(3.0, 1.5, 6.4)
const DRAGON_GAP := 0.6
const OBELISK_HALF := 1.5
## Built things go this deep into the rock.
const FOOTING := 2.5
const CHAIN_POINTS_PER_POST := 5
const CHAIN_SAG := 0.14
## How far inside the camera's far plane the sea ends.
const FAR_MARGIN := 20.0
const SEA_SEGMENTS := 96
## Throne: seat height above its base's top, half the seat's width, and how
## far behind the seat's middle its back stands.
const THRONE_SEAT := 0.62
const THRONE_HALF := 0.72
const THRONE_BACK := 0.5

var _luxe_mat: ShaderMaterial
## Terrain heights at the grid's vertices, (terrain_cells + 1)^2, row by row.
var _heights := PackedFloat32Array()

static var _noise: FastNoiseLite
static var _noise_key := Vector2(-1.0, -1.0)


func look() -> ArenaTuning:
	return Tuning.arena_dragon_hq


func _make_sky_material() -> Material:
	var t := Tuning.arena_dragon_hq
	var mat := _shader_material(BeachArena.SKY_SHADER)
	mat.set_shader_parameter("top", t.sky_top_color)
	mat.set_shader_parameter("horizon", t.sky_horizon_color)
	mat.set_shader_parameter("cloud_lit", t.cloud_lit)
	mat.set_shader_parameter("cloud_shade", t.cloud_shade)
	mat.set_shader_parameter("sun_glow", t.sun_glow)
	mat.set_shader_parameter("cover", t.cloud_cover)
	mat.set_shader_parameter("cloud_scale", t.cloud_scale)
	return mat


# --- layout (no nodes, so tests can check it against the play circle) ---------

static func court_radius(play_radius: float) -> float:
	return play_radius + Tuning.arena_dragon_hq.court_margin


## z of the first step, the dais's front and back edges, and the throne's seat.
static func stairs_z(play_radius: float) -> float:
	return -play_radius - Tuning.arena_dragon_hq.stairs_gap


static func dais_front_z(play_radius: float) -> float:
	var t := Tuning.arena_dragon_hq
	return stairs_z(play_radius) - t.step_count * t.step_run


static func dais_back_z(play_radius: float) -> float:
	return dais_front_z(play_radius) - Tuning.arena_dragon_hq.dais_depth


static func dais_height() -> float:
	var t := Tuning.arena_dragon_hq
	return t.step_count * t.step_rise


## The throne's floor under whoever sits on it, facing the ring (+z).
static func throne_transform(play_radius: float) -> Transform3D:
	var t := Tuning.arena_dragon_hq
	return Transform3D(Basis.IDENTITY, Vector3(0.0, dais_height() + t.throne_base_height,
			dais_front_z(play_radius) - t.throne_setback))


## The mountain of gold: its middle on the ground plane (x, z).
static func hoard_centre(play_radius: float) -> Vector2:
	var t := Tuning.arena_dragon_hq
	return Vector2(0.0, dais_back_z(play_radius) - t.hoard_radius * t.hoard_reach)


## Its surface's height at (x, z); below the rock outside its foot.
static func hoard_surface(x: float, z: float, play_radius: float) -> float:
	var t := Tuning.arena_dragon_hq
	var off := Vector2(x, z) - hoard_centre(play_radius)
	var d := off.length() / t.hoard_radius
	# A rounded top (no needle), a slope, a foot that thins out.
	var round_d := sqrt(d * d + 0.006)
	var slope := pow(maxf(1.0 - round_d, 0.0), t.hoard_steepness)
	var n := _terrain_noise()
	var lumps := n.get_noise_2d(x * 3.0 + 300.0, z * 3.0) + 0.5 * n.get_noise_2d(x * 7.0, z * 7.0 + 700.0)
	return -t.kerb_height - 0.8 + t.hoard_height * slope + t.hoard_lumps * lumps * smoothstep(1.0, 0.7, d)


## Its top: where the boss goes in and the dragon comes out.
static func hoard_peak(play_radius: float) -> Vector3:
	var c := hoard_centre(play_radius)
	return Vector3(c.x, hoard_surface(c.x, c.y, play_radius), c.y)


static func island_centre() -> Vector2:
	return Vector2(0.0, -Tuning.arena_dragon_hq.island_shift)


static func sea_y() -> float:
	return -Tuning.arena_dragon_hq.sea_drop


## The two temples' middles (x, z).
static func temple_spots(play_radius: float) -> PackedVector2Array:
	var t := Tuning.arena_dragon_hq
	return PackedVector2Array([Vector2(play_radius + t.temple_gap, t.temple_z),
			Vector2(-play_radius - t.temple_gap, t.temple_z)])


## The two obelisks' middles (x, z), at the dais's sides.
static func obelisk_spots(play_radius: float) -> PackedVector2Array:
	var x := Tuning.arena_dragon_hq.dais_width * 0.5 + OBELISK_HALF + 1.6
	var z := dais_front_z(play_radius) - 5.0
	return PackedVector2Array([Vector2(x, z), Vector2(-x, z)])


## The two gold dragons' plinths (x, z), in front of the dais.
static func dragon_spots(play_radius: float) -> PackedVector2Array:
	var t := Tuning.arena_dragon_hq
	var x := t.stairs_width * 0.5 + DRAGON_GAP + DRAGON_PLINTH.x * 0.5
	var z := dais_front_z(play_radius) + DRAGON_PLINTH.z * 0.5 - 1.5
	return PackedVector2Array([Vector2(x, z), Vector2(-x, z)])


## Column spots (x, z) of one side (`side` +1 = +X), from the arch round to
## the dais.
static func column_spots(play_radius: float, side: float) -> PackedVector2Array:
	var t := Tuning.arena_dragon_hq
	var ring := court_radius(play_radius) - t.column_inset
	var from := asin(clampf(t.arch_opening / ring, 0.0, 1.0))
	var to := PI - asin(clampf(t.dais_opening / ring, 0.0, 1.0))
	var bays := maxi(roundi((to - from) * ring / t.column_spacing), 1)
	var out := PackedVector2Array()
	for i in bays + 1:
		var a := lerpf(from, to, float(i) / bays)
		out.append(Vector2(sin(a) * side, cos(a)) * ring)
	return out


static func brazier_spots(play_radius: float) -> PackedVector2Array:
	var t := Tuning.arena_dragon_hq
	var ring := court_radius(play_radius) - t.column_inset - t.brazier_inset
	var out := PackedVector2Array()
	for side: float in [-1.0, 1.0]:
		var a := t.brazier_step_deg
		while a < 180.0 - t.brazier_step_deg:
			out.append(Vector2(sin(deg_to_rad(a)) * side, cos(deg_to_rad(a))) * ring)
			a += t.brazier_step_deg
	return out


## Low treasure spots (x, z): rings around the play circle, inside the
## camera's reach.
static func low_prop_spots(play_radius: float) -> PackedVector2Array:
	var t := Tuning.arena_dragon_hq
	var out := PackedVector2Array()
	for row in t.prop_row_gaps.size():
		var r := play_radius + t.prop_row_gaps[row]
		var count := maxi(int(TAU * r / t.prop_spacing), 1)
		for i in count:
			var a := TAU * (i + 0.5 * (row % 2)) / count
			out.append(Vector2(cos(a), sin(a)) * r)
	return out


## z where the arch stands, and where the causeway ends in the sea.
static func arch_z(play_radius: float) -> float:
	return court_radius(play_radius) - Tuning.arena_dragon_hq.arch_size.z * 0.5 - 0.2


static func causeway_end_z(play_radius: float) -> float:
	return court_radius(play_radius) + Tuning.arena_dragon_hq.causeway_length


static func causeway_y(z: float, play_radius: float) -> float:
	var u := clampf(inverse_lerp(court_radius(play_radius), causeway_end_z(play_radius), z), 0.0, 1.0)
	return lerpf(-0.15, sea_y() + 0.9, u)


## Distance (m) from (x, z) to the nearest thing built on the island's flat
## ground (court, dais, hoard); negative inside.
static func built_distance(x: float, z: float, play_radius: float) -> float:
	var t := Tuning.arena_dragon_hq
	var d := Vector2(x, z).length() - court_radius(play_radius)
	d = minf(d, Vector2(x, z).distance_to(hoard_centre(play_radius)) - t.hoard_radius)
	# The dais with the obelisks at its sides.
	var mid := (dais_front_z(play_radius) + dais_back_z(play_radius)) * 0.5
	var half_x := t.dais_width * 0.5 + OBELISK_HALF * 2.0 + 2.5
	return minf(d, maxf(absf(x) - half_x, absf(z - mid) - t.dais_depth * 0.5))


## The rock's height at (x, z): flat under what is built, crags around it, a
## cliff to the sea and its floor.
static func ground_height(x: float, z: float, play_radius: float) -> float:
	var t := Tuning.arena_dragon_hq
	var n := _terrain_noise()
	var free := built_distance(x, z, play_radius)
	var off := Vector2(x, z) - island_centre()
	var dir := off.normalized() * 55.0
	var reach := (play_radius + t.island_margin) * (1.0 + t.coast_wobble * n.get_noise_2d(dir.x + 90.0, dir.y - 40.0))
	var u := off.length() / reach
	var ridge := 1.0 - absf(n.get_noise_2d(x, z))
	var crags := t.crag_height * pow(ridge, 3.0) * smoothstep(t.crag_gap, t.crag_gap + t.crag_ramp, free)
	var front := smoothstep(-court_radius(play_radius), 0.0, z)
	crags *= lerpf(1.0, t.crag_front_share, front)
	var h := -t.kerb_height + crags - t.front_drop * front * smoothstep(0.5, 22.0, free)
	var fall := smoothstep(t.cliff_start, 1.0, u) * smoothstep(0.0, 14.0, free)
	h = lerpf(h, sea_y() - 0.5, fall)
	h -= t.sea_floor * smoothstep(1.0, 1.3, u)
	for spot in temple_spots(play_radius):
		var on_pad := 1.0 - smoothstep(t.temple_pad, t.temple_pad + 12.0, spot.distance_to(Vector2(x, z)))
		h = lerpf(h, t.temple_rise - t.kerb_height, on_pad)
	if z > 0.0:
		# The way cut for the causeway.
		var side := 1.0 - smoothstep(t.causeway_width * 0.5 + 2.0, t.causeway_width * 0.5 + 9.0, absf(x))
		var along := smoothstep(court_radius(play_radius) - 4.0, court_radius(play_radius), z) \
				* (1.0 - smoothstep(0.0, 8.0, z - causeway_end_z(play_radius)))
		h = lerpf(h, causeway_y(z, play_radius) - t.kerb_height, side * along)
	return h


static func _terrain_noise() -> FastNoiseLite:
	var t := Tuning.arena_dragon_hq
	var key := Vector2(t.scenery_seed, t.crag_scale)
	if _noise == null or _noise_key != key:
		_noise = FastNoiseLite.new()
		_noise.seed = t.scenery_seed
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise.frequency = t.crag_scale
		_noise.fractal_octaves = 3
		_noise_key = key
	return _noise


# --- the throne, for whoever waits on it ---------------------------------------

func throne_chair() -> Variant:
	return throne_transform(radius)


func throne_seat_height() -> float:
	return THRONE_SEAT


func throne_rise_step() -> float:
	return Tuning.arena_dragon_hq.throne_rise_step


## On the slope facing the ring, high enough to be seen over the throne.
func boss_dive_spot() -> Variant:
	var t := Tuning.arena_dragon_hq
	var z := hoard_centre(radius).y + t.hoard_radius * t.dive_share
	return Vector3(0.0, hoard_surface(0.0, z, radius), z)


# --- stage ----------------------------------------------------------------------

func _build_ground() -> void:
	var t := Tuning.arena_dragon_hq
	_luxe_mat = StageShader.material(StageShader.Kind.HQ_LUXE)
	_luxe_mat.set_shader_parameter("vein", t.vein_color)
	_luxe_mat.set_shader_parameter("stone_dark", t.coin_shade)
	var mat := StageShader.material(StageShader.Kind.HQ_FLOOR)
	mat.set_shader_parameter("marble", t.marble_color)
	mat.set_shader_parameter("vein", t.vein_color)
	mat.set_shader_parameter("gold", t.gold_color)
	mat.set_shader_parameter("inlay_dark", t.dark_marble)
	mat.set_shader_parameter("inlay_red", t.porphyry)
	mat.set_shader_parameter("radius", radius)
	var disc := CylinderMesh.new()
	disc.top_radius = court_radius(radius)
	disc.bottom_radius = disc.top_radius
	disc.height = t.kerb_height + FOOTING
	disc.radial_segments = 96
	disc.rings = 1
	disc.cap_bottom = false
	disc.material = mat
	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "Court"
	floor_mi.mesh = disc
	floor_mi.position.y = -disc.height * 0.5
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_mi)
	_then([_build_floor_body, _sample_terrain, _build_terrain, _build_sea])


func _sample_terrain() -> void:
	var n := Tuning.arena_dragon_hq.terrain_cells
	var corner := _terrain_corner()
	var cell := _terrain_cell()
	_heights.resize((n + 1) * (n + 1))
	for j in n + 1:
		for i in n + 1:
			_heights[j * (n + 1) + i] = ground_height(corner.x + i * cell, corner.y + j * cell, radius)


## The heightfield's square: the island and the shallows round it.
func _terrain_half() -> float:
	return (radius + Tuning.arena_dragon_hq.island_margin) * 1.25


func _terrain_corner() -> Vector2:
	return island_centre() - Vector2.ONE * _terrain_half()


func _terrain_cell() -> float:
	return _terrain_half() * 2.0 / Tuning.arena_dragon_hq.terrain_cells


func _build_terrain() -> void:
	var n := Tuning.arena_dragon_hq.terrain_cells
	var cell := _terrain_cell()
	var corner := _terrain_corner()
	var hidden := court_radius(radius) - cell * 1.5
	var m := PropMesh.new()
	for j in n:
		for i in n:
			var x := corner.x + i * cell
			var z := corner.y + j * cell
			if Vector2(x + cell * 0.5, z + cell * 0.5).length() < hidden:
				continue  # under the court
			var p00 := Vector3(x, _heights[j * (n + 1) + i], z)
			var p10 := Vector3(x + cell, _heights[j * (n + 1) + i + 1], z)
			var p01 := Vector3(x, _heights[(j + 1) * (n + 1) + i], z + cell)
			var p11 := Vector3(x + cell, _heights[(j + 1) * (n + 1) + i + 1], z + cell)
			if maxf(maxf(p00.y, p10.y), maxf(p01.y, p11.y)) < sea_y() - 3.0:
				continue  # under the sea
			_ground_tri(m, p00, p11, p10)
			_ground_tri(m, p00, p01, p11)
	var mi := MeshInstance3D.new()
	mi.name = "Island"
	mi.mesh = m.commit()
	mi.material_override = _prop_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## One facet of rock: scrub on the flats, dark on the steeps, wet by the sea.
func _ground_tri(m: PropMesh, a: Vector3, b: Vector3, c: Vector3) -> void:
	var t := Tuning.arena_dragon_hq
	var up := absf((b - a).cross(c - a).normalized().y)
	var mid := (a + b + c) / 3.0
	var color := t.rock_dark.lerp(t.rock_color, clampf(up * 0.9 + _rng.randf_range(-0.2, 0.2), 0.0, 1.0))
	color = color.lerp(t.scrub_color, smoothstep(0.88, 0.98, up) * _rng.randf_range(0.1, 0.55))
	color = color.lerp(t.rock_wet, 1.0 - smoothstep(sea_y() + 0.5, sea_y() + 4.0, mid.y))
	GreatWallArena._tri_facing(m, a, b, c, color, Vector3.UP)


## The drawn rock's own height at (x, z), so props stand on what is seen.
func _mesh_height(x: float, z: float) -> float:
	var n := Tuning.arena_dragon_hq.terrain_cells
	var corner := _terrain_corner()
	var gx := clampf((x - corner.x) / _terrain_cell(), 0.0, n - 0.001)
	var gz := clampf((z - corner.y) / _terrain_cell(), 0.0, n - 0.001)
	var i := int(gx)
	var j := int(gz)
	var fx := gx - i
	var fz := gz - j
	var h00 := _heights[j * (n + 1) + i]
	var h10 := _heights[j * (n + 1) + i + 1]
	var h01 := _heights[(j + 1) * (n + 1) + i]
	var h11 := _heights[(j + 1) * (n + 1) + i + 1]
	if fx >= fz:
		return h00 + (h10 - h00) * fx + (h11 - h10) * fz
	return h00 + (h11 - h01) * fx + (h01 - h00) * fz


## Rings of sea out to the far plane, dense at the coast; vertex red = how
## shoal it is (StageShader.Kind.HQ_SEA draws surf there).
func _build_sea() -> void:
	var t := Tuning.arena_dragon_hq
	var island := radius + t.island_margin
	var rings := PackedFloat32Array()
	for i in 19:
		rings.append(island * lerpf(0.6, 1.4, i / 18.0))
	var end := Tuning.camera.far - FAR_MARGIN - t.island_shift
	for i in range(1, 6):
		rings.append(lerpf(island * 1.4, end, pow(i / 5.0, 1.6)))
	var c := island_centre()
	var points: Array[PackedVector3Array] = []
	var shoals: Array[PackedFloat32Array] = []
	for r in rings:
		var line := PackedVector3Array()
		var shoal := PackedFloat32Array()
		for s in SEA_SEGMENTS + 1:
			var a := TAU * (s % SEA_SEGMENTS) / SEA_SEGMENTS
			var at := c + Vector2(cos(a), sin(a)) * r
			line.append(Vector3(at.x, sea_y(), at.y))
			shoal.append(clampf(1.0 + (ground_height(at.x, at.y, radius) - sea_y()) / 7.0, 0.0, 1.0))
		points.append(line)
		shoals.append(shoal)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for k in rings.size() - 1:
		for s in SEA_SEGMENTS:
			for corner: Vector2i in [Vector2i(k, s), Vector2i(k + 1, s), Vector2i(k + 1, s + 1),
					Vector2i(k, s), Vector2i(k + 1, s + 1), Vector2i(k, s + 1)]:
				st.set_color(Color(shoals[corner.x][corner.y], 0.0, 0.0))
				st.add_vertex(points[corner.x][corner.y])
	var mat := StageShader.material(StageShader.Kind.HQ_SEA)
	mat.set_shader_parameter("water_shallow", t.sea_shallow)
	mat.set_shader_parameter("water_deep", t.sea_deep)
	mat.set_shader_parameter("foam", t.sea_foam)
	mat.set_shader_parameter("outer", t.sky_horizon_color)
	var mi := MeshInstance3D.new()
	mi.name = "Sea"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## The play boundary: a gold chain on gold posts, in place of the energy wall.
func _build_ring() -> void:
	var t := Tuning.arena_dragon_hq
	var gold := _gold()
	var h := t.post_height
	var post := PropMesh.new()
	post.rod(Vector3.ZERO, Vector3.UP * 0.07, 0.17, 0.13, 8, _marble())
	post.rod(Vector3.UP * 0.07, Vector3.UP * h, 0.05, 0.04, 6, gold)
	_ball(post, Vector3.UP * (h + 0.05), 0.09, 6, gold)
	var posts: Array = []
	var ring_at := radius + 0.2
	var count := maxi(int(TAU * ring_at / t.post_spacing), 3)
	for i in count:
		var a := TAU * i / count
		posts.append([Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a), 0.0, sin(a)) * ring_at), Color.WHITE])
	_luxe_batch("Posts", post.commit(), posts)
	var chain := PropMesh.new()
	var points := PackedVector3Array()
	var radii := PackedFloat32Array()
	for i in count * CHAIN_POINTS_PER_POST + 1:
		var u := float(i) / CHAIN_POINTS_PER_POST
		var a := TAU * u / count
		var across := 2.0 * fmod(u, 1.0) - 1.0
		points.append(Vector3(cos(a) * ring_at, h - 0.04 - CHAIN_SAG * (1.0 - across * across), sin(a) * ring_at))
		radii.append(0.03)
	chain.tube(points, radii, 5, gold)
	_add_static("Chain", chain.commit(), _luxe_mat)


func _build_scenery() -> void:
	_rng.seed = look().scenery_seed
	_then([_build_dais, _build_throne, _build_dragons, _build_obelisks, _build_hoard, _build_hoard_pieces,
			_build_colonnade, _build_arch, _build_causeway, _build_temples, _build_braziers, _build_low_props,
			_build_rocks])


## The stairs, the carpet up them and the dais.
func _build_dais() -> void:
	var t := Tuning.arena_dragon_hq
	var m := PropMesh.new()
	var marble := _marble()
	var front := stairs_z(radius)
	var back := dais_back_z(radius)
	var carpet := Color(t.cloth_color, PAINT_ALPHA)
	for i in t.step_count:
		var y := (i + 1) * t.step_rise
		var z := front - i * t.step_run
		var w := t.stairs_width if i < t.step_count - 1 else t.dais_width
		# Each step runs back under the next ones, down into the court.
		var deep := z - (back if i == t.step_count - 1 else dais_front_z(radius) - 0.5)
		var low := 0.0 if i < t.step_count - 1 else -FOOTING
		m.block(Vector3(0.0, (y + low) * 0.5, z - deep * 0.5), Vector3(w, y - low, deep),
				marble if i % 2 == 0 else marble.darkened(0.06))
		m.block(Vector3(0.0, y - 0.03, z + 0.01), Vector3(w + 0.04, 0.06, 0.06), _gold())
		m.block(Vector3(0.0, y - t.step_rise * 0.5 + 0.012, z - t.step_run * 0.5 + 0.02),
				Vector3(t.carpet_width, t.step_rise + 0.024, t.step_run + 0.04), carpet)
		for sx: float in [-1.0, 1.0]:
			m.block(Vector3(sx * (t.carpet_width * 0.5 - 0.12), y - t.step_rise * 0.5 + 0.02, z - t.step_run * 0.5 + 0.03),
					Vector3(0.12, t.step_rise + 0.03, t.step_run + 0.05), _gold())
	# The carpet on to the throne.
	var top := dais_height()
	var throne_z := throne_transform(radius).origin.z
	m.block(Vector3(0.0, top + 0.006, (dais_front_z(radius) + throne_z) * 0.5 + 0.3),
			Vector3(t.carpet_width, 0.024, dais_front_z(radius) - throne_z + 0.4), carpet)
	# A porphyry frieze with gold studs along the dais's front.
	for sx: float in [-1.0, 1.0]:
		var from := t.stairs_width * 0.5
		var to := t.dais_width * 0.5
		var z := dais_front_z(radius) + t.step_run
		m.block(Vector3(sx * (from + to) * 0.5, top * 0.62, z + 0.02), Vector3(to - from, top * 0.3, 0.08),
				Color(t.porphyry, PAINT_ALPHA))
		for i in 6:
			_ball(m, Vector3(sx * lerpf(from + 0.6, to - 0.6, i / 5.0), top * 0.62, z + 0.08), 0.2, 8, _gold())
	_add_static("Dais", m.commit(), _luxe_mat)


## The clan leader's throne, in gold: a stepped Egyptian back with the winged
## sun on it, dragons' heads on its arms, a crimson cushion.
func _build_throne() -> void:
	var t := Tuning.arena_dragon_hq
	var gold := _gold()
	var deep := gold.darkened(0.22)
	var cloth := Color(t.cloth_color, PAINT_ALPHA)
	var m := PropMesh.new()
	var base := t.throne_base_height
	# Local: the sitter's floor at y = 0, facing +z, its hips over the origin.
	m.block(Vector3(0.0, -base * 0.75, 0.0), Vector3(5.4, base * 0.5, 4.6), Color(t.dark_marble, MARBLE_ALPHA))
	m.block(Vector3(0.0, -base * 0.25, 0.0), Vector3(4.4, base * 0.5, 3.8), _marble())
	for y: float in [-base * 0.5, 0.0]:
		var w := 4.44 if y == 0.0 else 5.44
		var d := 1.92 if y == 0.0 else 2.32
		m.block(Vector3(0.0, y - 0.03, d - 0.02), Vector3(w, 0.05, 0.05), gold)
	# Seat, on a box with sunk panels.
	var hw := THRONE_HALF
	m.block(Vector3(0.0, (THRONE_SEAT - 0.1) * 0.5, -0.08), Vector3(hw * 2.0, THRONE_SEAT - 0.1, 0.86), deep)
	for x: float in [-0.48, 0.0, 0.48]:
		m.block(Vector3(x, 0.26, 0.36), Vector3(0.36, 0.36, 0.04), gold)
		_ball(m, Vector3(x, 0.26, 0.39), 0.09, 6, Color(t.gem_colors[0], PAINT_ALPHA))
	m.block(Vector3(0.0, THRONE_SEAT - 0.05, -0.08), Vector3(hw * 2.0 - 0.06, 0.1, 0.88), cloth)
	# Arms ending in dragons' heads, on legs with claws.
	for sx: float in [-1.0, 1.0]:
		var ax := sx * (hw + 0.17)
		m.block(Vector3(ax, 0.48, -0.1), Vector3(0.3, 0.96, 0.9), gold)
		m.block(Vector3(ax, 1.0, -0.02), Vector3(0.36, 0.1, 1.1), deep)
		m.block(Vector3(ax, 0.5, 0.44), Vector3(0.24, 1.0, 0.2), gold)
		for k: float in [-0.1, 0.0, 0.1]:
			m.rod(Vector3(ax + k, 0.07, 0.5), Vector3(ax + k, 0.02, 0.72), 0.07, 0.015, 5, gold)
		_dragon_head(m, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.42), Vector3(ax, 1.08, 0.5)), gold)
	# The back: three steps narrowing upward, a cloth panel, gem borders.
	var top := t.throne_back_height
	var bz := -THRONE_BACK - 0.16
	m.block(Vector3(0.0, top * 0.25, bz), Vector3(2.3, top * 0.5, 0.36), gold)
	m.block(Vector3(0.0, top * 0.58, bz), Vector3(1.94, top * 0.2, 0.32), deep)
	m.block(Vector3(0.0, top * 0.74, bz), Vector3(1.56, top * 0.14, 0.28), gold)
	m.block(Vector3(0.0, top * 0.36, bz + 0.19), Vector3(1.2, top * 0.46, 0.04), cloth)
	for i in 7:
		for sx: float in [-1.0, 1.0]:
			_ball(m, Vector3(sx * 0.86, 1.25 + i * 0.27, bz + 0.18), 0.075, 6,
					Color(t.gem_colors[i % t.gem_colors.size()], PAINT_ALPHA))
	# The sun over it, its rays, and a wing to each side.
	var sun := Vector3(0.0, top * 0.92, bz)
	m.rod(sun + Vector3.BACK * -0.12, sun + Vector3.BACK * 0.16, 0.62, 0.62, 20, gold)
	m.rod(sun + Vector3.BACK * 0.16, sun + Vector3.BACK * 0.2, 0.44, 0.4, 20, Color(t.gem_colors[0], PAINT_ALPHA))
	m.block(sun + Vector3.BACK * 0.21, Vector3(0.09, 0.66, 0.03), gold)
	for i in 13:
		var a := lerpf(-0.15, PI + 0.15, i / 12.0)
		var out := Vector3(cos(a), sin(a), 0.0)
		m.rod(sun + out * 0.6, sun + out * (1.35 if i % 2 == 0 else 1.05), 0.1, 0.0, 4, gold)
	for sx: float in [-1.0, 1.0]:
		for row in 3:
			for i in 7:
				var u := i / 6.0
				var root := Vector3(sx * lerpf(0.7, 2.3, u), top * lerpf(0.66, 0.84, u) - row * 0.1, bz - 0.04 * row)
				var length := lerpf(0.9, 1.9, u) * (0.55 + 0.25 * row)
				var tip := root + Vector3(sx * lerpf(0.25, 0.8, u), -1.0, 0.0).normalized() * length
				_feather(m, root, tip, 0.17, gold if (i + row) % 2 == 0 else deep)
		m.tube(PackedVector3Array([Vector3(sx * 0.5, top * 0.62, bz), Vector3(sx * 0.5, top * 0.62, bz),
				Vector3(sx * 1.4, top * 0.79, bz), Vector3(sx * 2.45, top * 0.86, bz), Vector3(sx * 2.7, top * 0.8, bz)]),
				PackedFloat32Array([0.0, 0.16, 0.14, 0.1, 0.0]), 6, gold)
	var mi := _add_static("Throne", m.commit(), _luxe_mat)
	mi.transform = throne_transform(radius)
	placements["Throne"] = [mi.transform]


## Two gold dragons lying on marble, one each side of the stairs.
func _build_dragons() -> void:
	var gold := _gold()
	var deep := gold.darkened(0.2)
	var m := PropMesh.new()
	var top := DRAGON_PLINTH.y
	m.block(Vector3(0.0, top * 0.5, 0.0), DRAGON_PLINTH, _marble())
	for y: float in [0.12, top - 0.1]:
		m.block(Vector3(0.0, y, 0.0), Vector3(DRAGON_PLINTH.x + 0.16, 0.18, DRAGON_PLINTH.z + 0.16), gold)
	# Body, haunches and chest, neck up to the head, tail round the flank.
	m.tube(PackedVector3Array([Vector3(0, top + 0.7, -2.4), Vector3(0, top + 0.7, -2.4), Vector3(0, top + 0.85, -1.4),
			Vector3(0, top + 0.8, 0.0), Vector3(0, top + 1.05, 1.0), Vector3(0, top + 1.7, 1.75), Vector3(0, top + 2.3, 1.75),
			Vector3(0, top + 2.85, 2.05)]),
			PackedFloat32Array([0.0, 0.5, 0.85, 0.72, 0.9, 0.66, 0.5, 0.46]), 10, gold)
	for i in 9:
		var u := i / 8.0
		var at := Vector3(0.0, top + lerpf(1.6, 1.75, u), lerpf(-1.9, 0.6, u))
		m.rod(at, at + Vector3(0.0, 0.5, -0.25), 0.13, 0.0, 4, deep)
	for sx: float in [-1.0, 1.0]:
		_ball(m, Vector3(sx * 0.7, top + 0.6, -1.5), 0.72, 8, gold)
		m.rod(Vector3(sx * 0.85, top + 0.22, -1.3), Vector3(sx * 0.85, top + 0.2, 0.0), 0.26, 0.2, 6, gold)
		m.rod(Vector3(sx * 0.62, top + 0.9, 1.0), Vector3(sx * 0.72, top + 0.24, 1.3), 0.32, 0.24, 6, gold)
		m.rod(Vector3(sx * 0.72, top + 0.22, 1.2), Vector3(sx * 0.72, top + 0.2, 2.6), 0.24, 0.2, 6, gold)
		for k: float in [-0.15, 0.0, 0.15]:
			m.rod(Vector3(sx * 0.72 + k, top + 0.18, 2.55), Vector3(sx * 0.72 + k * 1.3, top + 0.04, 2.95), 0.08, 0.0, 5, deep)
		# Folded wings.
		for i in 6:
			var u := i / 5.0
			var root := Vector3(sx * 0.6, top + 1.75, 0.9 - u * 0.5)
			var tip := Vector3(sx * lerpf(1.05, 1.3, u), top + lerpf(3.3, 0.9, u), lerpf(-1.4, -2.7, u))
			_feather(m, root, tip, 0.3, gold if i % 2 == 0 else deep)
	m.tube(PackedVector3Array([Vector3(0, top + 0.6, -2.3), Vector3(0, top + 0.6, -2.3), Vector3(0.9, top + 0.3, -2.7),
			Vector3(1.3, top + 0.25, -1.8), Vector3(1.3, top + 0.2, -0.4), Vector3(1.2, top + 0.2, 0.5)]),
			PackedFloat32Array([0.0, 0.42, 0.32, 0.24, 0.15, 0.0]), 7, gold)
	_dragon_head(m, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.9), Vector3(0.0, top + 2.8, 2.1)), gold)
	var items: Array = []
	for spot in dragon_spots(radius):
		items.append([Transform3D(Basis.IDENTITY, Vector3(spot.x, 0.0, spot.y)), Color.WHITE])
	_luxe_batch("GoldDragons", m.commit(), items)


## Two marble needles with gold tips and gold signs down their faces.
func _build_obelisks() -> void:
	var h := Tuning.arena_dragon_hq.obelisk_height
	var gold := _gold()
	var m := PropMesh.new()
	m.block(Vector3(0.0, (1.6 - FOOTING) * 0.5, 0.0), Vector3(OBELISK_HALF * 2.0, 1.6 + FOOTING, OBELISK_HALF * 2.0), _marble().darkened(0.1))
	m.block(Vector3(0.0, 1.66, 0.0), Vector3(2.7, 0.14, 2.7), gold)
	var shaft_top := h - 2.2
	GizaArena._frustum(m, Vector3(0.0, 1.7, 0.0), Vector2(1.05, 1.05), Vector3(0.0, shaft_top, 0.0), Vector2(0.72, 0.72), _marble())
	GizaArena._frustum(m, Vector3(0.0, shaft_top, 0.0), Vector2(0.76, 0.76), Vector3(0.0, h, 0.0), Vector2(0.02, 0.02), gold)
	for face in 4:
		var turn := Basis(Vector3.UP, face * PI * 0.5)
		for i in 13:
			var y := lerpf(2.8, shaft_top - 0.8, i / 12.0)
			var out := lerpf(1.05, 0.72, inverse_lerp(1.7, shaft_top, y))
			var at := Vector3(0.0, y, out)
			match _rng.randi() % 4:
				0:
					m.box(Transform3D(turn, turn * at), Vector3(0.6, 0.12, 0.08), gold)
					m.box(Transform3D(turn, turn * (at + Vector3.UP * 0.3)), Vector3(0.6, 0.12, 0.08), gold)
				1:  # an ankh
					m.box(Transform3D(turn, turn * (at + Vector3.DOWN * 0.18)), Vector3(0.13, 0.5, 0.08), gold)
					m.box(Transform3D(turn, turn * (at + Vector3.UP * 0.06)), Vector3(0.52, 0.12, 0.08), gold)
					var loop := PackedVector3Array()
					var thick := PackedFloat32Array()
					for k in 9:
						var a := TAU * k / 8.0
						loop.append(turn * (at + Vector3(sin(a) * 0.15, 0.32 - cos(a) * 0.22, 0.0)))
						thick.append(0.055)
					m.tube(loop, thick, 4, gold)
				2:
					m.rod(turn * (at + Vector3.FORWARD * 0.05), turn * (at + Vector3.BACK * 0.05), 0.28, 0.28, 10, gold)
				3:
					m.box(Transform3D(turn * Basis(Vector3.BACK, 0.6), turn * at), Vector3(0.12, 0.7, 0.08), gold)
					m.box(Transform3D(turn * Basis(Vector3.BACK, -0.6), turn * at), Vector3(0.12, 0.7, 0.08), gold)
	var items: Array = []
	for spot in obelisk_spots(radius):
		items.append([Transform3D(Basis.IDENTITY, Vector3(spot.x, 0.0, spot.y)), Color.WHITE])
	_luxe_batch("Obelisks", m.commit(), items)


## The mountain itself, one smooth-shaded heap.
func _build_hoard() -> void:
	var t := Tuning.arena_dragon_hq
	var c := hoard_centre(radius)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var point := func(ring: int, s: int) -> Vector3:
		var a := TAU * (s % t.hoard_segments) / t.hoard_segments
		var at := c + Vector2(cos(a), sin(a)) * t.hoard_radius * 1.04 * ring / t.hoard_rings
		return Vector3(at.x, hoard_surface(at.x, at.y, radius), at.y)
	var color := Color(t.coin_color, COIN_ALPHA)
	for ring in t.hoard_rings:
		for s in t.hoard_segments:
			var a: Vector3 = point.call(ring, s)
			var b: Vector3 = point.call(ring + 1, s)
			var d: Vector3 = point.call(ring + 1, s + 1)
			var e: Vector3 = point.call(ring, s + 1)
			# Clockwise seen from above.
			for v: Vector3 in [a, b, d] if ring == 0 else [a, b, d, a, d, e]:
				st.set_color(color)
				st.add_vertex(v)
	st.generate_normals()
	_add_static("Hoard", st.commit(), _luxe_mat)


## Loose coins and treasure lying on its slopes.
func _build_hoard_pieces() -> void:
	var t := Tuning.arena_dragon_hq
	var coins: Array = []
	for i in t.hoard_coins:
		var xf := _on_hoard(_rng.randf_range(0.12, 0.97), 0.35)
		xf.basis = xf.basis.scaled(Vector3.ONE * _rng.randf_range(0.7, 1.5))
		coins.append([xf, Color.WHITE.darkened(_rng.randf_range(0.0, 0.1))])
	_luxe_batch("HoardCoins", _coin_mesh(), coins)
	var meshes := {"HoardChests": _chest_mesh(), "HoardGoblets": _goblet_mesh(), "HoardCrowns": _crown_mesh(),
			"HoardUrns": _urn_mesh(), "HoardIngots": _ingots_mesh(), "HoardSwords": _sword_mesh()}
	for kind: String in meshes:
		var items: Array = []
		# Few dark chests: the mountain is to read as gold.
		for i in t.hoard_treasures if kind != "HoardChests" else t.hoard_treasures / 3:
			var xf := _on_hoard(_rng.randf_range(0.2, 0.95), 0.3)
			# Big enough to read from the ring, half sunk in the coins.
			xf.basis = xf.basis.scaled(Vector3.ONE * _rng.randf_range(1.3, 2.4))
			xf.origin.y -= 0.15
			items.append([xf, Color.WHITE])
		_luxe_batch(kind, meshes[kind], items)


## A spot on the hoard's slope `share` of its radius out, up along the slope
## and tilted by up to `tilt` radians more. More of them face the ring.
func _on_hoard(share: float, tilt: float) -> Transform3D:
	var t := Tuning.arena_dragon_hq
	var a := _rng.randfn(PI * 0.5, 1.0)
	var c := hoard_centre(radius) + Vector2(cos(a), sin(a)) * t.hoard_radius * share
	var y := hoard_surface(c.x, c.y, radius)
	var e := 0.8
	var normal := Vector3(y - hoard_surface(c.x + e, c.y, radius), e, y - hoard_surface(c.x, c.y + e, radius)).normalized()
	var up := (normal + Vector3(_rng.randf_range(-tilt, tilt), 0.0, _rng.randf_range(-tilt, tilt))).normalized()
	var side := up.cross(Vector3.BACK).normalized()
	return Transform3D(Basis(side, up, side.cross(up)) * Basis(Vector3.UP, _rng.randf() * TAU), Vector3(c.x, y, c.y))


## Fluted columns under a gold-banded entablature, crimson hangings between
## every other pair.
func _build_colonnade() -> void:
	var t := Tuning.arena_dragon_hq
	var gold := _gold()
	var h := t.column_height
	var columns: Array = []
	var hangings: Array = []
	var beam := PropMesh.new()
	for side: float in [-1.0, 1.0]:
		var spots := column_spots(radius, side)
		for i in spots.size():
			var at := spots[i]
			columns.append([Transform3D(Basis(Vector3.UP, atan2(-at.x, -at.y)), Vector3(at.x, 0.0, at.y)), Color.WHITE])
			if i == 0:
				continue
			var was := spots[i - 1]
			var mid := (at + was) * 0.5
			var chord := at.distance_to(was)
			var turn := Basis(Vector3.UP, atan2(-mid.x, -mid.y))
			var centre := Vector3(mid.x, h, mid.y)
			var eh := t.entablature_height
			beam.box(Transform3D(turn, centre + Vector3.UP * eh * 0.5), Vector3(chord + 0.5, eh, 1.5), _marble())
			beam.box(Transform3D(turn, centre + Vector3.UP * eh * 0.5), Vector3(chord + 0.5, eh * 0.4, 1.56), gold)
			beam.box(Transform3D(turn, centre + Vector3.UP * (eh + 0.12)), Vector3(chord + 0.7, 0.24, 1.9), _marble().darkened(0.05))
			if i % 2 == 0:
				hangings.append([Transform3D(turn, centre), Color.WHITE])
	_luxe_batch("Columns", _column_mesh(h, t.column_radius), columns)
	_add_static("Entablature", beam.commit(), _luxe_mat)
	_luxe_batch("Hangings", _hanging_mesh(), hangings)


## The way in: a triumphal arch at the head of the causeway.
func _build_arch() -> void:
	var t := Tuning.arena_dragon_hq
	var size := t.arch_size
	var gold := _gold()
	var marble := _marble()
	var m := PropMesh.new()
	var open := size.x * 0.2  # half the gateway's width
	var spring := size.y * 0.42
	var pier := size.x * 0.5 - open
	for sx: float in [-1.0, 1.0]:
		m.block(Vector3(sx * (open + pier * 0.5), spring * 0.5, 0.0), Vector3(pier, spring, size.z), marble)
		m.block(Vector3(sx * (open + pier * 0.5), 0.5, 0.0), Vector3(pier + 0.3, 1.0, size.z + 0.3), marble.darkened(0.1))
		m.block(Vector3(sx * (open + pier * 0.5), spring, 0.0), Vector3(pier + 0.2, 0.3, size.z + 0.2), gold)
		for sz: float in [-1.0, 1.0]:
			var x := sx * (open + pier * 0.5)
			m.block(Vector3(x, spring * 0.55, sz * (size.z * 0.5 + 0.03)), Vector3(pier * 0.5, spring * 0.5, 0.06), Color(t.porphyry, PAINT_ALPHA))
			m.rod(Vector3(x, spring * 0.55, sz * size.z * 0.5), Vector3(x, spring * 0.55, sz * (size.z * 0.5 + 0.14)), 0.8, 0.8, 18, gold)
	# The vault: wedges from the opening out to a square front.
	var vault := size.y * 0.72
	var steps := 12
	for i in steps:
		var a0 := PI * i / steps
		var a1 := PI * (i + 1) / steps
		var in0 := Vector3(cos(a0) * open, spring + sin(a0) * open, 0.0)
		var in1 := Vector3(cos(a1) * open, spring + sin(a1) * open, 0.0)
		var top0 := Vector3(in0.x, vault, 0.0)
		var top1 := Vector3(in1.x, vault, 0.0)
		for sz: float in [-1.0, 1.0]:
			var z := Vector3.BACK * sz * size.z * 0.5
			GreatWallArena._face(m, in0 + z, in1 + z, top1 + z, top0 + z, marble, Vector3.BACK * sz)
			var lip := z + Vector3.BACK * sz * 0.06
			var grow0 := (in0 - Vector3.UP * spring) * 1.12 + Vector3.UP * spring
			var grow1 := (in1 - Vector3.UP * spring) * 1.12 + Vector3.UP * spring
			GreatWallArena._face(m, in0 + lip, in1 + lip, grow1 + lip, grow0 + lip, gold, Vector3.BACK * sz)
		var half := Vector3.BACK * size.z * 0.5
		GreatWallArena._face(m, in0 - half, in1 - half, in1 + half, in0 + half, gold.darkened(0.15),
				Vector3.UP * spring - (in0 + in1) * 0.5)
	for sx: float in [-1.0, 1.0]:
		m.block(Vector3(sx * (open + pier * 0.5), (spring + vault) * 0.5, 0.0), Vector3(pier, vault - spring, size.z), marble)
	# Cornice, attic, and a gold sun between two dragons' heads on top.
	m.block(Vector3(0.0, vault + 0.2, 0.0), Vector3(size.x + 0.8, 0.4, size.z + 0.8), gold)
	m.block(Vector3(0.0, (vault + size.y) * 0.5 + 0.2, 0.0), Vector3(size.x - 0.6, size.y - vault - 0.4, size.z - 0.3), marble)
	m.block(Vector3(0.0, size.y, 0.0), Vector3(size.x + 0.2, 0.3, size.z + 0.3), gold)
	for sz: float in [-1.0, 1.0]:
		m.block(Vector3(0.0, (vault + size.y) * 0.5 + 0.15, sz * (size.z * 0.5 - 0.13)), Vector3(size.x * 0.6, 1.5, 0.08), Color(t.porphyry, PAINT_ALPHA))
		for i in 7:
			_ball(m, Vector3((i - 3) * size.x * 0.08, (vault + size.y) * 0.5 + 0.15, sz * (size.z * 0.5 - 0.05)), 0.32, 8, gold)
	var sun := Vector3(0.0, size.y + 1.7, 0.0)
	m.rod(sun - Vector3.BACK * 0.2, sun + Vector3.BACK * 0.2, 1.3, 1.3, 24, gold)
	for i in 11:
		var a := lerpf(0.0, PI, i / 10.0)
		var out := Vector3(cos(a), sin(a), 0.0)
		m.rod(sun + out * 1.25, sun + out * 2.3, 0.2, 0.0, 4, gold)
	for sx: float in [-1.0, 1.0]:
		_dragon_head(m, Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * 2.0), Vector3(sx * size.x * 0.36, size.y + 0.9, 0.2)), gold)
	var mi := _add_static("Arch", m.commit(), _luxe_mat)
	mi.position.z = arch_z(radius)


## Marble steps from behind the arch down to the sea, lamps along them.
func _build_causeway() -> void:
	var t := Tuning.arena_dragon_hq
	var m := PropMesh.new()
	var from := court_radius(radius) - 0.4
	var to := causeway_end_z(radius)
	var steps := maxi(int((to - from) / 1.15), 1)
	var run := (to - from) / steps
	for i in steps:
		var z := from + (i + 0.5) * run
		var y := causeway_y(z, radius)
		m.block(Vector3(0.0, y - 1.5, z), Vector3(t.causeway_width, 3.0, run + 0.02), _marble().darkened(0.05 * (i % 2)))
		m.block(Vector3(0.0, y - 0.03, z + run * 0.5), Vector3(t.causeway_width + 0.04, 0.07, 0.07), _gold())
		if i % 6 == 3:
			for sx: float in [-1.0, 1.0]:
				var at := Vector3(sx * (t.causeway_width * 0.5 + 0.5), y, z)
				m.block(at + Vector3.UP * -0.9, Vector3(0.9, 3.4, 0.9), _marble())
				_ball(m, at + Vector3.UP * 1.15, 0.42, 10, _gold())
	# The landing.
	m.block(Vector3(0.0, sea_y() - 0.6, to + 3.0), Vector3(t.causeway_width + 5.0, 3.0, 6.4), _marble())
	m.block(Vector3(0.0, sea_y() + 0.86, to + 6.2), Vector3(t.causeway_width + 5.1, 0.12, 0.12), _gold())
	_add_static("Causeway", m.commit(), _luxe_mat)


## A Roman temple with a gold pediment on each side of the island.
func _build_temples() -> void:
	var t := Tuning.arena_dragon_hq
	var size := t.temple_size
	var gold := _gold()
	var marble := _marble()
	var m := PropMesh.new()
	# Local: facing +z, its floor's middle at the origin.
	for i in 4:
		var grow := (3 - i) * 0.7
		var low := -FOOTING if i == 0 else i * 0.4
		var high := (i + 1) * 0.4
		m.block(Vector3(0.0, (low + high) * 0.5, 0.0), Vector3(size.x + grow * 2.0, high - low, size.z + grow * 2.0),
				marble.darkened(0.05 * (i % 2)))
	var foot := 1.6
	var columns := 6
	for i in columns:
		var x := lerpf(-size.x * 0.5 + 1.1, size.x * 0.5 - 1.1, float(i) / (columns - 1))
		_column(m, Vector3(x, foot, size.z * 0.5 - 1.1), size.y, 0.6, 10)
	for sx: float in [-1.0, 1.0]:
		for i in 3:
			_column(m, Vector3(sx * (size.x * 0.5 - 1.1), foot, size.z * (0.2 - i * 0.28)), size.y, 0.6, 10)
	m.block(Vector3(0.0, foot + size.y * 0.5, -size.z * 0.12), Vector3(size.x - 5.0, size.y, size.z * 0.6), marble.darkened(0.12))
	m.block(Vector3(0.0, foot + size.y * 0.4, size.z * 0.18 + 0.05), Vector3(3.2, size.y * 0.8, 0.12), gold.darkened(0.2))
	var eaves := foot + size.y
	m.block(Vector3(0.0, eaves + 0.6, 0.0), Vector3(size.x + 0.4, 1.2, size.z + 0.4), marble)
	m.block(Vector3(0.0, eaves + 0.6, 0.0), Vector3(size.x + 0.5, 0.45, size.z + 0.5), gold)
	var y := eaves + 1.2
	var ridge := y + size.x * 0.2
	var hx := size.x * 0.5 + 0.6
	var hz := size.z * 0.5 + 0.6
	for sz: float in [-1.0, 1.0]:
		var a := Vector3(-hx, y, sz * hz)
		var b := Vector3(hx, y, sz * hz)
		GreatWallArena._tri_facing(m, a, b, Vector3(0.0, ridge, sz * hz), marble, Vector3.BACK * sz)
	for sx: float in [-1.0, 1.0]:
		GreatWallArena._face(m, Vector3(sx * hx, y, -hz), Vector3(sx * hx, y, hz), Vector3(0.0, ridge, hz),
				Vector3(0.0, ridge, -hz), gold, Vector3(sx, 2.0, 0.0))
		m.rod(Vector3(sx * hx, y, hz), Vector3(0.0, ridge, hz), 0.22, 0.22, 5, gold)
		_ball(m, Vector3(sx * hx, y + 0.5, hz), 0.5, 8, gold)
	m.rod(Vector3(0.0, y + size.x * 0.075, hz - 0.1), Vector3(0.0, y + size.x * 0.075, hz + 0.2), 1.1, 1.1, 20, gold)
	_ball(m, Vector3(0.0, ridge + 0.6, hz), 0.7, 8, gold)
	var items: Array = []
	for spot in temple_spots(radius):
		items.append([Transform3D(Basis(Vector3.UP, atan2(-spot.x, -spot.y)),
				Vector3(spot.x, t.temple_rise - t.kerb_height, spot.y)), Color.WHITE])
	_luxe_batch("Temples", m.commit(), items)


func _build_braziers() -> void:
	var t := Tuning.arena_dragon_hq
	var gold := _gold()
	var h := t.brazier_height
	var m := PropMesh.new()
	m.rod(Vector3.ZERO, Vector3.UP * 0.2, 0.45, 0.4, 10, _marble())
	m.tube(PackedVector3Array([Vector3.UP * 0.2, Vector3.UP * 0.2, Vector3.UP * 0.5, Vector3.UP * (h - 0.6), Vector3.UP * (h - 0.35)]),
			PackedFloat32Array([0.0, 0.26, 0.1, 0.09, 0.2]), 8, gold)
	m.tube(PackedVector3Array([Vector3.UP * (h - 0.4), Vector3.UP * (h - 0.4), Vector3.UP * (h - 0.2), Vector3.UP * h]),
			PackedFloat32Array([0.0, 0.2, 0.44, BRAZIER_REACH]), 12, gold)
	m.rod(Vector3.UP * (h - 0.1), Vector3.UP * (h - 0.05), BRAZIER_REACH - 0.06, BRAZIER_REACH - 0.08, 10,
			Color(t.flame_tip.darkened(0.4), PAINT_ALPHA))
	var stands: Array = []
	var flames: Array = []
	for spot in brazier_spots(radius):
		var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(spot.x, 0.0, spot.y))
		stands.append([xf, Color.WHITE])
		flames.append([xf.translated(Vector3.UP * (h - 0.1)), Color.WHITE])
	_luxe_batch("Braziers", m.commit(), stands)
	var flame := PropMesh.new()
	flame.tube(PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.UP * FLAME_HEIGHT * 0.3,
			Vector3.UP * FLAME_HEIGHT * 0.7, Vector3.UP * FLAME_HEIGHT]),
			PackedFloat32Array([0.0, 0.32, 0.3, 0.14, 0.0]), 7, Color.WHITE)
	var mat := _shader_material(GizaArena.FLAME_SHADER)
	mat.set_shader_parameter("core", t.flame_core)
	mat.set_shader_parameter("tip", t.flame_tip)
	mat.set_shader_parameter("height", FLAME_HEIGHT)
	var mi := _batch("Flames", flame.commit(), flames, false)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Treasure in the rings around the chain, low enough for the camera to pass
## over.
func _build_low_props() -> void:
	var t := Tuning.arena_dragon_hq
	var items := {"CoinHeaps": [], "Chests": [], "Urns": [], "Ingots": []}
	var kinds := items.keys()
	for spot in low_prop_spots(radius):
		if _rng.randf() < t.prop_skip_chance:
			continue
		var kind: String = kinds[_rng.randi() % kinds.size()]
		var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(spot.x, 0.0, spot.y))
		items[kind].append([xf, Color.WHITE])
		if kind != "CoinHeaps" and _rng.randf() < 0.5:  # spilled beside it
			var beside := Vector3(_rng.randf_range(-0.5, 0.5), 0.0, _rng.randf_range(-0.5, 0.5))
			items["CoinHeaps"].append([Transform3D(xf.basis.scaled(Vector3.ONE * 0.6), xf.origin + beside), Color.WHITE])
	_luxe_batch("CoinHeaps", _coin_heap_mesh(), _off_ringside(items["CoinHeaps"]))
	_luxe_batch("Chests", _chest_mesh(), _off_ringside(items["Chests"]))
	_luxe_batch("Urns", _urn_mesh(), _off_ringside(items["Urns"]))
	_luxe_batch("Ingots", _ingots_mesh(), _off_ringside(items["Ingots"]))


## Boulders on the island's slopes and stacks of rock in the sea round it.
func _build_rocks() -> void:
	var t := Tuning.arena_dragon_hq
	var variants: Array[ArrayMesh] = [_rock_mesh(), _rock_mesh(), _rock_mesh()]
	var boulders: Array = [[], [], []]
	var c := island_centre()
	var island := radius + t.island_margin
	for i in t.boulder_total:
		var a := _rng.randf() * TAU
		var at := c + Vector2(cos(a), sin(a)) * island * sqrt(_rng.randf_range(0.1, 1.05))
		var s := _rng.randf_range(0.8, 3.0)
		var turn := Basis(Vector3.UP, _rng.randf() * TAU)
		if not boulder_spot_ok(at, s * 1.5, radius):
			continue
		var xf := Transform3D(turn.scaled(Vector3(s, s * 0.8, s)), Vector3(at.x, _mesh_height(at.x, at.y) - s * 0.3, at.y))
		boulders[i % 3].append([xf, t.rock_color.darkened(_rng.randf_range(0.0, 0.3))])
	var stacks: Array = [[], [], []]
	for i in t.sea_stacks:
		var a := TAU * (i + _rng.randf_range(-0.35, 0.35)) / t.sea_stacks
		var dist := island * (1.0 + t.coast_wobble) + _rng.randf_range(t.sea_stack_near, t.sea_stack_far)
		var at := c + Vector2(cos(a), sin(a)) * dist
		var s := _rng.randf_range(5.0, 13.0)
		var turn := Basis(Vector3.UP, _rng.randf() * TAU)
		var tall := _rng.randf_range(1.2, 2.6)
		if absf(at.x) < 24.0 and at.y > 0.0:
			continue  # the view through the arch stays open
		stacks[i % 3].append([Transform3D(turn.scaled(Vector3(s, s * tall, s)), Vector3(at.x, sea_y() - s * 0.4, at.y)),
				t.rock_dark.lightened(_rng.randf_range(0.0, 0.12))])
	for i in 3:
		_batch("Boulders", variants[i], boulders[i])
		_batch("SeaStacks", variants[i], stacks[i])


## Where a boulder `reach` m around may lie: off everything built.
static func boulder_spot_ok(at: Vector2, reach: float, play_radius: float) -> bool:
	var t := Tuning.arena_dragon_hq
	if built_distance(at.x, at.y, play_radius) < reach + 1.0:
		return false
	if at.y > 0.0 and absf(at.x) < t.causeway_width * 0.5 + 1.5 + reach:
		return false
	for spot in temple_spots(play_radius):
		if spot.distance_to(at) < t.temple_size.x * 0.5 + 3.0 + reach:
			return false
	return true


# --- prop meshes (local origin on the ground) --------------------------------

static func _marble() -> Color:
	return Color(Tuning.arena_dragon_hq.marble_color, MARBLE_ALPHA)


static func _gold() -> Color:
	return Color(Tuning.arena_dragon_hq.gold_color, GOLD_ALPHA)


func _luxe_batch(node_name: String, mesh: Mesh, items: Array) -> MultiMeshInstance3D:
	var mi := _batch(node_name, mesh, items, false)
	if mi != null:
		mi.material_override = _luxe_mat
	return mi


static func _ball(m: PropMesh, at: Vector3, r: float, sides: int, color: Color) -> void:
	var points := PackedVector3Array()
	var radii := PackedFloat32Array()
	for i in 6:
		var a := PI * i / 5.0
		points.append(at - Vector3.UP * cos(a) * r)
		radii.append(sin(a) * r)
	m.tube(points, radii, sides, color)


## A flat blade from `root` to `tip`, widest at a third, seen from both sides.
static func _feather(m: PropMesh, root: Vector3, tip: Vector3, width: float, color: Color) -> void:
	var along := (tip - root).normalized()
	var across := along.cross(Vector3.BACK if absf(along.z) < 0.7 else Vector3.RIGHT).normalized() * width * 0.5
	var mid := root.lerp(tip, 0.4)
	m.two_sided_quad(root, mid + across, tip, mid - across, color)


## A horned dragon's head looking at +z, about 1 m long; its neck comes in at
## the origin.
static func _dragon_head(m: PropMesh, xf: Transform3D, gold: Color) -> void:
	var gem := Color(Tuning.arena_dragon_hq.gem_colors[0], PAINT_ALPHA)
	var s := xf.basis.get_scale().x
	var tube := func(points: Array, radii: Array, sides: int, color: Color) -> void:
		var at := PackedVector3Array()
		var r := PackedFloat32Array()
		for i in points.size():
			at.append(xf * (points[i] as Vector3))
			r.append(radii[i] * s)
		m.tube(at, r, sides, color)
	tube.call([Vector3(0, 0, -0.3), Vector3(0, 0, -0.3), Vector3(0, 0.1, 0.0), Vector3(0, 0.08, 0.35), Vector3(0, 0.03, 0.75),
			Vector3(0, 0.02, 0.85)], [0.0, 0.26, 0.32, 0.22, 0.15, 0.0], 8, gold)
	tube.call([Vector3(0, -0.12, 0.0), Vector3(0, -0.12, 0.0), Vector3(0, -0.2, 0.62), Vector3(0, -0.18, 0.7)],
			[0.0, 0.18, 0.1, 0.0], 6, gold.darkened(0.15))
	for sx: float in [-1.0, 1.0]:
		tube.call([Vector3(sx * 0.16, 0.3, -0.05), Vector3(sx * 0.16, 0.3, -0.05), Vector3(sx * 0.3, 0.55, -0.35),
				Vector3(sx * 0.28, 0.85, -0.65)], [0.0, 0.09, 0.07, 0.0], 5, gold.darkened(0.25))
		tube.call([Vector3(sx * 0.26, 0.0, -0.1), Vector3(sx * 0.26, 0.0, -0.1), Vector3(sx * 0.48, 0.08, -0.4)],
				[0.0, 0.07, 0.0], 4, gold.darkened(0.25))
		_ball(m, xf * Vector3(sx * 0.21, 0.2, 0.22), 0.07 * s, 6, gem)


## A fluted column `h` tall with gold base and capital, foot at `at`.
static func _column(m: PropMesh, at: Vector3, h: float, r: float, flutes: int) -> void:
	var marble := _marble()
	var gold := _gold()
	var half := r * PLINTH_REACH
	m.block(at + Vector3.UP * 0.18, Vector3(half * 2.0, 0.36, half * 2.0), marble.darkened(0.08))
	m.rod(at + Vector3.UP * 0.36, at + Vector3.UP * 0.62, r * 1.3, r * 1.12, 12, gold)
	var low := 0.62
	var high := h - 1.0
	# Flutes: a star-shaped ring, every other corner sunk.
	var corners := flutes * 2
	for s in corners:
		var a0 := TAU * s / corners
		var a1 := TAU * (s + 1) / corners
		var k0 := 1.0 if s % 2 == 0 else 0.86
		var k1 := 0.86 if s % 2 == 0 else 1.0
		var d0 := Vector3(cos(a0), 0.0, sin(a0)) * r * k0
		var d1 := Vector3(cos(a1), 0.0, sin(a1)) * r * k1
		GreatWallArena._face(m, at + d0 + Vector3.UP * low, at + d1 + Vector3.UP * low,
				at + d1 * 0.85 + Vector3.UP * high, at + d0 * 0.85 + Vector3.UP * high, marble, d0 + d1)
	# A lotus bell opening under a square slab.
	m.tube(PackedVector3Array([at + Vector3.UP * high, at + Vector3.UP * high, at + Vector3.UP * (high + 0.3),
			at + Vector3.UP * (h - 0.2)]), PackedFloat32Array([0.0, r * 0.95, r * 0.9, r * 1.4]), 12, gold)
	m.block(at + Vector3.UP * (h - 0.1), Vector3(half * 2.0, 0.2, half * 2.0), marble)


static func _column_mesh(h: float, r: float) -> ArrayMesh:
	var m := PropMesh.new()
	_column(m, Vector3.ZERO, h, r, 12)
	# A gold ball over each, on the entablature.
	var top := h + Tuning.arena_dragon_hq.entablature_height + 0.24
	m.block(Vector3.UP * (top + 0.15), Vector3(0.8, 0.3, 0.8), _marble())
	_ball(m, Vector3.UP * (top + 0.62), 0.36, 8, _gold())
	return m.commit()


## A crimson hanging with a gold sun, down from its origin.
static func _hanging_mesh() -> ArrayMesh:
	var t := Tuning.arena_dragon_hq
	var cloth := Color(t.cloth_color, PAINT_ALPHA)
	var gold := _gold()
	var m := PropMesh.new()
	var w := t.column_spacing * 0.42
	var top := -0.15
	var low := -t.column_height * 0.62
	m.rod(Vector3(-w * 0.58, top, 0.0), Vector3(w * 0.58, top, 0.0), 0.07, 0.07, 6, gold)
	m.block(Vector3(0.0, (top + low) * 0.5, 0.0), Vector3(w, top - low, 0.05), cloth)
	m.two_sided_quad(Vector3(-w * 0.5, low, 0.0), Vector3(0.0, low - 0.9, 0.0), Vector3(w * 0.5, low, 0.0),
			Vector3(0.0, low + 0.1, 0.0), cloth)
	for sx: float in [-1.0, 1.0]:
		m.block(Vector3(sx * (w * 0.5 - 0.1), (top + low) * 0.5, 0.0), Vector3(0.1, top - low, 0.08), gold)
	var sun := Vector3(0.0, lerpf(top, low, 0.42), 0.0)
	m.rod(sun - Vector3.BACK * 0.05, sun + Vector3.BACK * 0.05, w * 0.2, w * 0.2, 16, gold)
	for i in 12:
		var out := Vector3(cos(TAU * i / 12.0), sin(TAU * i / 12.0), 0.0)
		_feather(m, sun + out * w * 0.22 + Vector3.BACK * 0.045, sun + out * w * 0.36 + Vector3.BACK * 0.045, 0.14, gold)
		_feather(m, sun + out * w * 0.22 - Vector3.BACK * 0.045, sun + out * w * 0.36 - Vector3.BACK * 0.045, 0.14, gold)
	return m.commit()


## A jagged, flat-faced rock about 1 m around and 1.3 m tall.
func _rock_mesh() -> ArrayMesh:
	var m := PropMesh.new()
	var levels := [[0.0, 1.0], [0.45, 0.92], [0.9, 0.62], [1.3, 0.22]]
	var sides := 7
	var rings: Array[PackedVector3Array] = []
	for level: Array in levels:
		var ring := PackedVector3Array()
		for s in sides:
			var a := TAU * (s + _rng.randf_range(-0.25, 0.25)) / sides
			var r: float = level[1] * _rng.randf_range(0.75, 1.15)
			ring.append(Vector3(cos(a) * r, level[0] + _rng.randf_range(-0.12, 0.12), sin(a) * r))
		rings.append(ring)
	var crown := Vector3(0.0, 1.4, 0.0)
	for k in rings.size():
		for s in sides:
			var e := (s + 1) % sides
			var tint := Color.WHITE.darkened(_rng.randf_range(0.0, 0.2))
			var a := rings[k][s]
			var b := rings[k][e]
			var out := (a + b) * Vector3(0.5, 0.0, 0.5)
			if k == rings.size() - 1:
				GreatWallArena._tri_facing(m, a, b, crown, tint, out + Vector3.UP)
				continue
			GreatWallArena._tri_facing(m, a, b, rings[k + 1][e], tint, out)
			GreatWallArena._tri_facing(m, a, rings[k + 1][e], rings[k + 1][s], tint.darkened(0.06), out)
	return m.commit()


static func _coin_mesh() -> ArrayMesh:
	var m := PropMesh.new()
	m.rod(Vector3.ZERO, Vector3.UP * 0.07, 0.34, 0.34, 10, _gold())
	m.rod(Vector3.UP * 0.07, Vector3.UP * 0.085, 0.24, 0.24, 8, _gold().darkened(0.15))
	return m.commit()


static func _coin_heap_mesh() -> ArrayMesh:
	var t := Tuning.arena_dragon_hq
	var m := PropMesh.new()
	m.tube(PackedVector3Array([Vector3.ZERO, Vector3.UP * 0.12, Vector3.UP * 0.3, Vector3.UP * 0.4]),
			PackedFloat32Array([0.85, 0.62, 0.26, 0.0]), 11, Color(t.coin_color, COIN_ALPHA))
	for i in 12:
		var a := i * 2.4
		var r := 0.35 + 0.055 * i
		var at := Vector3(cos(a) * r, maxf(0.36 - r * 0.42, 0.0), sin(a) * r)
		var up := (Vector3.UP * 2.0 + Vector3(cos(a), 0.0, sin(a))).normalized() if r < 0.8 else Vector3.UP
		m.rod(at, at + up * 0.03, 0.09, 0.09, 8, _gold())
	return m.commit()


## An open chest of dark wood bound in gold, brimming with coins.
static func _chest_mesh() -> ArrayMesh:
	var t := Tuning.arena_dragon_hq
	var wood := Color(0.24, 0.12, 0.07, PAINT_ALPHA)
	var gold := _gold()
	var m := PropMesh.new()
	m.block(Vector3(0.0, 0.2, 0.0), Vector3(0.9, 0.4, 0.56), wood)
	for x: float in [-0.42, 0.0, 0.42]:
		m.block(Vector3(x, 0.2, 0.0), Vector3(0.08, 0.42, 0.6), gold)
	m.block(Vector3(0.0, 0.39, 0.0), Vector3(0.94, 0.05, 0.6), gold)
	m.tube(PackedVector3Array([Vector3.UP * 0.4, Vector3.UP * 0.48, Vector3.UP * 0.54]),
			PackedFloat32Array([0.27, 0.18, 0.0]), 10, Color(t.coin_color, COIN_ALPHA))
	var lid := Basis(Vector3.RIGHT, -0.35)
	m.box(Transform3D(lid, Vector3(0.0, 0.6, -0.36)), Vector3(0.9, 0.44, 0.1), wood)
	m.box(Transform3D(lid, Vector3(0.0, 0.6, -0.36)), Vector3(0.1, 0.46, 0.13), gold)
	m.block(Vector3(0.0, 0.28, 0.3), Vector3(0.14, 0.16, 0.05), gold)
	return m.commit()


## A two-handled gold urn.
static func _urn_mesh() -> ArrayMesh:
	var m := PropMesh.new()
	m.tube(PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.UP * 0.06, Vector3.UP * 0.12, Vector3.UP * 0.36,
			Vector3.UP * 0.56, Vector3.UP * 0.66, Vector3.UP * 0.76]),
			PackedFloat32Array([0.0, 0.16, 0.15, 0.08, 0.27, 0.2, 0.1, 0.16]), 11, _gold())
	m.rod(Vector3.UP * 0.4, Vector3.UP * 0.46, 0.28, 0.27, 11, Color(Tuning.arena_dragon_hq.gem_colors[2], PAINT_ALPHA))
	for sx: float in [-1.0, 1.0]:
		m.tube(PackedVector3Array([Vector3(sx * 0.12, 0.7, 0), Vector3(sx * 0.32, 0.66, 0), Vector3(sx * 0.24, 0.46, 0)]),
				PackedFloat32Array([0.025, 0.025, 0.025]), 5, _gold())
	return m.commit()


static func _ingots_mesh() -> ArrayMesh:
	var m := PropMesh.new()
	for layer in 3:
		for i in 3 - layer:
			var x := (i - (2 - layer) * 0.5) * 0.3
			GizaArena._frustum(m, Vector3(x, layer * 0.16, 0.0), Vector2(0.14, 0.34), Vector3(x, layer * 0.16 + 0.15, 0.0),
					Vector2(0.1, 0.29), _gold().darkened(0.07 * ((i + layer) % 2)))
	return m.commit()


static func _goblet_mesh() -> ArrayMesh:
	var m := PropMesh.new()
	m.tube(PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.UP * 0.05, Vector3.UP * 0.3, Vector3.UP * 0.42, Vector3.UP * 0.7]),
			PackedFloat32Array([0.0, 0.2, 0.05, 0.05, 0.2, 0.24]), 10, _gold())
	m.rod(Vector3.UP * 0.64, Vector3.UP * 0.66, 0.2, 0.2, 10, Color(Tuning.arena_dragon_hq.gem_colors[0], PAINT_ALPHA))
	return m.commit()


static func _crown_mesh() -> ArrayMesh:
	var t := Tuning.arena_dragon_hq
	var m := PropMesh.new()
	m.rod(Vector3.ZERO, Vector3.UP * 0.18, 0.36, 0.38, 12, _gold())
	m.rod(Vector3.UP * 0.18, Vector3.UP * 0.26, 0.3, 0.2, 10, Color(t.cloth_color, PAINT_ALPHA))
	for i in 8:
		var out := Vector3(cos(TAU * i / 8.0), 0.0, sin(TAU * i / 8.0))
		m.rod(out * 0.35 + Vector3.UP * 0.14, out * 0.42 + Vector3.UP * 0.44, 0.08, 0.0, 4, _gold())
		_ball(m, out * 0.385 + Vector3.UP * 0.1, 0.045, 5, Color(t.gem_colors[i % t.gem_colors.size()], PAINT_ALPHA))
	return m.commit()


## A sword stuck point down in the coins.
static func _sword_mesh() -> ArrayMesh:
	var m := PropMesh.new()
	var steel := Color(0.8, 0.82, 0.86, GOLD_ALPHA)
	GizaArena._frustum(m, Vector3(0.0, -0.3, 0.0), Vector2(0.03, 0.01), Vector3(0.0, 0.9, 0.0), Vector2(0.07, 0.02), steel)
	m.block(Vector3(0.0, 0.93, 0.0), Vector3(0.42, 0.07, 0.1), _gold())
	m.rod(Vector3.UP * 0.95, Vector3.UP * 1.2, 0.035, 0.035, 6, Color(Tuning.arena_dragon_hq.cloth_color, PAINT_ALPHA))
	_ball(m, Vector3.UP * 1.25, 0.07, 6, _gold())
	return m.commit()


## Ringside: marble stools with a crimson cushion on gold.
func _ringside_seat_mesh() -> ArrayMesh:
	var t := Tuning.arena_dragon_hq
	var m := PropMesh.new()
	var y := SEAT_HEIGHT
	m.rod(Vector3.ZERO, Vector3.UP * 0.08, 0.32, 0.3, 10, Color(t.marble_color, 1.0))
	m.rod(Vector3.UP * 0.08, Vector3.UP * (y - 0.12), 0.22, 0.26, 10, Color(t.marble_color, 1.0))
	m.rod(Vector3.UP * (y - 0.12), Vector3.UP * (y - 0.07), 0.31, 0.31, 10, Color(t.gold_color, 1.0))
	m.rod(Vector3.UP * (y - 0.07), Vector3.UP * y, 0.29, 0.26, 10, Color(t.cloth_color, 1.0))
	return m.commit()


func _ringside_seat_color(_index: int) -> Color:
	return Color.WHITE
