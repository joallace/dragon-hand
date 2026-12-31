class_name StoryMapView
extends SubViewportContainer
## The story world map (docs/SPEC_story.md §8): a low-poly globe the
## miniature walks over, Crash Bandicoot's island map fitted onto a "real"
## Earth. Every node stands at its real place (StoryMapNode.map_lat_lon: the
## Great Wall in China, the Cristo Redentor in Rio...) on a plinth with a
## landmark per kind (a pillar per fight, a hut per shop, a gate per give
## node, the clan's gold mountain at the HQ); the path between them is a
## dotted great-circle arc. A miniature of the player's fighter walks the
## arcs (walk_to: FighterVisual.drive_walk while its anchor slides along
## the arc), the camera following it around the globe, north up. The
## generals waiting at the fights the run can reach next stand there as
## dark silhouettes; at the fight the run is on, the two face each other
## across the node (stand_dir).
##
## The view spins around the globe: drag with the mouse or a finger (the
## surface follows it, a flick carries on), or the right stick; recenter()
## and every walk bring it back to the miniature. play_intro() swings the
## camera in from far off (a new run).
##
## Presentation only: it reads a StoryRun and never changes it (the screen
## calls StoryRun.move_to, then walk_to to show it). No sim: FighterVisuals
## without a Fighter.

## The miniature reached the node walk_to sent it to.
signal arrived(node: int)
## play_intro ended (or was skipped).
signal intro_finished

const GLOBE_SHADER := preload("res://scenes/menus/shaders/story_globe.gdshader")
const AIR_SHADER := preload("res://scenes/menus/shaders/story_atmosphere.gdshader")
const STARS_SHADER := preload("res://scenes/menus/shaders/story_stars.gdshader")
## Coast distance, relief and climate, baked by
## tools/generate_story_globe.tscn (which loads this script: no preload).
const GLOBE_MAP := "res://assets/ui/story/globe_map.png"
## Degrees of arc the baked coast distance reaches.
const COAST_RANGE := 10.0

var _viewport: SubViewport
var _camera: Camera3D
var _world: Node3D
var _run: StoryRun
var _map: StoryMap
## The miniature: an anchor moved over the globe, the visual under it.
var _anchor: Node3D
var _visual: FighterVisual
## Where the miniature is (unit vector from the globe's centre) and faces
## (a tangent).
var _dir := Vector3.BACK
var _facing := Vector3.UP
## Walk: the node walked to (-1 = standing), the unit vector walked from,
## distance done along the arc (m).
var _walk_to := -1
var _walk_from := Vector3.BACK
var _walk_done := 0.0
## node -> its ring (the picked exit pulses).
var _rings: Dictionary = {}
var _picked := -1
## node -> its Label3D, and per node the spot it last took (LABEL_SPOTS).
var _labels: Dictionary = {}
var _label_spot: Dictionary = {}
## node -> Rect2 (viewport px) of each label placed last frame.
var _label_rects: Dictionary = {}
## A panel over the view: labels keep clear of it while it shows.
var cover: Control
var _time := 0.0
## Vector2i(from, to) -> the MultiMeshInstance3D of that arc's dots.
var _segments: Dictionary = {}
## node -> the plate behind its label (a quad under the Label3D).
var _plates: Dictionary = {}
## Something else has the screen (the shop): the map steps back into the
## dark, without its labels.
var dimmed := false
## Generals' silhouettes (node -> FighterVisual).
var _silhouettes: Dictionary = {}
var _portrait := false
## Camera: the smoothed point (unit vector) it follows, beside the
## miniature.
var _cam_dir := Vector3.BACK
## The player's spin off it: longitude, latitude (rad), its speed after a
## flick (rad/s), and the camera pulled out (0..1).
var _spin := Vector2.ZERO
var _spin_vel := Vector2.ZERO
var _spin_out := 0.0
var _dragging := false
## Drag moved since the last frame (rad), for the flick's speed.
var _drag_moved := Vector2.ZERO
var _returning := false
## The view can be spun (the screen turns it off under the shop).
var spin_enabled := true:
	set(v):
		spin_enabled = v
		mouse_filter = Control.MOUSE_FILTER_STOP if v else Control.MOUSE_FILTER_IGNORE
		mouse_default_cursor_shape = Control.CURSOR_DRAG if v else Control.CURSOR_ARROW
		_dragging = false
## Seconds into the intro (< 0 = none).
var _intro := -1.0


func _init() -> void:
	stretch = true
	mouse_target = true  # the drag cursor is this container's
	spin_enabled = true
	_viewport = SubViewport.new()
	_viewport.gui_disable_input = true
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_viewport)
	_world = Node3D.new()
	_world.name = "World"
	_viewport.add_child(_world)


func _ready() -> void:
	UiTheme.configure_preview(self)


# --- globe geometry (presentation only: plain trig is fine here) -------------

## Unit vector of (lat, lon) in degrees: (0, 0) faces +Z, north is +Y, east +X.
static func lat_lon_dir(lat_lon: Vector2) -> Vector3:
	var lat := deg_to_rad(lat_lon.x)
	var lon := deg_to_rad(lat_lon.y)
	return Vector3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon))


## North on the surface at `n` (a tangent; poles fall back to -Z).
static func north_at(n: Vector3) -> Vector3:
	var t := Vector3.UP - n * n.y
	return t.normalized() if t.length_squared() > 1e-6 else Vector3.FORWARD


static func east_at(n: Vector3) -> Vector3:
	return north_at(n).cross(n)


## Basis standing on the surface at `n` (up = n), facing tangent `forward`
## (model forward is -Z).
static func surface_basis(n: Vector3, forward: Vector3) -> Basis:
	var f := forward - n * n.dot(forward)
	f = f.normalized() if f.length_squared() > 1e-6 else north_at(n)
	var z := -f
	return Basis(n.cross(z), n, z)


func _radius() -> float:
	return UiTheme.tuning().story_map_globe_radius


func node_dir(i: int) -> Vector3:
	var n := _map.node(i) if _map != null else null
	return lat_lon_dir(n.map_lat_lon()) if n != null else Vector3.BACK


## The middle of node `i`'s plinth.
func node_point(i: int) -> Vector3:
	return node_dir(i) * (_radius() + UiTheme.tuning().story_map_node_height)


## A general waits at node `i`: the fight the run is on, or one its exits
## lead to.
func has_rival(i: int) -> bool:
	if _run == null or _map == null:
		return false
	if i == _run.node:
		return _run.at_fight()
	return _run.exits().has(i) and _map.stage_index(i) >= 0


## Side of node `i` the miniature takes in a face-off, the one it comes from:
## -1 west, 1 east (east-west, so the camera to the south sees both side on).
func _face_off_side(i: int) -> float:
	var from := _run.node
	if i == _run.node:
		from = _run.path[-2] if _run.path.size() > 1 else -1
	return 1.0 if from >= 0 and node_dir(from).dot(east_at(node_dir(i))) > 0.0 else -1.0


## Where the miniature stands at node `i` (unit vector): its middle, or its
## side of the face-off; `rival`: where the general stands, across from it.
func stand_dir(i: int, rival := false) -> Vector3:
	var dir := node_dir(i)
	if not has_rival(i):
		return dir
	var side := _face_off_side(i) * (-1.0 if rival else 1.0)
	return (dir * _radius() + east_at(dir) * side * UiTheme.tuning().story_map_face_off_gap * 0.5).normalized()


# --- public -----------------------------------------------------------------

## Show `run`'s map, the miniature on its node. Rebuilds everything.
func setup(run: StoryRun, portrait := false) -> void:
	_run = run
	_portrait = portrait
	_map = run.map() if run != null else null
	for c in _world.get_children():
		c.queue_free()
	_rings.clear()
	_labels.clear()
	_label_spot.clear()
	_label_rects.clear()
	_segments.clear()
	_plates.clear()
	_silhouettes.clear()
	_visual = null
	_anchor = null
	_walk_to = -1
	_build_environment()
	if _map == null:
		return
	_build_globe()
	for i in _map.size():
		_build_node(i)
	_build_segments()
	_build_miniature()
	refresh()
	_place_camera(true)
	_place_labels(true)


## Recolour the path and redo the silhouettes from the run's state.
func refresh() -> void:
	if _run == null or _map == null:
		return
	var u := UiTheme.tuning()
	var walked := {}
	for k in range(1, _run.path.size()):
		walked[Vector2i(_run.path[k - 1], _run.path[k])] = true
	var open := _run.exits()
	for key: Vector2i in _segments:
		var col := u.story_map_path_closed
		if walked.has(key):
			col = u.story_map_path_walked
		elif key.x == _run.node and open.has(key.y):
			col = u.story_map_path_open
		elif key.x > _run.node:
			col = u.story_map_path_open.darkened(0.45)
		(_segments[key] as MultiMeshInstance3D).material_override = _flat(col, true)
	_refresh_silhouettes()
	pick(_picked)


## Highlight exit `node` (its ring pulses), -1 for none.
func pick(node: int) -> void:
	_picked = node
	for i: int in _rings:
		(_rings[i] as Node3D).visible = i == node


func picked() -> int:
	return _picked


func is_walking() -> bool:
	return _walk_to >= 0


## Walk the miniature from its node to `to` along their arc; arrived fires
## on reaching it.
func walk_to(to: int) -> void:
	if _anchor == null or _map == null:
		arrived.emit(to)
		return
	_walk_from = _dir
	_walk_to = to
	_walk_done = 0.0
	pick(-1)
	recenter()
	if _visual != null:
		_visual.preview_live = false


## Bring the view back to the miniature.
func recenter() -> void:
	_dragging = false
	_spin_vel = Vector2.ZERO
	_returning = not _spin.is_zero_approx()


## The player's spin (longitude, latitude; rad).
func spin() -> Vector2:
	return _spin


## Turn the view by `by` (longitude, latitude; rad).
func spin_by(by: Vector2) -> void:
	_returning = false
	var lat := asin(clampf(_cam_dir.y, -1.0, 1.0))
	var top := deg_to_rad(UiTheme.tuning().story_map_spin_max_lat)
	_spin = Vector2(wrapf(_spin.x + by.x, -PI, PI), clampf(_spin.y + by.y, minf(-top - lat, 0.0), maxf(top - lat, 0.0)))


## Swing the camera in from far around the globe (a new run).
func play_intro() -> void:
	recenter()
	_spin = Vector2.ZERO
	_intro = 0.0
	_place_camera(true)


func skip_intro() -> void:
	if _intro >= 0.0:
		_intro = -1.0
		_place_camera(true)
		intro_finished.emit()


func is_intro() -> bool:
	return _intro >= 0.0


## Tests: jump to the end of the current walk.
func finish_walk() -> void:
	if _walk_to < 0:
		return
	_walk_done = INF
	_step_walk(0.0)


## Node the miniature stands on or walks to.
func miniature_node() -> int:
	return _walk_to if _walk_to >= 0 else (_run.node if _run != null else -1)


func miniature() -> FighterVisual:
	return _visual


## Where the miniature is now (world position).
func miniature_position() -> Vector3:
	return _anchor.position if _anchor != null else Vector3.ZERO


func silhouette_at(node: int) -> FighterVisual:
	return _silhouettes.get(node)


# --- frame --------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _walk_to >= 0:
		_step_walk(delta)
	elif _anchor != null and has_rival(_run.node):
		# Arrived at a fight: turn to the general.
		_turn_to(stand_dir(_run.node, true), delta)
		_place_anchor()


func _process(delta: float) -> void:
	_time += delta
	var u := UiTheme.tuning()
	if _picked >= 0 and _rings.has(_picked):
		var s := 1.0 + 0.12 * sin(_time * TAU * u.story_map_pulse_hz)
		(_rings[_picked] as Node3D).scale = Vector3(s, 1.0, s)
	if _visual != null and _walk_to >= 0:
		# Fighter space: the anchor's scale shrinks the stride, so the legs
		# step at the drawn speed.
		_visual.drive_walk(Vector2(0.0, u.story_map_walk_speed / u.story_map_miniature_scale), delta)
	elif _visual != null and not _visual.preview_live:
		# Arrived: the feet settle into the stance, then it breathes again.
		_visual.drive_walk(Vector2.ZERO, delta)
		_visual.preview_live = _visual.gait().weight <= 0.0
	if _intro >= 0.0:
		_intro += delta
		if _intro >= u.story_map_intro_seconds:
			skip_intro()
	self_modulate = self_modulate.lerp(u.story_map_dimmed if dimmed else Color.WHITE,
			1.0 - exp(-u.story_map_dim_speed * delta))
	_step_spin(delta)
	_place_camera(false, delta)
	_place_labels(false, delta)


# --- spinning the globe -------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed and spin_enabled and not is_walking() and not is_intro()
		if _dragging:
			_spin_vel = Vector2.ZERO
			_drag_moved = Vector2.ZERO
			_returning = false
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		if not event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_dragging = false  # let go outside the window
			return
		var by: Vector2 = event.relative * _drag_rate()
		by.x = -by.x
		spin_by(by)
		_drag_moved += by
		accept_event()


## Radians the globe turns per pixel dragged, so the surface in the middle
## of the view follows the pointer.
func _drag_rate() -> float:
	var u := UiTheme.tuning()
	var dist := u.story_map_camera_distance * lerpf(1.0, u.story_map_spin_zoom_out, _spin_out)
	return 2.0 * dist * tan(deg_to_rad(u.story_map_camera_fov) * 0.5) / maxf(size.y, 1.0) / _radius()


## The right stick of whichever pad pushes it farthest (x = east, y = north).
func _stick() -> Vector2:
	var best := Vector2.ZERO
	for d in Input.get_connected_joypads():
		var s := Vector2(Input.get_joy_axis(d, JOY_AXIS_RIGHT_X), -Input.get_joy_axis(d, JOY_AXIS_RIGHT_Y))
		if s.length_squared() > best.length_squared():
			best = s
	var dead := UiTheme.tuning().story_map_spin_deadzone
	var l := best.length()
	return best / l * clampf((l - dead) / (1.0 - dead), 0.0, 1.0) if l > dead else Vector2.ZERO


func _step_spin(delta: float) -> void:
	var u := UiTheme.tuning()
	if _dragging:
		if delta > 0.0:
			var top := deg_to_rad(u.story_map_spin_max_flick)
			_spin_vel = _spin_vel.lerp((_drag_moved / delta).limit_length(top), 0.5)
		_drag_moved = Vector2.ZERO
	elif spin_enabled and not is_walking() and not is_intro():
		var s := _stick() if is_visible_in_tree() else Vector2.ZERO
		if s != Vector2.ZERO:
			_spin_vel = Vector2.ZERO
			spin_by(s * deg_to_rad(u.story_map_spin_stick_speed) * delta)
		elif not _spin_vel.is_zero_approx():
			spin_by(_spin_vel * delta)
			_spin_vel *= exp(-u.story_map_spin_friction * delta)
	if _returning:
		_spin *= exp(-u.story_map_spin_return * delta)
		if _spin.length() < 0.001:
			_spin = Vector2.ZERO
			_returning = false
	var want := 0.0 if _returning or _spin.is_zero_approx() else 1.0
	_spin_out = lerpf(_spin_out, want, 1.0 - exp(-u.story_map_spin_return * delta))


func _step_walk(delta: float) -> void:
	var u := UiTheme.tuning()
	var target := stand_dir(_walk_to)
	var length := _walk_from.angle_to(target) * _radius()
	_walk_done += u.story_map_walk_speed * delta
	if length <= 0.001 or _walk_done >= length:
		_dir = target
		var reached := _walk_to
		_walk_to = -1
		_place_anchor()
		refresh()
		arrived.emit(reached)
		return
	_dir = _walk_from.slerp(target, _walk_done / length).normalized()
	_turn_to(target, delta)
	_place_anchor()


## Turn the miniature toward the point `target` (unit vector), at most
## turn_speed.
func _turn_to(target: Vector3, delta: float) -> void:
	var want := target - _dir * _dir.dot(target)
	if want.length_squared() <= 1e-8:
		return
	want = want.normalized()
	_facing = (_facing - _dir * _dir.dot(_facing)).normalized()
	var ang := _facing.angle_to(want)
	if ang <= 1e-4:
		return
	var step := deg_to_rad(UiTheme.tuning().story_map_turn_speed) * delta
	# Straight behind: any way round, about the surface's up.
	var axis := _facing.cross(want)
	axis = axis.normalized() if axis.length_squared() > 1e-10 else _dir
	_facing = _facing.rotated(axis, minf(ang, step))


func _place_anchor() -> void:
	if _anchor == null:
		return
	var u := UiTheme.tuning()
	var b := surface_basis(_dir, _facing)
	_facing = -b.z
	_anchor.transform = Transform3D(b.scaled(Vector3.ONE * u.story_map_miniature_scale),
			_dir * (_radius() + u.story_map_node_height))


## The camera over its followed point, plus the player's spin and the intro's
## swing; north stays up.
func _place_camera(snap: bool, delta := 0.0) -> void:
	if _camera == null:
		return
	var u := UiTheme.tuning()
	var r := _radius()
	var off := u.story_map_camera_offset
	var shift := -north_at(_dir) * off.y if _portrait else -east_at(_dir) * off.x
	var want := (_dir * r + shift).normalized()
	_cam_dir = want if snap else _cam_dir.slerp(want, 1.0 - exp(-u.story_map_camera_follow * delta)).normalized()
	var lat := asin(clampf(_cam_dir.y, -1.0, 1.0)) + _spin.y
	var lon := atan2(_cam_dir.x, _cam_dir.z) + _spin.x
	var dist := u.story_map_camera_distance * lerpf(1.0, u.story_map_spin_zoom_out, _spin_out)
	if _intro >= 0.0:
		# Fast out of the far view, easing to rest on the miniature.
		var left := pow(1.0 - clampf(_intro / maxf(u.story_map_intro_seconds, 0.001), 0.0, 1.0), 3.0)
		lon -= deg_to_rad(u.story_map_intro_turn_deg) * left
		lat *= 1.0 - left
		dist *= lerpf(1.0, u.story_map_intro_distance, left)
	var aim_dir := lat_lon_dir(Vector2(rad_to_deg(lat), rad_to_deg(lon)))
	var north := north_at(aim_dir)
	var tilt := deg_to_rad(u.story_map_camera_tilt_deg)
	var aim := aim_dir * r
	_camera.position = aim + (aim_dir * cos(tilt) - north * sin(tilt)) * dist
	_camera.look_at(aim, north)


# --- labels -------------------------------------------------------------------

## Where a label may sit around its node, best first: over it, then beside,
## under and at the corners (x right, y down; (0, -1) = over the landmark).
const LABEL_SPOTS: Array[Vector2] = [Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1),
	Vector2(1, -1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]


## Rects (viewport px) of the labels on show.
func label_rects() -> Dictionary:
	return _label_rects


## Nodes in the order their labels get a spot: the picked exit, where the run
## stands, its exits, the way on, then the stops behind.
func _label_order() -> Array[int]:
	var out: Array[int] = []
	var add := func(i: int) -> void:
		if i >= 0 and i < _map.size() and not out.has(i):
			out.append(i)
	add.call(_picked)
	add.call(_run.node)
	for j in _run.exits():
		add.call(j)
	for i in range(_run.node, _map.size()):
		add.call(i)
	for i in range(_run.node - 1, -1, -1):
		add.call(i)
	return out


## Past the horizon as the camera sees it.
func _is_behind(dir: Vector3) -> bool:
	return dir.dot(_camera.position) <= _radius()


## Viewport pixels per metre at `at`.
func _px_per_m(at: Vector3) -> float:
	var depth := maxf(-(_camera.global_transform.affine_inverse() * at).z, 0.01)
	return _viewport.size.y / (2.0 * depth * tan(deg_to_rad(_camera.fov) * 0.5))


## Viewport rect of a fighter standing at `at`, up along `up`.
func _fighter_rect(at: Vector3, up: Vector3) -> Rect2:
	var u := UiTheme.tuning()
	var room := u.story_map_fighter_room * u.story_map_miniature_scale
	var half := room.x * 0.5 * _px_per_m(at)
	var r := Rect2(_camera.unproject_position(at), Vector2.ZERO).expand(_camera.unproject_position(at + up * room.y))
	return r.grow_individual(half, 0.0, half, 0.0)


## Give every label in view a spot clear of the ones placed before it, the
## fighters and the panel. One that fits nowhere hides, except the stop the
## run is on and its exits (they take the least crowded spot).
func _place_labels(snap: bool, delta := 0.0) -> void:
	_label_rects.clear()
	if _map == null or _camera == null or not is_inside_tree() or _viewport.size.y < 8:
		return
	var u := UiTheme.tuning()
	var ease_t := 1.0 if snap else 1.0 - exp(-u.story_map_label_ease * delta)
	var taken: Array[Rect2] = []
	var covered := Rect2()
	if cover != null and is_instance_valid(cover) and cover.is_visible_in_tree() and size.x > 0.0:
		var k := Vector2(_viewport.size) / size
		var c := get_global_transform().affine_inverse() * cover.get_global_rect()
		covered = Rect2(c.position * k, c.size * k)
		taken.append(covered)
	if _anchor != null and not _is_behind(_dir):
		taken.append(_fighter_rect(_anchor.position, _dir))
	for i: int in _silhouettes:
		if not _is_behind(node_dir(i)):
			taken.append(_fighter_rect(((_silhouettes[i] as Node).get_parent() as Node3D).position, node_dir(i)))
	var view := Rect2(Vector2.ZERO, _viewport.size)
	var must := _run.exits().duplicate()  # exits() may be the map's own array
	must.append(_run.node)
	must.append(_picked)
	for i in _label_order():
		var label := _labels[i] as Label3D
		var dir := node_dir(i)
		var placed := false
		if not dimmed and not _is_behind(dir):
			var at := label.global_position
			var anchor := _camera.unproject_position(at)
			var ppm := _px_per_m(at)
			var text_px := ppm * label.pixel_size
			var extent: Vector2 = label.get_meta(&"extent")
			var box := extent * text_px
			var gap := u.story_map_label_gap * u.story_map_label_font * text_px
			var base := _camera.unproject_position(dir * _radius())
			var best := -1
			var best_cost := INF
			var best_rect := Rect2()
			var last: int = _label_spot.get(i, 0)
			# Its last spot first: a label only moves when it has to.
			for n in LABEL_SPOTS.size() + 1:
				var s := last if n == 0 else n - 1
				var spot := LABEL_SPOTS[s]
				var mid := anchor
				if s > 0:
					mid = base + spot * (Vector2.ONE * u.story_map_label_reach * ppm + box * 0.5)
				else:
					# Seen from above the landmark is short: still clear the plinth.
					mid.y = minf(mid.y, base.y - u.story_map_label_reach * ppm - box.y * 0.5)
				var r := Rect2(mid - box * 0.5, box)
				var cost := 0.0
				for t in taken:
					cost += r.grow(gap).intersection(t).get_area()
				cost += maxf(box.x * box.y - r.intersection(view).get_area(), 0.0)
				if cost < best_cost - 0.5:
					best = s
					best_cost = cost
					best_rect = r
				if cost <= 0.5:
					break
			placed = best >= 0 and (best_cost <= 0.5 or (must.has(i) and not covered.has_point(base)))
			if placed:
				var shown := label.visible and label.modulate.a > 0.01
				_label_spot[i] = best
				var want := (best_rect.get_center() - anchor) / text_px
				want.y = -want.y
				label.offset = label.offset.lerp(want, ease_t if shown else 1.0)
				taken.append(best_rect)
				_label_rects[i] = best_rect
		var a := lerpf(label.modulate.a, 1.0 if placed else 0.0, ease_t)
		label.modulate.a = a
		label.outline_modulate.a = a
		label.visible = a > 0.01
		if label.visible:
			var plate := _plates[i] as MeshInstance3D
			var centre := Vector3(label.offset.x, label.offset.y, 0.0) * label.pixel_size
			var quad := plate.mesh as QuadMesh
			if not quad.center_offset.is_equal_approx(centre):
				quad.center_offset = centre
			(plate.material_override as StandardMaterial3D).albedo_color.a = u.story_map_label_plate.a * a


# --- building -------------------------------------------------------------------

func _build_environment() -> void:
	var u := UiTheme.tuning()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = u.story_map_sky_color
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = u.lineup_ambient
	env.ambient_light_energy = u.lineup_ambient_energy
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	_camera = Camera3D.new()
	_camera.fov = u.story_map_camera_fov
	_camera.current = true
	_world.add_child(_camera)
	# The sun rides with the camera (a lit face wherever the run is).
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(u.lineup_light_angles.x, u.lineup_light_angles.y, 0)
	sun.light_energy = u.lineup_light_energy
	_camera.add_child(sun)


## The globe (its land, relief and climates are the shader's, off the baked
## map), the air around it and the night sky.
func _build_globe() -> void:
	var u := UiTheme.tuning()
	var r := _radius()
	_add_sphere("Globe", r, u.story_map_globe_cells, GLOBE_SHADER, {
		&"map": load(GLOBE_MAP), &"coast_range": COAST_RANGE, &"radius": r,
		&"sea_depth": u.story_map_sea_depth, &"relief": u.story_map_relief, &"ice_lat": u.story_map_ice_lat,
		&"grass": u.story_map_land_color, &"forest": u.story_map_land_dark, &"desert": u.story_map_desert_color,
		&"tundra": u.story_map_tundra_color, &"rock": u.story_map_rock_color, &"sand": u.story_map_sand_color,
		&"ice": u.story_map_ice_color, &"sea": u.story_map_sea_color, &"shallows": u.story_map_shallows_color,
		&"atmosphere": u.story_map_air_color, &"rim_strength": u.story_map_air_rim, &"shimmer": u.story_map_shimmer,
	})
	var outer := r * u.story_map_air_reach
	# A hair wider than the glow, so the sphere's own facets never show.
	var air := _add_sphere("Air", outer * 1.02, Vector2i(48, 24), AIR_SHADER, {
		&"radius": r, &"outer": outer, &"glow": u.story_map_air_color, &"strength": u.story_map_air_glow,
	})
	# Before the labels and their plates, or it would light them up.
	air.render_priority = Material.RENDER_PRIORITY_MIN
	_add_sphere("Sky", u.story_map_sky_radius, Vector2i(32, 16), STARS_SHADER, {
		&"sky": u.story_map_sky_color, &"nebula": u.story_map_nebula_color, &"star": u.story_map_star_color,
	})


func _add_sphere(node_name_: String, radius: float, cells: Vector2i, shader: Shader,
		params: Dictionary) -> ShaderMaterial:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = maxi(cells.x, 8)
	mesh.rings = maxi(cells.y - 1, 3)
	var m := ShaderMaterial.new()
	m.shader = shader
	for key: StringName in params:
		m.set_shader_parameter(key, params[key])
	var mi := MeshInstance3D.new()
	mi.name = node_name_
	mi.mesh = mesh
	mi.material_override = m
	_world.add_child(mi)
	return m


static func kind_color(kind: StoryMapNode.Kind) -> Color:
	var u := UiTheme.tuning()
	match kind:
		StoryMapNode.Kind.STAGE:
			return u.color_ember
		StoryMapNode.Kind.SHOP:
			return u.color_jade
		StoryMapNode.Kind.GIVE:
			return u.color_gold_light
		StoryMapNode.Kind.HQ:
			return u.color_gold
	return u.color_text_dim


## Short name of node `i`: "Great Wall" for a fight (its arena), else its
## place ("Shopping Terceirão"); the HQ by its place name.
static func node_name(map: StoryMap, i: int) -> String:
	var n := map.node(i) if map != null else null
	if n == null:
		return ""
	if n.kind == StoryMapNode.Kind.HQ and n.place_name != "":
		return n.place_name
	if n.is_fight():
		return ArenaCatalog.display_name(n.arena_id)
	return n.place_name


## Label of node `i` on the globe: a fight's arena over its place.
static func node_label(map: StoryMap, i: int) -> String:
	var n := map.node(i) if map != null else null
	if n == null:
		return ""
	var name := node_name(map, i)
	if n.kind == StoryMapNode.Kind.STAGE and n.place_name != "" and n.place_name != name:
		return "%s\n%s" % [name, n.place_name]
	return name


func _build_node(i: int) -> void:
	var u := UiTheme.tuning()
	var n := _map.node(i)
	var dir := node_dir(i)
	var root := Node3D.new()
	root.name = "Node%d" % i
	# Facing south, toward the camera.
	root.transform = Transform3D(surface_basis(dir, -north_at(dir)), dir * _radius())
	_world.add_child(root)
	var plinth := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = u.story_map_node_radius
	cyl.bottom_radius = u.story_map_node_radius * 1.15
	cyl.height = u.story_map_node_height * 2.0
	cyl.radial_segments = 6
	cyl.rings = 1
	plinth.mesh = cyl
	plinth.material_override = _flat(kind_color(n.kind).darkened(0.35))
	if n.is_fight():
		var stretch := u.story_map_face_off_plinth
		plinth.scale = Vector3(stretch.x, stretch.y, 1.0)
	root.add_child(plinth)  # half sunk into the globe
	var top := u.story_map_node_height
	var mark := _landmark(n.kind)
	mark.position.y = top
	if n.kind == StoryMapNode.Kind.HQ:
		# The mountain rises off the plinth, north of the face-off.
		mark.position = Vector3(0.0, -top, u.story_map_node_radius * 2.4)
	elif n.is_fight():
		# Behind the two fighters (local +z = north, away from the camera).
		mark.position.z = u.story_map_node_radius * 0.75
	else:
		# At the back of the plinth, the front left to the miniature.
		mark.position.z = u.story_map_node_radius * 0.6
		mark.position.x = -u.story_map_node_radius * 0.45
	root.add_child(mark)
	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	var torus := TorusMesh.new()
	torus.inner_radius = u.story_map_node_radius * 1.2
	torus.outer_radius = u.story_map_node_radius * 1.4
	torus.rings = 6
	torus.ring_segments = 12
	ring.mesh = torus
	ring.material_override = _flat(u.color_focus, true)
	ring.position.y = top
	ring.visible = false
	root.add_child(ring)
	_rings[i] = ring
	var label := Label3D.new()
	label.name = "Label"
	label.text = node_label(_map, i)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font = UiTheme.tight_bold_font()
	label.font_size = u.story_map_label_font
	label.no_depth_test = true  # _place_labels hides those past the horizon
	label.pixel_size = u.story_map_label_pixel
	label.outline_size = u.story_map_label_font / 6
	label.modulate = kind_color(n.kind).lightened(0.3)
	label.outline_modulate = u.color_outline
	label.position.y = u.story_map_label_height
	var extent := label.font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_CENTER, -1,
			label.font_size) + u.story_map_label_pad * 2.0 * u.story_map_label_font
	label.set_meta(&"extent", extent)
	root.add_child(label)
	_labels[i] = label
	var plate := MeshInstance3D.new()
	plate.name = "Plate"
	var quad := QuadMesh.new()
	quad.size = extent * label.pixel_size
	plate.mesh = quad
	var m := _flat(u.story_map_label_plate, true)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.no_depth_test = true
	m.render_priority = label.outline_render_priority - 1
	plate.material_override = m
	label.add_child(plate)
	_plates[i] = plate


## A low-poly landmark per node kind, sized to the plinth.
func _landmark(kind: StoryMapNode.Kind) -> Node3D:
	var u := UiTheme.tuning()
	var s := u.story_map_node_radius
	var root := Node3D.new()
	match kind:
		StoryMapNode.Kind.STAGE:
			root.add_child(_prism(0.3 * s, 0.22 * s, 1.5 * s, 4, u.color_ember))
		StoryMapNode.Kind.HQ:
			# The clan's gold mountain.
			root.add_child(_prism(0.0, 1.6 * s, 2.0 * s, 5, u.color_gold))
		StoryMapNode.Kind.SHOP:
			var hut := _box(Vector3(0.9, 0.6, 0.7) * s, u.color_jade_dark)
			hut.position.y = 0.3 * s
			root.add_child(hut)
			var roof := _prism(0.0, 0.75 * s, 0.5 * s, 4, u.color_jade)
			roof.position.y += 0.6 * s
			root.add_child(roof)
		StoryMapNode.Kind.GIVE:
			for x: float in [-0.4, 0.4]:
				var post := _box(Vector3(0.12, 1.0, 0.12) * s, u.color_ember.darkened(0.3))
				post.position = Vector3(x * s, 0.5 * s, 0)
				root.add_child(post)
			var beam := _box(Vector3(1.15, 0.12, 0.18) * s, u.color_ember.darkened(0.3))
			beam.position.y = 1.0 * s
			root.add_child(beam)
		StoryMapNode.Kind.START:
			var pole := _box(Vector3(0.07, 1.4, 0.07) * s, u.color_text_dim)
			pole.position.y = 0.7 * s
			root.add_child(pole)
			var flag := _box(Vector3(0.5, 0.3, 0.04) * s, u.color_jade)
			flag.position = Vector3(0.25 * s, 1.25 * s, 0)
			root.add_child(flag)
	return root


func _prism(top_r: float, bottom_r: float, height: float, sides: int, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = top_r
	c.bottom_radius = bottom_r
	c.height = height
	c.radial_segments = sides
	c.rings = 1
	mi.mesh = c
	mi.material_override = _flat(col)
	mi.position.y = height * 0.5
	return mi


func _box(size3: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size3
	mi.mesh = b
	mi.material_override = _flat(col)
	return mi


## Each edge: dots along its great-circle arc, between the plinths.
func _build_segments() -> void:
	var u := UiTheme.tuning()
	var dot_mesh := BoxMesh.new()
	dot_mesh.size = Vector3.ONE * u.story_map_path_dot
	var r := _radius() + u.story_map_path_dot * 0.3
	for i in _map.size():
		for j in _map.next_of(i):
			var a := node_dir(i)
			var b := node_dir(j)
			var arc := a.angle_to(b) * r
			var skip := u.story_map_node_radius * 1.3  # off the plinths
			var dots: Array[Transform3D] = []
			var d := skip
			while d < arc - skip:
				var p := a.slerp(b, d / arc).normalized()
				dots.append(Transform3D(surface_basis(p, b - p * p.dot(b)), p * r))
				d += u.story_map_path_spacing
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = dot_mesh
			mm.instance_count = dots.size()
			for k in dots.size():
				mm.set_instance_transform(k, dots[k])
			var mi := MultiMeshInstance3D.new()
			mi.name = "Path%d_%d" % [i, j]
			mi.multimesh = mm
			_world.add_child(mi)
			_segments[Vector2i(i, j)] = mi


func _build_miniature() -> void:
	_anchor = Node3D.new()
	_anchor.name = "Miniature"
	_world.add_child(_anchor)
	_dir = stand_dir(_run.node)
	# Facing the general still to beat, else along the path ahead (or south,
	# at the camera, at the end).
	var nx := _map.next_of(_run.node)
	if has_rival(_run.node):
		_facing = stand_dir(_run.node, true) - _dir
	else:
		_facing = node_dir(nx[0]) - _dir if not nx.is_empty() else -north_at(_dir)
	_place_anchor()
	var p: Dictionary = _run.players[0] if not _run.players.is_empty() else {}
	var def := CharacterRegistry.load_def(StringName(p.get("character", &"")))
	if def == null:
		return
	_visual = FighterVisual.new()
	_visual.name = "Fighter"
	_visual.preview_def = def
	_visual.preview_live = true
	_visual.preview_tint = StoryRun.color_of(p)
	_visual.own_floor = true
	_anchor.add_child(_visual)


## A dark silhouette of each general the run can fight next (the fight it
## stands on, or the fights its exits lead to), facing the side of the node
## the miniature takes.
func _refresh_silhouettes() -> void:
	var want := {}
	for i in _map.size():
		if has_rival(i):
			want[i] = true
	for i: int in _silhouettes.keys():
		if not want.has(i):
			(_silhouettes[i] as Node).get_parent().queue_free()
			_silhouettes.erase(i)
	var u := UiTheme.tuning()
	for i: int in want:
		if _silhouettes.has(i):
			continue
		var def := CharacterRegistry.load_def(_run.node_general(i))
		if def == null:
			continue
		var dir := stand_dir(i, true)
		var holder := Node3D.new()
		holder.name = "General%d" % i
		holder.transform = Transform3D(surface_basis(dir, stand_dir(i) - dir).scaled(
				Vector3.ONE * u.story_map_miniature_scale), dir * (_radius() + u.story_map_node_height))
		_world.add_child(holder)
		var v := FighterVisual.new()
		v.name = "Silhouette"
		v.preview_def = def
		v.preview_live = true
		v.preview_tint = u.story_map_silhouette
		v.own_floor = true
		holder.add_child(v)
		_silhouettes[i] = v


static func _flat(col: Color, unshaded := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 1.0
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m
