extends Node
## Bakes the story globe's map (assets/ui/story/globe_map.png, read by
## scenes/menus/shaders/story_globe.gdshader) from StoryGlobeLand's outlines
## and the ridges and climates below. Rerun after changing any of them, or
## where the world map's stops stand (the relief is flattened along the
## route, so nobody walks through a mountain), then `--import`:
##   godot --headless res://tools/generate_story_globe.tscn
## Channels: r = distance to the coast (±COAST_RANGE degrees of arc, + on
## land), g = relief, b = climate (0 wet, 0.5 grass, 1 desert).

const OUT := "res://assets/ui/story/globe_map.png"
const SIZE := Vector2i(512, 256)
## Relief is flat within x degrees of the route, whole past y.
const ROUTE_CLEAR := Vector2(3.5, 6.5)
## Low bumps everywhere on land, so the facets show.
const BUMPS := 0.13
## How far the noise bends a mountain range off its line (deg).
const WANDER := 6.0

## Mountain ranges: [height 0..1, half width (deg), (longitude, latitude)...].
const RIDGES := [
	[0.75, 5.0, Vector2(-150, 63), Vector2(-135, 60), Vector2(-122, 52), Vector2(-113, 45), Vector2(-107, 38), Vector2(-105, 32), Vector2(-101, 22)],
	[0.4, 3.0, Vector2(-83, 35), Vector2(-76, 41)],
	[0.95, 4.0, Vector2(-75, 7), Vector2(-78, -2), Vector2(-76, -11), Vector2(-69, -17), Vector2(-69, -30), Vector2(-72, -42), Vector2(-72, -51)],
	[1.0, 5.5, Vector2(71, 37), Vector2(78, 34), Vector2(86, 32), Vector2(95, 31), Vector2(101, 30)],
	[0.7, 4.0, Vector2(74, 41), Vector2(86, 44), Vector2(92, 49)],
	[0.65, 2.5, Vector2(6, 45), Vector2(13, 47)],
	[0.5, 3.0, Vector2(59, 52), Vector2(60, 66)],
	[0.5, 3.0, Vector2(7, 61), Vector2(16, 67)],
	[0.65, 3.5, Vector2(42, 40), Vector2(47, 34), Vector2(54, 30)],
	[0.55, 4.5, Vector2(38, 12), Vector2(36, 3), Vector2(33, -8)],
	[0.45, 2.5, Vector2(-4, 33), Vector2(6, 35)],
	[0.45, 3.0, Vector2(145, -18), Vector2(150, -28), Vector2(147, -37)],
	[0.5, 4.0, Vector2(115, 58), Vector2(130, 62), Vector2(142, 65)],
	[0.5, 2.0, Vector2(137, -4), Vector2(145, -6)],
]

## Dry (+) and wet (-) lands: longitude, latitude, half sizes (deg), amount.
const CLIMATES := [
	[8, 23, 30, 10, 1.0], [47, 23, 13, 10, 1.0], [62, 31, 14, 7, 0.8], [92, 42, 22, 6, 0.8],
	[131, -25, 15, 9, 0.9], [20, -24, 8, 7, 0.7], [-69, -24, 5, 9, 0.8], [-69, -45, 5, 7, 0.6],
	[-111, 34, 9, 9, 0.8], [46, 7, 7, 6, 0.6],
	[-62, -4, 17, 10, -0.9], [20, 0, 15, 7, -0.9], [110, 3, 22, 9, -0.9], [141, -5, 11, 6, -0.9],
	[95, 58, 60, 7, -0.6], [-100, 54, 40, 6, -0.6], [-80, 40, 12, 8, -0.3], [105, 25, 12, 6, -0.4],
]

var _edges: Array[PackedVector2Array] = []
var _route: Array[Vector3] = []
var _bumps := FastNoiseLite.new()
var _rows: Array[PackedByteArray] = []


func _ready() -> void:
	for o: Array in StoryGlobeLand.OUTLINES + StoryGlobeLand.HOLES:
		for i in o.size():
			_edges.append(PackedVector2Array([o[i], o[(i + 1) % o.size()]]))
	var m := StoryMap.load_map(Tuning.story.map_id)
	for i in m.size():
		var a := StoryMapView.lat_lon_dir(m.node(i).map_lat_lon())
		_route.append(a)
		for j in m.next_of(i):
			var b := StoryMapView.lat_lon_dir(m.node(j).map_lat_lon())
			var steps := maxi(ceili(rad_to_deg(a.angle_to(b))), 1)
			for k in range(1, steps):
				_route.append(a.slerp(b, float(k) / steps))
	_bumps.seed = 5
	_bumps.frequency = 5.0
	StoryGlobeLand.is_land(0, 0)  # fills its caches before the threads read them
	_rows.resize(SIZE.y)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_bake_row, SIZE.y))
	var bytes := PackedByteArray()
	for row in _rows:
		bytes.append_array(row)
	var err := Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_RGB8, bytes).save_png(OUT)
	print("%s: %s" % [OUT, error_string(err)])
	get_tree().quit(0 if err == OK else 1)


func _bake_row(y: int) -> void:
	var row := PackedByteArray()
	var lat := 90.0 - (y + 0.5) * 180.0 / SIZE.y
	for x in SIZE.x:
		var p := Vector2(-180.0 + (x + 0.5) * 360.0 / SIZE.x, lat)
		var n := StoryMapView.lat_lon_dir(Vector2(p.y, p.x))
		var coast := StoryMapView.COAST_RANGE
		for e in _edges:
			coast = minf(coast, _distance(p, e[0], e[1]))
		if not StoryGlobeLand.is_land(p.y, p.x):
			coast = -coast
		row.append(_byte(0.5 + 0.5 * coast / StoryMapView.COAST_RANGE))
		row.append(_byte(_relief(p, n) * smoothstep(0.0, 2.0, coast)))
		row.append(_byte(_climate(p, n)))
	_rows[y] = row


func _byte(v: float) -> int:
	return roundi(clampf(v, 0.0, 1.0) * 255.0)


## Degrees of arc from `p` to the segment a-b (longitude, latitude), on the
## plane touching the globe at `p`, the short way round.
func _distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var squeeze := Vector2(cos(deg_to_rad(p.y)), 1.0)
	var ax := wrapf(a.x - p.x, -180.0, 180.0)
	var from := Vector2(ax, a.y - p.y) * squeeze
	var to := Vector2(ax + b.x - a.x, b.y - p.y) * squeeze
	return Geometry2D.get_closest_point_to_segment(Vector2.ZERO, from, to).length()


func _relief(p: Vector2, n: Vector3) -> float:
	var h := BUMPS * (0.5 + 0.5 * _bumps.get_noise_3dv(n * 3.0))
	# Ranges wander off their line and break into separate peaks.
	var bent := p + WANDER * Vector2(_bumps.get_noise_3dv(n * 1.6), _bumps.get_noise_3dv(n * 1.6 + Vector3.ONE * 7.0))
	var peaks := clampf(0.65 + 0.9 * _bumps.get_noise_3dv(n * 2.6 + Vector3.ONE * 3.0), 0.2, 1.0)
	for r: Array in RIDGES:
		for i in range(2, r.size() - 1):
			var d := _distance(bent, r[i], r[i + 1])
			h = maxf(h, float(r[0]) * peaks * (1.0 - smoothstep(0.0, float(r[1]) * 1.3, d)))
	var off := 180.0
	for q in _route:
		off = minf(off, rad_to_deg(n.angle_to(q)))
	return h * smoothstep(ROUTE_CLEAR.x, ROUTE_CLEAR.y, off)


func _climate(p: Vector2, n: Vector3) -> float:
	var c := 0.12 * _bumps.get_noise_3dv(n * 4.0)
	for r: Array in CLIMATES:
		var d := Vector2(wrapf(p.x - float(r[0]), -180.0, 180.0) / float(r[2]), (p.y - float(r[1])) / float(r[3])).length()
		c += float(r[4]) * (1.0 - smoothstep(0.55, 1.2, d))
	return 0.5 + 0.5 * c
