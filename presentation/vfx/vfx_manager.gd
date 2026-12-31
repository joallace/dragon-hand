class_name VfxManager
extends Node3D
## Spawns short-lived, visual-only effects in the shared world in response to
## fighter events (via MatchEventHub). No gameplay state is touched. The ki
## charge aura (KiAura), ki blasts (KiBlastVisual) and beams (BeamVisual)
## draw themselves; this adds the bursts around them.
##
## Effects are pooled meshes on two shared effect shaders, picked and
## animated through the uniforms of each mesh's own material (kept with
## the pooled mesh, one per shader it has drawn): 3D bursts (FxMaterials.Fx.BURST:
## cel-banded flash spheres and debris chunks that dissolve) and sprites
## (FxMaterials.Fx.SPRITE: rings lying flat in the world, dust puffs, zip
## streaks, glints). So an effect builds no node, material or tween (on the
## web build creating those cost ~2 ms per heavy hit) and compiles no shader:
## a finished one is hidden and goes back to the pool, which is prefilled at
## setup and grows on demand. _process moves, scales and ages them.
##
## Everything is depth tested; hit bursts are pulled Tuning.vfx.hit_pull
## toward the camera (fx_pull) so the victim's body doesn't swallow them,
## while a fighter standing in front (your own, with the camera behind you)
## still covers them.
##
## Handled events: &"hit" {position, heavy, blocked, attacker_slot},
## &"perfect_dodge", &"dodge", &"dodge_land" (backflip touchdown: dodge dust),
## &"land" (body only: fall dust), &"teleport" / &"vanish" / &"reappear"
## {position}, &"guard_break", &"ko", &"ultimate_start", &"push_off",
## &"counter_guard", &"throw", &"throw_break", &"ground_bounce",
## &"taunt_done", &"ki_blast", &"beam", &"ki_swallow" / &"ki_clash" (a ki
## move swallowed or cancelled another: spark in the winner's colour). Blocked hits are tinted by
## guard_result (ki guard). Co-op: &"entry" (enemy appears), &"downed",
## &"revived", &"lock_broken".

const Shape := FxMaterials.Shape
const Facing := FxMaterials.Facing
## Meta on an afterimage ghost node (clear() frees them).
const AFTERIMAGE_META := &"afterimage"

## How a pooled effect's 2D size maps onto its mesh's scale.
enum ScaleMode {
	QUAD,   ## sprite quad: (x, y, 1)
	ROUND,  ## sphere: (x, x, x)
	CHUNK,  ## debris box along its local -Z: (x, x, y)
	RING,   ## torus, squashed: (x, x * Tuning.vfx.ring_squash, x)
}

## One pooled effect mesh and its animation (Tween.interpolate_value curves).
class Fx:
	var mi: MeshInstance3D
	## This mesh's own material per effect shader it has drawn with
	## (FxMaterials.Fx -> ShaderMaterial), reused every time it comes back.
	var mats: Dictionary = {}
	var scale_mode := ScaleMode.QUAD
	var t := 0.0
	var duration := 1.0
	var pos_from := Vector3.ZERO
	var pos_to := Vector3.ZERO
	var pos_trans := Tween.TRANS_LINEAR
	var pos_ease := Tween.EASE_IN_OUT
	## Falling on top of that (m/s2).
	var fall := 0.0
	## Quad size (m): x = width, y = height (length along fx_dir for AXIS).
	var size_from := Vector2.ONE
	var size_to := Vector2.ONE
	var size_trans := Tween.TRANS_LINEAR
	var size_ease := Tween.EASE_IN_OUT
	var color := Color.WHITE
	## Fraction of the life after which alpha fades out linearly (1 = never).
	var fade_from := 0.75

var hub: MatchEventHub
var _active: Array[Fx] = []
var _free: Array[Fx] = []
## Seconds of _process so far, and when each victim last got a hit burst.
var _clock := 0.0
var _last_hit: Dictionary = {}  # victim instance id -> _clock
var _ball: SphereMesh
var _chunk: BoxMesh
var _torus: TorusMesh


func _init() -> void:
	name = "Vfx"


func setup(p_hub: MatchEventHub) -> void:
	hub = p_hub
	hub.fighter_event.connect(_on_fighter_event)
	if hub.director != null and not hub.director.entity_removed.is_connected(_on_entity_removed):
		hub.director.entity_removed.connect(_on_entity_removed)
	var v := Tuning.vfx
	_ball = SphereMesh.new()
	_ball.radius = 0.5
	_ball.height = 1.0
	_ball.radial_segments = 16
	_ball.rings = 8
	_chunk = BoxMesh.new()
	_torus = TorusMesh.new()
	_torus.inner_radius = 0.45
	_torus.outer_radius = 0.5
	_torus.rings = 32
	_torus.ring_segments = 6
	for i in v.fx_pool_prefill:
		_free.append(_new_fx())
	FxMaterials.warm_up(self)


func _process(delta: float) -> void:
	_clock += delta
	var i := 0
	while i < _active.size():
		var fx := _active[i]
		fx.t = minf(fx.t + delta, fx.duration)
		_apply(fx)
		if fx.t >= fx.duration:
			_release(fx)
			_active[i] = _active[_active.size() - 1]
			_active.pop_back()
		else:
			i += 1


## A ki blast or beam left the sim (hit, blocked, clashed, expired, round
## reset, rollback drop): take its visual over so it dissipates where it was
## drawn instead of vanishing with the entity. Not while a rollback rewinds
## (hub.is_rewinding): load_state drops projectiles the resim spawns again,
## and a resim removal usually repeats one already shown (one that only the
## resim finds, a mispredicted hit, still vanishes). The RollbackDriver's
## resync jump-ahead load (no rollback_to) does fade what it drops.
func _on_entity_removed(e: SimEntity) -> void:
	if not (e is KiBlast or e is Beam):
		return
	if hub.is_rewinding():
		return
	var smoothed := SmoothedVisual.of(e)
	if smoothed == null or not smoothed.is_inside_tree():
		return
	for c in smoothed.get_children():
		if c is KiBlastVisual or c is BeamVisual:
			c.reparent(self, true)
			c.call(&"dissipate")


## The match restarts in place: every effect playing stops (pooled meshes go
## back to the pool), and what isn't pooled (afterimages, blasts and beams
## dissipating) goes. The material warm-up holder stays.
func clear() -> void:
	for fx in _active:
		_release(fx)
	_active.clear()
	for c in get_children():
		if c is KiBlastVisual or c is BeamVisual or c.has_meta(AFTERIMAGE_META):
			remove_child(c)
			c.queue_free()
	_last_hit.clear()


## Effects currently playing (tests).
func active_count() -> int:
	return _active.size()


func _on_fighter_event(f: Fighter, kind: StringName, data: Dictionary) -> void:
	var v := Tuning.vfx
	var up := Vector3.UP * v.fallback_hit_height
	match kind:
		&"hit":
			var victim := hub.hit_victim(f, data)
			var pos := hub.event_position(victim, data, v.fallback_hit_height)
			var now := _clock
			var repeat := now - float(_last_hit.get(victim.get_instance_id(), -INF)) < v.hit_repeat_window
			_last_hit[victim.get_instance_id()] = now
			if repeat:
				var c := v.heavy_hit_color if data.get("heavy", false) else v.hit_color
				if _hit_fx(f, data) != &"":
					c = _own_hit_color(f, data)
				if data.get("blocked", false):
					c = v.blocked_color
				hit_spark(pos, c, v.hit_flash_size * v.hit_repeat_scale, v.hit_duration, v.spark_count_light / 2)
			elif data.get("blocked", false):
				var ki_guard: bool = data.get("guard_result", -1) == MoveData.GuardResult.KI_GUARD
				hit_spark(pos, v.ki_guard_color if ki_guard else v.blocked_color, v.hit_flash_size, v.hit_duration,
						v.spark_count_light)
			elif _hit_fx(f, data) == &"shock":
				shock_hit(pos, _own_hit_color(f, data), data.get("heavy", false))
			elif _hit_fx(f, data) == &"star":
				star_hit(pos, _own_hit_color(f, data), data.get("heavy", false))
			elif _hit_fx(f, data) == &"slash":
				slash_hit(pos, f.global_basis.x, _own_hit_color(f, data), data.get("heavy", false))
			elif data.get("heavy", false):
				hit_spark(pos, v.heavy_hit_color, v.heavy_flash_size, v.heavy_duration, v.spark_count_heavy, true)
			else:
				hit_spark(pos, v.hit_color, v.hit_flash_size, v.hit_duration, v.spark_count_light)
		&"perfect_dodge":
			afterimage(f, hub.last_position(f))
			glint(hub.last_position(f) + up, v.afterimage_color, v.teleport_flash_size, v.afterimage_duration)
		&"dodge":
			if not f.is_airborne() and data.get("kind", &"") != &"air_tech":
				dust(f.global_position, v.dodge_dust_count, v.dodge_dust_size, v.dodge_dust_size)
		&"dodge_land":
			dust(hub.event_position(f, data, 0.0), v.dodge_dust_count, v.dodge_dust_size, v.dodge_dust_size)
		&"land":
			if data.get("body", false):
				var feet := hub.event_position(f, data, 0.0)
				fall_dust(Vector3(feet.x, 0.0, feet.z), -f.global_basis.z,
						f.def.body_scale if f.def != null else Vector3.ONE)
		&"teleport", &"vanish", &"reappear":
			var p := hub.event_position(f, data, 0.0) + Vector3.UP
			zip(p, v.teleport_color, v.teleport_flash_size, v.teleport_duration)
			if kind == &"vanish" or data.get("hijack", false):
				ring(p, v.teleport_color, v.vanish_ring_size, v.teleport_duration * 1.5)
		&"guard_break":
			var p := f.global_position + up
			hit_spark(p, v.guard_break_color, v.guard_break_size * 0.5, v.guard_break_duration, v.spark_count_heavy, true)
			ring(p, v.guard_break_color, v.guard_break_size, v.guard_break_duration)
		&"push_off":
			var p := hub.event_position(f, data, 0.0) + up
			hit_spark(p, v.push_off_color, v.push_off_size * 0.5, v.push_off_duration, v.spark_count_heavy)
			ring(p, v.push_off_color, v.push_off_size, v.push_off_duration)
		&"ki_deflect":  # slapped aside: a glint on the hand, sparks
			var p := hub.event_position(f, data, 0.0)
			hit_spark(p, v.push_off_color, v.push_off_size * 0.4, v.push_off_duration, v.spark_count_light)
			glint(p, v.push_off_color, v.counter_size, v.counter_duration)
		&"counter_guard":
			var p := hub.event_position(f, data, 0.0) + up
			glint(p, v.counter_color, v.counter_size, v.counter_duration)
			ring(p, v.counter_color, v.counter_size * 1.5, v.counter_duration)
		&"throw":
			var p := hub.event_position(f, data, 0.0) + up
			flash(p, v.throw_color, v.throw_size, v.throw_duration, v.hit_pull)
		&"throw_break":
			var p := hub.event_position(f, data, 0.0) + up
			var thrower := _director_fighter(f, data.get("attacker_slot", -1))
			if thrower != null:
				p = p.lerp(thrower.global_position + up, 0.5)
			hit_spark(p, v.throw_break_color, v.throw_break_size * 0.5, v.throw_break_duration, v.spark_count_heavy)
			ring(p, v.throw_break_color, v.throw_break_size, v.throw_break_duration)
		&"throw_reversed", &"throw_chain":
			var p := hub.event_position(f, data, 0.0) + up
			hit_spark(p, v.heavy_hit_color, v.throw_break_size * 0.55, v.throw_break_duration, v.spark_count_heavy)
			ring(p, v.heavy_hit_color, v.throw_break_size, v.throw_break_duration)
		&"hold_tick":
			var p := hub.event_position(f, data, v.fallback_hit_height)
			hit_spark(p, v.hit_color, v.hit_flash_size * 0.85, v.hit_duration, v.spark_count_light)
		&"hold_slam":
			var p := hub.event_position(f, data, 0.0)
			p.y = 0.0
			shockwave(p, v.ground_bounce_color, v.ground_bounce_size * 1.15, v.ground_bounce_duration)
			hit_spark(p + up * 0.4, v.heavy_hit_color, v.hit_flash_size * 1.1, v.hit_duration, v.spark_count_heavy)
		&"lasso_reel":  # the victim's feet leave a scuff as the belt yanks
			var victim := _director_fighter(f, data.get("target_slot", -1))
			var p := victim.global_position if victim != null else hub.event_position(f, data, 0.0)
			dust(Vector3(p.x, 0.1, p.z), 5, 0.4, 0.6)
		&"plate_hit":  # Bulwark: a plate takes the hit (metal on metal)
			var p := hub.event_position(f, data, v.fallback_hit_height)
			hit_spark(p, v.push_off_color, v.push_off_size * 0.4, v.push_off_duration, v.spark_count_light)
			sparks(p, v.gold_color, v.spark_count_light, v.push_off_duration)
		&"plate_broken":
			var p := hub.event_position(f, data, v.fallback_hit_height)
			hit_spark(p, v.guard_break_color, v.guard_break_size * 0.5, v.guard_break_duration, v.spark_count_heavy, true)
			ring(p, v.guard_break_color, v.guard_break_size, v.guard_break_duration)
			sparks(p, v.trim_color, v.spark_count_heavy, v.guard_break_duration * 1.5)
			dust(Vector3(p.x, 0.1, p.z), 5, 0.35, 0.6)
		&"plates_shed":
			var p := hub.event_position(f, data, 0.0)
			ground_ring(p, v.guard_break_color, v.ultimate_size, v.ultimate_duration)
			dust(p, 10, 0.5, 1.0, 0.9)
		&"grab_slip":
			var p := hub.event_position(f, data, 0.0) + up
			hit_spark(p, v.push_off_color, v.push_off_size * 0.35, v.push_off_duration, v.spark_count_light)
		&"shrug_cancel":
			glint(f.global_position + up, v.counter_color, v.counter_size, v.counter_duration)
		&"stomp":  # Bulwark's stomps and floor slams
			var p := hub.event_position(f, data, 0.0)
			p.y = 0.0
			var big := bool(data.get("big", false))
			shockwave(p, v.ground_bounce_color, v.ground_bounce_size * (1.6 if big else 1.1), v.ground_bounce_duration)
			dust(p, 8 if big else 5, 0.4, 0.8, 0.7)
		&"frenzy_reset":  # Rend: a perfect dodge or a knockdown put its frenzy out
			var p := hub.event_position(f, data, v.fallback_hit_height)
			sparks(p, v.frenzy_hot, v.spark_count_heavy, v.push_off_duration * 1.5)
			ring(p, v.frenzy_color, v.counter_size * 1.4, v.counter_duration)
		&"feint":  # Twitch: the slash that never came
			glint(f.global_position + up, v.frenzy_color, v.counter_size * 0.7, v.counter_duration * 0.6)
		&"dash_through":  # Cross-up / Crosswind: kicked-up dust where it set off
			var p := hub.event_position(f, data, 0.0)
			dust(Vector3(p.x, 0.1, p.z), 5, 0.3, 0.6, 0.5)
		&"ki_torn":  # Flay: ki ripped out of the victim
			var p := hub.event_position(f, data, v.fallback_hit_height)
			sparks(p, v.taunt_ki_color, v.spark_count_heavy, v.push_off_duration * 1.5)
		&"shield_block", &"ki_reflect":  # Aegis: it rings off the shield
			var p := hub.event_position(f, data, 0.0)
			if kind == &"shield_block":
				p += up
			else:
				ring(p, v.ice_color, v.push_off_size, v.push_off_duration)
				glint(p, v.ice_flare_color, v.counter_size, v.counter_duration)
			sparks(p, v.gold_color, v.spark_count_light, v.push_off_duration)
		&"shield_crack", &"shield_broken":
			var p := hub.event_position(f, data, v.fallback_hit_height)
			var broken := kind == &"shield_broken"
			hit_spark(p, v.guard_break_color, v.guard_break_size * 0.5, v.guard_break_duration, v.spark_count_heavy, true)
			sparks(p, v.gold_color, v.spark_count_heavy, v.guard_break_duration * (1.5 if broken else 1.0))
			if broken:
				ring(p, v.guard_break_color, v.guard_break_size, v.guard_break_duration)
		&"shield_dropped", &"shield_planted":
			var p := hub.event_position(f, data, 0.0)
			p.y = 0.0
			shockwave(p, v.ground_bounce_color, v.ground_bounce_size * 0.8, v.ground_bounce_duration)
			dust(p, 5, 0.35, 0.6)
		&"shield_caught":
			glint(f.global_position + up, v.ice_flare_color, v.counter_size, v.counter_duration)
		&"ward_absorb":
			var p := hub.event_position(f, data, v.fallback_hit_height)
			ring(p, v.ice_color, v.muzzle_size * 2.0, v.muzzle_duration * 1.5)
			glint(p, v.ice_flare_color, v.counter_size, v.counter_duration)
		&"judgement":
			var p := hub.event_position(f, data, 0.0) + up
			glint(p, v.ice_hot, v.counter_size * 1.5, v.counter_duration)
			ring(p, v.ice_color, v.ultimate_size, v.counter_duration * 1.5)
		&"frozen":
			var p := hub.event_position(f, data, 0.0)
			ground_ring(p, v.ice_color, v.ground_bounce_size, v.ground_bounce_duration)
			flash(p + up, v.ice_hot, v.guard_break_size * 0.6, v.push_off_duration, v.hit_pull)
		&"thaw", &"ice_shatter":
			var p := hub.event_position(f, data, 0.0) + up
			sparks(p, v.ice_hot, v.spark_count_heavy, v.guard_break_duration * 1.5)
			sparks(p, v.ice_color, v.spark_count_heavy, v.guard_break_duration)
		&"veil", &"blink", &"cloak_drag":  # Phantom: gone in a swirl of cloak
			var p := hub.event_position(f, data, 0.0)
			zip(p + Vector3.UP, v.veil_color, v.teleport_flash_size, v.teleport_duration)
			dust(p, 5, 0.3, 0.6, 0.5)
			if kind == &"veil":
				ring(p + Vector3.UP, v.veil_color, v.vanish_ring_size, v.teleport_duration * 1.5)
		&"illusion_pop":
			var p := hub.event_position(f, data, 0.0)
			sparks(p + up, v.veil_color, v.spark_count_heavy, v.push_off_duration * 1.5)
			ring(p + up, v.veil_color, v.vanish_ring_size, v.teleport_duration * 1.5)
			dust(p, 6, 0.35, 0.7, 0.6)
		&"illusion_fade":
			dust(hub.event_position(f, data, 0.0), 5, 0.3, 0.6, 0.4)
		&"leap_target":  # Fortress fall: its shadow grows where it will land
			var p := hub.event_position(f, data, 0.0)
			p.y = 0.0
			var secs := float(data.get("frames", 40)) / Tuning.match_rules.tick_rate
			ground_ring(p, v.ultimate_color, v.ultimate_size, secs)
		&"ground_bounce":
			var p := hub.event_position(f, data, 0.0)
			p.y = 0.0
			shockwave(p, v.ground_bounce_color, v.ground_bounce_size, v.ground_bounce_duration)
		&"taunt_done":
			glint(f.global_position + up, v.taunt_ki_color, v.taunt_ki_size, v.taunt_ki_duration)
			ground_ring(f.global_position, v.taunt_ki_color, v.taunt_ki_size * 1.5, v.taunt_ki_duration)
		&"ko":
			var p := f.global_position + up
			hit_spark(p, v.ko_color, v.ko_size * 0.5, v.ko_duration, v.spark_count_heavy, true)
			shockwave(Vector3(f.global_position.x, 0.0, f.global_position.z), v.ground_bounce_color,
					v.ko_size, v.ko_duration)
		&"ultimate_start":
			var p := f.global_position + up
			ring(p, v.ultimate_color, v.ultimate_size, v.ultimate_duration)
			flash(p, v.ultimate_color, v.ultimate_size * 0.5, v.ultimate_duration * 0.6)
			ground_ring(f.global_position, v.ultimate_color, v.ultimate_size * 1.2, v.ultimate_duration)
		&"clap":  # Thunderclap: rings as wide as its reach, at the feet and the palms
			var p := hub.event_position(f, data, 0.0)
			var across := float(data.get("radius", 1.0)) * 2.0
			shockwave(Vector3(p.x, 0.0, p.z), own_hit_color(f, true), across, v.ground_bounce_duration)
			ring(p + up, own_hit_color(f, false), across, v.heavy_duration)
		&"flame_burst":
			var p := hub.event_position(f, data, 0.0)
			var r := float(data.get("radius", 2.3)) * 2.0
			var c := FxMaterials.fire_color(f.tint())
			ground_ring(p, c, r, 0.35)
			ring(p + up, v.fire_hot, r * 0.85, 0.3)
			flash(p + up, v.fire_hot, r * 0.45, 0.2)
		&"vent_start":
			var p := hub.event_position(f, data, 0.0) + Vector3.UP * 1.3
			dust(p, 8, 0.45, 0.9)
		&"blade_stuck":  # Emperor: the missed greatsword buried in the floor
			var p := hub.event_position(f, data, 0.0)
			p.y = 0.0
			shockwave(p, v.ground_bounce_color, v.ground_bounce_size, v.ground_bounce_duration)
			dust(p, 6, 0.4, 0.8, 0.7)
		&"blade_planted":  # Emperor: his greatsword driven into the floor for good
			var p := hub.event_position(f, data, 0.0)
			p.y = 0.0
			flash(p, v.fire_hot, v.blade_plant_size * 0.35, 0.16)
			shockwave(p, v.ground_bounce_color, v.blade_plant_size, v.ground_bounce_duration * 1.6)
			ground_ring(p, v.hoard_color, v.blade_plant_size * 0.6, v.ground_bounce_duration * 1.2)
			toss(p, v.blade_chip_color, v.blade_plant_chips, v.hoard_coin_size * 0.6, v.hoard_coin_speed * 0.5)
			dust(p, 10, 0.6, 1.2, 1.4)
		&"fire_wave":
			fire_wave(hub.event_position(f, data, 0.0))
		&"hoard_leap":
			var p := hub.event_position(f, data, 0.0)
			shockwave(p, v.ground_bounce_color, v.ground_bounce_size * 1.8, v.ground_bounce_duration * 1.3)
			dust(p, 12, 0.7, 1.3, 1.6)
		&"hoard_dive":
			var p := _gold_spot(f)
			flash(p, v.hoard_color, v.hoard_glow_size * 0.5, 0.25)
			toss(p, v.hoard_color, v.hoard_coins_dive, v.hoard_coin_size, v.hoard_coin_speed * 0.8)
		&"hoard_rumble":  # a glow under the gold, swelling until it erupts
			var p := _gold_spot(f)
			var until := (Tuning.boss.golden_burst_frame - Tuning.boss.golden_rumble_frame) / float(Tuning.match_rules.tick_rate)
			var glow := burst(_ball, ScaleMode.ROUND, v.fire_hot, p, Vector2.ONE * v.hoard_glow_size * 0.1,
					Vector2.ONE * v.hoard_glow_size * 1.6, until * 2.0)
			glow.size_trans = Tween.TRANS_QUAD
			glow.size_ease = Tween.EASE_IN
			glow.fade_from = 0.5  # (the eruption's own flash takes over)
			toss(p, v.hoard_color, v.hoard_coins_rumble, v.hoard_coin_size, v.hoard_coin_speed * 0.7)
		&"hoard_burst":  # Golden Emperor: out of the gold, coins flying
			var p := _gold_spot(f)
			flash(p, v.fire_hot, v.hoard_burst_size * 0.7, 0.2)
			ring(p + Vector3.UP * 2.0, v.hoard_color, v.hoard_burst_size * 1.4, v.ultimate_duration * 0.7)
			toss(p, v.hoard_color, v.hoard_coins_burst, v.hoard_coin_size * 1.3, v.hoard_coin_speed * 1.3)
		&"hoard_land":
			var p := hub.event_position(f, data, 0.0)
			flash(p, v.fire_hot, v.hoard_land_size * 0.4, 0.2)
			shockwave(p, v.hoard_color, v.hoard_land_size, v.ultimate_duration)
			ground_ring(p, v.fire_color, v.hoard_land_size * 0.65, v.ultimate_duration * 0.8)
			toss(p, v.hoard_color, v.hoard_coins_dive, v.hoard_coin_size * 0.6, v.hoard_coin_speed * 0.6)
			dust(p, 14, 0.8, 1.5, 2.2)
		&"kneel":  # his knee hits the floor
			var p := hub.event_position(f, data, 0.0)
			p.y = 0.0
			shockwave(p, v.ground_bounce_color, v.ground_bounce_size * 1.4, v.ground_bounce_duration)
			sparks(p + up, v.slip_ring_color, v.spark_count_heavy, v.guard_break_duration * 1.5)
			dust(p, 8, 0.5, 0.9, 0.8)
		&"stand_ground":  # the Emperor has had enough
			var p := hub.event_position(f, data, 0.0)
			p.y = 0.0
			shockwave(p, v.slip_ring_color, v.ground_bounce_size, v.ground_bounce_duration)
			ring(p + up, v.slip_ring_color, v.ground_bounce_size, v.heavy_duration)
		&"winded":
			dust(hub.event_position(f, data, 0.0) + up, 6, 0.4, 0.8)
		&"boss_phase_changed" when f.in_form_change():  # the final boss: down on a knee first
			dust(hub.event_position(f, data, 0.0), 8, 0.5, 0.9, 0.8)
		&"boss_phase_changed":
			var p := hub.event_position(f, data, 0.0)
			var elem := FxMaterials.element(f.def)
			var c := ki_color(f) if elem != FxMaterials.Element.KI else v.ultimate_color
			ring(p + up, c, v.ultimate_size, v.ultimate_duration)
			ground_ring(p, c, v.ultimate_size * 1.15, v.ultimate_duration)
			flash(p + up, v.ice_hot if elem == FxMaterials.Element.ICE else v.fire_hot, v.ultimate_size * 0.45, v.ultimate_duration * 0.5)
		&"ki_blast":
			var p := hub.event_position(f, data, v.fallback_hit_height)
			glint(p, ki_color(f), v.muzzle_size, v.muzzle_duration)
			ring(p, ki_color(f), v.muzzle_size, v.muzzle_duration)
		&"ki_swallow", &"ki_clash":
			var p := hub.event_position(f, data, v.fallback_hit_height)
			var c := ki_color(f)
			hit_spark(p, c, v.hit_flash_size, v.hit_duration, v.spark_count_light)
			ring(p, c, v.muzzle_size, v.muzzle_duration)
		&"beam":
			var p := f.global_position + up
			ring(p, ki_color(f), v.muzzle_size * 2.0, v.muzzle_duration * 2.0)
			ground_ring(f.global_position, ki_color(f), v.muzzle_size * 3.0, v.muzzle_duration * 2.5)
		&"entry" when not data.get("leap", false):  # a leap raises dust as it lands (StorySpectators)
			var feet := hub.event_position(f, data, 0.0)
			zip(feet + up, v.entry_color, v.entry_size, v.entry_duration)
			shockwave(Vector3(feet.x, 0.0, feet.z), v.entry_color, v.entry_size * 1.5, v.entry_duration)
		&"downed":
			var feet := hub.event_position(f, data, 0.0)
			shockwave(Vector3(feet.x, 0.0, feet.z), v.downed_color, v.downed_size, v.downed_duration)
		&"revived":
			glint(f.global_position + up, v.revive_color, v.revive_size, v.revive_duration)
			ground_ring(f.global_position, v.revive_color, v.revive_size, v.revive_duration)
		&"lock_broken":
			var p := hub.event_position(f, data, 0.0) + up
			hit_spark(p, v.lock_broken_color, v.lock_broken_size * 0.5, v.lock_broken_duration, v.spark_count_heavy)
			ring(p, v.lock_broken_color, v.lock_broken_size, v.lock_broken_duration)


# --- composed effects ----------------------------------------------------------

## Colour of `f`'s ki flashes (muzzle, beam rings, clashes): its body colour
## lightened, or its flame colour when its ki is fire (CharacterDef.ki_fx).
func ki_color(f: Fighter) -> Color:
	var elem := FxMaterials.element(f.def)
	if elem != FxMaterials.Element.KI:
		return FxMaterials.element_color(elem, f.tint())
	return f.tint().lightened(Tuning.vfx.aura_lighten)


## Impact: a cel-banded flash sphere with a white-hot core and debris chunks
## flying out; `heavy` adds a shock ring around it.
func hit_spark(pos: Vector3, color: Color, size: float, duration: float, count: int, heavy: bool = false) -> void:
	var v := Tuning.vfx
	flash(pos, Color(color, v.hit_flash_alpha), size, duration, v.hit_pull)
	flash(pos, Color(1, 1, 1, 0.95), size * v.hit_core_scale, duration * v.hit_core_life, v.hit_pull)
	sparks(pos, color, count, duration)
	if heavy:
		ring(pos, color, size * v.hit_ring_scale, duration * v.hit_ring_life)


## Hit look (CharacterDef.hit_fx) of the attacker of a &"hit" event.
func _hit_fx(f: Fighter, data: Dictionary) -> StringName:
	var a := _director_fighter(f, data.get("attacker_slot", -1))
	return a.def.hit_fx if a != null and a.def != null else &""


## Colour of `f`'s own hit look: the one it wears in this match, paler on a
## light hit.
func own_hit_color(f: Fighter, heavy: bool) -> Color:
	var v := Tuning.vfx
	return f.tint().lightened(v.own_heavy_lighten if heavy else v.own_hit_lighten)


## own_hit_color of the attacker of a &"hit" event.
func _own_hit_color(f: Fighter, data: Dictionary) -> Color:
	var a := _director_fighter(f, data.get("attacker_slot", -1))
	return own_hit_color(a if a != null else f, data.get("heavy", false))


## A &"star" hit (Sprite): a small flash and glints popping out of it.
func star_hit(pos: Vector3, c: Color, heavy: bool) -> void:
	var v := Tuning.vfx
	var secs := v.heavy_duration if heavy else v.hit_duration
	hit_spark(pos, c, (v.heavy_flash_size if heavy else v.hit_flash_size) * v.star_flash_scale, secs, 0)
	for i in v.star_count_heavy if heavy else v.star_count_light:
		var dir := Vector3(randf_range(-1, 1), randf_range(-0.4, 1), randf_range(-1, 1)).normalized()
		var fx := glint(pos, c, v.star_size, secs * v.star_life)
		fx.pos_to = pos + dir * v.star_spread
		fx.pos_trans = Tween.TRANS_CUBIC
		fx.pos_ease = Tween.EASE_OUT


## A &"slash" hit (Titan): a small flash and a long cut across the target,
## slanted at random in the plane of its shoulders (`across`).
func slash_hit(pos: Vector3, across: Vector3, c: Color, heavy: bool) -> void:
	var v := Tuning.vfx
	var secs := v.heavy_duration if heavy else v.hit_duration
	hit_spark(pos, c, (v.heavy_flash_size if heavy else v.hit_flash_size) * v.slash_flash_scale, secs, v.spark_count_light)
	var slant := deg_to_rad(randf_range(-v.slash_slant_deg, v.slash_slant_deg))
	var length := v.slash_length_heavy if heavy else v.slash_length_light
	_cut(pos, across * cos(slant) + Vector3.UP * sin(slant), c, length, secs * v.slash_life)
	if heavy:
		_cut(pos, across * -sin(slant) + Vector3.UP * cos(slant), c.lightened(0.3), length * v.slash_cross_share,
				secs * v.slash_life)


## One cut: a thin streak that opens to its full length and thins out.
func _cut(pos: Vector3, dir: Vector3, color: Color, length: float, secs: float) -> void:
	var w := Tuning.vfx.slash_width
	sprite(Shape.STREAK, color, pos, Vector2(w, length * 0.4), Vector2(w * 0.3, length), secs,
			Tuning.vfx.hit_pull, Facing.AXIS, dir)


## A &"shock" hit (Bulk): a blunt flash with little debris and, on a heavy, a
## wide flat ring that outlives it.
func shock_hit(pos: Vector3, c: Color, heavy: bool) -> void:
	var v := Tuning.vfx
	var size := (v.heavy_flash_size if heavy else v.hit_flash_size) * v.shock_flash_scale
	var secs := v.heavy_duration if heavy else v.hit_duration
	hit_spark(pos, c, size, secs, roundi((v.spark_count_heavy if heavy else v.spark_count_light) * v.shock_spark_share))
	if heavy:
		ring(pos, c, size * v.shock_ring_scale, secs * v.shock_ring_life)


## `count` debris chunks flying outward from `pos`, shrinking as they go.
func sparks(pos: Vector3, color: Color, count: int, duration: float) -> void:
	var v := Tuning.vfx
	for i in count:
		var dir := Vector3(randf_range(-1, 1), randf_range(-0.5, 1), randf_range(-1, 1)).normalized()
		var d := duration * randf_range(v.spark_life.x, v.spark_life.y)
		var fx := burst(_chunk, ScaleMode.CHUNK, color, pos, Vector2(v.spark_size, v.spark_length),
				Vector2(v.spark_size * 0.15, v.spark_length * 0.4), d, v.hit_pull, dir)
		FxMaterials.param(fx.mi, &"fx_core", v.spark_core)
		fx.pos_to = pos + dir * v.spark_speed * d
		fx.pos_trans = Tween.TRANS_CUBIC
		fx.pos_ease = Tween.EASE_OUT


## Expanding flash sphere that dissolves. `pull`: m toward the camera (fx_pull).
func flash(pos: Vector3, color: Color, size: float, duration: float, pull: float = 0.0) -> void:
	var fx := burst(_ball, ScaleMode.ROUND, color, pos, Vector2.ONE * size * 0.3, Vector2.ONE * size, duration, pull)
	fx.size_trans = Tween.TRANS_QUAD
	fx.size_ease = Tween.EASE_OUT
	fx.fade_from = 1.0


## Flat (horizontal) shock ring at `pos`, expanding: a squashed torus, so
## it keeps some thickness seen edge-on.
func ring(pos: Vector3, color: Color, size: float, duration: float) -> void:
	var fx := burst(_torus, ScaleMode.RING, color, pos, Vector2.ONE * size * 0.2, Vector2.ONE * size, duration)
	fx.size_trans = Tween.TRANS_EXPO
	fx.size_ease = Tween.EASE_OUT


## Ring lying on the floor at `feet` (y = 0 = the floor).
func ground_ring(feet: Vector3, color: Color, size: float, duration: float) -> void:
	ring(Vector3(feet.x, Tuning.vfx.ground_bounce_height, feet.z), color, size, duration)


## Ground impact: a ring on the floor and dust thrown outward.
func shockwave(feet: Vector3, color: Color, size: float, duration: float) -> void:
	var v := Tuning.vfx
	ground_ring(feet, color, size, duration)
	dust(feet, v.dust_puff_count, v.dust_puff_size.x, v.dust_puff_size.y, size * v.dust_spread)


## Where the final boss goes into the gold and comes out of it: his visual knows.
func _gold_spot(f: Fighter) -> Vector3:
	var fv := SmoothedVisual.of(f) as FighterVisual
	return fv.change_spot() if fv != null else f.global_position


## `count` chunks (coins, stone chips) thrown up from `pos` at about `speed`,
## falling back down.
func toss(pos: Vector3, color: Color, count: int, size: float, speed: float) -> void:
	var v := Tuning.vfx
	for i in count:
		var out := Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)) * 0.6
		var dir := (out + Vector3.UP * randf_range(0.5, 1.3)).normalized()
		var secs := v.hoard_coin_life * randf_range(0.6, 1.1)
		var s := size * randf_range(0.6, 1.2)
		var fx := burst(_chunk, ScaleMode.CHUNK, color.lightened(randf() * 0.35), pos + out * size * 3.0,
				Vector2(s, s * 1.2), Vector2(s, s * 1.2) * 0.7, secs, 0.0, dir)
		FxMaterials.param(fx.mi, &"fx_core", v.spark_core)
		fx.pos_to = fx.pos_from + dir * speed * randf_range(0.5, 1.15) * secs
		fx.fall = v.hoard_coin_gravity


## The wave of fire that throws everyone back: rings over the whole ring, one
## after the other, tongues of flame riding the first.
func fire_wave(feet: Vector3) -> void:
	var v := Tuning.vfx
	var d := v.fire_wave_duration
	flash(feet + Vector3.UP * 0.4, v.fire_hot, v.fire_wave_size * 0.1, d * 0.12)  # (small: he is what to look at)
	ground_ring(feet, v.fire_hot, v.fire_wave_size, d)
	ground_ring(feet, v.fire_color, v.fire_wave_size * 0.8, d * 1.2)
	ring(feet + Vector3.UP * 1.4, v.fire_color, v.fire_wave_size * 0.6, d)
	for i in v.fire_wave_tongues:
		var a := TAU * (i + randf_range(-0.3, 0.3)) / v.fire_wave_tongues
		var dir := Vector3(cos(a), 0.0, sin(a))
		var s := v.fire_wave_tongue_size * randf_range(0.7, 1.3)
		var from := feet + dir * 1.5 + Vector3.UP * s * 0.4
		var fx := sprite(Shape.PUFF, v.fire_color.lerp(v.fire_hot, randf() * 0.6), from, Vector2.ONE * s * 0.5,
				Vector2(s, s * 1.4), d * randf_range(0.8, 1.2))
		fx.pos_to = from + dir * v.fire_wave_size * 0.42
		fx.pos_trans = Tween.TRANS_EXPO
		fx.pos_ease = Tween.EASE_OUT
		fx.fade_from = 0.5


## `count` dust puffs at `feet`, sized min..max, drifting out by `spread` m.
func dust(feet: Vector3, count: int, size_min: float, size_max: float, spread: float = 0.4) -> void:
	var v := Tuning.vfx
	var phase := randf() * TAU
	for i in count:
		var a := phase + TAU * i / maxf(count, 1)
		_puff(feet, Vector3(cos(a), 0.0, sin(a)), randf_range(size_min, size_max), spread)


## Dust kicked up along a body falling flat at `feet` (knockdown, KO,
## downed): the dodge's puffs spread over the body's length along `axis`
## (its facing; the body lies centred on the feet, pivoted at the hips) and
## thrown out to either side, all sized by the character's `body_scale`.
func fall_dust(feet: Vector3, axis: Vector3, body_scale: Vector3) -> void:
	var v := Tuning.vfx
	axis = Vector3(axis.x, 0.0, axis.z)
	axis = axis.normalized() if axis.length_squared() > 0.0001 else Vector3.FORWARD
	var side := axis.cross(Vector3.UP)
	var width := (body_scale.x + body_scale.z) * 0.5
	var length := v.fall_dust_length * body_scale.y
	var count := maxi(1, roundi(v.fall_dust_count * body_scale.y))
	for i in count:
		var along := (float(i) + randf_range(0.25, 0.75)) / count - 0.5
		var lr := 1.0 if i % 2 == 0 else -1.0
		var out := (side * lr + axis * along).normalized()
		var s := randf_range(v.fall_dust_size.x, v.fall_dust_size.y) * width
		_puff(feet + axis * along * length, out, s, v.fall_dust_spread * width)


## One dust puff of size `s` near `at`, drifting `spread` m along `out`
## (horizontal, unit) as it grows and fades.
func _puff(at: Vector3, out: Vector3, s: float, spread: float) -> void:
	var v := Tuning.vfx
	var from := at + out * s * 0.3 + Vector3.UP * s * 0.35
	var fx := sprite(Shape.PUFF, v.dust_color, from, Vector2.ONE * s, Vector2.ONE * s * v.dust_grow,
			v.dust_duration * randf_range(0.8, 1.2))
	fx.pos_to = from + out * spread + Vector3.UP * s * 0.3
	fx.pos_trans = Tween.TRANS_QUAD
	fx.pos_ease = Tween.EASE_OUT
	fx.size_trans = Tween.TRANS_QUAD
	fx.size_ease = Tween.EASE_OUT
	fx.fade_from = 1.0


## Spinning glint (ki flares, perfect dodges, counters).
func glint(pos: Vector3, color: Color, size: float, duration: float) -> Fx:
	var fx := sprite(Shape.FLARE, color, pos, Vector2.ONE * size, Vector2.ONE * size * 1.4, duration, Tuning.vfx.hit_pull)
	FxMaterials.param(fx.mi, &"fx_spin", Tuning.vfx.blast_flare_spin)
	fx.size_trans = Tween.TRANS_BACK
	fx.size_ease = Tween.EASE_OUT
	return fx


## Vanish / reappear: a flash that zips away in streaks.
func zip(pos: Vector3, color: Color, size: float, duration: float) -> void:
	var v := Tuning.vfx
	flash(pos, color, size, duration)
	for i in v.teleport_streaks:
		var dir := Vector3(randf_range(-1, 1), randf_range(-0.3, 0.6), randf_range(-1, 1)).normalized()
		var start := pos + dir * size * 0.2
		var fx := sprite(Shape.STREAK, color.lightened(0.3), start, Vector2(v.spark_size * 1.5, v.teleport_streak_length),
				Vector2(v.spark_size * 0.4, v.teleport_streak_length * 0.3), duration * 1.2, 0.0, Facing.AXIS, dir)
		fx.pos_to = start + dir * v.teleport_streak_speed * duration
		fx.pos_trans = Tween.TRANS_EXPO
		fx.pos_ease = Tween.EASE_OUT


# --- primitives ----------------------------------------------------------------

## Fighter in `slot` of `f`'s match (read only), or null.
func _director_fighter(f: Fighter, slot: int) -> Fighter:
	if slot < 0 or f.director == null:
		return null
	return f.director.fighter_for_slot(slot)


func _new_fx() -> Fx:
	var fx := Fx.new()
	fx.mi = FxMaterials.sprite(Shape.RING, Color.WHITE, Facing.CAMERA)
	fx.mats[FxMaterials.Fx.SPRITE] = fx.mi.material_override
	# Built now, not on the first hit (a heavy hit takes many pooled meshes).
	fx.mats[FxMaterials.Fx.BURST] = FxMaterials.material(FxMaterials.Fx.BURST)
	fx.mi.visible = false
	add_child(fx.mi)
	return fx


## A pooled sprite drawing `shape` at `pos` (VfxManager is at the world
## origin), sized `size_from` -> `size_to` (m) over `duration`. Linear
## unless the caller changes the curves on the returned Fx. `pull`: m
## toward the camera (fx_pull; Tuning.vfx.hit_pull for hit bursts).
func sprite(shape: FxMaterials.Shape, color: Color, pos: Vector3, size_from: Vector2, size_to: Vector2,
		duration: float, pull: float = 0.0, facing: FxMaterials.Facing = Facing.CAMERA,
		dir: Vector3 = Vector3.UP) -> Fx:
	var fx := _take(FxMaterials.quad(), FxMaterials.Fx.SPRITE, ScaleMode.QUAD, pull)
	var mi := fx.mi
	FxMaterials.param(mi, &"fx_shape", shape)
	FxMaterials.param(mi, &"fx_facing", facing)
	FxMaterials.param(mi, &"fx_dir", dir)
	FxMaterials.param(mi, &"fx_spin", 0.0)
	return _start(fx, color, pos, size_from, size_to, duration)


## A pooled 3D burst mesh (`mesh`: a sphere or a debris box) at `pos`,
## sized `size_from` -> `size_to` (see ScaleMode) over `duration`; a CHUNK
## points its length along `dir`.
func burst(mesh: Mesh, mode: ScaleMode, color: Color, pos: Vector3, size_from: Vector2, size_to: Vector2,
		duration: float, pull: float = 0.0, dir: Vector3 = Vector3.ZERO) -> Fx:
	var fx := _take(mesh, FxMaterials.Fx.BURST, mode, pull)
	if not dir.is_zero_approx():
		fx.mi.basis = Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT)
	return _start(fx, color, pos, size_from, size_to, duration)


## A pooled mesh set up to draw `mesh` with its own material of `material`.
func _take(mesh: Mesh, material: FxMaterials.Fx, mode: ScaleMode, pull: float) -> Fx:
	var fx: Fx = _free.pop_back() if not _free.is_empty() else _new_fx()
	var mi := fx.mi
	mi.mesh = mesh
	if not fx.mats.has(material):
		fx.mats[material] = FxMaterials.material(material)
	mi.material_override = fx.mats[material]
	mi.basis = Basis.IDENTITY
	FxMaterials.param(mi, &"fx_seed", randf())
	FxMaterials.param(mi, &"fx_pull", pull)
	FxMaterials.param(mi, &"fx_core", Tuning.vfx.burst_core)
	fx.scale_mode = mode
	return fx


func _start(fx: Fx, color: Color, pos: Vector3, size_from: Vector2, size_to: Vector2, duration: float) -> Fx:
	var mi := fx.mi
	fx.t = 0.0
	fx.duration = maxf(duration, 0.001)
	fx.pos_from = pos
	fx.pos_to = pos
	fx.pos_trans = Tween.TRANS_LINEAR
	fx.fall = 0.0
	fx.size_from = size_from
	fx.size_to = size_to
	fx.size_trans = Tween.TRANS_LINEAR
	fx.color = color
	fx.fade_from = 0.75
	_apply(fx)
	mi.visible = true
	_active.append(fx)
	return fx


## Place, size and age `fx` for its current time.
func _apply(fx: Fx) -> void:
	var mi := fx.mi
	var k := fx.t / fx.duration
	mi.position = Tween.interpolate_value(fx.pos_from, fx.pos_to - fx.pos_from, fx.t, fx.duration,
			fx.pos_trans, fx.pos_ease)
	mi.position.y -= 0.5 * fx.fall * fx.t * fx.t
	var s: Vector2 = Tween.interpolate_value(fx.size_from, fx.size_to - fx.size_from, fx.t, fx.duration,
			fx.size_trans, fx.size_ease)
	s = Vector2(maxf(s.x, 0.001), maxf(s.y, 0.001))
	match fx.scale_mode:
		ScaleMode.QUAD: mi.scale = Vector3(s.x, s.y, 1.0)
		ScaleMode.ROUND: mi.scale = Vector3(s.x, s.x, s.x)
		ScaleMode.CHUNK: mi.scale = Vector3(s.x, s.x, s.y)
		ScaleMode.RING: mi.scale = Vector3(s.x, s.x * Tuning.vfx.ring_squash, s.x)
	var c := fx.color
	if k > fx.fade_from:
		c.a *= 1.0 - (k - fx.fade_from) / maxf(1.0 - fx.fade_from, 0.001)
	FxMaterials.param(mi, &"fx_color", c)
	FxMaterials.param(mi, &"fx_progress", k)


func _release(fx: Fx) -> void:
	fx.mi.visible = false
	_free.append(fx)


## Translucent copy of the fighter's meshes, fading out.
func afterimage(f: Fighter, at: Vector3) -> void:
	var v := Tuning.vfx
	var ghost := Node3D.new()
	ghost.name = "Afterimage"
	ghost.set_meta(AFTERIMAGE_META, true)
	add_child(ghost)
	var offset := at - f.global_position
	var mat := FxMaterials.make(FxMaterials.Kind.TRANSLUCENT, v.afterimage_color)
	var n := 0
	for node in f.find_children("*", "MeshInstance3D", true, false):
		var src := node as MeshInstance3D
		if src == null or not src.is_visible_in_tree() or src.mesh == null \
				or src.has_meta(FighterVisual.NO_AFTERIMAGE):
			continue
		var skel := src.get_parent() as Skeleton3D
		if skel != null and src.skin != null:
			# Skinned body: a frozen copy of its skeleton (current pose) + mesh.
			var copy := skel.duplicate() as Skeleton3D
			(copy.get_node(^"Body") as MeshInstance3D).material_override = mat
			ghost.add_child(copy)
			copy.global_transform = Transform3D(skel.global_basis, skel.global_position + offset)
			n += 1
			if n >= v.afterimage_max_meshes:
				break
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = src.mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ghost.add_child(mi)
		mi.global_transform = Transform3D(src.global_basis, src.global_position + offset)
		n += 1
		if n >= v.afterimage_max_meshes:
			break
	if n == 0:
		flash(at + Vector3.UP, v.afterimage_color, 1.2, v.afterimage_duration)
		ghost.queue_free()
		return
	var tw := ghost.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, v.afterimage_duration)
	tw.tween_callback(ghost.queue_free)
