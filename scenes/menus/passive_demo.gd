class_name PassiveDemo
extends BoonDemo
## BoonDemo for the story shop's passive powers (StoryBuild.PASSIVES): the
## player's fighter with the passive `id` against one clan minion, under the
## real rules (a one-minion story stage of its own), so what is shown is
## what is sold:
##   second_wind     nearly out of health, takes a heavy and stays standing
##   gold_sense      a coin dropped farther than usual flies to them
##   ki_thief        hits on the minion fill the ki gauge
##   perfect_payout  dodges a punch at the last moment, coins drop
##   iron_skin       takes a knockdown and only flinches

## Gold the minion carries: enough for every loop's payout.
const MINION_GOLD := 100
## The minion's moves tried for a knockdown, first one that has it.
const KNOCKDOWN_ROLES: Array[StringName] = [&"heavy_low", &"heavy_high", &"heavy", &"finisher", &"dash_attack"]

var id := &""
## The passive did its work in some loop (tests).
var worked := false


static func create_for(character: StringName, p_id: StringName, color_index := -1) -> PassiveDemo:
	var d := PassiveDemo.new()
	d.name = "Demo"
	d.id = p_id
	d._character = character
	d._color = color_index
	return d


func _config() -> MatchConfig:
	var b := StoryBuild.empty()
	b["passives"] = [String(id)]
	var cfg := _config_with(MatchConfig.Mode.COOP, b)
	cfg.coop = CoopConfig.new()
	cfg.coop.structure = CoopConfig.Structure.WAVES
	cfg.coop.enemy_character = PARTNER_CHARACTER
	var wave := WaveConfig.new()
	wave.count = 1
	cfg.coop.waves.append(wave)
	cfg.story.gold_budget = MINION_GOLD
	return cfg


## The stage sends the minion in itself.
func _bring_partner() -> void:
	while partner() == null or partner().is_entering() or director.phase != MatchDirector.Phase.FIGHT:
		director.step()
	director.sources[director.fighters.find(partner())] = InputSource.new()


func _stand() -> void:
	var u := UiTheme.tuning()
	var me := fighter()
	match id:
		&"gold_sense":
			_stand_apart(_coin_distance())
			partner().visible = false  # only there to frame the coin
		&"iron_skin":
			_stand_apart(gap_for(_knockdown_move()))
		&"second_wind":
			var blow := partner().def.move(partner().def.heavy)
			_stand_apart(gap_for(blow))
			me.health = maxf(blow.damage * u.shop_demo_low_health, 2.0)
		_:
			_stand_apart(u.boon_demo_gap)
	me.ki = 0.0


## Past the usual magnet's reach, inside the passive's.
func _coin_distance() -> float:
	var near := Tuning.story.coin_magnet_radius
	return lerpf(near, near * StoryBuild.passive_amount(&"gold_sense"), UiTheme.tuning().shop_demo_coin_reach)


func _knockdown_move() -> MoveData:
	var d := partner().def
	for r in KNOCKDOWN_ROLES:
		var m := d.move(d.get(r))
		if m != null and m.knockdown:
			return m
	return d.move(d.heavy)


func _act(at: int) -> void:
	var u := UiTheme.tuning()
	var foe := partner()
	match id:
		&"second_wind":
			if _frame == at:
				foe._start_move_id(foe.def.heavy)
		&"iron_skin":
			if _frame == at:
				foe._start_move_id(_knockdown_move().id)
		&"gold_sense":
			if _frame == at:
				var coin := Pickup.new()
				director.spawn_entity(coin)
				coin.drop(Pickup.Kind.GOLD, roundi(StoryBuild.passive_amount(&"perfect_payout")),
						foe.global_position + Vector3.UP * u.shop_demo_coin_height, Vector3.ZERO)
		&"perfect_payout":
			var jab := foe.def.move(foe.def.light_string[0])
			if _frame == at:
				foe._start_move_id(jab.id)
			elif _frame == at + jab.startup - 1:
				_hands.dodge = InputFrame.Dodge.RIGHT
		&"ki_thief":
			var beat := _frame - at
			var on := beat >= 0 and beat < u.shop_demo_press_frames * fighter().def.light_string.size() \
					and beat % u.shop_demo_press_frames < u.shop_demo_press_frames / 2
			_hands.held = InputFrame.Btn.LIGHT if on else 0


func _watch() -> void:
	var me := fighter()
	var hit := me.health < me.tuning.max_health
	match id:
		&"second_wind":
			_ran = _ran or me.health <= 1.0
			worked = worked or (_ran and not me.is_ko())
		&"iron_skin":
			_ran = _ran or hit
			worked = _ran and me.state != Fighter.State.KNOCKDOWN and (worked or hit)
		&"gold_sense":
			_ran = _ran or not director.entities.is_empty()
			worked = worked or director.story.purse(ME) > 0
		&"perfect_payout":
			_ran = _ran or me.state == Fighter.State.DODGE
			worked = worked or not director.entities.is_empty()
		&"ki_thief":
			_ran = _ran or partner().health < partner().tuning.max_health
			worked = worked or me.ki > StoryBuild.passive_amount(&"ki_thief")
	performed = performed or _ran
	connected = worked
