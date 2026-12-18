class_name Codex
extends PanelContainer
## A full-screen book of everything the generator made: world, history,
## factions, heroes, bestiary (with sprites) and quests.
## Left/Right turns pages, Up/Down scrolls, X/Esc closes. With the mouse:
## click Prev/Next/Close, scroll with the wheel.

signal closed

var gd: GameData
var _pages: Array = [] # each: {"title": String, "build": Callable}
var _page := 0
var _header := RetroTheme.label("", RetroTheme.ACCENT)
var _footer := HBoxContainer.new()
var _body := ScrollContainer.new()


func _init(p_gd: GameData) -> void:
	gd = p_gd
	theme = RetroTheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	add_child(vb)
	vb.add_child(_header)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	vb.add_child(_body)
	# Clickable page buttons; keyboard still works.
	_footer.add_theme_constant_override("separation", 16)
	_footer.add_child(_button("< Prev", func() -> void: _turn(-1)))
	_footer.add_child(_button("Next >", func() -> void: _turn(1)))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer.add_child(spacer)
	_footer.add_child(_button("Close", func() -> void: closed.emit()))
	vb.add_child(_footer)
	_make_pages()
	_show_page()


func _make_pages() -> void:
	var lore: Dictionary = gd.data["lore"]
	_pages.append({"title": "World", "text": "[color=#f8b800]%s[/color]\nSeed %d\n\n%s\n\n[color=#3cbcfc]Prophecy[/color]\n%s\n\n[color=#3cbcfc]Relic[/color]  %s\n[color=#3cbcfc]Foe[/color]  %s, %s" % [
		gd.title(), gd.get_seed(), lore.get("summary", ""), lore.get("prophecy", ""), lore.get("artifact", ""),
		lore["villain"]["name"], lore["villain"]["title"]]})
	var hist := ""
	for era: Dictionary in lore.get("eras", []):
		hist += "[color=#3cbcfc]%s[/color]\n%s\n\n" % [era["name"], era["text"]]
	_pages.append({"title": "History", "text": hist})
	var fac := "[color=#3cbcfc]Factions[/color]\n"
	for f: Dictionary in lore.get("factions", []):
		fac += "%s\n  led by %s (%s)\n" % [f["name"], f["leader"], f["stance"]]
	fac += "\n[color=#3cbcfc]Gods[/color]\n"
	for d: Dictionary in lore.get("deities", []):
		fac += "%s, god of %s\n" % [d["name"], d["domain"]]
	fac += "\n[color=#3cbcfc]Places[/color]\n"
	var sites: Array = gd.get_map("overworld").get("sites", [])
	for s: Dictionary in sites.slice(0, 60):
		fac += "%s (%s) at %d,%d\n" % [s["name"], s["kind"], s["x"], s["y"]]
	if sites.size() > 60:
		fac += "...and %d more\n" % (sites.size() - 60)
	_pages.append({"title": "Factions & Places", "text": fac})
	var regions: Array = gd.get_map("overworld").get("regions", [])
	if not regions.is_empty():
		var reg := "[color=#3cbcfc]Regions[/color] (danger rank 1-50)\n"
		var sorted: Array = regions.duplicate()
		sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["difficulty"]) < int(b["difficulty"]))
		for r: Dictionary in sorted:
			reg += "Rank %d  %s (%s)\n" % [int(r["difficulty"]), r["name"], ContentDB.region_theme(r.get("theme", "")).get("label", "")]
		_pages.append({"title": "Regions", "text": reg})
	var heroes := ""
	for c: Dictionary in gd.data["characters"]:
		heroes += "[color=#f8b800]%s[/color]  %s\n" % [c["name"], c["class"]]
		if c.has("stats"):
			var st: Dictionary = c["stats"]
			heroes += "HP %d MP %d ATK %d DEF %d AGI %d\n" % [st["hp"], st["mp"], st["atk"], st["def"], st["agi"]]
		if c.get("bio", "") != "":
			heroes += "%s\n" % c["bio"]
		heroes += "\n"
	_pages.append({"title": "Characters", "text": heroes})
	var enemies: Array = gd.data["enemies"]
	var per := 6
	for i in range(0, enemies.size(), per):
		_pages.append({"title": "Bestiary %d/%d" % [i / per + 1, ceili(enemies.size() / float(per))], "enemies": enemies.slice(i, i + per)})
	var q := ""
	for quest: Dictionary in gd.data["quests"]:
		q += "[color=#f8b800]%s[/color] (%s)\n" % [quest["name"], quest["type"]]
		for step: Dictionary in quest["steps"]:
			q += "- %s\n" % step["text"]
		q += "Reward: %s\n\n" % quest["reward"]["text"]
	_pages.append({"title": "Quests", "text": q})


func _show_page() -> void:
	for c in _body.get_children():
		c.queue_free()
	var p: Dictionary = _pages[_page]
	_header.text = "%s   (%d/%d)" % [p["title"], _page + 1, _pages.size()]
	if p.has("text"):
		var rt := RichTextLabel.new()
		rt.bbcode_enabled = true
		rt.fit_content = true
		rt.scroll_active = false
		rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rt.text = p["text"]
		_body.add_child(rt)
	else:
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 6)
		for e: Dictionary in p["enemies"]:
			var hb := HBoxContainer.new()
			var tr := TextureRect.new()
			tr.texture = EnemySpriteGen.make_texture(e["sprite"])
			tr.custom_minimum_size = Vector2(32, 32)
			hb.add_child(tr)
			var st: Dictionary = e["stats"]
			var l := RetroTheme.label("%s\nLv%d %s\nHP%d %s" % [_short(e["name"], 13), e["level"], e["family"], st["hp"], e["element"]])
			l.add_theme_constant_override("line_spacing", 2)
			hb.add_child(l)
			grid.add_child(hb)
		_body.add_child(grid)
	_body.scroll_vertical = 0


func _button(text: String, action: Callable) -> Label:
	var l := RetroTheme.label(text, RetroTheme.DIM)
	l.mouse_filter = Control.MOUSE_FILTER_STOP
	l.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	l.mouse_entered.connect(func() -> void: l.add_theme_color_override("font_color", RetroTheme.ACCENT))
	l.mouse_exited.connect(func() -> void: l.add_theme_color_override("font_color", RetroTheme.DIM))
	l.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			l.accept_event()
			action.call())
	return l


func _turn(step: int) -> void:
	_page = (_page + step + _pages.size()) % _pages.size()
	_show_page()


func _short(s: String, n: int) -> String:
	return s if s.length() <= n else s.substr(0, n - 1) + "."


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_right"):
		_turn(1)
	elif event.is_action_pressed("ui_left"):
		_turn(-1)
	elif event.is_action_pressed("ui_down"):
		_body.scroll_vertical += 24
	elif event.is_action_pressed("ui_up"):
		_body.scroll_vertical -= 24
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("open_codex"):
		closed.emit()
	else:
		return
	get_viewport().set_input_as_handled()
