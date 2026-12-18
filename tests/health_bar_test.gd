extends Node
## Layered (BT3-style) health bars: bar counts per character (and the
## max-health fallback), which layer a
## health ratio is in and how full, layer colours, the damage trail and the
## layer-break flash, and a real match HUD giving each panel its fighter's
## bar count.
##   godot --headless res://tests/health_bar_test.tscn

var _ok := true


func _check(cond: bool, what: String) -> void:
	if not cond:
		_ok = false
		printerr("FAIL: ", what)
	else:
		print("PASS ", what)


func _ready() -> void:
	var t := Tuning.hud
	var per := t.health_per_bar
	_check(per > 0.0, "health_per_bar is on by default")
	_check(HudHealthBar.bar_count(per * 4.0) == 4, "4x per-bar health = 4 bars")
	_check(HudHealthBar.bar_count(per * 3.4) == 3 and HudHealthBar.bar_count(per * 4.6) == 5, "bar count rounds")
	_check(HudHealthBar.bar_count(1.0) == 1, "at least one bar")
	_check(HudHealthBar.bar_count(per * 1000.0) == t.health_max_bars, "bar count capped")
	var want := {&"brawler": 3, &"titan": 3, &"bulk": 4, &"sprite": 2}
	for g in CharacterRegistry.GENERAL_IDS:
		want[g] = 5  # bosses (SPEC_story §10.1)
	for id in CharacterRegistry.all_ids():
		var d := CharacterRegistry.load_def(id)
		var n := HudHealthBar.bars_for(d, d.build_tuning(Tuning.fighter).max_health)
		_check(n == want.get(id, -1), "%s has %d health bars (got %d)" % [id, want.get(id, -1), n])
	_check(HudHealthBar.bars_for(null, Tuning.fighter.max_health) == HudHealthBar.bar_count(Tuning.fighter.max_health), "no def: bars from max health")
	_check(HudHealthBar.bars_for(CharacterDef.new(), 1000.0) == HudHealthBar.bar_count(1000.0), "def without a count: bars from max health")

	# Layer index / fill.
	_check(HudHealthBar.layer_at(1.0, 4) == 3 and is_equal_approx(HudHealthBar.layer_fill(1.0, 4), 1.0), "full health = top layer, full")
	_check(HudHealthBar.layer_at(0.75, 4) == 2 and is_equal_approx(HudHealthBar.layer_fill(0.75, 4), 1.0), "exact boundary = the lower layer, full")
	_check(HudHealthBar.layer_at(0.6, 4) == 2 and is_equal_approx(HudHealthBar.layer_fill(0.6, 4), 0.4), "0.6 of 4 bars = layer 2 at 40%")
	_check(HudHealthBar.layer_at(0.1, 4) == 0 and is_equal_approx(HudHealthBar.layer_fill(0.1, 4), 0.4), "0.1 of 4 bars = last layer at 40%")
	_check(HudHealthBar.layer_at(0.0, 4) == 0 and HudHealthBar.layer_fill(0.0, 4) == 0.0, "empty")
	_check(HudHealthBar.layer_at(0.5, 1) == 0 and is_equal_approx(HudHealthBar.layer_fill(0.5, 1), 0.5), "one bar = plain ratio")

	# Colours: distinct per layer, under-colour = next layer dimmed.
	_check(HudHealthBar.layer_color(0) != HudHealthBar.layer_color(1), "layers have their own colours")
	_check(HudHealthBar.under_color(0) == t.bar_bg_color, "under the last layer: empty bar")
	_check(HudHealthBar.under_color(2).v < HudHealthBar.layer_color(1).v, "under a layer: the next one, dimmed")

	# Trail + flash on a live bar.
	var hb := HudHealthBar.new()
	hb.size = Vector2(300, 24)
	add_child(hb)
	hb.bars = 4
	hb.set_ratio(1.0, true)
	hb.set_ratio(0.9)
	_check(hb.flash_left() == 0.0, "a hit inside the layer doesn't flash")
	_check(is_equal_approx(hb.trail, 1.0), "trail stays behind after a hit")
	hb.set_ratio(0.6)
	_check(hb.flash_left() > 0.0, "breaking a layer flashes")
	hb._process(t.health_trail_delay + 0.01)
	for i in 600:
		hb._process(1.0 / 60.0)
	_check(is_equal_approx(hb.trail, 0.6) and hb.flash_left() == 0.0, "trail catches up, flash ends")
	hb.set_ratio(0.9)
	_check(is_equal_approx(hb.trail, 0.9) and hb.flash_left() == 0.0, "healing: no trail, no flash")
	hb.set_ratio(0.1, true)
	_check(hb.flash_left() == 0.0, "instant set doesn't flash")

	# Low health: the last layer (one bar: under health_one_bar_low_ratio).
	_check(HudHealthBar.is_low_health(0.2, 4) and not HudHealthBar.is_low_health(0.3, 4), "4 bars: low on the last layer only")
	_check(HudHealthBar.is_low_health(1.0 / 3.0, 3) and not HudHealthBar.is_low_health(0.34, 3), "3 bars: a full last layer is low")
	_check(not HudHealthBar.is_low_health(0.0, 4), "KO'd is not low (no glow on an empty bar)")
	var one := t.health_one_bar_low_ratio
	_check(HudHealthBar.is_low_health(one, 1) and not HudHealthBar.is_low_health(one + 0.05, 1), "one bar: low at health_one_bar_low_ratio")
	# The glow pulses while low, and is off otherwise.
	hb.set_ratio(0.9, true)
	hb._process(0.1)
	_check(hb.glow_strength() == 0.0, "no glow above the last bar")
	hb.set_ratio(0.2, true)
	var lo := 1.0
	var hi := 0.0
	var period := 1.0 / t.health_low_glow_hz
	for i in roundi(period * 60.0):
		hb._process(1.0 / 60.0)
		lo = minf(lo, hb.glow_strength())
		hi = maxf(hi, hb.glow_strength())
	_check(lo < 0.1 and hi > 0.9, "last bar: the glow pulses through a full cycle (%.2f..%.2f)" % [lo, hi])
	hb.set_ratio(0.6, true)
	hb._process(1.0 / 60.0)
	_check(hb.glow_strength() == 0.0 and hb._glow_time == 0.0, "healed off the last bar: glow off, pulse restarts")
	hb.set_ratio(0.2, true)
	hb._process(1.0 / 60.0)
	_check(hb.glow_strength() < 0.05, "back on the last bar: the glow fades in from nothing")

	await _check_match_hud()
	get_tree().quit(0 if _ok else 1)


func _check_match_hud() -> void:
	var ids: Array[StringName] = [&"sprite", &"bulk"]  # different bar counts
	var cfg := MatchConfig.new()
	cfg.round_time_seconds = 0
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.device_kind = Bindings.Kind.KEYBOARD
		p.character_id = ids[i]
		cfg.players.append(p)
	Game.current_config = cfg
	var m := (load(Game.SCENE_MATCH) as PackedScene).instantiate()
	add_child(m)
	await get_tree().process_frame
	await get_tree().process_frame
	var hud: MatchHud = m.find_children("*", "MatchHud", true, false)[0]
	for f in m.director.fighters:
		var hb: HudHealthBar = hud.panels[f.slot]["health"]
		_check(hb.bars == HudHealthBar.bars_of(f), "P%d panel has its fighter's bar count (%d)" % [f.slot + 1, hb.bars])
	m.queue_free()
	await get_tree().process_frame
