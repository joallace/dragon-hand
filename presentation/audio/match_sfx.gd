class_name MatchSfx
extends Node
## Plays match sound effects (through the Sfx autoload) in response to fighter
## events, fighter state changes and director signals. Observes only; never
## touches gameplay state.
##
## Position: on a screen with a single view a fighter's sounds are panned to
## its side of the camera and drop a little far from it (Tuning.sfx
## "Position", placement()). Centred: the match's own sounds (round, timer,
## waves, KO, ultimates), and a Phantom among its illusions (and theirs), or
## the ears would tell the real one. Split screen has no single listener:
## everything is centred, both players hear it equally.
##
## Streams (MatchEventHub, docs/SPEC_online.md §9):
##   immediate — fighter events, state entries (attack swing whoosh unless the
##     move spawns a projectile or is a charge strike, dash, jump) and FIGHT:
##     deduplicated and muted while a rollback re-simulates.
##   confirmed — round start, KO/time-up, match won, co-op wave start / clear
##     and run end: they go with banners, so a rolled-back KO stays silent.
##   state — the ki charge loop (start sound + loop while in &"charge") starts
##     / stops on state entries and is reconciled with each fighter's current
##     state every frame, and last-seconds timer ticks follow the round timer,
##     so both are right after any resim.
## Fighter events: see Fighter's header. Blocked hits sound by guard result
## (ki guard buzz; push-offs are voiced by their own push_off event).
## Co-op: downed / revive_start / revived / out / lock_broken play their own
## sounds, an enemy's &"entry" plays enemy_entry, waves after the first play
## wave_start, wave clears before the last wave_clear, run_ended plays
## match_win / time_up; loops of fighters leaving the match stop.
## Story: a carrier's &"gold_dropped" plays coin_drop (the coins falling,
## not yet takeable), &"pickup_collected" coin / heal_orb.
## Footsteps: each fighter's FighterVisual.footstep (a walk footfall, drawn
## from the visual, so never rolled back) plays the stage's step_<surface>
## (Tuning.sfx.arena_surfaces); &"land" plays land_<surface> on the feet or
## body_fall lying flat, &"wakeup" its get-up scuff. Steps, landings and
## falls shift by the character's weight (Tuning.sfx.footstep_weight).

## Every sound this plays, as it plays it (tests).
signal played(id: StringName)

var director: MatchDirector
var hub: MatchEventHub
## The match's views: their camera listens (null: everything centred).
var views: ViewLayout

var _last_seconds := -2
## FighterVisual instance id -> true once its footstep is connected.
var _feet_heard: Dictionary = {}
## Footstep budget: tokens left, refilled since _step_usec (Time usec of
## the last footfall heard; -1 = none yet, the bucket starts full).
var _step_tokens := 0.0
var _step_usec := -1


func _init() -> void:
	name = "MatchSfx"


func setup(p_director: MatchDirector, p_hub: MatchEventHub) -> void:
	director = p_director
	hub = p_hub
	hub.bind_director(director)
	hub.fighter_event.connect(_on_fighter_event)
	hub.fighter_state.connect(_on_state_changed)
	hub.director_event.connect(_on_director_event)
	hub.confirmed_event.connect(_on_confirmed_event)
	director.entity_removed.connect(_on_entity_removed)


func _exit_tree() -> void:
	Sfx.stop_all_loops()


func _process(_delta: float) -> void:
	if director == null:
		return
	_listen_to_feet()
	_sync_charge_loops()
	_sync_timer()


## The floor stage `arena_id` sounds like (Tuning.sfx.arena_surfaces).
static func surface_for(arena_id: StringName) -> StringName:
	var t := Tuning.sfx
	return t.arena_surfaces.get(arena_id, t.default_surface)


static func step_sound(surface: StringName) -> StringName:
	return StringName("step_" + String(surface))


static func land_sound(surface: StringName) -> StringName:
	return StringName("land_" + String(surface))


## Vector2(semitones, dB) a character's feet and falls shift by
## (Tuning.sfx.footstep_weight; zero unlisted or without a def).
static func weight_offset(def: CharacterDef) -> Vector2:
	if def == null:
		return Vector2.ZERO
	return Tuning.sfx.footstep_weight.get(def.id, Vector2.ZERO)


func _surface() -> StringName:
	var cfg := director.config if director != null else null
	return surface_for(cfg.arena_id if cfg != null else &"")


## Fighters (co-op enemies too) join over the match: hook each one's visual
## once, the first frame it is there.
func _listen_to_feet() -> void:
	for f in director.fighters:
		if not is_instance_valid(f):
			continue
		var v := f.get_node_or_null("Visual") as FighterVisual
		if v == null or _feet_heard.has(v.get_instance_id()):
			continue
		_feet_heard[v.get_instance_id()] = true
		v.footstep.connect(_on_footstep.bind(f))
		v.entry_landed.connect(_on_entry_landed.bind(f))


## A story enemy came down in the ring after its leap.
func _on_entry_landed(f: Fighter) -> void:
	_play_weighted(f, land_sound(_surface()))


## A walk footfall, if the footstep budget has room (Tuning.sfx
## footstep_max_per_second / footstep_burst, all fighters together).
func _on_footstep(_foot: int, f: Fighter) -> void:
	if not is_instance_valid(f):
		return
	var t := Tuning.sfx
	var now := Time.get_ticks_usec()
	if _step_usec < 0:
		_step_tokens = t.footstep_burst
	else:
		_step_tokens = minf(_step_tokens + (now - _step_usec) * 1e-6 * t.footstep_max_per_second, t.footstep_burst)
	_step_usec = now
	if _step_tokens < 1.0:
		return
	_step_tokens -= 1.0
	_play_weighted(f, step_sound(_surface()))


## play_varied() shifted by `f`'s footstep weight.
func _play_weighted(f: Fighter, id: StringName) -> void:
	var w := weight_offset(f.def if is_instance_valid(f) else null)
	_play(f, id, pow(2.0, w.x / 12.0), w.y)


func _play(f: Fighter, id: StringName, pitch: float = 1.0, volume_db: float = 0.0) -> void:
	_play_at(f, id, pitch, volume_db)
	played.emit(id)


## Play `id` from where `f` is (`varied`: with the random pitch jitter).
func _play_at(f: Fighter, id: StringName, pitch: float = 1.0, volume_db: float = 0.0, varied: bool = true) -> void:
	if varied:
		pitch *= Sfx.jitter()
	var cam := _listener()
	if cam == null or not is_instance_valid(f):
		Sfx.play(id, pitch, volume_db)
		return
	var at := _placement_of(f, cam)
	Sfx.play_panned(id, at.x, pitch, volume_db + at.y)


## The camera of the only view; null in split screen or without views.
func _listener() -> Camera3D:
	if not is_instance_valid(views) or views.cameras.size() != 1:
		return null
	var cam: Camera3D = views.cameras.values()[0]
	return cam if is_instance_valid(cam) and cam.is_inside_tree() else null


func _placement_of(f: Fighter, cam: Camera3D) -> Vector2:
	return Vector2.ZERO if _has_doubles(f) else placement(cam.global_transform, f.global_position)


## `f` is an illusion, or has some out or on their way (they stand up at the
## end of the tick, after the sound of the teleport or blink that left them).
func _has_doubles(f: Fighter) -> bool:
	if f.is_illusion() or f.is_unmasked():
		return true
	var m := f.current_move()
	if m != null and m.mirrors > 0:
		return true
	for o in director.fighters:
		if is_instance_valid(o) and o.illusion_of == f.slot:
			return true
	return false


## Vector2(pan, dB) of a sound at `at` heard from the camera `cam`, on the
## ground plane: the pan follows the bearing, so it eases back to the centre
## behind the camera instead of jumping sides.
static func placement(cam: Transform3D, at: Vector3) -> Vector2:
	var t := Tuning.sfx
	var to := Vector2(at.x - cam.origin.x, at.z - cam.origin.z)
	var right := Vector2(cam.basis.x.x, cam.basis.x.z).normalized()
	var pan := to.normalized().dot(right) * t.pan_max
	var away := clampf(inverse_lerp(t.pos_near_distance, t.pos_far_distance, to.length()), 0.0, 1.0)
	return Vector2(pan, away * t.pos_far_db)


## Ki charge loop = "fighter is in &"charge" now": state entries are muted
## during a resim, so the loop is also checked against the state each frame.
func _sync_charge_loops() -> void:
	for f in director.fighters:
		if is_instance_valid(f) and not f.is_illusion():
			_set_charge_loop(f, f.current_state_name() == &"charge")


func _set_charge_loop(f: Fighter, charging: bool) -> void:
	if charging and not Sfx.is_looping(f):
		_play_at(f, &"ki_charge_start", 1.0, 0.0, false)
		Sfx.start_loop(f, &"ki_charge_loop", _listener() != null)
	elif not charging and Sfx.is_looping(f):
		Sfx.stop_loop(f)
	var cam := _listener()
	if charging and cam != null:
		var at := _placement_of(f, cam)
		Sfx.place_loop(f, at.x, at.y)


## Last-seconds ticks follow the round timer's whole seconds.
func _sync_timer() -> void:
	var cfg := director.config
	if cfg == null:
		return
	var s := -1 if cfg.is_infinite_time() else ceili(maxi(director.round_frames_left, 0) / float(Tuning.match_rules.tick_rate))
	if s == _last_seconds:
		return
	_last_seconds = s
	var warn := Tuning.sfx.timer_warning_seconds
	if director.phase == MatchDirector.Phase.FIGHT and s > 0 and s <= warn:
		Sfx.play(&"timer_tick")


func _on_director_event(kind: StringName, data: Dictionary) -> void:
	if kind == &"phase_changed" and data["phase"] == MatchDirector.Phase.FIGHT:
		Sfx.play(&"fight")


func _on_confirmed_event(_tick: int, kind: StringName, data: Dictionary) -> void:
	match kind:
		&"round_started":
			Sfx.stop_all_loops()
			Sfx.play(&"round_start")
		&"round_ended":
			Sfx.stop_all_loops()
			if data["reason"] != &"ko":  # KO already played its own sound via the fighter event
				Sfx.play(&"time_up")
		&"match_ended":
			if not director.is_coop():  # run_ended picks the co-op sound
				Sfx.play(&"match_win")
		&"run_ended":
			Sfx.stop_all_loops()
			Sfx.play(&"match_win" if data["cleared"] else &"time_up")
		&"wave_started":
			if int(data["wave"]) > 0:  # the first: round_start / fight like a versus round
				Sfx.play(&"wave_start")
		&"wave_cleared":
			if not data["last"]:  # the last one's clear is covered by run_ended
				Sfx.play(&"wave_clear")


func _on_entity_removed(e: SimEntity) -> void:
	if e is Fighter:
		Sfx.stop_loop(e)


func _on_fighter_event(f: Fighter, kind: StringName, data: Dictionary) -> void:
	match kind:
		&"land":
			_play_weighted(f, &"body_fall" if data.get("body", false) else land_sound(_surface()))
		&"wakeup":
			_play(f, &"wakeup")
		&"hit":
			var t := Tuning.sfx
			var combo: int = data.get("combo", 0)
			var pitch := 1.0 + minf(maxi(combo - 1, 0) * t.combo_pitch_step, t.combo_pitch_max)
			if data.get("blocked", false):
				match data.get("guard_result", -1):
					MoveData.GuardResult.KI_GUARD:
						_play_at(f, &"ki_guard")
					MoveData.GuardResult.PUSH_OFF, MoveData.GuardResult.PUSH_STOP:
						pass  # the push_off event plays its own clang
					_:
						_play_at(f, &"hit_block")
			elif data.get("heavy", false):
				_play_at(f, _heavy_sound(data), pitch)
			else:
				_play_at(f, &"hit_light", pitch)
		&"super_start":
			match data.get("kind", &""):
				&"rush": _play_at(f, &"super_rush", 1.0, 0.0, false)
				# (The kind names the slot: a bodily super 2, Quake drop say, charges no beam.)
				&"beam": _play_at(f, &"super_rush" if _is_bodily(f.current_move()) else &"beam_charge", 1.0, 0.0, false)
		&"ultimate_start":
			Sfx.play(&"ultimate")
		&"charge_start":
			_play_at(f, &"ki_charge_start", 1.0, 0.0, false)
		&"charge_release":
			_play_at(f, &"swing_heavy")
		&"beam":
			_play_at(f, &"beam_fire", 1.0, 0.0, false)
		&"flame_burst":
			_play_at(f, &"beam_fire", 1.15)
		&"vent_start":
			_play_at(f, &"guard_break", 0.75)
		&"grab_slip":  # (a plate_hit sounds as its blocked hit)
			_play_at(f, &"hit_block", 0.8)
		&"plate_broken":
			_play_at(f, &"guard_break", 0.85)
		&"plates_shed":
			_play_at(f, &"guard_break", 0.65)
		&"shrug_cancel":
			_play_at(f, &"counter_guard", 0.8)
		&"stomp":
			_play_at(f, &"ground_bounce", 0.7 if data.get("big", false) else 0.85)
		&"clap":
			_play_at(f, &"ground_bounce", 0.7)
		&"leap_target":
			_play_at(f, &"jump", 0.7)
		&"frenzy_reset":
			_play_at(f, &"stagger", 1.15)
		&"feint":
			_play_at(f, &"swing_light", 1.25)
		&"dash_through":
			_play_at(f, &"dash", 1.1)
		&"ki_torn":
			_play_at(f, &"ki_guard", 0.8)
		&"ki_reflect":
			_play_at(f, &"push_off", 1.25)
		&"ki_deflect":
			_play_at(f, &"push_off", 1.5)
		&"shield_crack":
			_play_at(f, &"guard_break", 1.2)
		&"shield_broken":
			_play_at(f, &"guard_break", 0.7)
		&"shield_throw":
			_play_at(f, &"swing_heavy", 1.3)
		&"shield_caught":
			_play_at(f, &"hit_block", 1.2)
		&"shield_dropped", &"shield_planted":
			_play_at(f, &"ground_bounce", 1.2)
		&"ward_absorb":
			_play_at(f, &"ki_guard", 1.3)
		&"judgement":
			_play_at(f, &"counter_guard", 0.7)
		&"frozen":
			_play_at(f, &"stagger", 1.5)
		&"thaw", &"ice_shatter":
			_play_at(f, &"guard_break", 1.6)
		&"veil", &"blink", &"cloak_drag":
			_play_at(f, &"vanish", 0.8)
		&"illusion_pop":
			_play_at(f, &"stagger", 1.4)
		&"blade_tell":  # the Emperor's cut is about to land: high = sway it, low = duck or flip
			_play_at(f, &"counter_guard", 1.5 if data.get("sway", false) else 0.85)
		&"stand_ground":
			_play_at(f, &"push_off", 0.7)
		&"blade_stuck":
			_play_at(f, &"ground_bounce", 0.8)
		&"slip":
			_play_at(f, &"vanish", 1.5)
		&"winded", &"kneel":
			_play_at(f, &"guard_break", 0.8)
		# The final boss's changes, centred: every camera is on him.
		&"blade_planted":
			Sfx.play(&"hit_slash", 0.6)
			Sfx.play(&"ground_bounce", 0.6)
		&"knuckles":
			Sfx.play(&"hit_block", 1.5)
		&"fire_wave":
			Sfx.play(&"ultimate", 0.8)
			Sfx.play(&"beam_fire", 0.7)
		&"hoard_leap":
			Sfx.play(&"dash", 0.6)
			Sfx.play(&"swing_heavy", 0.6)
		&"hoard_dive":
			Sfx.play(&"coin_drop", 0.7)
			Sfx.play(&"land_sand", 0.7)
		&"hoard_rumble":
			Sfx.play(&"beam_charge", 0.6)
			Sfx.play(&"coin_drop", 0.9)
		&"hoard_burst":
			Sfx.play(&"ultimate")
			Sfx.play(&"ground_bounce", 0.6)
			Sfx.play(&"coin_drop", 0.6)
		&"hoard_land":
			Sfx.play(&"ground_bounce", 0.5)
			Sfx.play(&"knockdown", 0.6)
		&"boss_phase_changed" when f.in_form_change():
			Sfx.play(&"guard_break", 0.7)
		&"boss_phase_changed":
			Sfx.play(&"ultimate")
		&"throw_reversed", &"throw_chain":
			_play_at(f, &"throw", 0.85)
		&"hold_tick":
			_play_at(f, &"hit_light", 0.85)
		&"hold_slam":
			_play_at(f, &"ground_bounce", 0.9)
		&"lasso_reel":
			_play_at(f, &"swing_heavy", 0.8)
		&"ki_swallow", &"ki_clash":
			_play_at(f, &"ki_guard")  # energy fizzling out
		&"entry":
			_play_at(f, &"enemy_entry")
		&"gold_dropped":
			_play_at(f, &"coin_drop")
		&"pickup_collected":
			_play_at(f, &"heal_orb" if int(data.get("kind", -1)) == Pickup.Kind.HEALTH else &"coin")
		&"downed", &"revive_start", &"revived", &"out", &"lock_broken":
			_play_at(f, kind)
		&"perfect_dodge", &"dodge", &"guard_break", &"stagger", &"teleport", \
				&"vanish", &"reappear", &"ki_blast", &"not_enough_ki", \
				&"knockdown", &"vanish_battle_end", &"push_off", \
				&"counter_guard", &"throw", &"throw_break", &"taunt", \
				&"taunt_done", &"ground_bounce":
			_play_at(f, kind)
		&"ko":
			Sfx.play_varied(kind)


## Sound of a clean heavy &"hit", by its attacker's CharacterDef.hit_fx.
func _heavy_sound(data: Dictionary) -> StringName:
	var a := director.fighter_for_slot(data.get("attacker_slot", -1)) if director != null else null
	match a.def.hit_fx if a != null and a.def != null else &"":
		&"shock": return &"hit_shock"
		&"star": return &"hit_star"
		&"slash": return &"hit_slash"
	return &"hit_heavy"


## A move done with the body or off the floor: no ki shot, no beam.
static func _is_bodily(m: MoveData) -> bool:
	return m != null and m.spawn_kind in [&"", &"hazard_ring", &"hazard_crack"]


func _on_state_changed(f: Fighter, state_name: StringName) -> void:
	if f.is_illusion():
		return  # it copies the Phantom: one whoosh is enough
	_set_charge_loop(f, state_name == &"charge")
	match state_name:
		&"attack":
			var m := f.current_move()
			# Charge strikes whoosh on release (charge_release), not on windup.
			if m != null and m.spawn_kind == &"" and not m.is_charge_strike():
				_play_at(f, &"swing_heavy" if m.is_heavy else &"swing_light")
		&"dash":
			_play_at(f, &"dash")
		&"jump":
			_play_at(f, &"jump")
