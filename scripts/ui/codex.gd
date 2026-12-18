class_name Codex
extends PanelContainer
## A full-screen book of everything the generator made: world, history,
## factions, heroes, bestiary (with sprites) and quests.
## Left/Right turns pages, Up/Down scrolls, X/Esc closes.

signal closed

var gd: GameData
var _pages: Array = [] # each: {"title": String, "build": Callable}
var _page := 0
var _header := RetroTheme.label("", RetroTheme.ACCENT)
var _footer := RetroTheme.label("<- ->  page    X  close", RetroTheme.DIM)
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
	for s: Dictionary in gd.get_map("overworld").get("sites", []):
		fac += "%s (%s)\n" % [s["name"], s["kind"]]
	_pages.append({"title": "Factions & Places", "text": fac})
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


func _short(s: String, n: int) -> String:
	return s if s.length() <= n else s.substr(0, n - 1) + "."


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_right"):
		_page = (_page + 1) % _pages.size()
		_show_page()
	elif event.is_action_pressed("ui_left"):
		_page = (_page - 1 + _pages.size()) % _pages.size()
		_show_page()
	elif event.is_action_pressed("ui_down"):
		_body.scroll_vertical += 24
	elif event.is_action_pressed("ui_up"):
		_body.scroll_vertical -= 24
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("open_codex"):
		closed.emit()
	else:
		return
	get_viewport().set_input_as_handled()
