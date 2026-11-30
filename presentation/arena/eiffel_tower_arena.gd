class_name EiffelTowerArena
extends PropArena
## Sunset on the first-floor deck of the Eiffel Tower, 57 m over Paris.
## Visual only, like every Arena: the play area is the brass ring of `radius`
## on the deck's planking, a glass floor in its middle over the drop, and
## everything taller than a bench stands beyond the camera's reach. The four
## lattice legs pass through the deck's corners and close in overhead toward
## the second floor and the spire. Below: the plaza between the legs' feet,
## the Seine and its bridges at +Z, terraced gardens rising across it to a
## crescent palace, the long park lawn at -Z, rooftops to the horizon, the
## sun setting at -X.
## Reads Tuning.arena_eiffel_tower (data/tuning/arena_eiffel_tower.tres). The
## tower and the railings are LatticeMeshes drawn with LATTICE_SHADER
## (X-braced panels cut out of plain quads), the city's walls share
## FACADE_SHADER, everything else is PropMesh; repeated props are MultiMeshes.

const DECK_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform vec4 plank_light : source_color;
uniform vec4 plank_dark : source_color;
uniform vec4 plate : source_color;
uniform vec4 brass : source_color;
uniform float radius = 18.0;
uniform float glass_radius = 11.0;
uniform float deck_half = 32.0;
varying vec3 world_pos;

//NOISE
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world_pos.xz;
	float r = length(p);
	if (r < glass_radius) {
		discard;  // the glass floor
	}
	float near = 1.0 - smoothstep(18.0, 50.0, length(world_pos - CAMERA_POSITION_WORLD));
	// Planks along X, their ends staggered.
	float w = 0.24;
	float len = 3.2;
	float row = floor(p.y / w);
	float along = p.x / len + hash(vec2(row, 7.0));
	vec2 f = vec2(fract(along) * len, fract(p.y / w) * w);
	float id = hash(vec2(floor(along), row));
	float grain = fbm(p * vec2(0.5, 7.0));
	vec3 c = mix(plank_light.rgb, plank_dark.rgb, clamp(id * 0.75 + grain * 0.4 - 0.15, 0.0, 1.0));
	float joint = max(1.0 - smoothstep(0.004, 0.016, min(f.y, w - f.y)), 1.0 - smoothstep(0.004, 0.02, min(f.x, len - f.x)));
	c = mix(c, c * 0.45, joint * near);
	// Riveted iron plates along the railings.
	float edge = max(abs(p.x), abs(p.y));
	vec2 pc = p / 1.3;
	vec2 pf = abs(fract(pc) - 0.5);
	vec3 iron = plate.rgb * (0.88 + 0.2 * hash(floor(pc)));
	iron *= 1.0 - smoothstep(0.46, 0.5, max(pf.x, pf.y)) * 0.35 * near;
	float plates = step(deck_half - 1.3, edge);
	c = mix(c, iron, plates);
	// Brass inlay: the boundary ring, a thin ring halfway in, the glass's rim.
	float ring = 1.0 - smoothstep(0.1, 0.15, abs(r - (radius - 0.35)));
	float mid = 1.0 - smoothstep(0.03, 0.06, abs(r - mix(glass_radius, radius, 0.5)));
	float rim = 1.0 - smoothstep(0.22, 0.27, r - glass_radius);
	float metal = max(max(ring, rim), mid * 0.8);
	c = mix(c, brass.rgb, metal);
	ALBEDO = c;
	ROUGHNESS = mix(mix(0.8, 0.55, plates), 0.3, metal);
	METALLIC = metal * 0.7 + plates * 0.3;
}
"""

const GLASS_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
uniform vec4 tint : source_color;
uniform vec4 frame : source_color;
uniform float pane = 1.6;
uniform float glass_radius = 11.0;
varying vec3 world_pos;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	if (length(world_pos.xz) > glass_radius) {
		discard;
	}
	vec2 f = abs(fract(world_pos.xz / pane) - 0.5);
	float bar = smoothstep(0.465, 0.48, max(f.x, f.y));
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0) * 0.6;
	ALBEDO = mix(tint.rgb, frame.rgb, bar);
	ALPHA = mix(clamp(tint.a + fres * 0.6, 0.0, 1.0), 1.0, bar);
	ROUGHNESS = mix(0.04, 0.6, bar);
	SPECULAR = mix(0.9, 0.4, bar);
}
"""

## Cut-out iron lattice: UV runs 0..1 across and up a panel, UV2 is the
## panel's (width, height) in member widths, (0, 0) on solid faces. Edge
## chords, struts top and bottom and both diagonals stay, the rest is cut
## away; each member is itself a girder (two rails, a zigzag web) when it is
## wide enough on screen to show it, and far off the members thicken to a
## pixel instead of vanishing.
const LATTICE_SHADER := """
shader_type spatial;
render_mode cull_disabled;

// One member: s = signed distance from its centre line, hw = its half
// width, along = distance along it, px = member widths per pixel (all in
// member widths). 1 on iron, 0 where cut away.
float member(float s, float hw, float along, float px) {
	hw = max(hw, px * 0.7);
	float a = abs(s);
	if (a > hw) {
		return 0.0;
	}
	float w = hw * 2.0;
	if (w < px * 9.0 || a > hw * 0.62) {
		return 1.0;
	}
	float t = s / w + 0.5;
	float zig = abs(fract(along / (w * 1.2)) * 2.0 - 1.0);
	return step(abs(zig - t), 0.11);
}

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));  // vertex colours are sRGB, as on PropMesh.material()
	if (UV2.x > 0.0) {
		vec2 size = UV2;
		vec2 p = UV * size;
		vec2 fw = fwidth(p);
		float px = max(fw.x, fw.y);
		float diag = length(size);
		vec2 dir = size / diag;
		float iron = member(p.x - 1.0, 1.0, p.y, px);
		iron = max(iron, member(size.x - p.x - 1.0, 1.0, p.y, px));
		iron = max(iron, member(p.y, 0.6, p.x, px));
		iron = max(iron, member(size.y - p.y, 0.6, p.x, px));
		iron = max(iron, member((p.x * size.y - p.y * size.x) / diag, 0.6, dot(p, dir), px));
		iron = max(iron, member(((size.x - p.x) * size.y - p.y * size.x) / diag, 0.6, dot(vec2(size.x - p.x, p.y), dir), px));
		if (iron < 0.5) {
			discard;
		}
	}
	ALBEDO = paint;
	ROUGHNESS = 0.6;
	METALLIC = 0.3;
}
"""

## City walls: storeys and window bays by world position, so a scaled
## instance keeps its windows square. Shopfronts on the ground floor,
## wrought-iron balconies on the second and fifth.
const FACADE_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform vec4 window_color : source_color;
uniform float ground_y = -57.0;
// MultiMesh buildings: each one's street level is its INSTANCE_CUSTOM.r.
uniform bool per_instance = false;
varying vec3 world_pos;
varying vec3 world_n;
varying float foot;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	foot = per_instance ? INSTANCE_CUSTOM.r : ground_y;
}
void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));  // vertex and instance colours are sRGB
	float side = 1.0 - abs(world_n.y);
	float across = abs(world_n.x) > 0.5 ? world_pos.z : world_pos.x;
	float y = world_pos.y - foot;
	float storey = floor(y / 3.2);
	float fy = fract(y / 3.2);
	float fx = fract(across / 3.6);
	float win = step(0.3, fx) * step(fx, 0.7) * step(0.28, fy) * step(fy, 0.86) * step(1.0, storey);
	float shop = (1.0 - step(1.0, storey)) * step(0.1, fx) * step(fx, 0.9) * step(0.08, fy) * step(fy, 0.82);
	float balcony = (1.0 - step(0.5, abs(storey - 2.0)) + 1.0 - step(0.5, abs(storey - 5.0))) * step(0.2, fy) * step(fy, 0.28);
	float glass = max(win, shop) * side;
	vec3 c = mix(paint, window_color.rgb, glass);
	c = mix(c, window_color.rgb * 0.5, min(balcony, 1.0) * side);
	ALBEDO = c;
	ROUGHNESS = mix(0.85, 0.25, glass);
	SPECULAR = mix(0.3, 0.7, glass);
}
"""

const WATER_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform vec4 water : source_color;
varying vec3 world_pos;

//NOISE
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world_pos.xz * 0.09;
	float e = 0.3;
	vec2 drift = vec2(TIME * 0.12, TIME * 0.05);
	float h0 = noise(p + drift);
	vec2 slope = vec2(noise(p + vec2(e, 0.0) + drift) - h0, noise(p + vec2(0.0, e) + drift) - h0);
	vec3 wn = normalize(vec3(-slope.x * 0.9, 1.0, -slope.y * 0.9));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	ALBEDO = water.rgb;
	ROUGHNESS = 0.1;
	SPECULAR = 0.6;
}
"""

## Footprint radius of a low prop (a bench, a planter).
const LOW_PROP_REACH := 1.1
const BENCH_SIZE := Vector3(1.8, 0.46, 0.5)
const PLANTER_SIZE := Vector3(0.9, 0.45, 0.9)
const TELESCOPE_HEIGHT := 1.45
## The deck reaches this far past the railings, to the belt.
const DECK_LEDGE := 1.0
const RAILING_PANEL := 1.25
const RAILING_MEMBER := 0.05
const CHAIN_POINTS_PER_POST := 5
const CHAIN_SAG := 0.1
const CHAIN_RADIUS := 0.025
## Arches per bridge, and their piers' width.
const BRIDGE_SPANS := 5
const PIER_WIDTH := 4.0
const BOAT_SIZE := Vector3(6.0, 1.3, 30.0)
const PERSON_HEIGHT := 1.7
## The ground's quads along X, and the river's.
const GROUND_STEP := 20.0
const GROUND_ROWS := 28
## How far a building's walls go below its lowest corner, so the drawn
## ground (coarser than ground_height) never shows a gap under it.
const BUILDING_SINK := 1.5
## Fog is total this far inside the camera's far plane, hiding where the
## city and its hills are cut off.
const FAR_MARGIN := 25.0
const ARCH_SEGMENTS := 18
## Lawn, path and paving levels above the street, against z-fighting far off.
const OVERLAY := 0.3

var _lattice_mat: ShaderMaterial
var _facade_mat: ShaderMaterial
var _water_mat: ShaderMaterial

static var _plaza_key := Vector3(-1.0, -1.0, -1.0)
static var _plaza_half := 0.0


func look() -> ArenaTuning:
	return Tuning.arena_eiffel_tower


func _make_sky_material() -> Material:
	var e := Tuning.arena_eiffel_tower
	var mat := _shader_material(BeachArena.SKY_SHADER)
	mat.set_shader_parameter("top", e.sky_top_color)
	mat.set_shader_parameter("horizon", e.sky_horizon_color)
	mat.set_shader_parameter("cloud_lit", e.cloud_lit)
	mat.set_shader_parameter("cloud_shade", e.cloud_shade)
	mat.set_shader_parameter("sun_glow", e.sun_glow)
	mat.set_shader_parameter("cover", e.cloud_cover)
	mat.set_shader_parameter("cloud_scale", e.cloud_scale)
	return mat


func _build_environment() -> void:
	super()
	var e := Tuning.arena_eiffel_tower
	_sun.light_color = e.sun_color
	var env: Environment = (get_node("WorldEnvironment") as WorldEnvironment).environment
	# Haze by distance, total just inside the far plane: the city and its
	# hills end there, into the horizon's colour, wherever the camera stands.
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_density = 1.0
	env.fog_depth_begin = e.fog_depth_begin
	env.fog_depth_end = Tuning.camera.far - FAR_MARGIN
	env.fog_depth_curve = e.fog_depth_curve
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return
	_sun.light_energy *= e.compatibility_light_scale
	env.ambient_light_energy *= e.compatibility_light_scale


# --- layout (no nodes, so tests can check it against the play circle) ---------

## Inner face of the deck's railings, on every side.
static func deck_half(play_radius: float) -> float:
	return play_radius + Tuning.arena_eiffel_tower.deck_margin


## The tower's size against the one in the tuning (the default play radius).
static func tower_scale(play_radius: float) -> float:
	return deck_half(play_radius) / deck_half(Tuning.match_rules.arena_radius)


static func glass_radius(play_radius: float) -> float:
	return play_radius * Tuning.arena_eiffel_tower.glass_share


## The city's street level, below the deck.
static func ground_y(play_radius: float) -> float:
	return Tuning.arena_eiffel_tower.leg_profile[0].x * tower_scale(play_radius)


static func second_floor_y(play_radius: float) -> float:
	var profile := Tuning.arena_eiffel_tower.leg_profile
	return profile[profile.size() - 1].x * tower_scale(play_radius)


static func top_y(play_radius: float) -> float:
	var profile := Tuning.arena_eiffel_tower.shaft_profile
	return profile[profile.size() - 1].x * tower_scale(play_radius)


## Half width of the tower's outline at height y (between the ground and the
## second floor): the legs' outer faces.
static func leg_outer(y: float, play_radius: float) -> float:
	var s := tower_scale(play_radius)
	return _curve(_leg_column(0), _leg_column(1), y / s) * s


static func leg_width(y: float, play_radius: float) -> float:
	var s := tower_scale(play_radius)
	return _curve(_leg_column(0), _leg_column(2), y / s) * s


## The legs' inner faces: the opening between them is twice this wide.
static func leg_inner(y: float, play_radius: float) -> float:
	return leg_outer(y, play_radius) - leg_width(y, play_radius)


## Half width of the single shaft above the second floor.
static func shaft_half(y: float, play_radius: float) -> float:
	var s := tower_scale(play_radius)
	var keys := PackedFloat32Array()
	var vals := PackedFloat32Array()
	for p in Tuning.arena_eiffel_tower.shaft_profile:
		keys.append(p.x)
		vals.append(p.y)
	return _curve(keys, vals, y / s) * s


## Low prop spots (x, z): rings around the play circle, inside the camera's
## reach, so nothing on them may stand taller than a bench.
static func low_prop_spots(play_radius: float) -> PackedVector2Array:
	var e := Tuning.arena_eiffel_tower
	var out := PackedVector2Array()
	for row in e.prop_row_gaps.size():
		var r := play_radius + e.prop_row_gaps[row]
		var count := maxi(int(TAU * r / e.prop_spacing), 1)
		for i in count:
			var a := TAU * (i + 0.5 * (row % 2)) / count
			out.append(Vector2(cos(a), sin(a)) * r)
	return out


## The span of each railing between two legs, from the middle of its side.
static func railing_span(play_radius: float) -> float:
	return leg_inner(0.0, play_radius)


## Coin telescopes along the railings on the river (+Z) and park (-Z) sides.
static func telescope_spots(play_radius: float) -> PackedVector2Array:
	var e := Tuning.arena_eiffel_tower
	var at := deck_half(play_radius) - 0.75
	var span := railing_span(play_radius) - 2.0
	var count := maxi(int(span * 2.0 / e.telescope_spacing), 1)
	var out := PackedVector2Array()
	for i in count + 1:
		var u := -span + span * 2.0 * i / count
		out.append(Vector2(u, at))
		out.append(Vector2(u, -at))
	return out


## Lamp posts: between the telescopes, and either side of the pavilions.
static func lamp_spots(play_radius: float) -> PackedVector2Array:
	var e := Tuning.arena_eiffel_tower
	var at := deck_half(play_radius) - 0.5
	var span := railing_span(play_radius) - 2.0
	var count := maxi(int(span * 2.0 / e.lamp_spacing), 1)
	var out := PackedVector2Array()
	for i in count:
		var u := -span + span * 2.0 * (i + 0.5) / count
		out.append(Vector2(u, at))
		out.append(Vector2(u, -at))
	var beside := (pavilion_half_length(play_radius) + railing_span(play_radius)) * 0.5
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			out.append(Vector2(sx * at, sz * beside))
	return out


## The café pavilions against the +X and -X railings: their front (toward
## the play circle) and half their length.
static func pavilion_front(play_radius: float) -> float:
	return deck_half(play_radius) - Tuning.arena_eiffel_tower.pavilion_depth


static func pavilion_half_length(play_radius: float) -> float:
	return Tuning.arena_eiffel_tower.pavilion_length * 0.5 * tower_scale(play_radius)


## Half the plaza under the tower, past the legs' feet.
static func plaza_half(play_radius: float) -> float:
	# Every river, park and hill question starts here: keep the last answer.
	var e := Tuning.arena_eiffel_tower
	var key := Vector3(play_radius, e.plaza_margin, e.get_instance_id())
	if key != _plaza_key:
		_plaza_half = leg_outer(ground_y(play_radius), play_radius) + e.plaza_margin
		_plaza_key = key
	return _plaza_half


## How far the river swings off its straight reach at x: an S bend past the
## gardens' width.
static func river_bend(x: float) -> float:
	var e := Tuning.arena_eiffel_tower
	var straight := e.garden_half_width + e.quay_width * 2.0
	return e.river_bend * signf(x) * smoothstep(straight, straight + e.river_wavelength * 0.5, absf(x))


## The river's near bank (the tower's side) and far bank at x.
static func river_near(x: float, play_radius: float) -> float:
	var e := Tuning.arena_eiffel_tower
	return plaza_half(play_radius) + e.quay_width + river_bend(x)


static func river_far(x: float, play_radius: float) -> float:
	return river_near(x, play_radius) + Tuning.arena_eiffel_tower.river_width


## Where the gardens across the river start (past the far quay).
static func garden_z(play_radius: float) -> float:
	return river_far(0.0, play_radius) + Tuning.arena_eiffel_tower.quay_width


## Centre of the circle the palace's wings stand on (toward the tower), and
## the wings' angles from the axis: from the esplanade's gap to their ends.
static func palace_centre(play_radius: float) -> Vector2:
	var e := Tuning.arena_eiffel_tower
	return Vector2(0.0, garden_z(play_radius) + e.garden_depth + e.palace_depth * 0.5 - e.palace_radius)


static func palace_angles() -> Vector2:
	var e := Tuning.arena_eiffel_tower
	var from := asin(clampf(e.palace_gap / e.palace_radius, 0.0, 0.9))
	var to := asin(clampf(e.garden_half_width * 0.95 / e.palace_radius, from + 0.05, 0.95))
	return Vector2(from, to)


## Everything around the gardens and the palace, kept free of city blocks.
static func gardens_rect(play_radius: float) -> Rect2:
	var e := Tuning.arena_eiffel_tower
	var half := maxf(e.garden_half_width, e.palace_radius * sin(palace_angles().y) + e.palace_depth) + 10.0
	var z0 := garden_z(play_radius) - e.quay_width
	var z1 := garden_z(play_radius) + e.garden_depth + e.palace_depth + 40.0
	return Rect2(-half, z0, half * 2.0, z1 - z0)


## The park lawn at -Z with its alleys of trees, out to the academy.
static func park_rect(play_radius: float) -> Rect2:
	var e := Tuning.arena_eiffel_tower
	var half := e.park_half_width + e.park_tree_rows * 8.0 + 10.0
	var z1 := -plaza_half(play_radius) + 1.0
	var z0 := -e.academy_distance - e.academy_size.z
	return Rect2(-half, z0, half * 2.0, z1 - z0)


## The academy closing the park's far end.
static func academy_rect() -> Rect2:
	var e := Tuning.arena_eiffel_tower
	var size := Vector2(e.academy_size.x, e.academy_size.z)
	return Rect2(Vector2(-size.x * 0.5, -e.academy_distance - size.y * 0.5), size).grow(e.street_width)


static func dome_rect() -> Rect2:
	var e := Tuning.arena_eiffel_tower
	var half := e.dome_radius * 2.2 + e.street_width
	return Rect2(e.dome_position - Vector2(half, half), Vector2(half, half) * 2.0)


## The ground's height at (x, z): street level by the tower, climbing into
## the basin's hills toward the horizon, flat along the river, under the
## plaza, the park and the gardens.
static func ground_height(x: float, z: float, play_radius: float) -> float:
	var e := Tuning.arena_eiffel_tower
	var y := ground_y(play_radius)
	var rise := smoothstep(e.hills_start, e.hills_end, Vector2(x, z).length())
	if rise <= 0.0:
		return y
	return lerpf(y, e.hills_crest, rise * (1.0 - flat_mask(x, z, play_radius)))


## 1 on the flat places (river and quays, plaza, park, gardens, academy),
## easing to 0 over flat_fade around them.
static func flat_mask(x: float, z: float, play_radius: float) -> float:
	var e := Tuning.arena_eiffel_tower
	var p := Vector2(x, z)
	var river := maxf(maxf(river_near(x, play_radius) - e.quay_width - z, z - river_far(x, play_radius) - e.quay_width), 0.0)
	var nearest := river
	var ph := plaza_half(play_radius) + e.street_width
	for rect: Rect2 in [Rect2(-ph, -ph, ph * 2.0, ph * 2.0), park_rect(play_radius), gardens_rect(play_radius), academy_rect()]:
		var d := Vector2(maxf(maxf(rect.position.x - p.x, p.x - rect.end.x), 0.0), maxf(maxf(rect.position.y - p.y, p.y - rect.end.y), 0.0))
		nearest = minf(nearest, d.length())
	return 1.0 - smoothstep(0.0, e.flat_fade, nearest)


## Whether a city block may stand on `rect` (x, z): not on the plaza, the
## quays or the river, the park, the gardens or the palace, or the two
## monuments' squares.
static func is_buildable(rect: Rect2, play_radius: float) -> bool:
	var e := Tuning.arena_eiffel_tower
	var ph := plaza_half(play_radius) + e.street_width
	if rect.intersects(Rect2(-ph, -ph, ph * 2.0, ph * 2.0)):
		return false
	# The bend is gentle: its edges and middle are enough.
	for x: float in [rect.position.x, rect.get_center().x, rect.end.x]:
		var z0 := river_near(x, play_radius) - e.quay_width
		var z1 := river_far(x, play_radius) + e.quay_width
		if rect.end.y > z0 and rect.position.y < z1:
			return false
	for keep_out: Rect2 in [park_rect(play_radius), gardens_rect(play_radius), academy_rect(), dome_rect()]:
		if rect.intersects(keep_out):
			return false
	return true


## City lots (x, z footprints, streets already taken off), on a grid lined
## up with the tower's axes.
static func city_lots(play_radius: float) -> Array[Rect2]:
	var e := Tuning.arena_eiffel_tower
	var out: Array[Rect2] = []
	var n := int(ceil(e.city_reach / e.lot_size))
	for i in range(-n, n):
		for j in range(-n, n):
			var lot := Rect2(i * e.lot_size, j * e.lot_size, e.lot_size, e.lot_size).grow(-e.street_width * 0.5)
			if lot.get_center().length() > e.city_reach:
				continue
			if is_buildable(lot, play_radius):
				out.append(lot)
	return out


static func _leg_column(k: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for p in Tuning.arena_eiffel_tower.leg_profile:
		out.append(p[k])
	return out


## Smooth curve through (keys[i], vals[i]) (cubic Hermite, Catmull-Rom
## slopes), flat past either end. keys ascend.
static func _curve(keys: PackedFloat32Array, vals: PackedFloat32Array, y: float) -> float:
	var n := keys.size()
	if y <= keys[0]:
		return vals[0]
	if y >= keys[n - 1]:
		return vals[n - 1]
	var i := 0
	while y > keys[i + 1]:
		i += 1
	var h := keys[i + 1] - keys[i]
	var t := (y - keys[i]) / h
	var m0 := _slope(keys, vals, i) * h
	var m1 := _slope(keys, vals, i + 1) * h
	var t2 := t * t
	var t3 := t2 * t
	return (2.0 * t3 - 3.0 * t2 + 1.0) * vals[i] + (t3 - 2.0 * t2 + t) * m0 \
			+ (3.0 * t2 - 2.0 * t3) * vals[i + 1] + (t3 - t2) * m1


static func _slope(keys: PackedFloat32Array, vals: PackedFloat32Array, i: int) -> float:
	var n := keys.size()
	if i == 0:
		return (vals[1] - vals[0]) / (keys[1] - keys[0])
	if i == n - 1:
		return (vals[n - 1] - vals[n - 2]) / (keys[n - 1] - keys[n - 2])
	return 0.5 * ((vals[i + 1] - vals[i]) / (keys[i + 1] - keys[i]) + (vals[i] - vals[i - 1]) / (keys[i] - keys[i - 1]))


# --- deck -----------------------------------------------------------------------

func _build_ground() -> void:
	var e := Tuning.arena_eiffel_tower
	_lattice_mat = _shader_material(LATTICE_SHADER)
	_facade_mat = _shader_material(FACADE_SHADER)
	_facade_mat.set_shader_parameter("window_color", e.window_color)
	_facade_mat.set_shader_parameter("ground_y", ground_y(radius))
	_water_mat = _shader_material(WATER_SHADER)
	_water_mat.set_shader_parameter("water", e.water_color)

	var dh := deck_half(radius)
	var deck := _shader_material(DECK_SHADER)
	deck.set_shader_parameter("plank_light", e.plank_light)
	deck.set_shader_parameter("plank_dark", e.plank_dark)
	deck.set_shader_parameter("plate", e.plate_color)
	deck.set_shader_parameter("brass", e.brass_color)
	deck.set_shader_parameter("radius", radius)
	deck.set_shader_parameter("glass_radius", glass_radius(radius))
	deck.set_shader_parameter("deck_half", dh)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (dh + DECK_LEDGE) * 2.0
	plane.material = deck
	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "Deck"
	floor_mi.mesh = plane
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_mi)

	var glass := _shader_material(GLASS_SHADER)
	glass.set_shader_parameter("tint", e.glass_tint)
	glass.set_shader_parameter("frame", e.frame_color)
	glass.set_shader_parameter("pane", e.glass_pane)
	glass.set_shader_parameter("glass_radius", glass_radius(radius))
	# Before the other see-through things (blob shadows, effects) on it.
	glass.render_priority = -1
	var pane := PlaneMesh.new()
	pane.size = Vector2.ONE * glass_radius(radius) * 2.0
	pane.material = glass
	var glass_mi := MeshInstance3D.new()
	glass_mi.name = "Glass"
	glass_mi.mesh = pane
	glass_mi.position.y = 0.004
	glass_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glass_mi)

	# Iron joists under the planking, leaving the glass clear over the drop.
	var joists := PropMesh.new()
	var step := e.joist_spacing
	var count := int(dh / step)
	var y := -e.joist_depth * 0.5 - 0.02
	var g := glass_radius(radius)
	for k in range(-count, count + 1):
		var u := k * step
		var spans: Array[Vector2] = [Vector2(-dh, dh)]
		if absf(u) < g:
			var cut := sqrt(g * g - u * u)
			spans = [Vector2(-dh, -cut), Vector2(cut, dh)]
		for span in spans:
			var c := (span.x + span.y) * 0.5
			var length := span.y - span.x
			joists.block(Vector3(u, y, c), Vector3(0.22, e.joist_depth, length), e.frame_color)
			joists.block(Vector3(c, y - 0.05, u), Vector3(length, e.joist_depth * 0.8, 0.18), e.frame_color.darkened(0.2))
	var joists_mi := _add_static("Joists", joists.commit())
	joists_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_build_floor_body()
	_build_city_ground()


## The play boundary: a chain on short cast-iron bollards, in place of the
## energy wall.
func _build_ring() -> void:
	var e := Tuning.arena_eiffel_tower
	var post := PropMesh.new()
	post.rod(Vector3.ZERO, Vector3.UP * 0.08, 0.13, 0.12, 8, e.post_color)
	post.rod(Vector3.UP * 0.08, Vector3.UP * e.post_height, 0.07, 0.05, 8, e.post_color)
	post.rod(Vector3.UP * e.post_height, Vector3.UP * (e.post_height + 0.07), 0.06, 0.0, 8, e.brass_color)
	var posts: Array = []
	var ring_at := radius + 0.15
	var count := maxi(int(TAU * ring_at / e.post_spacing), 3)
	for i in count:
		var a := TAU * i / count
		posts.append([Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a), 0.0, sin(a)) * ring_at), Color.WHITE])
	_batch("Posts", post.commit(), posts)

	var chain := PropMesh.new()
	var points := PackedVector3Array()
	var radii := PackedFloat32Array()
	var chain_y := e.post_height - 0.06
	for i in count * CHAIN_POINTS_PER_POST + 1:
		var t := float(i) / CHAIN_POINTS_PER_POST
		var a := TAU * t / count
		var u := 2.0 * fmod(t, 1.0) - 1.0
		points.append(Vector3(cos(a) * ring_at, chain_y - CHAIN_SAG * (1.0 - u * u), sin(a) * ring_at))
		radii.append(CHAIN_RADIUS)
	chain.tube(points, radii, 4, e.post_color)
	_add_static("Chain", chain.commit())


func _build_scenery() -> void:
	_rng.seed = look().scenery_seed
	_build_tower()
	_build_railings()
	_build_deck_props()
	_build_pavilions()
	_build_city()
	_build_monuments()
	_build_trees()
	_build_people()
	_build_boats()


# --- tower ----------------------------------------------------------------------

func _build_tower() -> void:
	var e := Tuning.arena_eiffel_tower
	var s := tower_scale(radius)
	var m := LatticeMesh.new()
	var y0 := ground_y(radius)
	var y2 := second_floor_y(radius)
	var top := top_y(radius)
	# The four legs, from their feet to the second floor.
	var rows := _rows(y0, y2, func(y: float) -> float: return leg_width(y, radius))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			for k in rows.size() - 1:
				var ca := _leg_corners(rows[k], sx, sz)
				var cb := _leg_corners(rows[k + 1], sx, sz)
				var mid := (leg_outer(rows[k], radius) + leg_inner(rows[k], radius)) * 0.5
				var centre := Vector3(sx * mid, rows[k], sz * mid)
				var member := leg_width(rows[k], radius) * e.member_share
				for f in 4:
					var a := ca[f]
					var b := ca[(f + 1) % 4]
					var outward := (a + b) * 0.5 - centre
					outward.y = 0.0
					m.panel(a, b, cb[(f + 1) % 4], cb[f], _iron(rows[k]), member, outward)

	# The shaft from the second floor to the top.
	var shaft_rows := _rows(y2, top, func(y: float) -> float: return shaft_half(y, radius) * 2.0)
	for k in shaft_rows.size() - 1:
		var ha := shaft_half(shaft_rows[k], radius)
		var hb := shaft_half(shaft_rows[k + 1], radius)
		_square_ring(m, shaft_rows[k], shaft_rows[k + 1], ha, hb, _iron(shaft_rows[k]), ha * 2.0 * e.member_share)

	_build_arches(m)
	_build_belt(m)

	# Second floor: its slab, a lattice belt around it.
	var h2 := e.second_floor_half * s
	var t2 := e.second_floor_thickness * s
	var iron2 := _iron(y2)
	m.solid_box(Vector3(0.0, y2 - t2 * 0.5, 0.0), Vector3(h2 * 2.0, t2 * 0.25, h2 * 2.0), iron2.darkened(0.25))
	m.solid_box(Vector3(0.0, y2 + 0.1, 0.0), Vector3(h2 * 2.0, 0.2, h2 * 2.0), iron2)
	_square_ring(m, y2 - t2, y2, h2, h2, iron2, t2 * 0.18)
	_square_ring(m, y2, y2 + 1.2 * s, h2, h2, iron2, 0.1 * s)

	# The top: a cabin, the lantern, the antenna.
	var cab := e.cabin_size * s
	var topc := _iron(top)
	m.solid_box(Vector3(0.0, top + cab.y * 0.5, 0.0), cab, topc)
	m.solid_box(Vector3(0.0, top + cab.y * 0.45, 0.0), Vector3(cab.x + 0.1, cab.y * 0.35, cab.z + 0.1), e.window_color)
	m.solid_box(Vector3(0.0, top + cab.y + 0.3 * s, 0.0), Vector3(cab.x + 1.0 * s, 0.6 * s, cab.z + 1.0 * s), topc)
	var lantern_from := top + cab.y + 0.6 * s
	var lantern_to := lantern_from + e.lantern_height * s
	_square_ring(m, lantern_from, lantern_to, 2.6 * s, 1.5 * s, topc, 0.35 * s)
	m.prism(Vector3(0.0, lantern_to, 0.0), Vector3(0.0, lantern_to + 2.0 * s, 0.0), 2.2 * s, 0.4 * s, 8, topc)
	var antenna := e.antenna_height * s
	var bands := 5
	for i in bands:
		var a := Vector3(0.0, lantern_to + 2.0 * s + antenna * i / bands, 0.0)
		var b := Vector3(0.0, lantern_to + 2.0 * s + antenna * (i + 1) / bands, 0.0)
		var r0 := lerpf(0.7, 0.15, float(i) / bands) * s
		var r1 := lerpf(0.7, 0.15, float(i + 1) / bands) * s
		m.prism(a, b, r0, r1, 6, Color(0.92, 0.9, 0.86) if i % 2 == 0 else Color(0.75, 0.15, 0.1))

	var mi := MeshInstance3D.new()
	mi.name = "Tower"
	mi.mesh = m.commit()
	mi.material_override = _lattice_mat
	_props.add_child(mi)

	# Masonry footings under each leg.
	var feet := PropMesh.new()
	var foot := leg_width(y0, radius) * 1.15
	var mid0 := (leg_outer(y0, radius) + leg_inner(y0, radius)) * 0.5
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			feet.block(Vector3(sx * mid0, y0 + 1.75, sz * mid0), Vector3(foot, 3.5, foot), e.quay_color)
	var feet_mi := _add_static("Footings", feet.commit())
	feet_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Heights splitting [from, to] into panels about as tall as width_of(y) *
## panel_aspect.
func _rows(from: float, to: float, width_of: Callable) -> PackedFloat32Array:
	var out := PackedFloat32Array([from])
	var y := from
	while true:
		var step := maxf(float(width_of.call(y)) * Tuning.arena_eiffel_tower.panel_aspect, 1.0)
		if y + step * 1.5 >= to:
			break
		y += step
		out.append(y)
	out.append(to)
	return out


## A leg's four vertical edges at height y, round its square section.
func _leg_corners(y: float, sx: float, sz: float) -> Array[Vector3]:
	var o := leg_outer(y, radius)
	var i := leg_inner(y, radius)
	var x0 := minf(sx * i, sx * o)
	var x1 := maxf(sx * i, sx * o)
	var z0 := minf(sz * i, sz * o)
	var z1 := maxf(sz * i, sz * o)
	return [Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(x1, y, z0), Vector3(x0, y, z0)]


## Four lattice faces round the vertical axis, from (ya, half ha) to (yb, hb).
static func _square_ring(m: LatticeMesh, ya: float, yb: float, ha: float, hb: float, color: Color, member: float) -> void:
	var ca: Array[Vector3] = [Vector3(-ha, ya, ha), Vector3(ha, ya, ha), Vector3(ha, ya, -ha), Vector3(-ha, ya, -ha)]
	var cb: Array[Vector3] = [Vector3(-hb, yb, hb), Vector3(hb, yb, hb), Vector3(hb, yb, -hb), Vector3(-hb, yb, -hb)]
	for f in 4:
		var outward := (ca[f] + ca[(f + 1) % 4]) * 0.5
		outward.y = 0.0
		m.panel(ca[f], ca[(f + 1) % 4], cb[(f + 1) % 4], cb[f], color, member, outward)


## The great arches between the legs under the first floor, one per side.
func _build_arches(m: LatticeMesh) -> void:
	var e := Tuning.arena_eiffel_tower
	var s := tower_scale(radius)
	var spring := e.arch_spring * s
	var rise := e.arch_apex * s - spring
	var span := leg_inner(spring, radius)
	var depth := e.arch_depth * s
	for side in 4:
		var n := [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT][side] as Vector3
		var t := Vector3(n.z, 0.0, -n.x)
		var ext: Array[Vector3] = []
		var intr: Array[Vector3] = []
		for i in ARCH_SEGMENTS + 1:
			var th := PI * i / ARCH_SEGMENTS
			var ye := spring + sin(th) * rise
			var yi := spring + sin(th) * (rise - depth)
			ext.append(t * (cos(th) * span) + n * _arch_plane(ye) + Vector3.UP * ye)
			intr.append(t * (cos(th) * (span - depth)) + n * _arch_plane(yi) + Vector3.UP * yi)
		for i in ARCH_SEGMENTS:
			var color := _iron(ext[i].y)
			m.panel(intr[i], intr[i + 1], ext[i + 1], ext[i], color, depth * 0.16, n)
			# The soffit, so the ribbon has some body from below.
			var back := -n * depth * 0.4
			m.solid(intr[i], intr[i + 1], intr[i + 1] + back, intr[i] + back, color.darkened(0.2), Vector3.DOWN)


## Where an arch's ribbon stands across its side at height y: near the legs'
## outer faces, so it leans with them.
func _arch_plane(y: float) -> float:
	return leg_outer(y, radius) - leg_width(y, radius) * 0.3


## The first floor's outer belt under the deck: lattice panels between a
## cornice and a lower band.
func _build_belt(m: LatticeMesh) -> void:
	var e := Tuning.arena_eiffel_tower
	var s := tower_scale(radius)
	var at := deck_half(radius) + DECK_LEDGE
	var h := e.belt_height * s
	var iron := _iron(0.0)
	var count := maxi(int(at * 2.0 / h), 1)
	for side in 4:
		var n := [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT][side] as Vector3
		var t := Vector3(n.z, 0.0, -n.x)
		for i in count:
			var u0 := -at + at * 2.0 * i / count
			var u1 := -at + at * 2.0 * (i + 1) / count
			var a := n * at + t * u0
			var b := n * at + t * u1
			m.panel(a + Vector3.UP * -h, b + Vector3.UP * -h, b + Vector3.UP * -0.6 * s, a + Vector3.UP * -0.6 * s, iron, h * 0.1, n)
		# Cornice (proud), and the deck's edge.
		var c0 := n * (at + 0.15) + t * -at
		var c1 := n * (at + 0.15) + t * at
		m.solid(c0 + Vector3.UP * -0.6 * s, c1 + Vector3.UP * -0.6 * s, c1 + Vector3.UP * 0.05, c0 + Vector3.UP * 0.05, iron.darkened(0.1), n)
		m.solid(c0 + Vector3.UP * 0.05, c1 + Vector3.UP * 0.05, c1 + Vector3.UP * 0.05 - n * 0.3, c0 + Vector3.UP * 0.05 - n * 0.3, iron, Vector3.UP)
		m.solid(c0 + Vector3.UP * -h, c1 + Vector3.UP * -h, c1 + Vector3.UP * (-h + 0.5 * s), c0 + Vector3.UP * (-h + 0.5 * s), iron.darkened(0.15), n)


## The iron's colour at height y: lighter toward the top, as it is painted.
func _iron(y: float) -> Color:
	var e := Tuning.arena_eiffel_tower
	var y0 := ground_y(radius)
	return e.iron_color.lerp(e.iron_top_color, clampf((y - y0) / (top_y(radius) - y0), 0.0, 1.0))


func _build_railings() -> void:
	var e := Tuning.arena_eiffel_tower
	var m := LatticeMesh.new()
	var at := deck_half(radius)
	var span := railing_span(radius)
	var h := e.railing_height
	var iron := _iron(0.0)
	for side in 4:
		var n := [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT][side] as Vector3
		var t := Vector3(n.z, 0.0, -n.x)
		var count := maxi(int(span * 2.0 / RAILING_PANEL), 1)
		for i in count:
			var a := n * at + t * (-span + span * 2.0 * i / count)
			var b := n * at + t * (-span + span * 2.0 * (i + 1) / count)
			m.panel(a + Vector3.UP * 0.1, b + Vector3.UP * 0.1, b + Vector3.UP * h, a + Vector3.UP * h, iron, RAILING_MEMBER, n)
			if i % 2 == 0:
				m.solid_box(a + Vector3.UP * h * 0.5, Vector3(0.08, h, 0.08), iron.darkened(0.15))
		var mid := n * (at + 0.02) + Vector3.UP * h
		var size := (t * span * 2.0 + n * 0.14).abs() + Vector3.UP * 0.08
		m.solid_box(mid, size, iron.darkened(0.15))
		m.solid_box(mid - Vector3.UP * (h - 0.06), size, iron.darkened(0.15))
	var mi := MeshInstance3D.new()
	mi.name = "Railings"
	mi.mesh = m.commit()
	mi.material_override = _lattice_mat
	_props.add_child(mi)


# --- deck props ---------------------------------------------------------------

func _build_deck_props() -> void:
	var e := Tuning.arena_eiffel_tower
	var benches: Array = []
	var planters: Array = []
	var flowers: Array = []
	for spot in low_prop_spots(radius):
		if _rng.randf() < e.prop_skip_chance:
			continue
		var pos := Vector3(spot.x, 0.0, spot.y)
		# Benches along the ring, planters squared to the deck.
		if _rng.randf() < 0.55:
			benches.append([Transform3D(Basis(Vector3.UP, atan2(spot.x, spot.y)), pos), Color.WHITE])
		else:
			var xf := Transform3D(Basis(Vector3.UP, _rng.randi_range(0, 3) * PI * 0.5), pos)
			planters.append([xf, Color.WHITE])
			flowers.append([xf, e.flower_colors[_rng.randi() % e.flower_colors.size()]])
	_batch("Benches", _bench_mesh(), benches)
	_batch("Planters", _planter_mesh(), planters)
	_batch("Flowers", _flower_mesh(), flowers)

	var scopes: Array = []
	for spot in telescope_spots(radius):
		# Looking out over the railing.
		scopes.append([Transform3D(Basis(Vector3.UP, 0.0 if spot.y > 0.0 else PI), Vector3(spot.x, 0.0, spot.y)), Color.WHITE])
	_batch("Telescopes", _telescope_mesh(), scopes)
	var lamps: Array = []
	for spot in lamp_spots(radius):
		lamps.append([Transform3D(Basis.IDENTITY, Vector3(spot.x, 0.0, spot.y)), Color.WHITE])
	_batch("Lamps", _lamp_mesh(), lamps)


## Glass café pavilions against the +X and -X railings, lit inside.
func _build_pavilions() -> void:
	var e := Tuning.arena_eiffel_tower
	var m := PropMesh.new()
	var hl := pavilion_half_length(radius)
	var h := e.pavilion_height
	var frame := _iron(0.0).darkened(0.2)
	var mullion := 1.6
	for side: float in [-1.0, 1.0]:
		var front := side * pavilion_front(radius)
		var back := side * (deck_half(radius) - 0.4)
		var cx := (front + back) * 0.5
		var depth := absf(back - front)
		var inward := Vector3(-side, 0.0, 0.0)
		m.block(Vector3(cx, h + 0.2, 0.0), Vector3(depth + 0.8, 0.4, hl * 2.0 + 0.8), frame)
		m.block(Vector3(cx, h - 0.1, 0.0), Vector3(depth, 0.2, hl * 2.0), e.pavilion_light.darkened(0.3))
		m.block(Vector3(cx, 0.1, 0.0), Vector3(depth + 0.3, 0.2, hl * 2.0 + 0.3), frame)
		# The lit room behind the glass, then the panes and their mullions.
		m.block(Vector3(back - side * 0.2, h * 0.5, 0.0), Vector3(0.2, h, hl * 2.0), e.pavilion_light.darkened(0.15))
		var count := maxi(int(hl * 2.0 / mullion), 1)
		for i in count:
			var z0 := -hl + hl * 2.0 * i / count
			var z1 := -hl + hl * 2.0 * (i + 1) / count
			var low := Vector3(front, 0.2, z0)
			_face(m, low, Vector3(front, 0.2, z1), Vector3(front, h * 0.55, z1), Vector3(front, h * 0.55, z0), e.pavilion_light, inward)
			_face(m, Vector3(front, h * 0.55, z0), Vector3(front, h * 0.55, z1), Vector3(front, h - 0.2, z1), Vector3(front, h - 0.2, z0),
					e.pavilion_glass, inward)
			m.block(Vector3(front, h * 0.5, z0), Vector3(0.12, h, 0.1), frame)
		m.block(Vector3(front, h * 0.5, hl), Vector3(0.12, h, 0.1), frame)
		m.block(Vector3(front, h * 0.55, 0.0), Vector3(0.1, 0.08, hl * 2.0), frame)
		for sz: float in [-1.0, 1.0]:
			_face(m, Vector3(front, 0.2, sz * hl), Vector3(back, 0.2, sz * hl), Vector3(back, h - 0.2, sz * hl),
					Vector3(front, h - 0.2, sz * hl), e.pavilion_glass, Vector3(0.0, 0.0, sz))
	_add_static("Pavilions", m.commit())


# --- city -----------------------------------------------------------------------

## The ground under the tower: streets, the plaza, the quays and the river,
## the park, the terraced gardens and the palace's esplanade.
func _build_city_ground() -> void:
	var e := Tuning.arena_eiffel_tower
	var y := ground_y(radius)
	var yw := y - e.river_drop
	var half := e.outer_ground_size * 0.5
	var g := PropMesh.new()
	var water := PropMesh.new()
	var x := -half
	# Both banks' ground in rows from the edge of the world to the quay; each
	# column of points is measured once and shared by the quads either side.
	var column := _ground_column(x, half)
	while x < half:
		var x1 := x + GROUND_STEP
		var n0 := river_near(x, radius)
		var n1 := river_near(x1, radius)
		var f0 := river_far(x, radius)
		var f1 := river_far(x1, radius)
		var next := _ground_column(x1, half)
		for k in column.size() - 1:
			if k == GROUND_ROWS:
				continue  # the river between the banks
			_face(g, column[k], next[k], next[k + 1], column[k + 1], e.street_color.darkened(_rng.randf_range(0.0, 0.06)), Vector3.UP)
		column = next
		_face(g, Vector3(x, y, n0), Vector3(x1, y, n1), Vector3(x1, yw - 1.0, n1), Vector3(x, yw - 1.0, n0), e.quay_color, Vector3.BACK)
		_face(g, Vector3(x, y, f0), Vector3(x1, y, f1), Vector3(x1, yw - 1.0, f1), Vector3(x, yw - 1.0, f0), e.quay_color, Vector3.FORWARD)
		_face(water, Vector3(x, yw, n0), Vector3(x1, yw, n1), Vector3(x1, yw, f1), Vector3(x, yw, f0), Color.WHITE, Vector3.UP)
		x = x1

	# The plaza between the legs' feet, a paved ring round its middle.
	var ph := plaza_half(radius)
	var yo := y + OVERLAY
	_flat(g, Rect2(-ph, -ph, ph * 2.0, ph * 2.0), yo, e.gravel_color)
	var ring_r := leg_inner(y, radius) * 0.7
	for i in 24:
		var a0 := TAU * i / 24.0
		var a1 := TAU * (i + 1) / 24.0
		var p0 := Vector3(cos(a0), 0.0, sin(a0))
		var p1 := Vector3(cos(a1), 0.0, sin(a1))
		_face(g, p0 * ring_r + Vector3.UP * (yo + 0.05), p1 * ring_r + Vector3.UP * (yo + 0.05),
				p1 * (ring_r - 3.0) + Vector3.UP * (yo + 0.05), p0 * (ring_r - 3.0) + Vector3.UP * (yo + 0.05),
				e.quay_color, Vector3.UP)

	# The park: a long lawn between gravel alleys, cross paths every so often.
	var park := park_rect(radius)
	var lawn_end := -e.academy_distance + e.academy_size.z * 0.5 + 20.0
	var lawn := Rect2(-e.park_half_width, lawn_end, e.park_half_width * 2.0, -ph - 6.0 - lawn_end)
	_flat(g, Rect2(park.position.x, lawn_end, park.size.x, -ph - lawn_end), yo, e.gravel_color)
	_flat(g, lawn, yo + 0.05, e.lawn_color)
	var cross := -ph - 90.0
	while cross > lawn_end + 40.0:
		_flat(g, Rect2(-e.park_half_width, cross - 4.0, e.park_half_width * 2.0, 8.0), yo + 0.1, e.gravel_color)
		cross -= 110.0
	_flat(g, Rect2(-4.0, lawn_end, 8.0, lawn.size.y), yo + 0.1, e.gravel_color)

	# The gardens across the river: three terraces up to the esplanade, a
	# long basin on the lowest.
	var gz := garden_z(radius)
	var third := e.garden_depth / 3.0
	var gh := e.garden_half_width
	var esplanade_half := gardens_rect(radius).size.x * 0.5 - 10.0
	for k in 3:
		var top := y + OVERLAY + e.garden_rise * k / 2.0
		var z0 := gz + third * k
		var z1 := gz + e.garden_depth + e.palace_depth + 30.0 if k == 2 else gz + third * (k + 1)
		var w := esplanade_half if k == 2 else gh
		var rect := Rect2(-w, z0, w * 2.0, z1 - z0)
		_flat(g, rect, top, e.lawn_color if k < 2 else e.gravel_color)
		_face(g, Vector3(-w, y, z0), Vector3(w, y, z0), Vector3(w, top, z0), Vector3(-w, top, z0), e.quay_color, Vector3.FORWARD)
		for sx: float in [-1.0, 1.0]:
			_face(g, Vector3(sx * w, y, z0), Vector3(sx * w, y, z1), Vector3(sx * w, top, z1), Vector3(sx * w, top, z0), e.quay_color,
					Vector3(sx, 0.0, 0.0))
		if k == 2:
			_face(g, Vector3(-w, y, z1), Vector3(w, y, z1), Vector3(w, top, z1), Vector3(-w, top, z1), e.quay_color, Vector3.BACK)
		elif k == 1:
			_flat(g, Rect2(-12.0, z0, 24.0, z1 - z0), top + 0.05, e.gravel_color)
	var basin := Rect2(-12.0, gz + 6.0, 24.0, third - 12.0)
	_flat(g, basin.grow(1.2), y + OVERLAY + 0.05, e.quay_color)
	_flat(water, basin, y + OVERLAY + 0.15, Color.WHITE)

	var ground_mi := _add_static("Ground", g.commit())
	ground_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var river_mi := _add_static("River", water.commit(), _water_mat)
	river_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Fountain jets in two rows along the basin.
	var jet := PropMesh.new()
	jet.rod(Vector3.ZERO, Vector3.UP * 6.0, 0.35, 0.05, 6, Color(0.9, 0.95, 1.0))
	jet.rod(Vector3.ZERO, Vector3.UP * 0.6, 1.0, 0.4, 6, Color(0.85, 0.92, 0.97))
	var jets: Array = []
	var jz := basin.position.y + 3.0
	while jz < basin.end.y - 2.0:
		for jx: float in [-6.0, 6.0]:
			jets.append([Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * _rng.randf_range(0.8, 1.2)), Vector3(jx, y + OVERLAY + 0.15, jz)), Color.WHITE])
		jz += 6.0
	jets.append([Transform3D(Basis.IDENTITY.scaled(Vector3(2.0, 2.4, 2.0)), Vector3(0.0, y + OVERLAY + 0.15, basin.get_center().y)), Color.WHITE])
	var jets_mi := _batch("Fountains", jet.commit(), jets)
	jets_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The ground's points along z at x: GROUND_ROWS + 1 from the world's edge
## to the near quay, then as many from the far quay to the other edge.
func _ground_column(x: float, half: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for bank: Vector2 in [Vector2(-half, river_near(x, radius)), Vector2(river_far(x, radius), half)]:
		for k in GROUND_ROWS + 1:
			var z := lerpf(bank.x, bank.y, float(k) / GROUND_ROWS)
			out.append(Vector3(x, ground_height(x, z, radius), z))
	return out


## Haussmann blocks: each lot a row of buildings of a few heights, walls
## with the facade shader, zinc mansards with chimneys on top.
func _build_city() -> void:
	var e := Tuning.arena_eiffel_tower
	var y := ground_y(radius)
	var walls: Array = []
	var roofs: Array = []
	for lot in city_lots(radius):
		var parts := _rng.randi_range(1, 3)
		var along_x := _rng.randf() < 0.5
		for p in parts:
			var rect := lot
			if along_x:
				rect = Rect2(lot.position.x + lot.size.x * p / parts, lot.position.y, lot.size.x / parts, lot.size.y)
			else:
				rect = Rect2(lot.position.x, lot.position.y + lot.size.y * p / parts, lot.size.x, lot.size.y / parts)
			var c := rect.get_center()
			# On the hills: from below the lowest corner (the drawn ground is
			# coarser than ground_height), as tall as the highest needs.
			var low := INF
			var high := -INF
			for corner: Vector2 in [rect.position, rect.end, Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y)]:
				var gh := ground_height(corner.x, corner.y, radius)
				low = minf(low, gh)
				high = maxf(high, gh)
			var base := low - BUILDING_SINK
			var h := _rng.randf_range(e.building_min_height, e.building_max_height) + high - base
			var tint := Color.WHITE.darkened(_rng.randf_range(0.0, 0.12)).lerp(Color(1.0, 0.92, 0.8), _rng.randf_range(0.0, 0.4))
			# Storeys count from the street at the middle of its front.
			var street := Color(ground_height(c.x, c.y, radius), 0.0, 0.0, 0.0)
			walls.append([Transform3D(Basis.from_scale(Vector3(rect.size.x, h, rect.size.y)), Vector3(c.x, base, c.y)), e.facade_color * tint, street])
			var rh := e.roof_height * _rng.randf_range(0.8, 1.15)
			roofs.append([Transform3D(Basis.from_scale(Vector3(rect.size.x, rh, rect.size.y)), Vector3(c.x, base + h, c.y)),
					Color.WHITE.darkened(_rng.randf_range(0.0, 0.15))])
	var walls_mi := _batch("Buildings", _wall_mesh(), walls)
	var per_building := _facade_mat.duplicate() as ShaderMaterial
	per_building.set_shader_parameter("per_instance", true)
	walls_mi.material_override = per_building
	walls_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var roofs_mi := _batch("Roofs", _roof_mesh(), roofs)
	roofs_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Stone bridges: a deck on piers, shallow arches between them.
	var b := PropMesh.new()
	var yw := y - e.river_drop
	for bx in e.bridge_xs:
		var z0 := river_near(bx, radius) - 4.0
		var z1 := river_far(bx, radius) + 4.0
		var hw := e.bridge_width * 0.5
		var deck_bottom := y - 2.2
		b.block(Vector3(bx, y - 0.9, (z0 + z1) * 0.5), Vector3(e.bridge_width, 2.6, z1 - z0), e.quay_color)
		for sx: float in [-1.0, 1.0]:
			b.block(Vector3(bx + sx * (hw - 0.3), y + 0.9, (z0 + z1) * 0.5), Vector3(0.6, 1.0, z1 - z0), e.quay_color.darkened(0.08))
		var n0 := river_near(bx, radius)
		var span := (e.river_width - PIER_WIDTH * (BRIDGE_SPANS - 1)) / BRIDGE_SPANS
		for k in BRIDGE_SPANS:
			var a := n0 + k * (span + PIER_WIDTH)
			if k > 0:
				b.block(Vector3(bx, (yw - 1.0 + deck_bottom) * 0.5, a - PIER_WIDTH * 0.5), Vector3(e.bridge_width + 1.0, deck_bottom - yw + 1.0, PIER_WIDTH),
						e.quay_color.darkened(0.12))
			_bridge_arch(b, bx, hw, a, a + span, yw + 1.2, deck_bottom, e.quay_color.darkened(0.05))
	var bridges_mi := _add_static("Bridges", b.commit())
	bridges_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The masonry over one arch of a bridge at x = bx (half width hw), from z0
## to z1: both faces down to the arch's curve and its underside.
static func _bridge_arch(m: PropMesh, bx: float, hw: float, z0: float, z1: float, spring: float, top: float, color: Color) -> void:
	var parts := 8
	var crown := top - 0.5
	var zs: Array[float] = []
	var ys: Array[float] = []
	for i in parts + 1:
		var z := lerpf(z0, z1, float(i) / parts)
		var u := (z - (z0 + z1) * 0.5) / ((z1 - z0) * 0.5)
		zs.append(z)
		ys.append(spring + (crown - spring) * (1.0 - u * u))
	for i in parts:
		for sx: float in [-1.0, 1.0]:
			_face(m, Vector3(bx + sx * hw, ys[i], zs[i]), Vector3(bx + sx * hw, ys[i + 1], zs[i + 1]),
					Vector3(bx + sx * hw, top, zs[i + 1]), Vector3(bx + sx * hw, top, zs[i]), color, Vector3(sx, 0.0, 0.0))
		_face(m, Vector3(bx - hw, ys[i], zs[i]), Vector3(bx + hw, ys[i], zs[i]), Vector3(bx + hw, ys[i + 1], zs[i + 1]),
				Vector3(bx - hw, ys[i + 1], zs[i + 1]), color.darkened(0.3), Vector3.DOWN)


## The crescent palace over the gardens, the academy at the park's end, and
## a gilded dome among the roofs.
func _build_monuments() -> void:
	var e := Tuning.arena_eiffel_tower
	var y := ground_y(radius)
	var walls := PropMesh.new()
	var domes := PropMesh.new()
	var stone := e.facade_color.lightened(0.1)

	var c := palace_centre(radius)
	var angles := palace_angles()
	var base := y + OVERLAY + e.garden_rise
	# The wings run down to the street (lower floors under the esplanade),
	# so where they overhang the terraces nothing floats.
	var plinth := base - y
	var segments := 9
	for sx: float in [-1.0, 1.0]:
		for i in segments:
			var a0 := lerpf(angles.x, angles.y, float(i) / segments)
			var a1 := lerpf(angles.x, angles.y, float(i + 1) / segments)
			var am := (a0 + a1) * 0.5
			var pos := Vector3(c.x + sx * sin(am) * e.palace_radius, base + e.palace_height * 0.5, c.y + cos(am) * e.palace_radius)
			var length := 2.0 * e.palace_radius * sin((a1 - a0) * 0.5) + 0.6
			walls.box(Transform3D(Basis(Vector3.UP, sx * am), pos - Vector3.UP * plinth * 0.5),
					Vector3(length, e.palace_height + plinth, e.palace_depth), stone)
			# A colonnade along the gardens' side, and the roof's balustrade.
			var face := Vector3(-sx * sin(am), 0.0, -cos(am))
			var front := pos + face * (e.palace_depth * 0.5 + 1.5) + Vector3.UP * (e.palace_height * 0.5 - 1.0)
			walls.box(Transform3D(Basis(Vector3.UP, sx * am), front), Vector3(length, 1.2, 3.0), stone)
			walls.box(Transform3D(Basis(Vector3.UP, sx * am), pos + Vector3.UP * (e.palace_height * 0.5 + 0.6)),
					Vector3(length, 1.2, e.palace_depth * 0.9), stone.darkened(0.05))
		# Pavilions at both ends of each wing, taller.
		for a: float in [angles.x, angles.y]:
			var tall := e.palace_height * 1.3 + plinth
			var p := Vector3(c.x + sx * sin(a) * e.palace_radius, y + tall * 0.5, c.y + cos(a) * e.palace_radius)
			walls.box(Transform3D(Basis(Vector3.UP, sx * a), p), Vector3(26.0, tall, e.palace_depth + 8.0), stone)

	# The academy across the park's far end, a dome over its middle.
	var ac := Vector3(0.0, y, -e.academy_distance)
	walls.block(ac + Vector3.UP * e.academy_size.y * 0.5, e.academy_size, stone.darkened(0.04))
	walls.block(ac + Vector3(0.0, e.academy_size.y * 0.6, e.academy_size.z * 0.5), Vector3(50.0, e.academy_size.y * 1.2, 8.0), stone)
	_dome(domes, ac + Vector3(0.0, e.academy_size.y * 1.2, 0.0), 11.0, e.zinc_color, e.gold_color)

	# The gilded dome: a square base, a drum with columns, the dome, a spire.
	var d := Vector3(e.dome_position.x, ground_height(e.dome_position.x, e.dome_position.y, radius), e.dome_position.y)
	var r := e.dome_radius
	# Its square base reaches down to the slope's lowest corner.
	var low := d.y
	for k in 4:
		var corner := Vector2(e.dome_position.x + r * 2.0 * (1 if k & 1 else -1), e.dome_position.y + r * 2.0 * (1 if k & 2 else -1))
		low = minf(low, ground_height(corner.x, corner.y, radius) - BUILDING_SINK)
	var top := d.y + 18.0
	walls.block(Vector3(d.x, (low + top) * 0.5, d.z), Vector3(r * 4.0, top - low, r * 4.0), stone)
	domes.rod(d + Vector3.UP * 18.0, d + Vector3.UP * 32.0, r, r, 16, stone)
	for i in 16:
		var a := TAU * (i + 0.5) / 16.0
		var at := d + Vector3(cos(a) * (r + 0.8), 18.0, sin(a) * (r + 0.8))
		domes.rod(at, at + Vector3.UP * 12.0, 0.6, 0.6, 6, stone.lightened(0.1))
	_dome(domes, d + Vector3.UP * 32.0, r, e.gold_color, e.gold_color)

	var walls_mi := _add_static("Monuments", walls.commit(), _facade_mat)
	walls_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var domes_mi := _add_static("Domes", domes.commit())
	domes_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A dome of radius r on `base`, with a lantern and a spire.
static func _dome(m: PropMesh, base: Vector3, r: float, color: Color, spire: Color) -> void:
	var points := PackedVector3Array()
	var radii := PackedFloat32Array()
	var rings := 8
	for i in rings + 1:
		var a := PI * 0.5 * i / rings
		points.append(base + Vector3.UP * sin(a) * r * 1.15)
		radii.append(cos(a) * r + 0.001)
	m.tube(points, radii, 16, color)
	var top := base + Vector3.UP * r * 1.15
	m.rod(top - Vector3.UP * 0.5, top + Vector3.UP * r * 0.35, r * 0.18, r * 0.15, 8, color.lightened(0.1))
	m.rod(top + Vector3.UP * r * 0.35, top + Vector3.UP * r * 0.75, r * 0.12, 0.0, 8, spire)


func _build_trees() -> void:
	var e := Tuning.arena_eiffel_tower
	var y := ground_y(radius) + OVERLAY
	var spots: Array[Vector3] = []
	var reach := e.city_reach
	# Along both quays, clear of the bridges.
	var x := -reach
	while x < reach:
		var clear := true
		for bx in e.bridge_xs:
			if absf(x - bx) < e.bridge_width * 0.5 + 4.0:
				clear = false
		if clear:
			spots.append(Vector3(x, y, river_near(x, radius) - 5.0))
			spots.append(Vector3(x, y, river_far(x, radius) + 5.0))
		x += e.tree_spacing
	# The park's alleys.
	var ph := plaza_half(radius)
	var z := -ph - 12.0
	while z > -e.academy_distance + e.academy_size.z * 0.5 + 25.0:
		for k in e.park_tree_rows:
			for sx: float in [-1.0, 1.0]:
				spots.append(Vector3(sx * (e.park_half_width + 4.0 + k * 8.0), y, z))
		z -= e.tree_spacing
	# The plaza's sides, the gardens' edges and lawns.
	z = -ph + 6.0
	while z < ph - 6.0:
		for sx: float in [-1.0, 1.0]:
			spots.append(Vector3(sx * (ph - 4.0), y, z))
		z += e.tree_spacing
	var gz := garden_z(radius)
	var third := e.garden_depth / 3.0
	for k in 2:
		var gy := y + e.garden_rise * k / 2.0
		var zg := gz + third * k + 6.0
		while zg < gz + third * (k + 1) - 4.0:
			for sx: float in [-1.0, 1.0]:
				spots.append(Vector3(sx * (e.garden_half_width - 5.0), gy, zg))
				if _rng.randf() < 0.7:
					spots.append(Vector3(sx * _rng.randf_range(30.0, e.garden_half_width - 15.0), gy, zg + _rng.randf_range(-3.0, 3.0)))
			zg += e.tree_spacing
	var trees: Array = []
	for p in spots:
		if Vector2(p.x, p.z).length() > Tuning.camera.far - 20.0:
			continue
		var h := _rng.randf_range(e.tree_min_height, e.tree_max_height)
		var w := h * _rng.randf_range(0.85, 1.1)
		trees.append([Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(w, h, w)), p),
				e.tree_colors[_rng.randi() % e.tree_colors.size()]])
	var mi := _batch("Trees", _tree_mesh(), trees)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Strollers on the plaza (round the legs' footings), in the park, and on the
## palace's esplanade.
func _build_people() -> void:
	var e := Tuning.arena_eiffel_tower
	var y := ground_y(radius) + OVERLAY
	var ph := plaza_half(radius) - 2.0
	var foot := leg_width(ground_y(radius), radius) * 0.6 + 1.0
	var mid0 := (leg_outer(ground_y(radius), radius) + leg_inner(ground_y(radius), radius)) * 0.5
	var c := palace_centre(radius)
	var esplanade_z := c.y + e.palace_radius - e.palace_depth
	var people: Array = []
	var attempts := 0
	while people.size() < e.people_count and attempts < e.people_count * 4:
		attempts += 1
		var roll := _rng.randf()
		var p := Vector3.ZERO
		if roll < 0.6:
			p = Vector3(_rng.randf_range(-ph, ph), y, _rng.randf_range(-ph, ph))
			if absf(absf(p.x) - mid0) < foot and absf(absf(p.z) - mid0) < foot:
				continue
		elif roll < 0.8:
			p = Vector3(_rng.randf_range(-e.palace_gap, e.palace_gap), y + e.garden_rise, esplanade_z - _rng.randf_range(0.0, 30.0))
		else:
			var side := -1.0 if _rng.randf() < 0.5 else 1.0
			p = Vector3(side * (e.park_half_width + _rng.randf_range(1.0, 15.0)), y, -plaza_half(radius) - _rng.randf_range(5.0, 300.0))
		var tint: Color = e.people_colors[_rng.randi() % e.people_colors.size()]
		people.append([Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), p), tint])
	var mi := _batch("People", _person_mesh(), people)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Tour boats on the river, along its flow.
func _build_boats() -> void:
	var e := Tuning.arena_eiffel_tower
	var yw := ground_y(radius) - e.river_drop
	var boats: Array = []
	var attempts := 0
	while boats.size() < e.boat_count and attempts < 50:
		attempts += 1
		var x := _rng.randf_range(-e.city_reach * 0.8, e.city_reach * 0.8)
		var clear := true
		for bx in e.bridge_xs:
			if absf(x - bx) < e.bridge_width + BOAT_SIZE.z:
				clear = false
		if not clear:
			continue
		var mid := (river_near(x, radius) + river_far(x, radius)) * 0.5 + _rng.randf_range(-0.2, 0.2) * e.river_width
		var dz := (river_near(x + 1.0, radius) - river_near(x - 1.0, radius)) * 0.5
		boats.append([Transform3D(Basis(Vector3.UP, atan2(1.0, dz)), Vector3(x, yw, mid)), Color.WHITE])
	var mi := _batch("Boats", _boat_mesh(), boats)
	if mi != null:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# --- helpers ------------------------------------------------------------------

## A quad facing `outward`, whatever order its corners come in.
static func _face(m: PropMesh, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, outward: Vector3) -> void:
	if (b - a).cross(d - a).dot(outward) >= 0.0:
		m.quad(a, b, c, d, color)
	else:
		m.quad(d, c, b, a, color)


## A flat rectangle (x, z) at height y, facing up.
static func _flat(m: PropMesh, rect: Rect2, y: float, color: Color) -> void:
	_face(m, Vector3(rect.position.x, y, rect.position.y), Vector3(rect.end.x, y, rect.position.y),
			Vector3(rect.end.x, y, rect.end.y), Vector3(rect.position.x, y, rect.end.y), color, Vector3.UP)


# --- prop meshes (local origin on the ground) --------------------------------

## A backless bench along local X: iron ends, three slats.
static func _bench_mesh() -> ArrayMesh:
	var e := Tuning.arena_eiffel_tower
	var m := PropMesh.new()
	var s := BENCH_SIZE
	for sx: float in [-1.0, 1.0]:
		m.block(Vector3(sx * (s.x * 0.5 - 0.15), (s.y - 0.04) * 0.5, 0.0), Vector3(0.07, s.y - 0.04, s.z * 0.9), e.post_color)
	for k in 3:
		m.block(Vector3(0.0, s.y - 0.02, (k - 1) * s.z * 0.32), Vector3(s.x, 0.04, s.z * 0.28), e.bench_wood)
	return m.commit()


static func _planter_mesh() -> ArrayMesh:
	var e := Tuning.arena_eiffel_tower
	var m := PropMesh.new()
	var s := PLANTER_SIZE
	m.block(Vector3(0.0, s.y * 0.5, 0.0), s, e.planter_color)
	m.block(Vector3(0.0, s.y, 0.0), Vector3(s.x + 0.06, 0.05, s.z + 0.06), e.planter_color.darkened(0.25))
	m.block(Vector3(0.0, s.y + 0.02, 0.0), Vector3(s.x - 0.1, 0.03, s.z - 0.1), Color(0.24, 0.16, 0.1))
	for i in 5:
		var a := TAU * i / 5.0
		m.block(Vector3(cos(a) * 0.22, s.y + 0.09, sin(a) * 0.22), Vector3(0.26, 0.14, 0.26), e.leaf_color)
	return m.commit()


## The blooms on a planter, white: the instance colour paints them.
static func _flower_mesh() -> ArrayMesh:
	var m := PropMesh.new()
	var y := PLANTER_SIZE.y + 0.17
	for i in 7:
		var a := TAU * i / 7.0 + 0.4
		var r := 0.12 + 0.17 * (i % 2)
		m.block(Vector3(cos(a) * r, y, sin(a) * r), Vector3(0.1, 0.06, 0.1), Color.WHITE)
	return m.commit()


## A coin telescope on a post, looking along local +Z.
static func _telescope_mesh() -> ArrayMesh:
	var e := Tuning.arena_eiffel_tower
	var m := PropMesh.new()
	var h := TELESCOPE_HEIGHT
	var iron := e.iron_color.darkened(0.2)
	m.rod(Vector3.ZERO, Vector3.UP * 0.06, 0.25, 0.22, 8, iron)
	m.rod(Vector3.UP * 0.06, Vector3.UP * (h - 0.32), 0.07, 0.06, 8, iron)
	m.block(Vector3(0.0, h - 0.2, 0.0), Vector3(0.4, 0.26, 0.34), e.brass_color.darkened(0.2))
	for sx: float in [-1.0, 1.0]:
		m.rod(Vector3(sx * 0.1, h - 0.16, 0.12), Vector3(sx * 0.1, h - 0.12, 0.34), 0.07, 0.08, 8, iron)
		m.rod(Vector3(sx * 0.1, h - 0.16, -0.17), Vector3(sx * 0.1, h - 0.16, -0.25), 0.05, 0.05, 6, iron)
	m.block(Vector3(0.0, h - 0.04, 0.0), Vector3(0.44, 0.05, 0.42), iron)
	return m.commit()


## A Paris lamp post: fluted post, lantern, little roof.
static func _lamp_mesh() -> ArrayMesh:
	var e := Tuning.arena_eiffel_tower
	var m := PropMesh.new()
	var h := e.lamp_height
	m.rod(Vector3.ZERO, Vector3.UP * 0.5, 0.18, 0.12, 8, e.post_color)
	m.rod(Vector3.UP * 0.5, Vector3.UP * (h - 0.6), 0.07, 0.05, 8, e.post_color)
	m.rod(Vector3.UP * (h - 0.6), Vector3.UP * (h - 0.5), 0.14, 0.14, 8, e.brass_color)
	m.rod(Vector3.UP * (h - 0.5), Vector3.UP * (h - 0.05), 0.22, 0.17, 6, e.pavilion_light)
	m.rod(Vector3.UP * (h - 0.08), Vector3.UP * (h + 0.22), 0.3, 0.0, 6, e.post_color)
	return m.commit()


## A unit box (origin on the ground, 1 m on every side): a building's walls,
## scaled per instance.
static func _wall_mesh() -> ArrayMesh:
	var m := PropMesh.new()
	m.block(Vector3(0.0, 0.5, 0.0), Vector3.ONE, Color.WHITE)
	return m.commit()


## A unit mansard roof (scaled like _wall_mesh, height = the roof's):
## a steep zinc slope, a flat top, a cornice, chimneys.
static func _roof_mesh() -> ArrayMesh:
	var e := Tuning.arena_eiffel_tower
	var m := PropMesh.new()
	var inset := 0.12
	var brk := 0.78
	var z := e.zinc_color
	var lo: Array[Vector3] = [Vector3(-0.5, 0.0, 0.5), Vector3(0.5, 0.0, 0.5), Vector3(0.5, 0.0, -0.5), Vector3(-0.5, 0.0, -0.5)]
	var hi: Array[Vector3] = []
	for p in lo:
		hi.append(Vector3(p.x * (1.0 - inset * 2.0), brk, p.z * (1.0 - inset * 2.0)))
	for k in 4:
		var outward := (lo[k] + lo[(k + 1) % 4]) * 0.5
		_face(m, lo[k], lo[(k + 1) % 4], hi[(k + 1) % 4], hi[k], z.darkened(0.04 * k), outward)
	_face(m, hi[0], hi[1], hi[2], hi[3], z.lightened(0.08), Vector3.UP)
	m.block(Vector3(0.0, 0.015, 0.0), Vector3(1.02, 0.03, 1.02), e.facade_color.lightened(0.05))
	for i in 3:
		var at := Vector3((i - 1) * 0.3, brk + 0.12, 0.18 * (1 if i % 2 == 0 else -1))
		m.block(at, Vector3(0.05, 0.25, 0.06), e.chimney_color)
	return m.commit()


## A plane tree, 1 m tall (scaled per instance), crown tinted.
static func _tree_mesh() -> ArrayMesh:
	var m := PropMesh.new()
	m.rod(Vector3.ZERO, Vector3.UP * 0.45, 0.04, 0.03, 5, Color(0.5, 0.45, 0.38))
	m.tube(PackedVector3Array([Vector3.UP * 0.3, Vector3.UP * 0.3, Vector3.UP * 0.45, Vector3.UP * 0.7,
			Vector3.UP * 0.92, Vector3.UP * 1.0]),
			PackedFloat32Array([0.0, 0.2, 0.36, 0.38, 0.24, 0.0]), 7, Color.WHITE)
	return m.commit()


## A stroller, white: the instance colour is their coat.
static func _person_mesh() -> ArrayMesh:
	var m := PropMesh.new()
	var h := PERSON_HEIGHT
	m.block(Vector3(0.0, h * 0.25, 0.0), Vector3(0.3, h * 0.5, 0.22), Color(0.2, 0.2, 0.24))
	m.block(Vector3(0.0, h * 0.64, 0.0), Vector3(0.46, h * 0.3, 0.28), Color.WHITE)
	m.block(Vector3(0.0, h * 0.9, 0.0), Vector3(0.22, 0.22, 0.22), Color(0.85, 0.68, 0.55))
	return m.commit()


## A glass-roofed tour boat along local +Z.
static func _boat_mesh() -> ArrayMesh:
	var e := Tuning.arena_eiffel_tower
	var m := PropMesh.new()
	var s := BOAT_SIZE
	m.block(Vector3(0.0, s.y * 0.5 - 0.4, 0.0), s, Color(0.94, 0.93, 0.9))
	m.block(Vector3(0.0, s.y - 0.35, 0.0), Vector3(s.x + 0.1, 0.12, s.z + 0.1), Color(0.15, 0.2, 0.3))
	m.rod(Vector3(0.0, s.y * 0.5 - 0.4, s.z * 0.5), Vector3(0.0, s.y * 0.5 - 0.4, s.z * 0.5 + 2.5), s.x * 0.5, 0.3, 6, Color(0.94, 0.93, 0.9))
	m.block(Vector3(0.0, s.y + 0.6, -s.z * 0.05), Vector3(s.x - 0.8, 1.4, s.z * 0.75), e.pavilion_glass)
	m.block(Vector3(0.0, s.y + 1.35, -s.z * 0.05), Vector3(s.x - 0.6, 0.1, s.z * 0.77), e.window_color)
	return m.commit()


## Quads with the lattice's UVs (see LATTICE_SHADER): the tower, the
## railings. Corners in any order; each face is turned toward `outward`.
class LatticeMesh:
	var _verts := PackedVector3Array()
	var _normals := PackedVector3Array()
	var _colors := PackedColorArray()
	var _uvs := PackedVector2Array()
	var _uv2s := PackedVector2Array()

	## An X-braced panel: a, b along its bottom, c above b, d above a.
	## `member`: its members' width in metres.
	func panel(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, member: float, outward: Vector3) -> void:
		var wb := a.distance_to(b) / member
		var wt := d.distance_to(c) / member
		var h := ((a + b) * 0.5).distance_to((c + d) * 0.5) / member
		_quad([a, b, c, d], color, outward, [Vector2(wb, h), Vector2(wb, h), Vector2(wt, h), Vector2(wt, h)])

	func solid(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, outward: Vector3) -> void:
		_quad([a, b, c, d], color, outward, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])

	## An axis-aligned solid box from its centre.
	func solid_box(center: Vector3, size: Vector3, color: Color) -> void:
		var h := size * 0.5
		for axis in 3:
			for sgn: float in [-1.0, 1.0]:
				var n := Vector3.ZERO
				n[axis] = sgn
				var u := Vector3.ZERO
				u[(axis + 1) % 3] = h[(axis + 1) % 3]
				var v := Vector3.ZERO
				v[(axis + 2) % 3] = h[(axis + 2) % 3]
				var c := center + n * h[axis]
				solid(c - u - v, c + u - v, c + u + v, c - u + v, color, n)

	## A solid tapered prism along `from` -> `to`, capped at the top.
	func prism(from: Vector3, to: Vector3, r_from: float, r_to: float, sides: int, color: Color) -> void:
		var axis := (to - from).normalized()
		var up := Vector3.FORWARD if absf(axis.y) > 0.9 else Vector3.UP
		var u := up.cross(axis).normalized()
		var v := axis.cross(u).normalized()
		for i in sides:
			var a0 := TAU * i / sides
			var a1 := TAU * (i + 1) / sides
			var d0 := u * cos(a0) + v * sin(a0)
			var d1 := u * cos(a1) + v * sin(a1)
			solid(from + d0 * r_from, from + d1 * r_from, to + d1 * r_to, to + d0 * r_to, color, d0 + d1)
			if r_to > 0.0:
				_quad([to, to, to + d1 * r_to, to + d0 * r_to], color, axis, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])

	func commit() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _verts
		arrays[Mesh.ARRAY_NORMAL] = _normals
		arrays[Mesh.ARRAY_COLOR] = _colors
		arrays[Mesh.ARRAY_TEX_UV] = _uvs
		arrays[Mesh.ARRAY_TEX_UV2] = _uv2s
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh

	## Two triangles, wound so that Godot's front face (clockwise) and the
	## normal look along `outward`.
	func _quad(p: Array, color: Color, outward: Vector3, uv2: Array) -> void:
		var uv: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		var a: Vector3 = p[0]
		var n := ((p[1] as Vector3) - a).cross((p[3] as Vector3) - a)
		if n.is_zero_approx():
			n = ((p[2] as Vector3) - a).cross((p[3] as Vector3) - a)
		var order: Array[int] = [0, 2, 1, 0, 3, 2]
		if n.dot(outward) < 0.0:
			n = -n
			order = [0, 1, 2, 0, 2, 3]
		n = n.normalized()
		for i in order:
			_verts.append(p[i])
			_normals.append(n)
			_colors.append(color)
			_uvs.append(uv[i])
			_uv2s.append(uv2[i])
