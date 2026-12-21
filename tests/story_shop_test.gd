extends Node
## Story mode build step 4, the shop (docs/SPEC_story.md §4, §7, §11): item
## data, prices and their growth, max counts, gold never below zero, what
## each item does to the run (drink, max health, ki, armour, passives, a
## move into its role, the ally, the continue: spent on a wipe, only once),
## move offers (seeded, never the player's own move in that role, unlocked
## ones added), the unlocks file, the run's round trip with all of it, and
## the shop on the story screen. Run as a scene:
##   godot --headless res://tests/story_shop_test.tscn

var _failures := 0
var _save_path := ""
var _unlocks_path := ""


func _ready() -> void:
	var tmp := OS.get_cache_dir()
	_save_path = tmp.path_join("dragon_hand_shop_test_%d.dat" % OS.get_process_id())
	_unlocks_path = tmp.path_join("dragon_hand_shop_unlocks_%d.cfg" % OS.get_process_id())
	StorySave.path = _save_path
	StoryUnlocks.path = _unlocks_path
	StoryUnlocks.clear()
	var tests: Array[Callable] = [
		_test_items, _test_prices, _test_gold_never_negative, _test_effects, _test_caps, _test_moves,
		_test_ally, _test_continue, _test_unlocks, _test_round_trip, _test_screen,
	]
	for t in tests:
		t.call()
	StorySave.clear()
	StoryUnlocks.clear()
	StorySave.path = StorySave.DEFAULT_PATH
	StoryUnlocks.path = StoryUnlocks.DEFAULT_PATH
	Game.story_run = null
	print("STORY SHOP TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


## A run past its first stage, at the shop node before the next, with `gold`.
func _run(gold := 10000, character := &"brawler") -> StoryRun:
	var chars: Array[StringName] = [character]
	var r := StoryRun.create(77, chars)
	r.goto_stage(1)
	r.players[0]["gold"] = gold
	return r


func _test_items() -> void:
	var items := StoryItems.all()
	var kinds := {}
	for it in items:
		kinds[it.kind] = true
	_check(kinds.size() == StoryItem.Kind.size(), "every item kind is on sale")
	var passives_ok := true
	for p in StoryBuild.PASSIVES:
		var it := StoryItems.get_item(p)
		passives_ok = passives_ok and it != null and it.kind == StoryItem.Kind.PASSIVE
	_check(passives_ok, "every passive has its item")
	var sorted := true
	for i in range(1, items.size()):
		sorted = sorted and items[i - 1].order <= items[i].order
	_check(sorted, "items come in shop order")
	_check(ContentHash.data_paths().has(StoryItems.DIR + "drink.tres"), "the content hash covers the items")
	_check(StoryItems.of_kind(StoryItem.Kind.CONTINUE).max_count == 1, "one continue per run")


func _test_prices() -> void:
	var r := _run()
	var item := StoryItems.get_item(&"max_health")
	var p0 := r.price(0, item)
	_check(p0 == item.price, "the first purchase costs the item's price")
	r.buy(0, &"max_health")
	var p1 := r.price(0, item)
	_check(p1 == item.price * (100 + Tuning.story.price_growth) / 100, "each purchase raises the price by price_growth")
	var gold := int(r.players[0]["gold"])
	r.buy(0, &"max_health")
	_check(int(r.players[0]["gold"]) == gold - p1 and r.bought(0, &"max_health") == 2, "the price paid is the raised one")
	var closed := StoryRun.create(1, [&"brawler"] as Array[StringName])
	closed.players[0]["gold"] = 10000
	_check(closed.can_buy(0, &"drink") == "closed", "no shop before the first stage")
	closed.goto_stage(1)
	closed.in_stage = true
	_check(closed.can_buy(0, &"armor") == "closed", "no shop during a stage")


func _test_gold_never_negative() -> void:
	var r := _run(39)
	r.players[0]["health_permille"] = 500
	_check(not r.buy(0, &"drink") and int(r.players[0]["gold"]) == 39, "can't buy without the gold")
	r.players[0]["gold"] = StoryItems.get_item(&"drink").price
	_check(r.buy(0, &"drink") and int(r.players[0]["gold"]) == 0, "exactly enough gold buys it, down to 0")
	_check(r.can_buy(0, &"armor") == "not enough gold", "and then nothing more")
	_check(not r.buy(0, &"nothing_like_this"), "an unknown item can't be bought")


func _test_effects() -> void:
	var r := _run()
	r.players[0]["health_permille"] = 300
	r.players[0]["revived"] = true
	r.buy(0, &"drink")
	_check(int(r.players[0]["health_permille"]) == 300 + roundi(Tuning.story.drink_heal_ratio * 1000)
			and not bool(r.players[0]["revived"]), "a drink heals now (and the top-up comes back)")
	r.players[0]["health_permille"] = 1000
	r.players[0]["revived"] = false
	_check(r.can_buy(0, &"drink") == "health full", "no drink at full health")
	r.buy(0, &"max_health")
	r.buy(0, &"ki_bar")
	r.buy(0, &"armor")
	r.buy(0, &"second_wind")
	var b: Dictionary = r.players[0]["build"]
	_check(int(b["max_health_steps"]) == 1 and int(b["ki_bar_steps"]) == 1 and int(b["armor_steps"]) == 1
			and StoryBuild.has_passive(b, &"second_wind"), "upgrades and a passive join the build")
	_check(r.can_buy(0, &"second_wind") != "", "a passive is bought once")
	var cfg := r.stage_config()
	_check(cfg.story.build_for(0) == StoryBuild.normalized(b), "the stage config carries the build")


func _test_caps() -> void:
	var r := _run(1000000)
	var item := StoryItems.get_item(&"max_health")
	for i in item.max_count:
		r.buy(0, &"max_health")
	_check(r.can_buy(0, &"max_health") == "sold out", "max count reached: sold out")
	var bars := StoryRun.base_ki_bars(&"brawler")
	var room := Tuning.story.max_ki_bars - bars
	var got := 0
	while r.buy(0, &"ki_bar"):
		got += 1
	_check(got == mini(room, StoryItems.get_item(&"ki_bar").max_count), "ki bars stop at max_ki_bars or the max count")


func _test_moves() -> void:
	var r := _run()
	var offers := r.shop_moves(0)
	_check(offers.size() == Tuning.story.shop_move_offers, "the shop draws shop_move_offers moves")
	_check(offers == _run().shop_moves(0), "the same run and stop draw the same moves")
	var other := _run()
	other.goto_stage(2)
	var own_ok := true
	var def := CharacterRegistry.load_def(&"brawler")
	for ref in offers + other.shop_moves(0):
		var role := StoryBuild.role_of(ref)
		own_ok = own_ok and StoryBuild.resolve_move(ref).id != def.get(role)
	_check(own_ok, "never the player's own move in that role")
	var unlocked: Array[String] = []
	for ref in StoryBuild.all_role_moves():
		if not offers.has(ref) and StoryBuild.resolve_move(ref).id != def.get(StoryBuild.role_of(ref)):
			unlocked.append(ref)
			break
	var with_unlocked := r.shop_moves(0, unlocked)
	_check(with_unlocked.has(unlocked[0]) and with_unlocked.size() == offers.size() + 1, "unlocked moves are always offered")
	_check(r.can_buy(0, &"move", unlocked[0]) == "not offered", "a move not on offer can't be bought")
	var pick := offers[0]
	var role := StoryBuild.role_of(pick)
	_check(r.buy(0, &"move", pick), "buy an offered move")
	_check(String((r.players[0]["build"]["loadout"] as Dictionary).get(String(role), "")) == pick,
			"it goes into its role")
	_check(not r.shop_moves(0).has(pick), "the move now equipped is no longer offered")
	var cfg := r.stage_config()
	var back := MatchConfig.from_dict(cfg.to_dict())
	_check(back != null and back.story.build_for(0)["loadout"][String(role)] == pick,
			"the loadout survives the wire form")


func _test_ally() -> void:
	var r := _run()
	var who := r.ally_offer()
	_check(who in CharacterRegistry.ids() and who == _run().ally_offer(), "the ally on offer is drawn from the seed")
	_check(r.can_buy(0, &"ally", "nobody") == "not offered", "only the offered ally can be hired")
	var price := r.price(0, StoryItems.get_item(&"ally"))
	_check(r.buy(0, &"ally", String(who)) and StringName(r.ally["character"]) == who and int(r.ally["owner"]) == 0,
			"hire the ally")
	_check(r.given_gold == price, "gold spent on an ally counts as given (endings)")
	_check(r.can_buy(0, &"ally", String(who)) == "ally hired", "one ally at a time")
	var full := StoryRun.create(1, [&"brawler", &"titan", &"bulk", &"sprite"] as Array[StringName])
	full.goto_stage(1)
	full.players[0]["gold"] = 10000
	_check(full.can_buy(0, &"ally", String(full.ally_offer())) == "team full", "no ally when the team is full")


func _wipe(r: StoryRun) -> Dictionary:
	return {"stage": r.stage, "cleared": false, "slots": {0: {"health_permille": 0, "out": true,
			"revive_permille": 300, "gold": 55}}}


func _test_continue() -> void:
	var r := _run()
	r.players[0]["health_permille"] = 640
	var gold := int(r.players[0]["gold"])
	r.apply_result(_wipe(r))
	_check(r.result == StoryRun.LOST, "without a continue a wipe ends the run")
	r = _run()
	r.players[0]["health_permille"] = 640
	_check(r.buy(0, &"continue") and r.continues == 1, "buy the continue")
	gold = int(r.players[0]["gold"])
	_check(r.can_buy(0, &"continue") == "sold out", "only one per run")
	r.begin_stage()
	r.apply_result(_wipe(r))
	_check(not r.is_over() and r.stage == 1 and r.retrying and r.continues == 0,
			"a wipe spends the continue: the same stage again")
	_check(int(r.players[0]["health_permille"]) == 640 and int(r.players[0]["gold"]) == gold,
			"with the health and gold the team had on entering it")
	# The retry stands on the fight (no shop); at the next shop it is still gone.
	var later := StoryRun.from_dict(r.to_dict())
	later.goto_stage(2)
	_check(later.shop_open() and later.can_buy(0, &"continue") == "sold out", "and it can't be bought again")
	r.apply_result(_wipe(r))
	_check(r.result == StoryRun.LOST, "a second wipe ends the run")
	var team := StoryRun.create(3, [&"brawler", &"titan"] as Array[StringName])
	team.goto_stage(1)
	for p in team.players:
		p["gold"] = 10000
	team.buy(0, &"continue")
	team.continues = 0  # spent on a wipe
	_check(team.can_buy(1, &"continue") == "sold out", "one continue per run for the whole team")


func _test_unlocks() -> void:
	StoryUnlocks.clear()
	_check(StoryUnlocks.moves().is_empty(), "no unlocks at first")
	var ref := StoryBuild.all_role_moves()[3]
	_check(StoryUnlocks.unlock_move(ref) and StoryUnlocks.moves() == ([ref] as Array[String]), "a bought move is unlocked")
	StoryUnlocks.unlock_move(ref)
	_check(StoryUnlocks.moves().size() == 1, "unlocking twice keeps one entry")
	var cfg := ConfigFile.new()
	cfg.load(StoryUnlocks.path)
	cfg.set_value(StoryUnlocks.SECTION, "moves", PackedStringArray([ref, "nobody/nothing"]))
	cfg.save(StoryUnlocks.path)
	_check(StoryUnlocks.moves() == ([ref] as Array[String]), "refs that no longer resolve are left out")
	StoryUnlocks.clear()


func _test_round_trip() -> void:
	var r := _run()
	r.players[0]["health_permille"] = 700
	r.buy(0, &"max_health")
	r.buy(0, &"iron_skin")
	r.buy(0, &"move", r.shop_moves(0)[1])
	r.buy(0, &"ally", String(r.ally_offer()))
	r.buy(0, &"continue")
	r.picked_gold = 345
	var back := StoryRun.from_dict(bytes_to_var(var_to_bytes(r.to_dict())))
	_check(back != null and back.to_dict() == r.to_dict(), "a run with a build, an ally and a continue round-trips")
	var good := r.to_dict()
	var cases := {
		"a bad build": func(d: Dictionary) -> void: d["players"][0]["build"]["passives"] = ["flight"],
		"a bad loadout": func(d: Dictionary) -> void: d["players"][0]["build"]["loadout"] = {"super1": "x/y"},
		"an unknown item count": func(d: Dictionary) -> void: d["players"][0]["bought"] = {"cake": 1},
		"a negative count": func(d: Dictionary) -> void: d["players"][0]["bought"] = {"drink": -1},
		"an ally of nobody": func(d: Dictionary) -> void: d["ally"]["owner"] = 3,
		"an unknown ally": func(d: Dictionary) -> void: d["ally"]["character"] = "nobody",
		"two continues": func(d: Dictionary) -> void: d["continues"] = 2,
		"old format": func(d: Dictionary) -> void: d["format"] = 1,
	}
	for label: String in cases:
		var d: Dictionary = good.duplicate(true)
		(cases[label] as Callable).call(d)
		_check(StoryRun.from_dict(d) == null, "from_dict rejects %s" % label)
	var sc := r.stage_config().story.to_dict()
	sc["builds"][0]["build"]["armor_steps"] = "lots"
	_check(StoryStageConfig.from_dict(sc) == null, "StoryStageConfig rejects a bad build")


func _spawn_screen() -> StoryScreen:
	for c in get_children():
		remove_child(c)
		c.free()
	var s := (load(Game.SCENE_STORY) as PackedScene).instantiate() as StoryScreen
	s.navigate = func(_p: String) -> void: pass
	add_child(s)
	return s


func _test_screen() -> void:
	StorySave.clear()
	var fresh := StoryRun.create(9, [&"brawler"] as Array[StringName])
	Game.story_run = fresh
	var s := _spawn_screen()
	_check(s.find_child("ShopButton", true, false) == null, "no Shop before the first stage")
	var r := _run(500)
	r.players[0]["health_permille"] = 400
	Game.story_run = r
	s = _spawn_screen()
	_check(s.find_child("ShopButton", true, false) != null, "the map offers the Shop on a shop node")
	s.open_shop()
	var shop := s.find_child("Shop", true, false) as StoryShopPanel
	if not _check(shop != null and s.find_child("MapPanel", true, false) == null,
			"Shop opens the shop in place of the map's panel"):
		return
	_check(shop.row_count() >= StoryItems.all().size() - 1 + Tuning.story.shop_move_offers,
			"a row per item and per move offer")
	var drink_row := -1
	for i in shop.row_count():
		if shop.row_item(i)[0] == &"drink":
			drink_row = i
	var price := shop.find_child("Row%d" % drink_row, true, false).get_node("PriceRow/Price") as Label
	_check(price.text == str(StoryItems.get_item(&"drink").price)
			and (shop.find_child("Gold", true, false) as Label).text == str(r.players[0]["gold"]),
			"prices and the gold held are a coin and a number")
	var gold := int(r.players[0]["gold"])
	_check(shop.buy_row(drink_row) and int(r.players[0]["gold"]) == gold - StoryItems.get_item(&"drink").price,
			"pressing a row buys it")
	var saved := StorySave.load_run()
	_check(saved["status"] == StorySave.Status.OK and int(saved["run"].players[0]["gold"]) == int(r.players[0]["gold"]),
			"every purchase saves the run")
	var move_row := -1
	for i in shop.row_count():
		if shop.row_item(i)[0] == &"move":
			move_row = i
	r.players[0]["gold"] = 10000
	var ref: String = shop.row_item(move_row)[1]
	_check(shop.buy_row(move_row) and StoryUnlocks.moves().has(ref), "a bought move is unlocked for good")
	r.players[0]["gold"] = 0
	shop.refresh()
	_check(not shop.buy_row(0), "a row the player can't afford isn't bought")
	shop._close()
	_check(s.find_child("MapPanel", true, false) != null and s.find_child("Shop", true, false) == null,
			"Done goes back to the map")
	r.continues = 1
	r.begin_stage()
	r.apply_result(_wipe(r))
	s = _spawn_screen()
	_check(s.find_child("Retry", true, false) != null and s.find_child("FightButton", true, false) != null,
			"after a spent continue the map offers the retry")
	Game.story_run = null
