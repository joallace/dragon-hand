class_name BoonDemo
extends SubViewportContainer
## A looping little fight that shows what a power does: the player's fighter
## with the move `ref` equipped uses it on a sparring partner, effects and
## all, again and again (StoryBoonPanel's cards). A private MatchDirector of
## its own, stepped from here: no match, no sound, no input. celebrate()
## ends the loop: the fighter alone, charging up in its aura.
##
## The set-up comes from the move's own data: how far away it starts (its
## leap or lunge), and for a counter the partner throws the first punch.
## PassiveDemo sets up the shop's passives the same way.

## The partner's and the fighter's slots.
const ME := 0
const PARTNER := 1
const PARTNER_CHARACTER := &"brawler"


## Nobody at the controls, except that `held` buttons stay down and `dodge`
## is flicked once.
class Hands:
	extends InputSource

	var held := 0
	var dodge := InputFrame.Dodge.NONE

	func _sample(_tick: int) -> InputFrame:
		var f := InputFrame.new()
		f.held = held
		f.dodge = dodge
		dodge = InputFrame.Dodge.NONE
		return f


var ref := ""
var role := &""
var move: MoveData
var director: MatchDirector
## Loops finished, and whether the move ran / touched the partner in any of
## them (tests).
var loops := 0
var performed := false
var connected := false

var _character := &""
## Palette index of the player's colour (-1 = the character's own).
var _color := -1
var _viewport: SubViewport
var _camera: Camera3D
var _hub: MatchEventHub
var _vfx: VfxManager
var _hands := Hands.new()
## The sim as each loop starts.
var _start: Dictionary = {}
var _frame := 0
## The move ran in this loop.
var _ran := false
## Frame the move was over (-1: not yet).
var _over := -1
var _celebrating := false
## The camera's smoothed aim (x, y, z) and distance.
var _aim := Vector3.ZERO
var _distance := 0.0


static func create(character: StringName, p_ref: String, color_index := -1) -> BoonDemo:
	var d := BoonDemo.new()
	d.name = "Demo"
	d.ref = p_ref
	d.role = StoryBuild.role_of(p_ref)
	d.move = StoryBuild.resolve_move(p_ref)
	d._character = character
	d._color = color_index
	return d


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport = SubViewport.new()
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_viewport)
	_build_world()
	_build_fight()
	Settings.video_applied.connect(_apply_pixel_look)
	get_viewport().size_changed.connect(_apply_pixel_look)
	_apply_pixel_look()


func _apply_pixel_look() -> void:
	UiTheme.sync_settings()
	UiTheme.configure_preview(self)


func fighter() -> Fighter:
	return director.fighter_for_slot(ME)


func partner() -> Fighter:
	return director.fighter_for_slot(PARTNER)


## How far apart (m) they start for `m`: where its leap or lunge lands.
static func gap_for(m: MoveData) -> float:
	var u := UiTheme.tuning()
	if m.leap_range > 0.0:
		return m.leap_range * u.boon_demo_leap_share
	if m.spawn_kind != &"":
		return u.boon_demo_spawn_gap
	var lunge := m.lunge_speed * m.lunge_frames / float(Engine.physics_ticks_per_second)
	return minf(u.boon_demo_gap + lunge * u.boon_demo_lunge_share, u.boon_demo_max_gap)


## The loop stops: the fighter alone, powering up toward the camera.
func celebrate() -> void:
	_celebrating = true
	_rewind()
	partner().visible = false
	fighter().ki = 0.0
	_hands.held = InputFrame.Btn.CHARGE
	modulate.a = 1.0


func _build_world() -> void:
	var u := UiTheme.tuning()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = u.lineup_ambient
	env.ambient_light_energy = u.lineup_ambient_energy
	var we := WorldEnvironment.new()
	we.environment = env
	_viewport.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(u.lineup_light_angles.x, u.boon_demo_camera_yaw_deg + u.lineup_light_angles.y, 0)
	sun.light_energy = u.lineup_light_energy
	_viewport.add_child(sun)
	# A round lacquer floor with a gold rim.
	for ring: Array in [[u.boon_demo_floor_radius, u.color_gold.darkened(u.boon_demo_floor_rim_darken), -0.02],
			[u.boon_demo_floor_radius - u.boon_demo_floor_rim, u.color_panel_raised, 0.0]]:
		var disc := CylinderMesh.new()
		disc.top_radius = ring[0]
		disc.bottom_radius = ring[0]
		disc.height = 0.1
		var mat := StandardMaterial3D.new()
		mat.albedo_color = ring[1]
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var mi := MeshInstance3D.new()
		mi.mesh = disc
		mi.material_override = mat
		mi.position.y = -0.05 + float(ring[2])
		_viewport.add_child(mi)
	_camera = Camera3D.new()
	_camera.fov = u.boon_demo_fov
	_camera.current = true
	_viewport.add_child(_camera)


func _build_fight() -> void:
	_hub = MatchEventHub.new()
	add_child(_hub)
	director = MatchDirector.new()
	director.auto_step = false
	director.source_factory = func(_p: PlayerSlotConfig) -> InputSource: return _hands
	_viewport.add_child(director)
	_hub.bind_director(director)
	_vfx = VfxManager.new()
	_viewport.add_child(_vfx)
	_vfx.setup(_hub)
	director.setup(_config())
	_bring_partner()
	_stand()
	director.step()
	_start = director.save_state().duplicate(true)
	_vfx.clear()
	_place_camera(1.0)


## The fight's set-up: the player's fighter with what is on show.
func _config() -> MatchConfig:
	var b := StoryBuild.empty()
	b["loadout"] = {String(role): ref}
	return _config_with(MatchConfig.Mode.LOCAL_VERSUS, b)


func _config_with(mode: MatchConfig.Mode, build: Dictionary) -> MatchConfig:
	var cfg := MatchConfig.from_defaults(mode)
	cfg.round_time_seconds = 0
	var ps := PlayerSlotConfig.new()
	ps.slot = ME
	ps.character_id = _character
	ps.color_index = _color
	cfg.players.append(ps)
	cfg.story = StoryStageConfig.new()
	cfg.story.builds.append({"slot": ME, "health_permille": StoryRun.FULL_PERMILLE,
			"build": StoryBuild.normalized(build), "purse_slot": ME})
	return cfg


## The sparring partner in, nobody playing it, and the fight on.
func _bring_partner() -> void:
	# Not in the config, so it wears the clan's colour.
	director.spawn_fighter(PARTNER, PARTNER_CHARACTER, 0, 1)
	director.sources[director.fighters.find(partner())] = InputSource.new()
	while director.phase != MatchDirector.Phase.FIGHT:
		director.step()


## Everyone in place for the loop's first frame.
func _stand() -> void:
	_stand_apart(gap_for(move))
	fighter().ki = fighter().ki_max()


func _stand_apart(gap: float) -> void:
	fighter().reset_for_round(Transform3D(Basis.IDENTITY, Vector3(0, 0, gap * 0.5)))
	partner().reset_for_round(Transform3D(DetMath.looking_at(Vector3.BACK), Vector3(0, 0, -gap * 0.5)))


## Back to the loop's first frame.
func _rewind() -> void:
	_hub.reset()  # its ticks come round again
	director.load_state(_start.duplicate(true))
	_vfx.clear()
	_frame = 0
	_ran = false
	_over = -1
	for f in director.fighters:
		SmoothedVisual.of(f).snap()


func _physics_process(_delta: float) -> void:
	step()


## One 60 Hz frame of the demo.
func step() -> void:
	director.step()
	_frame += 1
	if _celebrating:
		return
	var u := UiTheme.tuning()
	_act(u.boon_demo_wait_frames)
	_watch()
	if _over < 0 and _ran and _frame > u.boon_demo_wait_frames + 1 \
			and fighter().state == Fighter.State.IDLE and director.entities.is_empty():
		_over = _frame
	var last := (_over + u.boon_demo_hold_frames) if _over >= 0 else u.boon_demo_max_frames
	last = mini(last, u.boon_demo_max_frames)
	# The cut back to the start hides in a short fade.
	var fade := float(u.boon_demo_fade_frames)
	modulate.a = clampf(minf(_frame / fade, (last - _frame) / fade), 0.0, 1.0)
	if _frame >= last:
		loops += 1
		_rewind()


## Did what is on show happen (`_ran`, `performed`), did it touch the partner.
func _watch() -> void:
	var me := fighter()
	if me.current_move() != null and me.current_move().id == move.id:
		_ran = true
		performed = true
	if partner().health < partner().tuning.max_health or partner().current_state_name() == &"thrown":
		connected = true


## Who does what at frame `at`: the move, or the punch it answers.
func _act(at: int) -> void:
	if role != &"counter":
		if _frame == at:
			fighter()._start_move_id(move.id)
		return
	var jab := partner().def.move(partner().def.light_string[0])
	if _frame == at:
		partner()._start_move_id(jab.id)
	elif _frame == at + jab.startup - 1:  # the punch lands in the stance's opening frames
		fighter()._enter(Fighter.State.COUNTER)


func _process(delta: float) -> void:
	_place_camera(1.0 - exp(-UiTheme.tuning().boon_demo_camera_follow * delta))


## From the side, both of them in the frame (up to boon_demo_view_gap apart);
## celebrating, the front of the fighter alone. `k`: how far to catch up.
func _place_camera(k: float) -> void:
	var u := UiTheme.tuning()
	var me := fighter().global_position
	var to := (partner().global_position - me).limit_length(u.boon_demo_view_gap)
	var tall := u.boon_demo_view_height * fighter().def.body_scale.y
	var yaw := u.boon_demo_camera_yaw_deg
	var aim := me + to * 0.5
	var wide := to.length() * absf(sin(deg_to_rad(yaw))) + u.boon_demo_view_margin
	if _celebrating:
		yaw = 180.0
		aim = me
		wide = u.boon_demo_view_margin
	aim.y = me.y * 0.5 + tall * 0.5
	var aspect := size.x / size.y if size.y > 0.0 else 1.0
	var reach := maxf(tall, wide / aspect) * 0.5 / tan(deg_to_rad(_camera.fov) * 0.5)
	_aim = _aim.lerp(aim, k)
	_distance = lerpf(_distance, reach, k)
	var out := Basis.from_euler(Vector3(deg_to_rad(-u.boon_demo_camera_pitch_deg), deg_to_rad(yaw), 0)) * Vector3.BACK
	_camera.position = _aim + out * _distance
	_camera.look_at(_aim)
