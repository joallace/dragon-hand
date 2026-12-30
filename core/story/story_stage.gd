class_name StoryStage
extends RefCounted
## A story stage's gold and health drops (docs/SPEC_story.md §5), owned by
## the MatchDirector (`director.story`, null outside story mode) next to
## CoopRun and saved with it. Sim state: integers, seeded RNG, no clock.
##
## Gold budget (§5.1): MatchConfig.story.gold_budget is split evenly over the
## stage's minions (every wave's, in spawn order; the remainder goes to the
## last), the general carries story.general_gold on top. A carrier
## releases gold_per_drop each time its health crosses the matching share
## (integer permille steps), and whatever is left on its KO; who hit it
## doesn't matter. Health drops (§5.3): story.health_drops minions, picked
## from the stage seed at the start, drop a health orb on their KO; a dragon
## general drops a big one when its health reaches general_health_drop_at
## and another when beaten.
##
## Pickups (gameplay/story/Pickup) are collected through taker_for/collect:
## a coin adds to the taker's purse, an orb heals the taker. The collecting
## fighter emits `event` &"pickup_collected" {kind, value, position} (the
## hub's keyed stream: sounds, HUD pops).
##
## Clear window (§5.3): when the last enemy falls, CoopRun asks
## hold_clear() instead of ending the run: for Tuning.story.stage_clear_frames
## every pickup flies to a taker, then end_clear() hands out what is left
## (coins to the nearest teammate, orbs to a hurt one or lost) and the run
## ends. Versus and plain co-op never create a StoryStage.

var director: MatchDirector
var cfg: StoryStageConfig

## Team-0 slot -> gold picked up this stage.
var _purse: Dictionary = {}
## Enemy slot -> [gold carried at spawn, gold drops released, KO orb heal
## (permille, 0 = none), gold left, mid-fight orb heal (permille, 0 = none
## or dropped)]
var _carriers: Dictionary = {}
## Minions spawned so far this stage (index of the next one).
var _minions_spawned: int = 0
## Gold released by carriers / lost to expired coins this stage.
var _dropped_gold: int = 0
var _expired_gold: int = 0
## Team-0 slots that used their Second wind this stage (slot -> true).
var _second_wind: Dictionary = {}
## Final boss forms whose orb is out (his boss_phase when it dropped).
var _phase_orbs: int = 0
## Clear window frames left; -1 = not in the window.
var _clear_left: int = -1
## Scatter RNG (state, saved).
var _rng := RandomNumberGenerator.new()
## Derived at stage start from the config (not state): gold per minion
## index, and the minion indices that carry an orb.
var _shares := PackedInt32Array()
var _orb_minions: Dictionary = {}


func _init(p_director: MatchDirector) -> void:
	director = p_director
	cfg = director.config.story


## Stage start (director._start_round, before CoopRun.start spawns enemies).
func start() -> void:
	_purse.clear()
	for p in director.config.players:
		_purse[p.slot] = 0
	_carriers.clear()
	_minions_spawned = 0
	_dropped_gold = 0
	_expired_gold = 0
	_second_wind.clear()
	_phase_orbs = 0
	_clear_left = -1
	_rng.seed = _mix_seed(director.config.rng_seed, 0x5EED601D)
	_plan(director.coop.planned_minions() if director.coop != null else 0)


## Split the budget over `minions` and pick the orb carriers.
func _plan(minions: int) -> void:
	_shares = PackedInt32Array()
	_orb_minions.clear()
	if minions <= 0:
		return
	_shares.resize(minions)
	var each := cfg.gold_budget / minions
	_shares.fill(each)
	_shares[minions - 1] += cfg.gold_budget - each * minions
	var pick := RandomNumberGenerator.new()
	pick.seed = _mix_seed(director.config.rng_seed, 0x0B5)
	var bag: Array[int] = []
	for i in minions:
		bag.append(i)
	for k in mini(cfg.health_drops, minions):
		var j := pick.randi_range(0, bag.size() - 1)
		_orb_minions[bag[j]] = true
		bag.remove_at(j)


static func _mix_seed(s: int, salt: int) -> int:
	return (s * 1103515245 + salt) & 0x7FFFFFFF


## CoopRun took the next minion off its queue (`f` = the spawned fighter,
## null if the spawn failed: its share is skipped, the indices stay aligned).
func on_minion_queued(f: Fighter) -> void:
	var i := _minions_spawned
	_minions_spawned += 1
	if f != null:
		_carry(f, _shares[i] if i < _shares.size() else 0,
				Tuning.story.health_drop_permille if _orb_minions.has(i) else 0, 0)


## CoopRun spawned the wave's boss: story.general_gold. A dragon general
## (CharacterRegistry.GENERAL_IDS) also carries two big health orbs (§5.3):
## one at general_health_drop_at, one when beaten. The final boss drops one
## as each phase change starts and none when beaten (_drop_phase_orbs).
func on_boss_spawned(f: Fighter) -> void:
	var orb := Tuning.story.boss_health_drop_permille \
			if f.def != null and CharacterRegistry.is_general(f.def.id) else 0
	_carry(f, cfg.general_gold, orb, orb)


func _carry(f: Fighter, gold: int, orb: int, mid_orb: int) -> void:
	if gold > 0 or orb > 0 or mid_orb > 0:
		_carriers[f.slot] = [gold, 0, orb, gold, mid_orb]


## Once per tick after combat (MatchDirector.step): carriers release what
## their health lost.
func sim_tick(_tick: int) -> void:
	_drop_phase_orbs()
	if _carriers.is_empty():
		return
	var per := maxi(Tuning.story.gold_per_drop, 1)
	for f in director.fighters:
		if not _carriers.has(f.slot):
			continue
		var c: Array = _carriers[f.slot]
		var total: int = c[0]
		if f.is_ko():
			release_all(f)
			continue
		var left := clampi(ceili(f.health_ratio() * StoryStageConfig.FULL_PERMILLE), 0, StoryStageConfig.FULL_PERMILLE)
		if int(c[4]) > 0 and left <= Tuning.story.general_health_drop_at:
			_spawn(Pickup.Kind.HEALTH, int(c[4]), _drop_point(f))
			c[4] = 0
		if total <= 0:
			continue
		var lost := StoryStageConfig.FULL_PERMILLE - left
		var due := mini(lost * total / (per * StoryStageConfig.FULL_PERMILLE), total / per)
		if due > int(c[1]):
			# Capped by what it still carries (Perfect payout may have shaken some loose).
			var amount := mini((due - int(c[1])) * per, int(c[3]))
			c[1] = due
			if amount > 0:
				c[3] = int(c[3]) - amount
				_release_gold(f, amount, _drop_point(f))


## A big orb as the final boss's phase change starts (§5.3): while he can't
## act, so there is time to take it.
func _drop_phase_orbs() -> void:
	for f in director.fighters:
		if f.boss and not f.is_ko() and not f.base_def().phase_defs.is_empty() and f.boss_phase > _phase_orbs:
			_phase_orbs = f.boss_phase
			_spawn(Pickup.Kind.HEALTH, Tuning.story.boss_health_drop_permille, _drop_point(f))


## Carrier `f` is down (or leaving the field): drop all the gold it still
## carries and its health orbs (a general beaten in one blow still drops
## its mid-fight orb too).
func release_all(f: Fighter) -> void:
	if not _carriers.has(f.slot):
		return
	var c: Array = _carriers[f.slot]
	_carriers.erase(f.slot)
	var at := _drop_point(f)
	if int(c[3]) > 0:
		_release_gold(f, int(c[3]), at)
	if int(c[4]) > 0:
		_spawn(Pickup.Kind.HEALTH, int(c[4]), at)
	if int(c[2]) > 0:
		_spawn(Pickup.Kind.HEALTH, int(c[2]), at)


## Perfect payout (story passive): carrier `f` drops up to `amount` of the
## gold it still carries now (out of the budget, never on top of it).
func shake_loose(f: Fighter, amount: int) -> void:
	if not _carriers.has(f.slot) or amount <= 0:
		return
	var c: Array = _carriers[f.slot]
	var n := mini(amount, int(c[3]))
	if n <= 0:
		return
	c[3] = int(c[3]) - n
	_release_gold(f, n, _drop_point(f))


## Second wind (story passive): true the first time `slot` asks this stage.
func use_second_wind(slot: int) -> bool:
	if _second_wind.has(slot):
		return false
	_second_wind[slot] = true
	return true


static func _drop_point(f: Fighter) -> Vector3:
	return f.global_position + Vector3.UP * Tuning.story.pickup_spawn_height


## Pop `amount` gold as coins_per_release coins (fewer for little gold or
## past coin_max_alive: then bigger coins). The carrier `f` emits `event`
## &"gold_dropped" {value, position} (presentation: the coin_drop sound).
func _release_gold(f: Fighter, amount: int, at: Vector3) -> void:
	var t := Tuning.story
	var room := maxi(t.coin_max_alive - _alive_coins(), 1)
	var n := clampi(mini(t.coins_per_release, amount), 1, room)
	var each := amount / n
	for i in n:
		_spawn(Pickup.Kind.GOLD, each + (amount - each * n if i == n - 1 else 0), at)
	_dropped_gold += amount
	f.event.emit(&"gold_dropped", {"value": amount, "position": at})


func _spawn(kind: Pickup.Kind, value: int, at: Vector3) -> void:
	var t := Tuning.story
	var a := _rng.randf() * TAU
	var speed := t.pickup_scatter_speed * (0.5 + 0.5 * _rng.randf())
	var vel := Vector3(DetMath.sin(a) * speed, t.pickup_pop_speed, DetMath.cos(a) * speed)
	var p := Pickup.new()
	director.spawn_entity(p)
	p.drop(kind, value, at, vel)
	p.homing = _clear_left >= 0


func _alive_coins() -> int:
	var n := 0
	for e in director.entities:
		if e is Pickup and not e.sim_dead and (e as Pickup).kind == Pickup.Kind.GOLD:
			n += 1
	return n


# --- collecting ------------------------------------------------------------------

## Can `f` take pickup `p` now: a standing team-0 fighter, not reeling from
## a hit; a health orb only when hurt.
static func can_take(f: Fighter, p: Pickup) -> bool:
	if f.team != CoopRun.HUMAN_TEAM or f.is_ko() or f.is_entering() or f.is_illusion():
		return false
	var s := f.current_state_name()
	if s == &"hitstun" or s == &"knockdown" or s == &"guard_break" or s == &"thrown":
		return false
	return p.kind != Pickup.Kind.HEALTH or f.health < f.tuning.max_health


## Nearest fighter that can take `p` within `radius` (ground plane); ties go
## to the lowest slot. null if none. `magnet`: the coin magnet's reach, which
## the Gold sense passive multiplies for its owner.
func taker_for(p: Pickup, radius: float, magnet := false) -> Fighter:
	var best: Fighter = null
	var best_d := INF
	var sense := maxf(StoryBuild.passive_amount(&"gold_sense"), 1.0) if magnet else 1.0
	for f in director.fighters:
		if not can_take(f, p):
			continue
		var d := _flat_dist2(f.global_position, p.global_position)
		var r := radius * sense if magnet and f.has_passive(&"gold_sense") else radius
		if d > r * r:
			continue
		if best == null or d < best_d or (d == best_d and f.slot < best.slot):
			best = f
			best_d = d
	return best


## Nearest team-0 fighter in any state (the clear window's fallback for
## coins: they are never wasted); ties to the lowest slot.
func nearest_teammate(at: Vector3) -> Fighter:
	var best: Fighter = null
	var best_d := INF
	for f in director.fighters:
		if f.team != CoopRun.HUMAN_TEAM or f.is_illusion():
			continue
		var d := _flat_dist2(f.global_position, at)
		if best == null or d < best_d or (d == best_d and f.slot < best.slot):
			best = f
			best_d = d
	return best


static func _flat_dist2(a: Vector3, b: Vector3) -> float:
	var dx := a.x - b.x
	var dz := a.z - b.z
	return dx * dx + dz * dz


## `f` takes `p`: gold to its purse or the orb's heal, then `p` is gone.
func collect(p: Pickup, f: Fighter) -> void:
	if p.sim_dead:
		return
	p.sim_dead = true
	if p.kind == Pickup.Kind.GOLD:
		var to := cfg.purse_slot(f.slot)  # a hired ally's gold goes to its hirer
		if director.config_index(to) < 0:
			to = f.slot  # a purse nobody reads would lose the gold
		_purse[to] = int(_purse.get(to, 0)) + p.value
	else:
		f.restore(p.value / float(StoryStageConfig.FULL_PERMILLE), 0.0)
	f.event.emit(&"pickup_collected", {"kind": int(p.kind), "value": p.value, "position": p.global_position})


## `p` ran out of time: gone, a coin's gold lost.
func expire(p: Pickup) -> void:
	if p.sim_dead:
		return
	p.sim_dead = true
	if p.kind == Pickup.Kind.GOLD:
		_expired_gold += p.value


# --- clear window ----------------------------------------------------------------

## The last enemy fell (CoopRun): open the clear window. True = CoopRun waits
## for clear_tick() to say it closed.
func hold_clear() -> bool:
	_clear_left = maxi(Tuning.story.stage_clear_frames, 1)
	for e in director.entities:
		if e is Pickup:
			(e as Pickup).homing = true
		elif e is CombatEntity:
			e.sim_dead = true
	return true


func in_clear_window() -> bool:
	return _clear_left >= 0


func clear_frames_left() -> int:
	return maxi(_clear_left, 0)


## One tick of the window (CoopRun.tick_fight). True once it closed: every
## pickup left was handed out (end_clear) and the run can end.
func clear_tick() -> bool:
	if _clear_left < 0:
		return true
	_clear_left -= 1
	if _clear_left > 0:
		return false
	end_clear()
	return true


## Hand out every pickup still on the field: coins to the nearest teammate,
## orbs to the nearest hurt one (lost when nobody is hurt).
func end_clear() -> void:
	_clear_left = -1
	for e in director.entities:
		var p := e as Pickup
		if p == null or p.sim_dead:
			continue
		var f := taker_for(p, INF)
		if f == null and p.kind == Pickup.Kind.GOLD:
			f = nearest_teammate(p.global_position)
		if f != null:
			collect(p, f)
		else:
			p.sim_dead = true


# --- results -------------------------------------------------------------------

## Gold `slot` picked up this stage.
func purse(slot: int) -> int:
	return int(_purse.get(slot, 0))


## Gold every carrier has released so far / lost to expiry.
func dropped_gold() -> int:
	return _dropped_gold


func expired_gold() -> int:
	return _expired_gold


## Gold still carried by enemies on the field (not released yet).
func carried_gold() -> int:
	var n := 0
	for c: Array in _carriers.values():
		n += int(c[3])
	return n


## True if enemy `slot` carries a health orb it drops when beaten.
func carries_orb(slot: int) -> bool:
	return _carriers.has(slot) and int(_carriers[slot][2]) > 0


## True if enemy `slot` still carries a mid-fight orb (a general above
## general_health_drop_at).
func carries_mid_orb(slot: int) -> bool:
	return _carriers.has(slot) and int(_carriers[slot][4]) > 0


func save_state() -> Dictionary:
	return {
		"purse": _sorted(_purse), "carriers": _sorted(_carriers, true),
		"minions_spawned": _minions_spawned, "dropped": _dropped_gold, "expired": _expired_gold,
		"clear_left": _clear_left, "rng": _rng.state, "second_wind": _sorted(_second_wind),
		"phase_orbs": _phase_orbs,
	}


func load_state(s: Dictionary) -> void:
	_purse = s["purse"].duplicate()
	_carriers = s["carriers"].duplicate(true)
	_minions_spawned = s["minions_spawned"]
	_dropped_gold = s["dropped"]
	_expired_gold = s["expired"]
	_clear_left = s["clear_left"]
	_rng.state = s["rng"]
	_second_wind = s["second_wind"].duplicate()
	_phase_orbs = s["phase_orbs"]
	if _shares.is_empty() and director.coop != null:
		_plan(director.coop.planned_minions())


## Copy of `d` with sorted keys (the snapshot hash must not depend on
## insertion order).
static func _sorted(d: Dictionary, deep := false) -> Dictionary:
	var keys := d.keys()
	keys.sort()
	var out := {}
	for k: Variant in keys:
		out[k] = d[k].duplicate() if deep else d[k]
	return out
