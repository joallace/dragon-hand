class_name MatchMusic
extends Node
## Tells the music what the match is doing (Music.set_signal / Music.fire),
## so the song playing can follow it: docs/music_hooks.md lists what songs
## do with these. Observes only; never touches gameplay state.
##
## One soundtrack for everyone on screen, so the signals describe the match,
## not one player: "the fighters" below are everyone in versus and the
## players' team in a co-op run (enemies fall all the time).
##
## Signals (read from sim state every frame, so right after any resim):
##   fighting       1 while a round is being fought, 0 in intro / outro
##   health_min     lowest health ratio among the fighters still standing
##   health_local   the same among this machine's players (= health_min when
##                  there are none): for songs that side with the player
##   ki_max         highest ki ratio among the fighters
##   charging       1 while any of them charges ki
##   combo          longest combo running (hits)
##   timer          round time left, 1 -> 0 (1 with no timer)
##   time_left      whole seconds left (Tuning.music.time_left_infinite with
##                  none)
##   round_number   from 1 (not `round`: a cue condition would read that as
##                  the function)
##   match_point    1 when a team needs one more round
##   final_round    1 when two teams do (this round decides the match)
##   paused         1 while the pause menu is open
##   wave           co-op: wave number, from 1 (0 in versus)
##   last_wave      co-op: 1 on the run's final wave
##   breather       co-op: 1 between waves
##   enemies_left   co-op: enemies still to beat in this wave
##   downed         co-op: players down or out
##   boss_in        co-op: 1 from the wave boss's entrance (story's general or
##                  final boss) until the run is over or starts again
## Events, immediate stream (cosmetic: deduplicated, muted in a resim):
##   hit, heavy_hit (unblocked hits), block, guard_break, perfect_dodge,
##   vanish (teleport / vanish), super, ultimate, ko, downed_player, revived,
##   fight (the round's FIGHT call; co-op: also each wave after a breather);
##   co-op: an enemy's defeat is enemy_ko (ko is one of the fighters), and
##   the others come from enemies too
## Events, confirmed stream (they go with banners):
##   round_start, round_end, match_end, wave_start, wave_clear, run_end,
##   final_ko (with the round_end that decides the match, or with run_end:
##   the match is over; match_end only comes after the outro)

## Fighter event kind -> music event.
const FIGHTER_EVENTS: Dictionary[StringName, StringName] = {
	&"guard_break": &"guard_break",
	&"perfect_dodge": &"perfect_dodge",
	&"teleport": &"vanish",
	&"vanish": &"vanish",
	&"super_start": &"super",
	&"ultimate_start": &"ultimate",
	&"ko": &"ko",
	&"downed": &"downed_player",
	&"revived": &"revived",
}
## Confirmed director event kind -> music event.
const FLOW_EVENTS: Dictionary[StringName, StringName] = {
	&"round_started": &"round_start",
	&"round_ended": &"round_end",
	&"match_ended": &"match_end",
	&"wave_started": &"wave_start",
	&"wave_cleared": &"wave_clear",
	&"run_ended": &"run_end",
}
const MATCH_POINT_TEAMS := 1
const FINAL_ROUND_TEAMS := 2

var director: MatchDirector
var hub: MatchEventHub
var pause_menu: PauseMenu


func _init() -> void:
	name = "MatchMusic"
	# The music keeps playing behind the pause menu and has to hear about it.
	process_mode = Node.PROCESS_MODE_ALWAYS


func setup(p_director: MatchDirector, p_hub: MatchEventHub, p_pause_menu: PauseMenu = null) -> void:
	director = p_director
	hub = p_hub
	pause_menu = p_pause_menu
	hub.bind_director(director)
	hub.fighter_event.connect(_on_fighter_event)
	hub.director_event.connect(_on_director_event)
	hub.confirmed_event.connect(_on_confirmed_event)
	publish()


func _exit_tree() -> void:
	Music.clear_signals()


func _process(_delta: float) -> void:
	if director != null:
		publish()


## Reads the match and publishes every signal (always all of them, whatever
## the mode: cue conditions may name any).
func publish() -> void:
	var t := Tuning.music
	var cfg := director.config
	var fighting := director.phase == MatchDirector.Phase.FIGHT
	var paused := director.paused or (pause_menu != null and pause_menu.is_open)

	var local: Array[int] = []
	if cfg != null:
		local = cfg.local_view_slots()
	var health_min := 1.0
	var health_local := 1.0
	var any_local := false
	var ki_max := 0.0
	var charging := false
	var combo := 0
	var downed := 0
	for f in director.fighters:
		if not is_instance_valid(f) or not _counts(f):
			continue
		if f.is_ko():
			downed += 1
			continue
		var ratio := f.health_ratio()
		health_min = minf(health_min, ratio)
		if f.slot in local:
			health_local = minf(health_local, ratio)
			any_local = true
		ki_max = maxf(ki_max, f.ki / f.ki_max())
		charging = charging or f.current_state_name() == &"charge"
		combo = maxi(combo, f.combo_hits)

	var timer := 1.0
	var time_left := t.time_left_infinite
	if cfg != null and not cfg.is_infinite_time():
		var rate := float(Tuning.match_rules.tick_rate)
		# Whole seconds, like the HUD clock: a value that moved every tick
		# would send the state to the song every time.
		time_left = ceilf(maxi(director.round_frames_left, 0) / rate)
		timer = clampf(time_left / cfg.round_time_seconds, 0.0, 1.0)

	var coop := director.coop
	var near_win := 0
	if coop == null and cfg != null:
		for won in director.wins:
			if won >= cfg.rounds_to_win - 1:
				near_win += 1

	Music.set_signal(&"fighting", float(fighting))
	Music.set_signal(&"health_min", health_min)
	Music.set_signal(&"health_local", health_local if any_local else health_min)
	Music.set_signal(&"ki_max", ki_max)
	Music.set_signal(&"charging", float(charging))
	Music.set_signal(&"combo", combo)
	Music.set_signal(&"timer", timer)
	Music.set_signal(&"time_left", time_left)
	Music.set_signal(&"round_number", director.round_number)
	Music.set_signal(&"match_point", float(near_win >= MATCH_POINT_TEAMS))
	Music.set_signal(&"final_round", float(near_win >= FINAL_ROUND_TEAMS))
	Music.set_signal(&"paused", float(paused))
	Music.set_signal(&"wave", coop.wave + 1 if coop != null else 0)
	Music.set_signal(&"last_wave", float(coop != null and coop.is_waves() and coop.is_last_wave()))
	Music.set_signal(&"breather", float(coop != null and coop.in_break()))
	Music.set_signal(&"enemies_left", coop.enemies_left() if coop != null else 0)
	Music.set_signal(&"downed", downed if coop != null else 0)
	Music.set_signal(&"boss_in", float(coop != null and coop.boss_entered()))


## Whether `f` is one of "the fighters" the signals describe (see header).
func _counts(f: Fighter) -> bool:
	return not f.is_illusion() and (director.coop == null or f.team == CoopRun.HUMAN_TEAM)


func _on_fighter_event(f: Fighter, kind: StringName, data: Dictionary) -> void:
	if kind == &"hit":
		if data.get("blocked", false):
			Music.fire(&"block")
		else:
			Music.fire(&"heavy_hit" if data.get("heavy", false) else &"hit")
	elif kind == &"ko" and not _counts(f):
		Music.fire(&"enemy_ko")
	elif FIGHTER_EVENTS.has(kind):
		Music.fire(FIGHTER_EVENTS[kind])


func _on_director_event(kind: StringName, data: Dictionary) -> void:
	var fight_call: bool = kind == &"phase_changed" and data["phase"] == MatchDirector.Phase.FIGHT
	# A co-op wave after a breather starts without a phase change.
	var next_wave: bool = kind == &"wave_started" and int(data.get("wave", 0)) > 0
	if fight_call or next_wave:
		_publish_with_event()
		Music.fire(&"fight")


func _on_confirmed_event(_tick: int, kind: StringName, _data: Dictionary) -> void:
	if FLOW_EVENTS.has(kind):
		_publish_with_event()
		Music.fire(FLOW_EVENTS[kind])
	if kind == &"run_ended" or (kind == &"round_ended" and _match_decided()):
		Music.fire(&"final_ko")


## The signals as they stand now, before a flow event fires: the sim emits
## it mid-tick, before this frame's publish(), and the cue it flips (calm on
## a KO, off on FIGHT!) must reach the song in the same push as the event,
## or the song reacts to them a slice apart.
func _publish_with_event() -> void:
	if director != null:
		publish()


## Whether a team has won the match (versus: the round that just ended
## decided it; the director counts the win before it reports the round).
func _match_decided() -> bool:
	var cfg := director.config
	if director.coop != null or cfg == null:
		return false
	for won in director.wins:
		if won >= cfg.rounds_to_win:
			return true
	return false
