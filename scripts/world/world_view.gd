class_name WorldView
extends Node2D
## The walking part of the game: draws the current map, moves the hero
## tile by tile, handles NPCs, talking, warps between maps, and random
## encounters. Everything it shows comes from the GameData dictionary.
##
## Wrapped worlds: the hero's cell is allowed to run past the edge (x = -1,
## x = width...) and every tile lookup wraps it back, so walking across the
## seam is seamless. Tiles are drawn relative to an origin near the hero,
## which keeps screen positions small even on a 128000-wide world.
##
## Play Test mode (started from the builder) drops you at any spot and the
## menu offers "Back to Builder" instead of saving.
##
## Battles: random encounters (and talking to a dungeon guardian) open a
## BattleScreen on top. If the whole party falls, the world's battle rules
## decide what is lost and where the party wakes up. Inns rest the party,
## chapels raise fallen companions and item shops sell battle items.

signal quit_to_title
signal back_to_builder

const TILE := 16
const STEP_TIME := 0.14
const PEOPLE_TEX := "res://assets/sprites/people.png"
## Big maps are drawn in chunks around the hero instead of all at once.
const CHUNK := 32
const CHUNK_RADIUS := 1
const STREAM_ABOVE := 160 * 160
## Re-center the drawing origin after walking this far (keeps numbers small).
const RECENTER := 2048

var gd: GameData
var map: Dictionary
var map_id := ""
var player_cell := Vector2i.ZERO
var facing := 0 # 0 down, 1 left, 2 right, 3 up

var _tilemap := TileMapLayer.new()
var _player := Sprite2D.new()
var _camera := Camera2D.new()
var _npc_nodes: Dictionary = {} # npc id -> Sprite2D
var _npc_cells: Dictionary = {} # npc id -> Vector2i
var _npc_facing: Dictionary = {} # npc id -> facing
var _moving := false
var _anim_t := 0.0
var _wander_t := 0.0
var _rng := RandomNumberGenerator.new()
var _people: Texture2D
var _streaming := false
var _chunks: Dictionary = {} # Vector2i chunk -> true
var _chunk_queue: Array = []
var _path: Array = [] # cells to walk to after a mouse click
var _origin := Vector2i.ZERO # world cell drawn at screen position 0,0
var _wrap_x := false
var _wrap_y := false
var test_start: Dictionary = {} # set = Play Test mode
var _status_cell := Vector2i(-99999, -99999)
var _status_region := ""

var _ui := CanvasLayer.new()
var _dialog := DialogBox.new()
var _banner := PanelContainer.new()
var _banner_label := RetroTheme.label("")
var _menu: RetroMenu
var _codex: Codex
var _status := PanelContainer.new()
var _status_label := RetroTheme.label("")
var _menu_button: Control
var _root: Control
var _battle: BattleScreen
var _shop: RetroMenu


func _init(p_gd: GameData, p_test_start: Dictionary = {}) -> void:
	gd = p_gd
	test_start = p_test_start


func _ready() -> void:
	_rng.seed = gd.get_seed() ^ 0x5EED
	_people = load(PEOPLE_TEX)
	_tilemap.tile_set = _build_tileset()
	add_child(_tilemap)
	_player.texture = _people
	_player.region_enabled = true
	_player.centered = false
	_player.z_index = 2
	add_child(_player)
	_player.add_child(_camera)
	_camera.position = Vector2(TILE / 2.0, TILE / 2.0)
	_camera.make_current()
	_setup_ui()
	var save: Dictionary = gd.data.get("save", {})
	var start: Dictionary = save if save.has("map") else gd.data["world"]["start"]
	if not test_start.is_empty():
		start = test_start
	load_map(start["map"], Vector2i(start["x"], start["y"]))
	if test_start.has("battle"):
		var group := EncounterGen.pick_group(gd, map, player_cell.x, player_cell.y, _rng, int(BattleRules.of(gd)["max_foes"]), EncounterGen.party_level(gd))
		if group.is_empty() and not gd.data["enemies"].is_empty():
			group = [gd.data["enemies"][0]]
		if not group.is_empty():
			start_battle(group, "", str(test_start["battle"]))


func _build_tileset() -> TileSet:
	var info := ContentDB.tiles()
	var ts := TileSet.new()
	ts.tile_size = Vector2i(TILE, TILE)
	var src := TileSetAtlasSource.new()
	src.texture = load(info["atlas"])
	src.texture_region_size = Vector2i(TILE, TILE)
	var cols: int = info["atlas_columns"]
	for t: Dictionary in info["tiles"]:
		for a: int in [int(t["atlas"])] + Array(t.get("variants", [])).map(func(v: Variant) -> int: return int(v)):
			var coords := Vector2i(a % cols, a / cols)
			if not src.has_tile(coords):
				src.create_tile(coords)
	ts.add_source(src, 0)
	return ts


func _setup_ui() -> void:
	add_child(_ui)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = RetroTheme.get_theme()
	_ui.add_child(root)
	_root = root

	_dialog.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_dialog.offset_left = 8
	_dialog.offset_right = -8
	_dialog.offset_bottom = -6
	_dialog.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(_dialog)

	_banner.add_child(_banner_label)
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.offset_top = 8
	_banner.visible = false
	root.add_child(_banner)

	_status.add_child(_status_label)
	_status.position = Vector2(6, 6)
	_status.visible = false
	root.add_child(_status)

	var menu_button := RetroTheme.label("MENU", RetroTheme.FG)
	var mb := PanelContainer.new()
	mb.add_child(menu_button)
	mb.position = Vector2(270, 4)
	mb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mb.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			mb.accept_event()
			_open_menu())
	root.add_child(mb)
	_menu_button = mb

	var items := ["Party", "Codex", "Save", "Title Screen", "Quit Game", "Close"]
	if not test_start.is_empty():
		items = ["Party", "Codex", "Back to Builder", "Quit Game", "Close"]
	_menu = RetroMenu.new(items)
	_menu.position = Vector2(176 if not test_start.is_empty() else 196, 8)
	_menu.visible = false
	_menu.chosen.connect(_on_menu)
	_menu.cancelled.connect(func() -> void: _menu.visible = false)
	root.add_child(_menu)

	_codex = Codex.new(gd)
	_codex.visible = false
	_codex.closed.connect(func() -> void: _codex.visible = false)
	root.add_child(_codex)


# --- maps --------------------------------------------------------------------

func load_map(id: String, cell: Vector2i) -> void:
	map_id = id
	map = gd.get_map(id)
	if map.is_empty():
		push_error("Missing map " + id)
		return
	_tilemap.clear()
	_chunks.clear()
	_chunk_queue.clear()
	_path.clear()
	var wrap: String = map.get("wrap", "border")
	_wrap_x = wrap == "globe" or wrap == "torus"
	_wrap_y = wrap == "torus"
	_streaming = int(map["width"]) * int(map["height"]) > STREAM_ABOVE or _wrap_x or _wrap_y
	_origin = cell if _streaming else Vector2i.ZERO
	if not _streaming:
		_draw_rect(Rect2i(0, 0, int(map["width"]), int(map["height"])))
	for n: Node in _npc_nodes.values():
		n.queue_free()
	_npc_nodes.clear()
	_npc_cells.clear()
	_npc_facing.clear()
	var party := PartyState.ensure(gd)
	if map.get("type", "") == "town":
		party["last_town"] = id
	for npc: Dictionary in map.get("npcs", []):
		if _is_defeated(npc):
			continue
		var s := Sprite2D.new()
		s.texture = _people
		s.region_enabled = true
		s.centered = false
		s.z_index = 1
		add_child(s)
		var c := Vector2i(npc["x"], npc["y"])
		s.position = _px(c)
		_npc_nodes[npc["id"]] = s
		_npc_cells[npc["id"]] = c
	player_cell = cell
	_player.position = _px(cell)
	if _streaming:
		_update_chunks(true)
	_set_camera_limits()
	_camera.reset_smoothing()
	_show_banner(str(map["name"]))
	_update_sprites()


## Screen position of a world cell.
func _px(c: Vector2i) -> Vector2:
	return Vector2((c - _origin) * TILE)


## The cell folded back into the map on wrapped edges (for warps, saving...).
func _norm(c: Vector2i) -> Vector2i:
	if _wrap_x:
		c.x = posmod(c.x, int(map["width"]))
	if _wrap_y:
		c.y = posmod(c.y, int(map["height"]))
	return c


func _set_camera_limits() -> void:
	var big := 100000000
	_camera.limit_left = -big if _wrap_x else -_origin.x * TILE
	_camera.limit_right = big if _wrap_x else (int(map["width"]) - _origin.x) * TILE
	_camera.limit_top = -big if _wrap_y else -_origin.y * TILE
	_camera.limit_bottom = big if _wrap_y else (int(map["height"]) - _origin.y) * TILE


## Moves the drawing origin to the hero and redraws (after long walks).
func _recenter() -> void:
	_origin = player_cell
	_tilemap.clear()
	_chunks.clear()
	_chunk_queue.clear()
	_player.position = _px(player_cell)
	for id: String in _npc_nodes:
		(_npc_nodes[id] as Sprite2D).position = _px(_npc_cells[id])
	_update_chunks(true)
	_set_camera_limits()
	_camera.reset_smoothing()


func _draw_rect(r: Rect2i) -> void:
	var cols: int = ContentDB.tiles()["atlas_columns"]
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var td := ContentDB.tile_by_char(GameData.tile_at(map, x, y))
			var a := int(td.get("atlas", 0))
			var vs: Array = td.get("variants", [])
			if vs.size() > 1:
				# Same spot, same look; neighbors get different looks.
				var c := _norm(Vector2i(x, y))
				a = int(vs[variant_index(c.x, c.y, vs.size())])
			_tilemap.set_cell(Vector2i(x, y) - _origin, 0, Vector2i(a % cols, a / cols))


## Which of a tile's looks to show at a cell (a fixed scramble of x and y).
static func variant_index(x: int, y: int, n: int) -> int:
	var hsh := (x * 73856093) ^ (y * 19349663)
	hsh = (hsh ^ (hsh >> 13)) * 1274126177
	return ((hsh ^ (hsh >> 16)) & 0x7fffffff) % n


## Queues the chunks around the hero and drops far-away ones.
## now = draw them immediately (used when arriving on a map).
func _update_chunks(now: bool = false) -> void:
	var c := Vector2i(floori(player_cell.x / float(CHUNK)), floori(player_cell.y / float(CHUNK)))
	var max_c := Vector2i((int(map["width"]) - 1) / CHUNK, (int(map["height"]) - 1) / CHUNK)
	for dy in range(-CHUNK_RADIUS, CHUNK_RADIUS + 1):
		for dx in range(-CHUNK_RADIUS, CHUNK_RADIUS + 1):
			var k := c + Vector2i(dx, dy)
			if _chunks.has(k):
				continue
			if not _wrap_x and (k.x < 0 or k.x > max_c.x):
				continue
			if not _wrap_y and (k.y < 0 or k.y > max_c.y):
				continue
			_chunks[k] = true
			if now:
				_draw_chunk(k)
			else:
				_chunk_queue.append(k)
	for k: Vector2i in _chunks.keys():
		if absi(k.x - c.x) > CHUNK_RADIUS + 1 or absi(k.y - c.y) > CHUNK_RADIUS + 1:
			_chunks.erase(k)
			_chunk_queue.erase(k)
			for y in range(k.y * CHUNK, (k.y + 1) * CHUNK):
				for x in range(k.x * CHUNK, (k.x + 1) * CHUNK):
					_tilemap.erase_cell(Vector2i(x, y) - _origin)


func _draw_chunk(k: Vector2i) -> void:
	var r := Rect2i(k * CHUNK, Vector2i(CHUNK, CHUNK))
	# Clip to the map on hard edges; wrapped edges draw the other side.
	var w := int(map["width"])
	var h := int(map["height"])
	if not _wrap_x:
		r = r.intersection(Rect2i(0, r.position.y, w, r.size.y))
	if not _wrap_y:
		r = r.intersection(Rect2i(r.position.x, 0, r.size.x, h))
	_draw_rect(r)


func _show_banner(text: String) -> void:
	_banner_label.text = text
	_banner.visible = true
	_banner.reset_size()
	get_tree().create_timer(2.0).timeout.connect(func() -> void: _banner.visible = false)


func _walkable(c: Vector2i) -> bool:
	var ch := GameData.tile_at(map, c.x, c.y)
	if ch == "" or not ContentDB.is_walkable_char(ch):
		return false
	return _npc_at(c) == ""


func _npc_at(c: Vector2i) -> String:
	for id: String in _npc_cells:
		if _npc_cells[id] == c:
			return id
	return ""


func _npc_data(id: String) -> Dictionary:
	for n: Dictionary in map.get("npcs", []):
		if n["id"] == id:
			return n
	return {}


## Bosses stay beaten (saved in the party state as "map:npc").
func _is_defeated(npc: Dictionary) -> bool:
	return "%s:%s" % [map_id, npc["id"]] in PartyState.ensure(gd).get("defeated", [])


# --- per-frame -----------------------------------------------------------------

func _ui_busy() -> bool:
	return _dialog.is_open() or _menu.visible or _codex.visible or _battle != null or _shop != null


func _process(delta: float) -> void:
	_anim_t += delta
	_update_sprites()
	_status.visible = not _ui_busy() and not _moving and map_id == "overworld"
	_menu_button.visible = not _ui_busy()
	if _status.visible:
		var nc := _norm(player_cell)
		if nc != _status_cell:
			_status_cell = nc
			_status_region = ""
			var regions: Array = map.get("regions", [])
			var ri := WorldSampler.for_map(map).region_at(nc.x, nc.y) if not regions.is_empty() else -1
			if ri >= 0:
				_status_region = "\n%s  Rank %d" % [regions[ri]["name"], int(regions[ri].get("difficulty", 1))]
		var tile: Dictionary = ContentDB.tile_by_char(GameData.tile_at(map, nc.x, nc.y))
		_status_label.text = "%s%s\n%d,%d %s" % [gd.get_character("hero").get("name", "Hero"), " (TEST)" if not test_start.is_empty() else "", nc.x, nc.y, tile.get("id", "")] + _status_region
	if not _chunk_queue.is_empty():
		_draw_chunk(_chunk_queue.pop_front()) # one chunk per frame keeps walking smooth
	if _ui_busy():
		return
	_wander_t += delta
	if _wander_t > 0.9:
		_wander_t = 0.0
		_wander_npcs()
	if _moving:
		return
	var dir := Vector2i.ZERO
	if Input.is_action_pressed("ui_down"):
		dir = Vector2i(0, 1); facing = 0
	elif Input.is_action_pressed("ui_up"):
		dir = Vector2i(0, -1); facing = 3
	elif Input.is_action_pressed("ui_left"):
		dir = Vector2i(-1, 0); facing = 1
	elif Input.is_action_pressed("ui_right"):
		dir = Vector2i(1, 0); facing = 2
	if dir != Vector2i.ZERO:
		_path.clear() # keyboard wins over a mouse path
	elif not _path.is_empty():
		dir = (_path.pop_front() as Vector2i) - player_cell
		facing = _dir_to_facing(dir)
		if absi(dir.x) + absi(dir.y) != 1 or not _walkable(player_cell + dir):
			_path.clear()
			return
	if dir != Vector2i.ZERO:
		_try_move(dir)


func _update_sprites() -> void:
	var frame := int(_anim_t / 0.3) % 2
	_player.region_rect = Rect2(Vector2((facing * 2 + frame) * TILE, 0), Vector2(TILE, TILE))
	for id: String in _npc_nodes:
		var n := _npc_data(id)
		if n.is_empty():
			continue
		var f: int = _npc_facing.get(id, 0)
		(_npc_nodes[id] as Sprite2D).region_rect = Rect2(Vector2((f * 2 + frame) * TILE, int(n.get("sprite", 1)) * TILE), Vector2(TILE, TILE))


func _try_move(dir: Vector2i) -> void:
	var target := player_cell + dir
	var outside := (not _wrap_x and (target.x < 0 or target.x >= int(map["width"]))) or \
		(not _wrap_y and (target.y < 0 or target.y >= int(map["height"])))
	if outside:
		var ex: Variant = map.get("exit")
		if ex is Dictionary:
			load_map(ex["map"], Vector2i(ex["x"], ex["y"]))
		return
	if not _walkable(target):
		return
	_moving = true
	player_cell = target
	var tw := create_tween()
	tw.tween_property(_player, "position", _px(target), STEP_TIME)
	tw.finished.connect(_on_step_done)


func _on_step_done() -> void:
	_moving = false
	if _streaming:
		if absi(player_cell.x - _origin.x) > RECENTER or absi(player_cell.y - _origin.y) > RECENTER:
			_recenter()
		else:
			_update_chunks()
	var here := _norm(player_cell)
	for w: Dictionary in map.get("warps", []):
		if int(w["x"]) == here.x and int(w["y"]) == here.y:
			load_map(w["target_map"], Vector2i(w["tx"], w["ty"]))
			return
	if _maybe_encounter():
		_path.clear()


func _maybe_encounter() -> bool:
	var tile: Dictionary = ContentDB.tile_by_char(GameData.tile_at(map, player_cell.x, player_cell.y))
	var rules := BattleRules.of(gd)
	if _rng.randf() >= float(tile.get("encounter", 0.0)) * int(rules["encounter_rate"]) / 100.0:
		return false
	var group := EncounterGen.pick_group(gd, map, player_cell.x, player_cell.y, _rng, int(rules["max_foes"]), EncounterGen.party_level(gd))
	if group.is_empty():
		return false
	start_battle(group)
	return true


# --- battles -------------------------------------------------------------------

## Opens the battle screen over the world. boss_npc = the guardian's NPC id.
func start_battle(group: Array, boss_npc: String = "", view: String = "") -> void:
	var here := _norm(player_cell)
	_battle = BattleScreen.new(gd, group, _rng, {
		"boss": boss_npc != "",
		"view": view,
		"scene": BattleBackdrop.kind_for(map, here.x, here.y),
		"seed": here.x * 92821 + here.y * 68917,
	})
	_battle.finished.connect(_on_battle_finished.bind(boss_npc))
	_root.add_child(_battle)


func _on_battle_finished(outcome: String, boss_npc: String) -> void:
	if _battle:
		_battle.queue_free()
	_battle = null
	if outcome == "win" and boss_npc != "":
		var party := PartyState.ensure(gd)
		party["defeated"].append("%s:%s" % [map_id, boss_npc])
		var nm: String = _npc_data(boss_npc).get("name", "The guardian")
		if _npc_nodes.has(boss_npc):
			(_npc_nodes[boss_npc] as Node).queue_free()
			_npc_nodes.erase(boss_npc)
			_npc_cells.erase(boss_npc)
		_dialog.show_lines(["%s is no more. The way is clear." % nm])
	elif outcome == "lose":
		var lines := PartyState.apply_death_penalty(gd, BattleRules.of(gd), _rng)
		var wake := _wake_spot()
		load_map(wake["map"], Vector2i(wake["x"], wake["y"]))
		_dialog.show_lines([wake["text"]] + lines)


## Where the party wakes after falling, per the world's battle rules.
func _wake_spot() -> Dictionary:
	var rules := BattleRules.of(gd)
	var start: Dictionary = gd.data["world"]["start"]
	var castle := {"map": start["map"], "x": int(start["x"]), "y": int(start["y"]), "text": "You wake at the castle, battered but alive."}
	var where: String = rules["death_return"]
	if where == "castle":
		return castle
	var town_id: String = PartyState.ensure(gd).get("last_town", "")
	if town_id == "" or gd.get_map(town_id).is_empty():
		for s: Dictionary in gd.get_map("overworld").get("sites", []):
			if s["kind"] == "town":
				town_id = s["map"]
				break
	var town := gd.get_map(town_id)
	if town.is_empty():
		return castle
	var spot := Vector2i(int(town["entry"]["x"]), int(town["entry"]["y"]))
	var roles: Array = town.get("npcs", []).map(func(n: Dictionary) -> String: return n.get("role", ""))
	if not roles.has("shop:" + where):
		# No chapel in this town: the inn will do (and the other way round).
		where = "inn" if where == "church" else "church"
	for n: Dictionary in town.get("npcs", []):
		if n.get("role", "") == "shop:" + where:
			# The keeper stands behind a counter; wake in front of it.
			for dy: int in [2, -2]:
				var c := Vector2i(int(n["x"]), int(n["y"]) + dy)
				if ContentDB.is_walkable_char(GameData.tile_at(town, c.x, c.y)):
					spot = c
					break
	var place := "chapel" if where == "church" else "inn"
	return {"map": town_id, "x": spot.x, "y": spot.y, "text": "You wake in the %s of %s, battered but alive." % [place, town["name"]]}


func _scaled(img: Image, k: int) -> Image:
	var c := img.duplicate() as Image
	c.resize(img.get_width() * k, img.get_height() * k, Image.INTERPOLATE_NEAREST)
	return c


func _wander_npcs() -> void:
	for npc: Dictionary in map.get("npcs", []):
		if not npc.get("wander", false) or _rng.randf() > 0.35:
			continue
		var id: String = npc["id"]
		var d: Vector2i = SeedUtil.pick(_rng, WorldGen.DIRS)
		var cur: Vector2i = _npc_cells[id]
		var to := cur + d
		var home := Vector2i(npc["x"], npc["y"])
		if to == player_cell or not _walkable(to) or (to - home).length() > 3.0:
			continue
		var ch := GameData.tile_at(map, to.x, to.y)
		if ch == ContentDB.char_of("door"):
			continue
		_npc_facing[id] = _dir_to_facing(d)
		_npc_cells[id] = to
		create_tween().tween_property(_npc_nodes[id], "position", _px(to), 0.25)


func _dir_to_facing(d: Vector2i) -> int:
	if d.y > 0: return 0
	if d.x < 0: return 1
	if d.x > 0: return 2
	return 3


func _facing_dir() -> Vector2i:
	return [Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1)][facing]


# --- input -------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _ui_busy() or _moving:
		return
	if event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_talk()
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_open_menu()
	elif event is InputEventMouseButton and event.pressed:
		get_viewport().set_input_as_handled()
		if event.button_index == MOUSE_BUTTON_LEFT:
			var world_pos: Vector2 = get_canvas_transform().affine_inverse() * (event as InputEventMouseButton).position
			_click_cell(Vector2i((world_pos / TILE).floor()) + _origin)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_open_menu()
	elif event.is_action_pressed("open_codex"):
		get_viewport().set_input_as_handled()
		_codex.visible = true


func _open_menu() -> void:
	if _ui_busy():
		return
	_path.clear()
	_menu.index = 0
	_menu.visible = true


## Mouse: click a person next to you (or across a counter) to talk, or click
## any open tile on screen to walk there.
func _click_cell(target: Vector2i) -> void:
	var d := target - player_cell
	var dist := absi(d.x) + absi(d.y)
	var across_counter := dist == 2 and (d.x == 0 or d.y == 0) and \
		GameData.tile_at(map, player_cell.x + d.x / 2, player_cell.y + d.y / 2) == ContentDB.char_of("counter")
	if _npc_at(target) != "" and (dist == 1 or across_counter):
		facing = _dir_to_facing(d / dist if dist == 1 else d / 2)
		_talk()
		return
	if dist == 0:
		return
	_path = _find_path(player_cell, target)


## Breadth-first search over walkable tiles, limited to about one screen.
func _find_path(from: Vector2i, to: Vector2i) -> Array:
	var walk_to := to
	if not _walkable(to):
		# Clicked a person or wall: walk next to it instead.
		var best := Vector2i(-99999, -99999)
		for d: Vector2i in WorldGen.DIRS:
			var n := to + d
			if _walkable(n) and (best.x == -99999 or (n - from).length() < (best - from).length()):
				best = n
		if best.x == -99999:
			return []
		walk_to = best
	var limit := 24
	var prev := {from: from}
	var queue: Array = [from]
	var head := 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		if c == walk_to:
			break
		for d: Vector2i in WorldGen.DIRS:
			var n: Vector2i = c + d
			if prev.has(n) or absi(n.x - from.x) > limit or absi(n.y - from.y) > limit:
				continue
			if _walkable(n):
				prev[n] = c
				queue.append(n)
	if not prev.has(walk_to):
		return []
	var path: Array = []
	var p := walk_to
	while p != from:
		path.push_front(p)
		p = prev[p]
	return path


func _talk() -> void:
	var d := _facing_dir()
	var c := player_cell + d
	# Talk across shop counters, like the old games.
	if GameData.tile_at(map, c.x, c.y) == ContentDB.char_of("counter"):
		c += d
	var id := _npc_at(c)
	if id == "":
		_dialog.show_lines(["There is nobody there."])
		return
	var npc := _npc_data(id)
	_npc_facing[id] = _dir_to_facing(-d)
	var lines: Array = npc.get("dialog", ["..."]).filter(func(l: String) -> bool: return not "next step of the build" in l)
	match npc.get("role", ""):
		"boss":
			var e := gd.get_enemy(npc.get("enemy", ""))
			_dialog.show_lines(lines, str(npc.get("name", "")))
			if not e.is_empty():
				_dialog.finished.connect(start_battle.bind([e], id), CONNECT_ONE_SHOT)
			return
		"shop:inn":
			lines = lines + [_rest_at_inn(lines)]
		"shop:church":
			var n := PartyState.revive_fallen(gd)
			lines = lines + ["%d companion%s rise%s, restored." % [n, "" if n == 1 else "s", "s" if n == 1 else ""] if n > 0 else "Your companions are well. Go in peace."]
		"shop:items":
			_dialog.show_lines(lines, str(npc.get("name", "")))
			_dialog.finished.connect(_open_item_shop, CONNECT_ONE_SHOT)
			return
	_dialog.show_lines(lines, str(npc.get("name", "")))


## Inn: pay the price in the keeper's greeting to rest the whole party.
func _rest_at_inn(lines: Array) -> String:
	var price := 10
	var re := RegEx.create_from_string("(\\d+) gold")
	for l: String in lines:
		var m := re.search(l)
		if m:
			price = int(m.get_string(1))
	var party := PartyState.ensure(gd)
	if int(party["gold"]) < price:
		return "You can't afford a room (you have %d gold)." % int(party["gold"])
	party["gold"] = int(party["gold"]) - price
	PartyState.restore_all(gd)
	return "You sleep soundly. Everyone is rested. (-%d gold)" % price


func _open_item_shop() -> void:
	var its: Array = ContentDB.battle().get("items", [])
	var rows: Array = its.map(func(it: Dictionary) -> String: return "%s%4dG" % [str(it["name"]).rpad(14), int(it["price"])])
	rows.append("Done")
	_shop = RetroMenu.new(rows, true)
	_shop.position = Vector2(60, 40)
	_shop.chosen.connect(_on_shop_buy.bind(its))
	_shop.cancelled.connect(_close_shop)
	_root.add_child(_shop)
	_update_shop_header()


func _update_shop_header() -> void:
	_shop.set_header("BUY?   You have %dG" % int(PartyState.ensure(gd)["gold"]))


func _on_shop_buy(i: int, _item: String, its: Array) -> void:
	if i >= its.size():
		_close_shop()
		return
	var it: Dictionary = its[i]
	var party := PartyState.ensure(gd)
	if int(party["gold"]) < int(it["price"]):
		_shop.set_header("Not enough gold!")
		return
	party["gold"] = int(party["gold"]) - int(it["price"])
	PartyState.add_item(gd, it["id"])
	_update_shop_header()


func _close_shop() -> void:
	_shop.queue_free()
	await get_tree().process_frame
	_shop = null


## The Party page of the menu: levels, HP, MP, gold and the bag.
func party_lines() -> Array:
	var party := PartyState.ensure(gd)
	var pages: Array = []
	var t := ""
	for i in party["members"].size():
		var m: Dictionary = party["members"][i]
		var c := gd.get_character(m["id"])
		var s: Dictionary = c["stats"]
		t += "%s Lv%d %s\n HP %d/%d  MP %d/%d%s\n" % [c["name"], int(c.get("level", 1)), c.get("class", ""),
			int(m["hp"]), int(s["hp"]), int(m["mp"]), int(s["mp"]), "  (fallen)" if int(m["hp"]) <= 0 else ""]
		if i % 2 == 1 or i == party["members"].size() - 1:
			pages.append(t.strip_edges())
			t = ""
	var bag: Array = []
	var inv: Dictionary = party["inventory"]
	for id: String in inv:
		bag.append("%s x%d" % [ContentDB.item_def(id).get("name", id), int(inv[id])])
	return pages + ["Gold: %d\nBag: %s" % [int(party["gold"]), ", ".join(bag) if not bag.is_empty() else "empty"]]


func _on_menu(_i: int, item: String) -> void:
	_menu.visible = false
	match item:
		"Party":
			_dialog.show_lines(party_lines())
		"Codex":
			_codex.visible = true
		"Save":
			var here := _norm(player_cell)
			gd.data["save"] = {"map": map_id, "x": here.x, "y": here.y}
			var err := gd.save()
			if err == OK:
				WorldStore.set_last_played(gd.path)
			_dialog.show_lines(["Your journey has been recorded." if err == OK else "Could not save (error %d)." % err])
		"Back to Builder":
			back_to_builder.emit()
		"Title Screen":
			quit_to_title.emit()
		"Quit Game":
			get_tree().quit()
