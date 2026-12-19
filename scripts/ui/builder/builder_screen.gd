class_name BuilderScreen
extends Control
## The World Builder: a map of the world on the left, commands on the right.
##
##   World      - size (8 presets or custom up to 128000), shape, edge
##                wrapping and every terrain slider; apply with the same seed
##                or a new one.
##   Regions    - every named region: rename, theme, danger rank 1-50, lock
##                (keep) at the same spot or a new one, save to the library.
##   Battle     - battle rules: how often each camera view (first person,
##                side, back) is used, encounter rate, rewards and what is
##                lost when the party falls; try a battle in any view.
##   Library    - regions you saved; drop one into this world.
##   Reroll     - a new world around your locked regions, or all new.
##   Play Test  - walk the world from the spot you clicked on the map.
##   View       - tint the map by region theme or by danger.
##   Undo       - back up to 10 steps.
##   Save, More Tools (what comes next), Exit.
##
## The screen only holds the world (GameData); WorldBuilder does the work.

signal play_test(gd: GameData, start: Dictionary)
signal exit_to_title

const UNDO_STEPS := 10
const VIEW_NAMES := ["Plain", "Region", "Danger"]

var gd: GameData
var _map := MapOverview.new(Vector2i(200, 200))
var _menu: RetroMenu
var _head := RetroTheme.label("", RetroTheme.ACCENT)
var _stats := RetroTheme.label("", RetroTheme.DIM)
var _info := RetroTheme.label("", RetroTheme.FG)
var _stack: Array = [] # open windows, top one has the keyboard
var _undo: Array = [] # snapshots of gd.data
var _dirty := false
var _busy := false
var _hover := Vector2i(-1, -1)


func _init(p_gd: GameData = null) -> void:
	gd = p_gd


func _ready() -> void:
	theme = RetroTheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_head.position = Vector2(4, 2)
	add_child(_head)
	var frame := Panel.new()
	frame.position = Vector2(2, 12)
	frame.size = Vector2(204, 204)
	add_child(frame)
	_map.position = Vector2(4, 14)
	_map.cell_clicked.connect(_on_cell_clicked)
	_map.cell_hovered.connect(func(c: Vector2i) -> void:
		_hover = c
		_update_info())
	add_child(_map)

	_menu = RetroMenu.new(_menu_items())
	_menu.position = Vector2(208, 12)
	_menu.custom_minimum_size = Vector2(110, 0)
	(_menu.get_child(0) as Control).add_theme_constant_override("separation", 4)
	_menu.chosen.connect(_on_command)
	_menu.cancelled.connect(_ask_exit)
	add_child(_menu)
	_stats.position = Vector2(212, 174)
	add_child(_stats)
	_info.position = Vector2(4, 220)
	add_child(_info)

	if gd == null:
		_new_world()
	else:
		_show_world()


func _menu_items() -> Array:
	return ["World", "Regions", "Battle", "Library", "Reroll", "Play Test", "View:" + VIEW_NAMES[_map.mode],
		"Undo (%d)" % _undo.size(), "Save", "More Tools", "Exit"]


func _new_world() -> void:
	var o := WorldOptions.defaults()
	await _run_busy("Building a new world...", func() -> void:
		gd = GameGenerator.generate(SeedUtil.random_seed(), o))
	_dirty = true
	_show_world()


func _show_world(keep_view: bool = false) -> void:
	WorldSampler.clear_cache()
	var ow := gd.get_map("overworld")
	_map.set_map(ow, keep_view)
	_head.text = ("BUILDER: " + gd.title()).left(38)
	var o: Dictionary = gd.data["meta"].get("options", {})
	_stats.text = "%dx%d\nSeed %d\n%d regions" % [int(ow["width"]), int(ow["height"]), gd.get_seed(), ow.get("regions", []).size()]
	_menu.set_items(_menu_items())
	_update_info()


func _update_info() -> void:
	var ow := gd.get_map("overworld") if gd else {}
	var c := _hover if _hover.x >= 0 else _map.selected
	if ow.is_empty() or c.x < 0:
		_info.text = "Click the map to pick a spot. Wheel zooms."
		return
	var regions: Array = ow.get("regions", [])
	var ri := WorldSampler.for_map(ow).region_at(c.x, c.y) if not regions.is_empty() else -1
	var reg := ""
	if ri >= 0:
		var r: Dictionary = regions[ri]
		reg = " %s R%d%s" % [r["name"], int(r.get("difficulty", 1)), " L" if r.get("locked", false) else ""]
	_info.text = ("%d,%d%s" % [c.x, c.y, reg]).left(39)


## A click picks the spot Play Test starts from.
func _on_cell_clicked(_c: Vector2i) -> void:
	_update_info()


# --- window stack ----------------------------------------------------------------

func _push(c: Control) -> void:
	for x: Control in _stack:
		x.set("active", false)
	_menu.active = false
	add_child(c)
	_stack.append(c)


func _pop() -> void:
	if _stack.is_empty():
		return
	var c: Control = _stack.pop_back()
	c.queue_free()
	# Wait a frame so the key that closed the window doesn't reach the next one.
	await get_tree().process_frame
	if _stack.is_empty():
		_menu.active = true
	else:
		(_stack.back() as Control).set("active", true)


func _close_all() -> void:
	while not _stack.is_empty():
		(_stack.pop_back() as Control).queue_free()
	await get_tree().process_frame
	_menu.active = true


func _dialog(message: String, choices: Array, then: Callable = Callable()) -> void:
	var d := RetroDialog.new(message, choices)
	d.answered.connect(_on_dialog_answer.bind(then))
	_push(d)
	d.reset_size()
	d.position = ((Vector2(320, 240) - d.size) * 0.5).floor()


func _on_dialog_answer(i: int, item: String, then: Callable) -> void:
	await _pop()
	if then.is_valid() and i >= 0:
		then.call(i, item)


func _list_window(header: String, items: Array, rows: int = 12) -> RetroMenu:
	var m := RetroMenu.new(items, true, rows)
	m.set_header(header)
	m.position = Vector2(4, 4)
	m.custom_minimum_size = Vector2(312, 0)
	m.cancelled.connect(_pop)
	_push(m)
	return m


## Runs slow work behind a "please wait" notice.
func _run_busy(text: String, work: Callable) -> void:
	_busy = true
	var notice := PanelContainer.new()
	notice.add_child(RetroTheme.label(text))
	add_child(notice)
	notice.reset_size()
	notice.position = ((Vector2(320, 240) - notice.size) * 0.5).floor()
	await get_tree().process_frame
	await get_tree().process_frame
	work.call()
	notice.queue_free()
	_busy = false


# --- undo -----------------------------------------------------------------------

func _save_undo() -> void:
	_undo.append(gd.data.duplicate(true))
	if _undo.size() > UNDO_STEPS:
		_undo.pop_front()
	_dirty = true


func _do_undo() -> void:
	if _undo.is_empty():
		_flash("Nothing to undo.")
		return
	gd.data = _undo.pop_back()
	_dirty = true
	_show_world(true)
	_flash("Undone.")


func _flash(text: String) -> void:
	_info.text = text.left(39)


# --- commands -------------------------------------------------------------------

func _on_command(_i: int, item: String) -> void:
	if _busy:
		return
	if item.begins_with("View:"):
		_map.mode = (_map.mode + 1) % VIEW_NAMES.size()
		_map.redraw()
		_menu.set_items(_menu_items())
		return
	if item.begins_with("Undo"):
		_do_undo()
		return
	if item == "World":
		_open_world()
	elif item == "Regions":
		_open_regions()
	elif item == "Battle":
		_open_battle()
	elif item == "Library":
		_open_library()
	elif item == "Reroll":
		_open_reroll()
	elif item == "Play Test":
		_play_test()
	elif item == "Save":
		var err := gd.save()
		_dirty = err != OK
		_flash("Saved to Saved Worlds." if err == OK else "Could not save (error %d)." % err)
	elif item == "More Tools":
		_dialog("Coming next in the builder:\n- Paint tiles (fill, 10-step undo)\n- Place towns, caves, NPCs, chests, warps\n- Town, castle and dungeon editors\n- Lore, races, enemies, items\nEach will appear in this menu.", ["OK"])
	elif item == "Exit":
		_ask_exit()


func _ask_exit() -> void:
	if not _dirty:
		exit_to_title.emit()
		return
	_dialog("Save this world before leaving?", ["Save and exit", "Exit without saving", "Stay"], _on_exit_answer)


func _on_exit_answer(_i: int, c: String) -> void:
	if c == "Save and exit":
		gd.save()
		exit_to_title.emit()
	elif c == "Exit without saving":
		exit_to_title.emit()


# --- World panel ----------------------------------------------------------------

func _open_world() -> void:
	var values: Dictionary = WorldOptions.complete(gd.data["meta"].get("options", {}))
	values.erase("keep_regions")
	var panel := SettingsList.new([], values, WorldOptions.HELP)
	panel.title = "WORLD SETTINGS"
	panel.max_visible = 10
	panel.position = Vector2(4, 4)
	panel.custom_minimum_size = Vector2(312, 232)
	panel.set_rows(_world_rows(values), values)
	panel.changed.connect(_on_world_changed.bind(values, panel))
	panel.action.connect(_on_world_action.bind(values))
	panel.cancelled.connect(_pop)
	_push(panel)


func _on_world_changed(key: String, v: Variant, values: Dictionary, panel: SettingsList) -> void:
	if key == "size_preset" and v != "Custom":
		values["world_width"] = WorldOptions.preset_size(v)
		values["world_height"] = WorldOptions.preset_size(v)
	elif key == "world_width" or key == "world_height":
		values["size_preset"] = "Custom"
	panel.set_rows(_world_rows(values), values)


func _on_world_action(key: String, values: Dictionary) -> void:
	if key == "apply_same":
		_apply_options(values, false)
	elif key == "apply_new":
		_apply_options(values, true)
	else:
		_pop()


func _world_rows(values: Dictionary) -> Array:
	var rows: Array = []
	for r: Dictionary in WorldOptions.SETTINGS:
		var row := r.duplicate()
		if row["key"] == "continents" and values.get("shape") != "continents":
			row["disabled"] = true
		rows.append(row)
	rows.append({"key": "apply_same", "label": "Apply: rebuild with the same seed", "kind": "action", "help": "Rebuilds the world with these settings. Locked regions are kept."})
	rows.append({"key": "apply_new", "label": "Apply: rebuild with a new seed", "kind": "action", "help": "A brand new world with these settings. Locked regions are kept."})
	rows.append({"key": "back", "label": "Back (don't apply)", "kind": "action", "help": "Close without changing the world."})
	return rows


func _apply_options(values: Dictionary, new_seed: bool) -> void:
	await _close_all()
	_save_undo()
	var copy := GameData.new()
	copy.data = gd.data.duplicate(true)
	copy.path = gd.path
	copy.data["meta"]["options"] = values.duplicate(true)
	var s := SeedUtil.random_seed() if new_seed else gd.get_seed()
	await _run_busy("Building a %dx%d world..." % [int(values["world_width"]), int(values["world_height"])], func() -> void:
		gd = WorldBuilder.rebuild(copy, s))
	_show_world()
	_flash("Built a %dx%d world." % [int(values["world_width"]), int(values["world_height"])])


# --- Battle panel -------------------------------------------------------------------

func _open_battle() -> void:
	var values := BattleRules.of(gd)
	var rows: Array = BattleRules.SETTINGS.duplicate()
	for v: Dictionary in BattleViews.VIEWS:
		rows.append({"key": "try_" + v["id"], "label": "Try a battle: " + v["label"], "kind": "action",
			"help": "Play Test from the spot picked on the map and start a battle in this view right away."})
	rows.append({"key": "back", "label": "Back", "kind": "action", "help": ""})
	var panel := SettingsList.new(rows, values, BattleRules.HELP)
	panel.title = "BATTLE RULES"
	panel.max_visible = 10
	panel.position = Vector2(4, 4)
	panel.custom_minimum_size = Vector2(312, 232)
	panel.changed.connect(_on_battle_changed.bind(values))
	panel.action.connect(_on_battle_action)
	panel.cancelled.connect(_pop)
	_push(panel)


func _on_battle_changed(key: String, v: Variant, values: Dictionary) -> void:
	_save_undo()
	values[key] = v
	gd.data["battle_rules"] = values.duplicate()


func _on_battle_action(key: String) -> void:
	if key.begins_with("try_"):
		await _close_all()
		_play_test(key.trim_prefix("try_"))
	else:
		_pop()


# --- Reroll -----------------------------------------------------------------------

func _open_reroll() -> void:
	var locked := WorldBuilder.count_locked(gd)
	var msg := "Reroll the world with a new seed?\n%d region(s) are locked and will be kept." % locked if locked > 0 else \
		"Reroll the world with a new seed?\nTip: lock regions you like in Regions first, and they will be kept."
	_dialog(msg, ["Reroll, keep locked", "Reroll everything", "Cancel"], _on_reroll_answer)


func _on_reroll_answer(_i: int, c: String) -> void:
	if c == "Cancel":
		return
	_save_undo()
	var keep := c == "Reroll, keep locked"
	await _run_busy("Rerolling...", func() -> void:
		gd = WorldBuilder.rebuild(gd, SeedUtil.random_seed(), keep))
	_show_world()


# --- Regions ----------------------------------------------------------------------

func _region_items() -> Array:
	var items: Array = []
	for r: Dictionary in gd.get_map("overworld").get("regions", []):
		items.append("R%-2d %s %s" % [int(r.get("difficulty", 1)), "L" if r.get("locked", false) else " ", str(r["name"]).left(28)])
	items.append_array(["Lock all", "Unlock all", "Back"])
	return items


func _open_regions() -> void:
	var regions: Array = gd.get_map("overworld").get("regions", [])
	var m := _list_window("REGIONS  (R = danger rank, L = locked)", _region_items(), 12)
	if regions.is_empty():
		m.set_header("This world has no regions yet: use World > Apply")
	m.chosen.connect(_on_regions_pick.bind(m))


func _on_regions_pick(i: int, item: String, m: RetroMenu) -> void:
	var regs: Array = gd.get_map("overworld").get("regions", [])
	if i < regs.size():
		_open_region(i)
	elif item == "Lock all" or item == "Unlock all":
		_save_undo()
		for r: Dictionary in regs:
			r["locked"] = item == "Lock all"
		m.set_items(_region_items())
		_map.queue_redraw()
	else:
		_pop()


func _region_rows() -> Array:
	var themes := ContentDB.region_themes()
	var ids: Array = themes.map(func(t: Dictionary) -> String: return t["id"])
	var labels := {}
	for t: Dictionary in themes:
		labels[t["id"]] = t["label"]
	return [
		{"key": "name", "label": "Name", "kind": "text", "help": "Click or press Z to rename this region."},
		{"key": "theme", "label": "Theme", "kind": "choice", "choices": ids, "labels": labels, "help": "Changes the land inside the region (wetter, drier, colder, hillier...). Shows on the map right away."},
		{"key": "difficulty", "label": "Danger", "kind": "int", "min": 1, "max": 50, "help": "Danger rank 1-50: which monsters appear here."},
		{"key": "locked", "label": "Locked", "kind": "toggle", "help": "Locked regions are kept exactly when you Reroll or Apply settings."},
		{"key": "keep_at", "label": "Keep at", "kind": "choice", "choices": ["same", "move"], "labels": {"same": "Same spot", "move": "New spot"}, "help": "When rerolling, keep this region at the same coordinates or move it somewhere new."},
		{"key": "show", "label": "Show on map", "kind": "action", "help": "Zoom the map to this region."},
		{"key": "test", "label": "Play Test here", "kind": "action", "help": "Walk around this region right now."},
		{"key": "library", "label": "Save to Library", "kind": "action", "help": "Keep a copy of this region's land, towns and caves to drop into any world later."},
		{"key": "rename", "label": "New random name", "kind": "action", "help": "Roll a new name that fits the theme."},
		{"key": "back", "label": "Back", "kind": "action", "help": ""},
	]


func _open_region(i: int) -> void:
	var r: Dictionary = gd.get_map("overworld")["regions"][i]
	var values := {"name": r["name"], "theme": r.get("theme", "plains"), "difficulty": int(r.get("difficulty", 1)),
		"locked": r.get("locked", false), "keep_at": r.get("keep_at", "same")}
	var panel := SettingsList.new(_region_rows(), values)
	panel.title = "REGION: " + str(r["name"]).left(28)
	panel.position = Vector2(4, 4)
	panel.custom_minimum_size = Vector2(312, 0)
	panel.changed.connect(_on_region_changed.bind(i))
	panel.edit_text.connect(_on_region_rename.bind(i, values, panel))
	panel.action.connect(_on_region_action.bind(i, values, panel))
	panel.cancelled.connect(_pop)
	_push(panel)


func _region(i: int) -> Dictionary:
	return gd.get_map("overworld")["regions"][i]


func _on_region_changed(key: String, v: Variant, i: int) -> void:
	_save_undo()
	_region(i)[key] = v
	if key == "theme":
		_show_world(true)
	_refresh_region_list()


func _on_region_rename(_key: String, i: int, values: Dictionary, panel: SettingsList) -> void:
	var p := RetroPrompt.new("New name for the region:", str(_region(i)["name"]))
	p.position = Vector2(24, 80)
	p.submitted.connect(_on_region_named.bind(i, values, panel))
	p.cancelled.connect(_pop)
	_push(p)


func _on_region_named(t: String, i: int, values: Dictionary, panel: SettingsList) -> void:
	if t.strip_edges() != "":
		_set_region_name(i, t.strip_edges(), values, panel)
	_pop()


func _set_region_name(i: int, nm: String, values: Dictionary, panel: SettingsList) -> void:
	_save_undo()
	_region(i)["name"] = nm
	values["name"] = nm
	panel.title = "REGION: " + nm.left(28)
	_refresh_region_list()


func _on_region_action(key: String, i: int, values: Dictionary, panel: SettingsList) -> void:
	var r := _region(i)
	if key == "show":
		var ow: Dictionary = _map.map
		var rad: float = sqrt(float(ow["width"]) * float(ow["height"]) / maxf(1.0, ow["regions"].size()))
		_map.selected = Vector2i(int(r["x"]), int(r["y"]))
		_map.center_on(Vector2(r["x"], r["y"]), rad * 1.6 / 200.0)
		await _close_all()
		_update_info()
	elif key == "test":
		_map.selected = Vector2i(int(r["x"]), int(r["y"]))
		await _close_all()
		_play_test()
	elif key == "library":
		var path := AssetLibrary.save_region(RegionStamp.make(gd.get_map("overworld"), i))
		_dialog(("Saved \"%s\" to your library.\nUse Library in any world to add it." % r["name"]) if path != "" else "Could not save to the library.", ["OK"])
	elif key == "rename":
		var th := ContentDB.region_theme(r.get("theme", "plains"))
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		var names := NameGen.new(rng)
		var nm := "%s %s" % [names.place(), SeedUtil.pick(rng, th["nouns"])]
		if rng.randf() < 0.45:
			nm = "The %s %s" % [SeedUtil.pick(rng, th["adjectives"]), SeedUtil.pick(rng, th["nouns"])]
		_set_region_name(i, nm, values, panel)
	else:
		_pop()


func _refresh_region_list() -> void:
	for c: Control in _stack:
		if c is RetroMenu and (c as RetroMenu).items.size() == gd.get_map("overworld")["regions"].size() + 3:
			(c as RetroMenu).set_items(_region_items())
	_map.queue_redraw()
	_update_info()


# --- Library ---------------------------------------------------------------------

func _open_library() -> void:
	var entries := AssetLibrary.list("regions")
	var items: Array = entries.map(func(e: Dictionary) -> String:
		return "R%-2d %s (%s)" % [int(e["difficulty"]), str(e["name"]).left(22), ContentDB.region_theme(e["theme"]).get("label", "")])
	items.append("Back")
	var m := _list_window("REGION LIBRARY" if not entries.is_empty() else "LIBRARY EMPTY: save regions from Regions", items, 12)
	m.chosen.connect(_on_library_pick.bind(entries))


func _on_library_pick(i: int, _item: String, entries: Array) -> void:
	if i >= entries.size():
		_pop()
		return
	var e: Dictionary = entries[i]
	_dialog("Add \"%s\" to this world?\nThe world is rebuilt around it (same seed, locked regions kept)." % e["name"],
		["At its old spot", "At a new spot", "Delete from library", "Back"], _on_library_action.bind(e))


func _on_library_action(_j: int, c: String, e: Dictionary) -> void:
	if c == "At its old spot" or c == "At a new spot":
		var stamp := AssetLibrary.load_asset(e["path"])
		var keep_at := "same" if c == "At its old spot" else "move"
		await _close_all()
		_save_undo()
		await _run_busy("Adding %s..." % e["name"], func() -> void:
			gd = WorldBuilder.add_kept_region(gd, stamp, keep_at))
		_show_world()
		_flash("Added %s (locked)." % e["name"])
	elif c == "Delete from library":
		_dialog("Delete \"%s\" from your library?" % e["name"], ["No", "Delete"], _on_library_delete.bind(e))


func _on_library_delete(_k: int, c: String, e: Dictionary) -> void:
	if c == "Delete":
		AssetLibrary.delete(e["path"])
		await _close_all()
		_open_library()


# --- Play Test --------------------------------------------------------------------

## battle_view = start a battle in that view as soon as the test begins.
func _play_test(battle_view: String = "") -> void:
	var ow := gd.get_map("overworld")
	var start: Dictionary = gd.data["world"]["start"]
	var spot := Vector2i(int(start["x"]), int(start["y"]))
	if _map.selected.x >= 0:
		var found := _walkable_near(ow, _map.selected)
		if found.x < 0:
			_dialog("No walkable land near that spot. Pick another spot on the map.", ["OK"])
			return
		spot = found
	var test_at := {"map": "overworld", "x": spot.x, "y": spot.y}
	if battle_view != "":
		test_at["battle"] = battle_view
	play_test.emit(gd, test_at)


func _walkable_near(ow: Dictionary, c: Vector2i) -> Vector2i:
	for r in 40:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var q := c + Vector2i(dx, dy)
				if ContentDB.is_walkable_char(GameData.tile_at(ow, q.x, q.y)):
					return q
	return Vector2i(-1, -1)


# --- keys for the map ----------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed:
		return
	var k := event as InputEventKey
	var handled := true
	if k.keycode == KEY_Q:
		_map.zoom(2.0)
	elif k.keycode == KEY_E:
		_map.zoom(0.5)
	elif k.keycode == KEY_Z and k.ctrl_pressed:
		_do_undo()
	elif k.shift_pressed and k.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		var d := {KEY_LEFT: Vector2(-40, 0), KEY_RIGHT: Vector2(40, 0), KEY_UP: Vector2(0, -40), KEY_DOWN: Vector2(0, 40)}
		_map.pan(d[k.keycode])
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()
