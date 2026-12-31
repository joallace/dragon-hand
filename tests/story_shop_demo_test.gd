extends Node
## The story shop's pictures and live previews (StoryShopPanel): every item
## has its icon, every role a move can fill shows its input, every roster
## move's demo (BoonDemo) performs and connects, every passive's demo
## (PassiveDemo) shows the passive at work on every character and loops
## alike, and the preview follows the cursor, one live view at a time; by
## touch the first tap looks, the second buys. Run as a scene:
##   godot --headless res://tests/story_shop_demo_test.tscn

const MOVE_FRAMES := 600

var _failures := 0


func _ready() -> void:
	_test_pictures()
	_test_moves()
	_test_passives()
	await _test_preview()
	print("STORY SHOP DEMO TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _test_pictures() -> void:
	var missing: PackedStringArray = []
	for item in StoryItems.all():
		var arg := "brawler/brawler_throw" if item.kind == StoryItem.Kind.MOVE else "brawler"
		if StoryShopPanel.picture_of(item, arg) == null:
			missing.append(item.id)
	for badge: StringName in [&"badge_move", &"badge_ally", &"owned"]:
		if StoryShopPanel.icon(badge) == null:
			missing.append(badge)
	_check(missing.is_empty(), "every item has its picture %s" % [missing])
	_check(StoryBuild.ROLES.all(func(r: StringName) -> bool: return StoryBoonPanel.INPUTS.has(r)),
			"every role shows how its move is done")


## Frames of each of the first two loops.
func _play(d: BoonDemo) -> Array[int]:
	add_child(d)
	d.set_physics_process(false)
	var frames: Array[int] = [0, 0]
	for i in MOVE_FRAMES:
		frames[d.loops] += 1
		d.step()
		if d.loops > 1:
			break
	return frames


func _test_moves() -> void:
	var bad: PackedStringArray = []
	var refs := StoryBuild.all_role_moves()
	for ref in refs:
		var d := BoonDemo.create(&"brawler", ref)
		var frames := _play(d)
		if d.loops != 2 or frames[0] != frames[1] or not d.performed or not d.connected:
			bad.append("%s (%s, performed %s, connected %s)" % [ref, frames, d.performed, d.connected])
		d.free()
	_check(bad.is_empty(), "%d moves perform, connect and loop alike" % refs.size())
	for b in bad:
		print("  ", b)


func _test_passives() -> void:
	var bad: PackedStringArray = []
	for c in CharacterRegistry.ids() + CharacterRegistry.GENERAL_IDS:
		for id in StoryBuild.PASSIVES:
			var d := PassiveDemo.create_for(c, id)
			var frames := _play(d)
			if d.loops != 2 or frames[0] != frames[1] or not d.worked or d.fighter().is_ko():
				bad.append("%s on %s (%s, worked %s)" % [id, c, frames, d.worked])
			d.free()
	_check(bad.is_empty(), "every passive is seen at work on every character")
	for b in bad:
		print("  ", b)


func _index_of(shop: StoryShopPanel, id: StringName) -> int:
	for i in shop.row_count():
		if shop.row_item(i)[0] == id:
			return i
	return -1


func _test_preview() -> void:
	var r := StoryRun.create(77, [&"brawler"] as Array[StringName])
	r.goto_stage(1)
	r.players[0]["gold"] = 10000
	r.players[0]["health_permille"] = 500
	var shop := StoryShopPanel.create(r, 0)
	shop.persist = false
	shop.unlocked_override = []
	add_child(shop)
	shop.fit_to(1000.0, 600.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var gauge := shop.find_child("Gauge", true, false) as UpgradeGauge
	shop._focus_row(_index_of(shop, &"drink"))
	shop.start_live()
	_check(shop.live == null and is_equal_approx(gauge.filled, 0.5)
			and is_equal_approx(gauge.gain, Tuning.story.drink_heal_ratio), "a drink is a gauge: health now, and after")
	shop._focus_row(_index_of(shop, &"armor"))
	shop.buy_row(_index_of(shop, &"armor"))
	_check(gauge.filled == 1.0 and gauge.gain == 1.0, "an upgrade bought moves its gauge on")
	await get_tree().process_frame  # its tile takes the focus back
	shop._focus_row(_index_of(shop, &"second_wind"))
	_check(shop.live == null, "the live preview waits for the cursor to rest")
	shop.start_live()
	var demo := shop.live
	_check(demo is PassiveDemo, "a passive plays")
	shop.buy_row(_index_of(shop, &"second_wind"))
	_check(shop.live == demo, "buying it doesn't restart it")
	await get_tree().process_frame  # the focus comes back to the rebuilt tile
	_check(shop._status.text.begins_with("Bought"), "and it says so")
	shop.buy_row(_index_of(shop, &"second_wind"))
	_check(shop._status.text == StoryShopPanel.REASONS["owned"] or shop._status.text == StoryShopPanel.REASONS["sold out"],
			"a second press says why not")
	_check(shop.find_child("Row%d" % _index_of(shop, &"second_wind"), true, false).has_node("Owned"),
			"what is owned gets a tick")
	shop._focus_row(_index_of(shop, &"move"))
	shop.start_live()
	_check(shop.live is BoonDemo and not shop.live is PassiveDemo and not demo.is_inside_tree(),
			"a move plays in its place")
	shop._focus_row(_index_of(shop, &"ally"))
	shop.start_live()
	_check(shop.live is LobbyLineup, "the ally stands there")
	# Touch.
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	Prompts.note_event(tap)
	if _check(Prompts.touch_active(), "a finger makes touch the last device"):
		var i := _index_of(shop, &"gold_sense")
		var tile := shop.find_child("Row%d" % i, true, false) as Button
		tile.pressed.emit()
		_check(r.bought(0, &"gold_sense") == 0 and shop._shown[0] == &"gold_sense", "the first tap looks")
		tile.pressed.emit()
		_check(r.bought(0, &"gold_sense") == 1, "the second one buys")
	shop.queue_free()
	await get_tree().process_frame
