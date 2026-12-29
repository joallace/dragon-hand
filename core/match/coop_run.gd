class_name CoopRun
extends RefCounted
## Co-op run flow (MatchConfig.Mode.COOP, docs/SPEC_coop_and_teams.md §2/§6), owned by the
## MatchDirector (`director.coop`, null in versus) and saved with it.
##
## One run, no rounds: team 0 (config.players: humans + optional CPU ally)
## against team 1 enemies the run spawns itself through
## MatchDirector.spawn_fighter. `_queue` enemies are still to come; at most
## field_cap_for(config) fighters (both teams, KO'd enemies until removed)
## are on the field. A freed slot is refilled after refill_delay_frames; a
## KO'd enemy lingers enemy_fade_frames, then is removed. New enemies appear
## on the ring edge farthest from team 0 and play their ENTERING state.
##
## Cleared = queue empty and no enemy standing. Lost = every team-0 fighter at
## 0 HP (DOWNED / OUT / KO all have health 0) or the run timer ran out (the
## director owns the timer).
##
## Waves (CoopConfig.Structure.WAVES): the queue holds the current wave only.
## A cleared wave emits director.wave_cleared; the last one (never, when
## endless) clears the run, any other starts a breather of
## coop.wave_break_frames: downed / out teammates revive at their
## Fighter.revived_health_ratio() (lower per down this run), every team-0 fighter gets wave_heal_ratio health and
## wave_ki_refill bars of ki, then the next wave enters (wave_started; also
## sent for the first wave at start()). Each wave's count / level / character
## come from its WaveConfig, falling back to the CoopConfig; endless waves
## start at enemy_count and grow by coop.endless_count_growth per wave (up to
## endless_max_count), one CPU level per endless_waves_per_level waves. Brawl
## is a single wave without banners.
##
## Boss (WaveConfig.boss, story mode's general): a wave with one holds it
## back until Tuning.story.general_entry_ratio of the wave's enemies are down
## (none still queued), then it enters on the ring edge like the rest, at
## full health, once the field has room. Until it is beaten the wave isn't
## cleared; it counts in enemies_left() while waiting. With no other enemy
## standing it makes an entrance (in_entrance): general_entry_delay_frames
## after the last KO, ENTERING for general_entrance_frames, team 0 without
## control and every projectile gone meanwhile.
##
## Ringside (MatchConfig.story.ringside): the enemies wait outside the ring.
## Everyone who will come is known from the start (_plan_roster: characters
## as _spawn_enemy would draw them, so a seed's enemies don't depend on it),
## each has a seat (a bearing), and enters on the ring edge in front of it.
## They keep together: every wave's seats are side by side around the
## general's. The next wave to enter (front_wave) waits on its feet, the
## later ones behind it.
## Derived from the config, not state. Presentation (StorySpectators) reads
## who waits where: minion_waiting, front_wave, minion_wave, boss_waiting,
## seat_of_slot, seat_direction.
##
## Story stages (director.story): spawns report to StoryStage (gold and
## health carriers), and a clear first holds the stage clear window
## (StoryStage.hold_clear, is_clearing()) before the run ends.

const HUMAN_TEAM := 0
const ENEMY_TEAM := 1
## seat_of_slot(): the boss's seat / a fighter without one.
const BOSS_SEAT := -1
const NO_SEAT := -2

var director: MatchDirector
var cfg: CoopConfig

## Enemies of the current wave not spawned yet.
var _queue: int = 0
## Slot for the next spawned enemy (never reused).
var _next_slot: int = 0
## Frames until the next refill spawn; -1 = no refill pending.
var _refill_wait: int = -1
## Slot -> frames left before a KO'd enemy is removed.
var _fading: Dictionary = {}
## Current wave index (Brawl: always 0).
var wave: int = 0
## Waves fully beaten so far.
var _waves_cleared: int = 0
## Breather frames left before the next wave enters; -1 = not in a break.
var _break_left: int = -1
var _ended := false
## Last value sent with enemies_left_changed (-1 = none yet).
var _last_left: int = -1
## The current wave's boss hasn't entered yet.
var _boss_pending := false
## Slots of the bosses spawned this run (full health: is_boss_slot).
var _boss_slots := PackedInt32Array()
## Story stage clear window open (StoryStage.hold_clear).
var _clearing := false
var _rng := RandomNumberGenerator.new()
## Ringside: every minion's character and bearing (radians), in spawn order
## (derived in _init, not state). Empty without a ringside.
var _roster: Array[StringName] = []
var _seat_angles := PackedFloat32Array()


func _init(p_director: MatchDirector) -> void:
	director = p_director
	cfg = director.config.coop if director.config.coop != null else CoopConfig.new()
	_rng.seed = director.config.rng_seed
	for p in director.config.players:
		_next_slot = maxi(_next_slot, p.slot + 1)
	if is_ringside():
		_plan_roster()


## Most fighters this config can have on the field at once (sizes the arena).
static func planned_field_size(config: MatchConfig) -> int:
	var c := config.coop if config.coop != null else CoopConfig.new()
	var enemies := c.enemy_count
	if c.structure == CoopConfig.Structure.WAVES:
		for w in c.waves:
			enemies = maxi(enemies, w.count + (1 if w.boss != &"" else 0))
		if c.endless:
			enemies = maxi(enemies, Tuning.coop.endless_max_count)
	return mini(field_cap_for(config), config.players.size() + enemies)


## Fighter cap of the field for this config: Tuning.coop.field_cap, clamped
## online to config.online_field_cap (set by the host, e.g. for a browser
## peer) or else Tuning.coop.online_field_cap (every peer re-simulates the whole
## field on a rollback; docs/SPEC_online.md §12), and never so low that team 0
## leaves no room for an enemy. Shared config -> same on every peer.
static func field_cap_for(config: MatchConfig) -> int:
	if config == null:
		return Tuning.coop.field_cap
	var cap := Tuning.coop.field_cap
	if config.is_online():
		cap = mini(cap, config.online_field_cap if config.online_field_cap > 0 else Tuning.coop.online_field_cap)
	return maxi(cap, config.players.size() + 1)


## Team-0 start transform for the i-th of n teammates: around the centre at
## human_spawn_radius, facing outward until start() turns them to the enemies.
static func human_transform(i: int, n: int) -> Transform3D:
	var a := TAU * i / maxi(n, 1)
	var radial := Vector3(DetMath.sin(a), 0.0, DetMath.cos(a))
	return Transform3D(DetMath.looking_at(radial), radial * Tuning.coop.human_spawn_radius)


## Run start (after team 0 is placed): fill the field from the first wave.
func start() -> void:
	_ended = false
	_clearing = false
	_waves_cleared = 0
	_break_left = -1
	_boss_slots = PackedInt32Array()
	_start_wave(0)
	_face_first_enemies()


## Turn team 0 to the middle of the enemies coming in. By position: nobody
## can target an ENTERING enemy, so the players have no target yet.
func _face_first_enemies() -> void:
	var middle := Vector3.ZERO
	var n := 0
	for f in director.fighters:
		if f.team == ENEMY_TEAM:
			middle += f.global_position
			n += 1
	if n == 0:
		return
	middle /= n
	for f in director.fighters:
		if f.team == HUMAN_TEAM:
			f.face_point(middle)


## Queue wave `i` and fill the field from it.
func _start_wave(i: int) -> void:
	wave = i
	_break_left = -1
	_queue = _enemies_for_wave(wave)
	_refill_wait = -1
	var wc := _wave_config(wave)
	_boss_pending = wc != null and wc.boss != &""
	if is_waves():
		director.wave_started.emit(wave)
	var k := 0
	while _queue > 0 and director.field_size() < field_cap_for(director.config):
		_spawn_enemy(k)
		k += 1
	for f in director.fighters:
		if f.team == HUMAN_TEAM:
			f.target = director.pick_default_target(f)
	_emit_left()


## Once per FIGHT tick, before the director's time-out check.
func tick_fight() -> void:
	if _ended:
		return
	_tick_fades()
	if _clearing:
		# A world freeze holds the window like the round timer (pickups
		# don't move meanwhile).
		if director.world_freeze == 0 and director.story.clear_tick():
			_clearing = false
			_ended = true
			director._end_run(true)
		return
	if _break_left >= 0:
		_break_left -= 1
		if _break_left <= 0:
			_start_wave(wave + 1)
		return
	_tick_refill()
	_tick_boss()
	_tick_entrance()
	_emit_left()
	if _queue == 0 and _alive(ENEMY_TEAM) == 0 and not _boss_pending:
		_on_field_cleared()
	elif _alive(HUMAN_TEAM) == 0:
		_finish(false)


## Enemies still to beat: queued + standing on the field + a boss not in yet.
func enemies_left() -> int:
	return _queue + _alive(ENEMY_TEAM) + (1 if _boss_pending else 0)


## True for a boss's slot (WaveConfig.boss): full health, not the setup's
## enemy health percent.
func is_boss_slot(slot: int) -> bool:
	return slot in _boss_slots


## The current wave's boss is still to enter.
func boss_pending() -> bool:
	return _boss_pending


## A boss is making its entrance: it is the only enemy standing and still
## ENTERING, by the long way in (beside minions it gets theirs). Read from the fighters, so a rollback needs nothing.
func in_entrance() -> bool:
	var f := entering_boss()
	return f != null and _alive(ENEMY_TEAM) == 1 and f.entry_length() == Tuning.story.general_entrance_frames


## The boss while it is ENTERING, or null.
func entering_boss() -> Fighter:
	if _boss_slots.is_empty():
		return null
	for f in director.fighters:
		if f.boss and f.is_entering():
			return f
	return null


## Team 0 can't act during an entrance (the cameras are on the boss).
func _tick_entrance() -> void:
	if _boss_slots.is_empty():
		return
	var on := not in_entrance()
	for f in director.fighters:
		if f.team == HUMAN_TEAM and f.is_control_enabled() != on:
			f.set_control_enabled(on)


# --- ringside --------------------------------------------------------------------

## This stage's enemies wait outside the ring (never when endless).
func is_ringside() -> bool:
	return director.config.story != null and director.config.story.ringside and not cfg.endless


## Characters in spawn order and seats: each wave side by side on both
## sides of the boss, whose bearing is kept clear (waves share bearings: one
## at a time stands there).
func _plan_roster() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = director.config.rng_seed
	var t := Tuning.story
	for w in wave_total():
		for j in _enemies_for_wave(w):
			_roster.append(_draw_character(w, rng))
			var side := 1.0 if (j + w) % 2 == 0 else -1.0
			var off := t.general_seat_clear_degrees + t.ringside_spacing_degrees * ((j >> 1) + 0.5)
			_seat_angles.append(DetMath.deg_to_rad(t.general_seat_degrees + side * off))


func roster_character(minion: int) -> StringName:
	return _roster[minion]


## The run's boss (&"" = none): the last wave's.
func roster_boss() -> StringName:
	var w := _wave_config(wave_total() - 1)
	return w.boss if w != null else &""


## Ringside minion `i` (spawn order) hasn't entered yet.
func minion_waiting(i: int) -> bool:
	var entered := _enemies_for_wave(wave) - _queue
	for w in wave:
		entered += _enemies_for_wave(w)
	return i >= entered


## Wave of ringside minion `i` (spawn order).
func minion_wave(i: int) -> int:
	var end := 0
	for w in wave_total():
		end += _enemies_for_wave(w)
		if i < end:
			return w
	return wave_total()


## The wave next in line: the first with a minion still waiting
## (wave_total() = none left).
func front_wave() -> int:
	var end := 0
	for w in wave_total():
		end += _enemies_for_wave(w)
		if minion_waiting(end - 1):
			return w
	return wave_total()


## A boss has come in this run (its entrance counts; stays true once beaten).
func boss_entered() -> bool:
	return not _boss_slots.is_empty()


func boss_waiting() -> bool:
	return roster_boss() != &"" and _boss_slots.is_empty()


## Seat of the fighter in `slot`: its minion index, BOSS_SEAT, or NO_SEAT
## (players, illusions, no ringside).
func seat_of_slot(slot: int) -> int:
	if not is_ringside():
		return NO_SEAT
	if is_boss_slot(slot):
		return BOSS_SEAT
	var first := 0
	for p in director.config.players:
		first = maxi(first, p.slot + 1)
	var i := slot - first
	return i if i >= 0 and i < _roster.size() else NO_SEAT


## Bearing of a seat from the ring's centre (unit, ground plane).
func seat_direction(seat: int) -> Vector3:
	var a := DetMath.deg_to_rad(Tuning.story.general_seat_degrees) if seat == BOSS_SEAT else _seat_angles[seat]
	return Vector3(DetMath.sin(a), 0.0, DetMath.cos(a))


func is_ended() -> bool:
	return _ended


## In story mode's stage clear window (cleared, the run ends when it closes).
func is_clearing() -> bool:
	return _clearing


## Minions in the whole run (every wave's count, bosses not included); 0
## when endless.
func planned_minions() -> int:
	var total := wave_total()
	if total < 0:
		return 0
	var n := 0
	for i in total:
		n += _enemies_for_wave(i)
	return n


func is_waves() -> bool:
	return cfg.structure == CoopConfig.Structure.WAVES


## Waves in the run: 1 for Brawl, -1 when endless.
func wave_total() -> int:
	if not is_waves():
		return 1
	if cfg.endless:
		return -1
	return maxi(cfg.waves.size(), 1)


func waves_cleared() -> int:
	return _waves_cleared


## The current wave is the run's last (never when endless).
func is_last_wave() -> bool:
	var total := wave_total()
	return total >= 0 and wave + 1 >= total


## True during the breather between two waves.
func in_break() -> bool:
	return _break_left >= 0


# --- internals -----------------------------------------------------------------

## Enemy count of wave `i`. Brawl: the whole run is wave 0.
func _enemies_for_wave(i: int) -> int:
	var w := _wave_config(i)
	if w != null and w.count > 0:
		return w.count
	if is_waves() and cfg.endless:
		var t := Tuning.coop
		return mini(cfg.enemy_count + floori(i * t.endless_count_growth), maxi(t.endless_max_count, cfg.enemy_count))
	return cfg.enemy_count


## CPU level of wave `i`'s enemies.
func _level_for_wave(i: int) -> int:
	var w := _wave_config(i)
	var level := cfg.enemy_level if cfg.enemy_level >= 0 else Tuning.cpu.default_level
	if w != null and w.level >= 0:
		level = w.level
	elif is_waves() and cfg.endless:
		level += floori(i / float(maxi(Tuning.coop.endless_waves_per_level, 1)))
	return Tuning.cpu.clamp_level(level)


## Character of wave `i`'s enemies (&"" = random per enemy).
func _character_for_wave(i: int) -> StringName:
	var w := _wave_config(i)
	if w != null and w.character != &"":
		return w.character
	return cfg.enemy_character


func _wave_config(i: int) -> WaveConfig:
	if is_waves() and i >= 0 and i < cfg.waves.size():
		return cfg.waves[i]
	return null


## Every enemy of the current wave is down: the run is cleared after the last
## wave (Brawl: its only one), otherwise the breather starts.
func _on_field_cleared() -> void:
	_waves_cleared += 1
	if is_waves():
		director.wave_cleared.emit(wave)
	if is_last_wave():
		_finish(true)
		return
	_begin_break()


## Wave break: revive the team, top everyone up, then wait for the next wave.
func _begin_break() -> void:
	var t := Tuning.coop
	_break_left = maxi(t.wave_break_frames, 1)
	_refill_wait = -1
	for f in director.fighters:
		if f.team != HUMAN_TEAM:
			continue
		f.revive_now(f.revived_health_ratio())
		f.restore(t.wave_heal_ratio, t.wave_ki_refill * Tuning.fighter.ki_bar_size)


## Run over. Story mode holds a clear for its clear window (StoryStage
## .hold_clear; tick_fight ends the run when it closes).
func _finish(cleared: bool) -> void:
	if cleared and director.story != null and director.story.hold_clear():
		_clearing = true
		_break_left = -1
		_refill_wait = -1
		return
	_ended = true
	director._end_run(cleared)


func _tick_fades() -> void:
	for f in director.fighters.duplicate():
		if f.team != ENEMY_TEAM or not f.is_ko() or f.is_illusion():
			continue
		if not _fading.has(f.slot):
			_fading[f.slot] = Tuning.coop.enemy_fade_frames
		_fading[f.slot] -= 1
		if _fading[f.slot] <= 0:
			_fading.erase(f.slot)
			if director.story != null:
				director.story.release_all(f)  # never leaves with gold (a world freeze hid its KO)
			director.remove_fighter(f)


func _tick_refill() -> void:
	if _queue <= 0 or director.field_size() >= field_cap_for(director.config):
		_refill_wait = -1
		return
	if _refill_wait < 0:
		_refill_wait = Tuning.coop.refill_delay_frames  # counted from the next tick
		return
	if _refill_wait > 0:
		_refill_wait -= 1
		return
	_refill_wait = -1
	_spawn_enemy(0)


## The waiting boss enters once enough of its wave is down (or nobody of it
## is standing), every minion has come in and the field has room.
func _tick_boss() -> void:
	if not _boss_pending or _queue > 0 or director.field_size() >= field_cap_for(director.config):
		return
	var w := _wave_config(wave)
	var alive := _alive(ENEMY_TEAM)
	var total := _enemies_for_wave(wave)
	var downed := total - _queue - alive
	var needed := ceili(total * Tuning.story.general_entry_ratio)
	if downed < needed and alive > 0:
		return
	if alive == 0:
		# The last KO's moment: counted on the fallen still fading.
		for left: int in _fading.values():
			if left > Tuning.coop.enemy_fade_frames - Tuning.story.general_entry_delay_frames:
				return
	_boss_pending = false
	var slot := _take_slot()
	_boss_slots.append(slot)  # before the spawn: _apply_mode_flags reads it
	var f := director.spawn_fighter(slot, w.boss, Tuning.cpu.clamp_level(w.boss_level), ENEMY_TEAM)
	if f == null:
		return
	f.reset_for_round(_entry_transform(slot, 0))
	f.target = director.pick_default_target(f)
	if alive == 0:
		f.begin_entry(Tuning.story.general_entrance_frames, is_ringside())
		for e in director.entities:
			# Nothing in flight at players who can't act. A Warden's real shield
			# is no shot: only its body can give it back.
			if e is CombatEntity and not (e is WardenShield and not e.ice):
				e.sim_dead = true
	else:
		f.begin_entry(_entry_frames(), is_ringside())
	if director.story != null:
		director.story.on_boss_spawned(f)


## Spawn one queued enemy; `k` spreads several spawned on the same tick.
func _spawn_enemy(k: int) -> void:
	_queue -= 1
	var slot := _take_slot()
	var character := _draw_character(wave, _rng)
	var f := director.spawn_fighter(slot, character, _level_for_wave(wave), ENEMY_TEAM)
	if director.story != null:
		director.story.on_minion_queued(f)
	if f == null:
		return
	f.reset_for_round(_entry_transform(slot, k))
	f.target = director.pick_default_target(f)
	f.begin_entry(_entry_frames(), is_ringside())


## Wave `i`'s character, drawn from `rng` when the wave leaves it open.
func _draw_character(i: int, rng: RandomNumberGenerator) -> StringName:
	var character := _character_for_wave(i)
	if character != &"":
		return character
	var ids := CharacterRegistry.ids()
	return ids[rng.randi_range(0, ids.size() - 1)]


func _entry_frames() -> int:
	return Tuning.story.ringside_entry_frames if is_ringside() else Tuning.coop.entry_frames


## Where the enemy in `slot` enters: in front of its seat, else _edge_transform.
func _entry_transform(slot: int, k: int) -> Transform3D:
	var seat := seat_of_slot(slot)
	if seat == NO_SEAT:
		return _edge_transform(k)
	return _edge_at(seat_direction(seat))


## The next enemy slot, stepping over the ones kept for illusions.
func _take_slot() -> int:
	if MatchDirector.is_illusion_slot(_next_slot):
		_next_slot = MatchDirector.ILLUSION_SLOT_END
	_next_slot += 1
	return _next_slot - 1


## On the ring edge, on the far side from team 0's centroid; the k-th spawn
## of a burst alternates sides by spawn_spread_degrees. Faces the centre.
func _edge_transform(k: int) -> Transform3D:
	var c := Vector3.ZERO
	var n := 0
	for f in director.fighters:
		if f.team == HUMAN_TEAM:
			c += f.global_position
			n += 1
	var away := Vector3.FORWARD
	if n > 0:
		c /= n
		var flat := Vector3(-c.x, 0.0, -c.z)
		if flat.length() > 0.001:
			away = flat.normalized()
	var t := Tuning.coop
	var step := DetMath.deg_to_rad(t.spawn_spread_degrees) * ((k + 1) >> 1) * (1.0 if k % 2 == 1 else -1.0)
	var a := DetMath.atan2(away.x, away.z) + step
	var dir := Vector3(DetMath.sin(a), 0.0, DetMath.cos(a))
	return _edge_at(dir)


## On the ring edge toward `dir` (unit, ground plane), facing the centre.
func _edge_at(dir: Vector3) -> Transform3D:
	var r := director.arena_radius - Tuning.fighter.body_radius - Tuning.coop.spawn_edge_inset
	return Transform3D(DetMath.looking_at(-dir), dir * r)


func _alive(team: int) -> int:
	var n := 0
	for f in director.fighters:
		if f.team == team and not f.is_ko() and not f.is_illusion():
			n += 1
	return n


func _emit_left() -> void:
	var left := enemies_left()
	if left != _last_left:
		_last_left = left
		director.enemies_left_changed.emit(left)


func save_state() -> Dictionary:
	# _fading saved with sorted keys: the snapshot (and StateHash) must not
	# depend on insertion order.
	var keys := _fading.keys()
	keys.sort()
	var fading := {}
	for k: int in keys:
		fading[k] = _fading[k]
	var s := {
		"queue": _queue, "next_slot": _next_slot, "refill_wait": _refill_wait,
		"fading": fading, "wave": wave, "ended": _ended,
		"waves_cleared": _waves_cleared, "break_left": _break_left,
		"last_left": _last_left, "rng": _rng.state,
		"boss_pending": _boss_pending, "boss_slots": _boss_slots.duplicate(),
	}
	if director.story != null:
		s["clearing"] = _clearing  # story only: plain co-op snapshots keep their shape
	return s


func load_state(s: Dictionary) -> void:
	_queue = s["queue"]
	_next_slot = s["next_slot"]
	_refill_wait = s["refill_wait"]
	_fading = s["fading"].duplicate()
	wave = s["wave"]
	_waves_cleared = s["waves_cleared"]
	_break_left = s["break_left"]
	_ended = s["ended"]
	_last_left = s["last_left"]
	_rng.state = s["rng"]
	_boss_pending = s["boss_pending"]
	_boss_slots = (s["boss_slots"] as PackedInt32Array).duplicate()
	_clearing = s.get("clearing", false)
