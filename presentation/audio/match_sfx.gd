class_name MatchSfx
extends Node
## Plays match sound effects (through the Sfx autoload) in response to fighter
## events, fighter state changes and director signals. Observes only; never
## touches gameplay state. Sounds are non-positional: with split screen there
## is no single listener, so both players hear everything equally.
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
	_play(id, pow(2.0, w.x / 12.0), w.y)


func _play(id: StringName, pitch: float = 1.0, volume_db: float = 0.0) -> void:
	Sfx.play_varied(id, pitch, volume_db)
	played.emit(id)


## Ki charge loop = "fighter is in &"charge" now": state entries are muted
## during a resim, so the loop is also checked against the state each frame.
func _sync_charge_loops() -> void:
	for f in director.fighters:
		if is_instance_valid(f) and not f.is_illusion():
			_set_charge_loop(f, f.current_state_name() == &"charge")


func _set_charge_loop(f: Fighter, charging: bool) -> void:
	if charging and not Sfx.is_looping(f):
		Sfx.play(&"ki_charge_start")
		Sfx.start_loop(f, &"ki_charge_loop")
	elif not charging and Sfx.is_looping(f):
		Sfx.stop_loop(f)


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
			_play(&"wakeup")
		&"hit":
			var t := Tuning.sfx
			var combo: int = data.get("combo", 0)
			var pitch := 1.0 + minf(maxi(combo - 1, 0) * t.combo_pitch_step, t.combo_pitch_max)
			if data.get("blocked", false):
				match data.get("guard_result", -1):
					MoveData.GuardResult.KI_GUARD:
						Sfx.play_varied(&"ki_guard")
					MoveData.GuardResult.PUSH_OFF, MoveData.GuardResult.PUSH_STOP:
						pass  # the push_off event plays its own clang
					_:
						Sfx.play_varied(&"hit_block")
			elif data.get("heavy", false):
				Sfx.play_varied(_heavy_sound(data), pitch)
			else:
				Sfx.play_varied(&"hit_light", pitch)
		&"super_start":
			match data.get("kind", &""):
				&"rush": Sfx.play(&"super_rush")
				# (The kind names the slot: a bodily super 2, Quake drop say, charges no beam.)
				&"beam": Sfx.play(&"super_rush" if _is_bodily(f.current_move()) else &"beam_charge")
		&"ultimate_start":
			Sfx.play(&"ultimate")
		&"charge_start":
			Sfx.play(&"ki_charge_start")
		&"charge_release":
			Sfx.play_varied(&"swing_heavy")
		&"beam":
			Sfx.play(&"beam_fire")
		&"flame_burst":
			Sfx.play_varied(&"beam_fire", 1.15)
		&"vent_start":
			Sfx.play_varied(&"guard_break", 0.75)
		&"grab_slip":  # (a plate_hit sounds as its blocked hit)
			Sfx.play_varied(&"hit_block", 0.8)
		&"plate_broken":
			Sfx.play_varied(&"guard_break", 0.85)
		&"plates_shed":
			Sfx.play_varied(&"guard_break", 0.65)
		&"shrug_cancel":
			Sfx.play_varied(&"counter_guard", 0.8)
		&"stomp":
			Sfx.play_varied(&"ground_bounce", 0.7 if data.get("big", false) else 0.85)
		&"clap":
			Sfx.play_varied(&"ground_bounce", 0.7)
		&"leap_target":
			Sfx.play_varied(&"jump", 0.7)
		&"frenzy_reset":
			Sfx.play_varied(&"stagger", 1.15)
		&"feint":
			Sfx.play_varied(&"swing_light", 1.25)
		&"dash_through":
			Sfx.play_varied(&"dash", 1.1)
		&"ki_torn":
			Sfx.play_varied(&"ki_guard", 0.8)
		&"ki_reflect":
			Sfx.play_varied(&"push_off", 1.25)
		&"shield_crack":
			Sfx.play_varied(&"guard_break", 1.2)
		&"shield_broken":
			Sfx.play_varied(&"guard_break", 0.7)
		&"shield_throw":
			Sfx.play_varied(&"swing_heavy", 1.3)
		&"shield_caught":
			Sfx.play_varied(&"hit_block", 1.2)
		&"shield_dropped", &"shield_planted":
			Sfx.play_varied(&"ground_bounce", 1.2)
		&"ward_absorb":
			Sfx.play_varied(&"ki_guard", 1.3)
		&"judgement":
			Sfx.play_varied(&"counter_guard", 0.7)
		&"frozen":
			Sfx.play_varied(&"stagger", 1.5)
		&"thaw", &"ice_shatter":
			Sfx.play_varied(&"guard_break", 1.6)
		&"veil", &"blink", &"cloak_drag":
			Sfx.play_varied(&"vanish", 0.8)
		&"illusion_pop":
			Sfx.play_varied(&"stagger", 1.4)
		&"blade_stuck":
			Sfx.play_varied(&"ground_bounce", 0.8)
		&"slip":
			Sfx.play_varied(&"vanish", 1.5)
		&"winded", &"kneel":
			Sfx.play_varied(&"guard_break", 0.8)
		&"hoard_burst":
			Sfx.play_varied(&"ground_bounce", 0.6)
		&"boss_phase_changed":
			Sfx.play(&"ultimate")
		&"throw_reversed", &"throw_chain":
			Sfx.play_varied(&"throw", 0.85)
		&"hold_tick":
			Sfx.play_varied(&"hit_light", 0.85)
		&"hold_slam":
			Sfx.play_varied(&"ground_bounce", 0.9)
		&"lasso_reel":
			Sfx.play_varied(&"swing_heavy", 0.8)
		&"ki_swallow", &"ki_clash":
			Sfx.play_varied(&"ki_guard")  # energy fizzling out
		&"entry":
			Sfx.play_varied(&"enemy_entry")
		&"gold_dropped":
			Sfx.play_varied(&"coin_drop")
		&"pickup_collected":
			Sfx.play_varied(&"heal_orb" if int(data.get("kind", -1)) == Pickup.Kind.HEALTH else &"coin")
		&"downed", &"revive_start", &"revived", &"out", &"lock_broken":
			Sfx.play_varied(kind)
		&"perfect_dodge", &"dodge", &"guard_break", &"stagger", &"teleport", \
				&"vanish", &"reappear", &"ki_blast", &"not_enough_ki", \
				&"knockdown", &"ko", &"vanish_battle_end", &"push_off", \
				&"counter_guard", &"throw", &"throw_break", &"taunt", \
				&"taunt_done", &"ground_bounce":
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
				Sfx.play_varied(&"swing_heavy" if m.is_heavy else &"swing_light")
		&"dash":
			Sfx.play_varied(&"dash")
		&"jump":
			Sfx.play_varied(&"jump")
