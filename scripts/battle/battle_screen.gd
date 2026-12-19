class_name BattleScreen
extends Control
## A whole battle on screen: the camera view (first person, side or back,
## picked per battle by the world's shares), the party's numbers, the
## command menus and the message window. BattleEngine does the rules.
##
## Keyboard: arrows pick, Z/Enter chooses, X/Esc goes back (to the previous
## party member's command). While messages play, Z or a click speeds them up.
## Mouse: hover and click the menus, right-click to go back.
##
## Emits finished("win" | "lose" | "fled") when the battle is over; the
## world then applies what happens next (waking at the chapel, etc).

signal finished(outcome: String)

const COMMANDS := ["Attack", "Magic", "Defend", "Item", "Run"]
const MSG_TIME := 0.9
const PANEL_Y := 158.0

var gd: GameData
var engine: BattleEngine
var view: BattleView
var view_id := ""
var rng: RandomNumberGenerator
var scene_kind := "grass"
var art_seed := 1

var _cmds: Array = []
var _hero_i := -1
var _playing := false
var _skip := false
var _cmd_menu: RetroMenu
var _sub: RetroMenu
var _sub_pick: Callable
var _sub_move: Callable
var _msg := PanelContainer.new()
var _msg_label := RetroTheme.label("")
var _boxes: Array = [] # top boxes (first person)
var _table := PanelContainer.new()
var _table_text := RichTextLabel.new()


## enemies: enemy dictionaries from gd.data.enemies (repeats allowed).
## opts: boss (bool), view (force a view id), scene (backdrop kind), seed.
func _init(p_gd: GameData, enemies: Array, p_rng: RandomNumberGenerator, opts: Dictionary = {}) -> void:
	gd = p_gd
	rng = p_rng
	engine = BattleEngine.new(gd, enemies, rng, opts.get("boss", false))
	view_id = opts.get("view", "")
	if view_id == "":
		view_id = BattleViews.pick(engine.rules, rng, int(gd.data.get("party", {}).get("battles", 0)))
	scene_kind = opts.get("scene", "grass")
	art_seed = int(opts.get("seed", rng.randi()))


func _ready() -> void:
	theme = RetroTheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var party := PartyState.ensure(gd)
	party["battles"] = int(party.get("battles", 0)) + 1
	view = BattleViews.make(view_id)
	add_child(view)
	view.setup(engine, scene_kind, art_seed)
	_build_hud()

	_cmd_menu = RetroMenu.new(COMMANDS, true)
	_tight(_cmd_menu)
	_cmd_menu.position = Vector2(4, PANEL_Y)
	_cmd_menu.custom_minimum_size = Vector2(116, 80)
	_cmd_menu.chosen.connect(_on_command)
	_cmd_menu.cancelled.connect(_on_command_back)
	_cmd_menu.visible = false
	add_child(_cmd_menu)

	_msg.position = Vector2(4, PANEL_Y)
	_msg.custom_minimum_size = Vector2(312, 80)
	_msg.size = Vector2(312, 80)
	_msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_msg_label.custom_minimum_size = Vector2(296, 0)
	_msg.add_child(_msg_label)
	_msg.visible = false
	add_child(_msg)
	_refresh_hud()
	_start.call_deferred()


func _start() -> void:
	await _say(_intro_text(), 1.2)
	_begin_round()


func _intro_text() -> String:
	if engine.boss:
		return "%s attacks!" % engine.foes[0]["name"]
	var n := engine.foes.size()
	var first: String = gd.get_enemy(engine.foes[0]["ref"]).get("name", engine.foes[0]["name"])
	if n == 1:
		return "%s appears!" % first
	var same := engine.foes.all(func(f: Dictionary) -> bool: return f["ref"] == engine.foes[0]["ref"])
	if same:
		return "%d %ss appear!" % [n, first] if not first.ends_with("s") else "%d %s appear!" % [n, first]
	return "%s and %d other%s appear!" % [first, n - 1, "s" if n > 2 else ""]


# --- party numbers ----------------------------------------------------------------

func _build_hud() -> void:
	if view.hud == "boxes":
		for i in engine.heroes.size():
			var p := PanelContainer.new()
			p.position = Vector2(2 + i * 79, 2)
			p.custom_minimum_size = Vector2(77, 0)
			var l := RetroTheme.label("")
			p.add_child(l)
			add_child(p)
			_boxes.append(l)
	else:
		_table.position = Vector2(124, PANEL_Y)
		_table.custom_minimum_size = Vector2(192, 80)
		_table_text.bbcode_enabled = true
		_table_text.fit_content = true
		_table_text.scroll_active = false
		_table_text.custom_minimum_size = Vector2(176, 0)
		_table_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_table.add_child(_table_text)
		add_child(_table)


func _refresh_hud() -> void:
	view.sync_heroes()
	if view.hud == "boxes":
		for i in _boxes.size():
			var h: Dictionary = engine.heroes[i]
			var l: Label = _boxes[i]
			l.text = "%s\n%d/%d" % [str(h["name"]).left(8).to_upper(), int(h["hp"]), int(h["mp"])]
			l.add_theme_color_override("font_color", _hero_color(i))
	else:
		var t := "[color=#8c8c8c]NAME     HP  MP[/color]"
		for i in engine.heroes.size():
			var h: Dictionary = engine.heroes[i]
			t += "\n[color=#%s]%s%4d%4d[/color]" % [_hero_color(i).to_html(false), str(h["name"]).left(8).to_upper().rpad(8), int(h["hp"]), int(h["mp"])]
		_table_text.text = t


func _hero_color(i: int) -> Color:
	var h: Dictionary = engine.heroes[i]
	if not BattleEngine.alive(h):
		return Color("#e04040")
	if i == _hero_i and _cmd_menu and _cmd_menu.visible:
		return RetroTheme.ACCENT
	if int(h["hp"]) * 4 <= int(h["max_hp"]):
		return Color("#f8a040")
	return RetroTheme.FG


# --- choosing commands ---------------------------------------------------------------

func _begin_round() -> void:
	_cmds.clear()
	for h: Dictionary in engine.heroes:
		_cmds.append({})
	_hero_i = -1
	_next_hero(1)


## Moves to the next (dir 1) or previous (dir -1) party member who can act.
func _next_hero(dir: int) -> void:
	var i := _hero_i + dir
	while i >= 0 and i < engine.heroes.size() and not engine.can_act(engine.heroes[i]):
		i += dir
	if i >= engine.heroes.size():
		_resolve()
		return
	if i >= 0:
		_hero_i = i
	_open_commands()


func _open_commands() -> void:
	_close_sub()
	_msg.visible = false
	_cmd_menu.set_header(str(engine.heroes[_hero_i]["name"]).left(12).to_upper())
	_cmd_menu.index = 0
	_cmd_menu.visible = true
	_cmd_menu.active = true
	_table.visible = view.hud == "table"
	_refresh_hud()


func _on_command(_i: int, item: String) -> void:
	var h: Dictionary = engine.heroes[_hero_i]
	match item:
		"Attack":
			_choose_foe(_set_attack)
		"Magic":
			var spells: Array = h.get("spells", [])
			if spells.is_empty():
				_note("%s knows no magic." % h["name"])
				return
			var items: Array = spells.map(func(s: String) -> String: return "%s%3d" % [s.rpad(10), int(engine.spell_def(s).get("mp", 0))])
			_open_sub("MAGIC  MP %d" % int(h["mp"]), items, _on_spell.bind(spells))
		"Defend":
			_set_cmd({"act": "defend"})
		"Item":
			var inv: Dictionary = PartyState.ensure(gd)["inventory"]
			var ids: Array = inv.keys().filter(func(id: String) -> bool: return int(inv[id]) > 0 and not ContentDB.item_def(id).is_empty())
			if ids.is_empty():
				_note("The bag is empty.")
				return
			var items: Array = ids.map(func(id: String) -> String: return "%s x%d" % [str(ContentDB.item_def(id)["name"]).left(13).rpad(13), int(inv[id])])
			_open_sub("ITEM", items, _on_item.bind(ids))
		"Run":
			_cmds[_hero_i] = {"act": "run"}
			_resolve()


func _on_command_back() -> void:
	if _hero_i > 0:
		_next_hero(-1)


func _set_attack(target: int) -> void:
	_set_cmd({"act": "attack", "target": target})


func _on_spell(i: int, spells: Array) -> void:
	var s: String = spells[i]
	var h: Dictionary = engine.heroes[_hero_i]
	if not engine.can_cast(h, s):
		_note("Not enough MP for %s." % s)
		return
	match engine.spell_target(s):
		"enemy":
			_choose_foe(_set_spell.bind(s))
		"ally":
			_choose_hero(false, _set_spell.bind(s))
		"fallen":
			_choose_hero(true, _set_spell.bind(s))
		_:
			_set_spell(0, s)


func _set_spell(target: int, s: String) -> void:
	_set_cmd({"act": "spell", "spell": s, "target": target})


func _on_item(i: int, ids: Array) -> void:
	var id: String = ids[i]
	_choose_hero(BattleEngine.item_target(id) == "fallen", _set_item.bind(id))


func _set_item(target: int, id: String) -> void:
	_set_cmd({"act": "item", "item": id, "target": target})


func _set_cmd(c: Dictionary) -> void:
	if _hero_i < 0:
		return
	_cmds[_hero_i] = c
	_close_sub()
	view.point_at_foe(-1)
	_next_hero(1)


## Pick a monster (skipped when only one is standing). Calls then(foe_index).
func _choose_foe(then: Callable) -> void:
	var idx: Array = []
	for i in engine.foes.size():
		if BattleEngine.alive(engine.foes[i]):
			idx.append(i)
	if idx.size() == 1:
		then.call(idx[0])
		return
	var names: Array = idx.map(func(i: int) -> String: return str(engine.foes[i]["name"]).left(20))
	_open_sub("TARGET", names, _pick_from.bind(idx, then), _point_from.bind(idx))
	view.point_at_foe(idx[0])


func _pick_from(i: int, idx: Array, then: Callable) -> void:
	then.call(idx[i])


func _point_from(i: int, idx: Array) -> void:
	view.point_at_foe(idx[i])


## Pick a party member: standing ones, or fallen ones (for revives).
func _choose_hero(fallen: bool, then: Callable) -> void:
	var idx: Array = []
	for i in engine.heroes.size():
		if BattleEngine.alive(engine.heroes[i]) != fallen:
			idx.append(i)
	if idx.is_empty():
		_note("No one has fallen." if fallen else "No one can take it.")
		return
	var names: Array = idx.map(func(i: int) -> String:
		var h: Dictionary = engine.heroes[i]
		return "%s%4d/%d" % [str(h["name"]).left(8).rpad(9), int(h["hp"]), int(h["max_hp"])])
	_open_sub("WHO?", names, _pick_from.bind(idx, then))


func _open_sub(header: String, items: Array, pick: Callable, move: Callable = Callable()) -> void:
	_close_sub()
	_sub = RetroMenu.new(items, true, 4)
	_tight(_sub)
	_sub.set_header(header)
	_sub.position = Vector2(124, PANEL_Y)
	_sub.custom_minimum_size = Vector2(192, 80)
	_sub_pick = pick
	_sub_move = move
	_sub.chosen.connect(func(i: int, _item: String) -> void: _sub_pick.call(i))
	_sub.cancelled.connect(_back_from_sub)
	if move.is_valid():
		_sub.moved.connect(func(i: int) -> void: _sub_move.call(i))
	add_child(_sub)
	_cmd_menu.active = false
	_table.visible = false


func _back_from_sub() -> void:
	_close_sub()
	view.point_at_foe(-1)
	_cmd_menu.active = true
	_table.visible = view.hud == "table"


func _close_sub() -> void:
	if _sub:
		_sub.queue_free()
		_sub = null


## A short message during command input, then back to the menu.
func _note(text: String) -> void:
	_cmd_menu.active = false
	_close_sub()
	await _say(text, 1.0)
	_msg.visible = false
	_cmd_menu.active = true
	_table.visible = view.hud == "table"


## Smaller gaps between menu rows so five commands fit under the battle.
func _tight(m: RetroMenu) -> void:
	(m.get_child(0) as Control).add_theme_constant_override("separation", 3)


# --- playing a round -------------------------------------------------------------------

func _resolve() -> void:
	_close_sub()
	view.point_at_foe(-1)
	_cmd_menu.visible = false
	_hero_i = -1
	_refresh_hud()
	var events := engine.run_round(_cmds)
	for ev: Dictionary in events:
		view.play(ev)
		_refresh_hud()
		await _say(ev["text"], MSG_TIME)
	if engine.outcome == "":
		_begin_round()
	else:
		_end()


func _end() -> void:
	match engine.outcome:
		"win":
			var r := engine.claim_rewards()
			for line: String in r["lines"]:
				_refresh_hud()
				await _say(line, 1.4)
		"lose":
			engine.write_back()
			await _say("The whole party has fallen...", 1.8)
		_:
			engine.write_back()
			await _pause(0.4)
	finished.emit(engine.outcome)


## Shows a message and waits (Z or a click skips ahead).
func _say(text: String, secs: float) -> void:
	_msg_label.text = text
	_msg.visible = true
	_table.visible = false
	await _pause(secs)


func _pause(secs: float) -> void:
	_playing = true
	_skip = false
	var t := 0.0
	while t < secs and not _skip and is_inside_tree():
		await get_tree().process_frame
		t += get_process_delta_time()
	_playing = false


func _gui_input(event: InputEvent) -> void:
	if _playing and event is InputEventMouseButton and event.pressed:
		accept_event()
		_skip = true


func _unhandled_input(event: InputEvent) -> void:
	if _playing and (event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		_skip = true
