class_name WorldView
extends Node2D
## The walking part of the game: draws the current map, moves the hero
## tile by tile, handles NPCs, talking, warps between maps, and random
## encounters. Everything it shows comes from the GameData dictionary.

signal quit_to_title

const TILE := 16
const STEP_TIME := 0.14
const PEOPLE_TEX := "res://assets/sprites/people.png"
## Big maps are drawn in chunks around the hero instead of all at once.
const CHUNK := 32
const CHUNK_RADIUS := 1
const STREAM_ABOVE := 160 * 160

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

var _ui := CanvasLayer.new()
var _dialog := DialogBox.new()
var _banner := PanelContainer.new()
var _banner_label := RetroTheme.label("")
var _menu: RetroMenu
var _codex: Codex
var _status := PanelContainer.new()
var _status_label := RetroTheme.label("")
var _menu_button: Control


func _init(p_gd: GameData) -> void:
	gd = p_gd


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
	load_map(start["map"], Vector2i(start["x"], start["y"]))


func _build_tileset() -> TileSet:
	var info := ContentDB.tiles()
	var ts := TileSet.new()
	ts.tile_size = Vector2i(TILE, TILE)
	var src := TileSetAtlasSource.new()
	src.texture = load(info["atlas"])
	src.texture_region_size = Vector2i(TILE, TILE)
	var cols: int = info["atlas_columns"]
	for t: Dictionary in info["tiles"]:
		var a := int(t["atlas"])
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

	_menu = RetroMenu.new(["Codex", "Save", "Title Screen", "Quit Game", "Close"])
	_menu.position = Vector2(196, 8)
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
	_streaming = int(map["width"]) * int(map["height"]) > STREAM_ABOVE
	if not _streaming:
		_draw_rect(Rect2i(0, 0, int(map["width"]), int(map["height"])))
	for n: Node in _npc_nodes.values():
		n.queue_free()
	_npc_nodes.clear()
	_npc_cells.clear()
	_npc_facing.clear()
	for npc: Dictionary in map.get("npcs", []):
		var s := Sprite2D.new()
		s.texture = _people
		s.region_enabled = true
		s.centered = false
		s.z_index = 1
		add_child(s)
		var c := Vector2i(npc["x"], npc["y"])
		s.position = Vector2(c * TILE)
		_npc_nodes[npc["id"]] = s
		_npc_cells[npc["id"]] = c
	player_cell = cell
	_player.position = Vector2(cell * TILE)
	if _streaming:
		_update_chunks(true)
	_camera.limit_left = 0
	_camera.limit_top = 0
	_camera.limit_right = int(map["width"]) * TILE
	_camera.limit_bottom = int(map["height"]) * TILE
	_camera.reset_smoothing()
	_show_banner(str(map["name"]))
	_update_sprites()


func _draw_rect(r: Rect2i) -> void:
	var cols: int = ContentDB.tiles()["atlas_columns"]
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var a := int(ContentDB.tile_by_char(GameData.tile_at(map, x, y)).get("atlas", 0))
			_tilemap.set_cell(Vector2i(x, y), 0, Vector2i(a % cols, a / cols))


## Queues the chunks around the hero and drops far-away ones.
## now = draw them immediately (used when arriving on a map).
func _update_chunks(now: bool = false) -> void:
	var c := Vector2i(player_cell.x / CHUNK, player_cell.y / CHUNK)
	var max_c := Vector2i((int(map["width"]) - 1) / CHUNK, (int(map["height"]) - 1) / CHUNK)
	for dy in range(-CHUNK_RADIUS, CHUNK_RADIUS + 1):
		for dx in range(-CHUNK_RADIUS, CHUNK_RADIUS + 1):
			var k := c + Vector2i(dx, dy)
			if k.x < 0 or k.y < 0 or k.x > max_c.x or k.y > max_c.y or _chunks.has(k):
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
					_tilemap.erase_cell(Vector2i(x, y))


func _draw_chunk(k: Vector2i) -> void:
	var r := Rect2i(k * CHUNK, Vector2i(CHUNK, CHUNK)).intersection(Rect2i(0, 0, int(map["width"]), int(map["height"])))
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


# --- per-frame -----------------------------------------------------------------

func _ui_busy() -> bool:
	return _dialog.is_open() or _menu.visible or _codex.visible


func _process(delta: float) -> void:
	_anim_t += delta
	_update_sprites()
	_status.visible = not _ui_busy() and not _moving and map_id == "overworld"
	_menu_button.visible = not _ui_busy()
	if _status.visible:
		var tile: Dictionary = ContentDB.tile_by_char(GameData.tile_at(map, player_cell.x, player_cell.y))
		_status_label.text = "%s\n%d,%d %s" % [gd.get_character("hero").get("name", "Hero"), player_cell.x, player_cell.y, tile.get("id", "")]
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
		var f: int = _npc_facing.get(id, 0)
		(_npc_nodes[id] as Sprite2D).region_rect = Rect2(Vector2((f * 2 + frame) * TILE, int(n.get("sprite", 1)) * TILE), Vector2(TILE, TILE))


func _try_move(dir: Vector2i) -> void:
	var target := player_cell + dir
	var outside := target.x < 0 or target.y < 0 or target.x >= int(map["width"]) or target.y >= int(map["height"])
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
	tw.tween_property(_player, "position", Vector2(target * TILE), STEP_TIME)
	tw.finished.connect(_on_step_done)


func _on_step_done() -> void:
	_moving = false
	if _streaming:
		_update_chunks()
	for w: Dictionary in map.get("warps", []):
		if int(w["x"]) == player_cell.x and int(w["y"]) == player_cell.y:
			load_map(w["target_map"], Vector2i(w["tx"], w["ty"]))
			return
	if _maybe_encounter():
		_path.clear()


func _maybe_encounter() -> bool:
	var tile: Dictionary = ContentDB.tile_by_char(GameData.tile_at(map, player_cell.x, player_cell.y))
	if _rng.randf() >= float(tile.get("encounter", 0.0)):
		return false
	var e := EncounterGen.pick_enemy(gd, map, player_cell.x, player_cell.y, _rng)
	if e.is_empty():
		return false
	var tex := EnemySpriteGen.make_texture(e["sprite"])
	var big := ImageTexture.create_from_image(_scaled(tex.get_image(), 3))
	_dialog.show_lines([
		"%s blocks your path! (Lv%d %s)" % [e["name"], e["level"], e["family"]],
		"[color=#7c7c7c]The battle screen is the next step of the build. The monster slinks away.[/color]",
	], "", big)
	return true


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
		create_tween().tween_property(_npc_nodes[id], "position", Vector2(to * TILE), 0.25)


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
			_click_cell(Vector2i((world_pos / TILE).floor()))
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
	_dialog.show_lines(npc.get("dialog", ["..."]), str(npc.get("name", "")))


func _on_menu(_i: int, item: String) -> void:
	_menu.visible = false
	match item:
		"Codex":
			_codex.visible = true
		"Save":
			gd.data["save"] = {"map": map_id, "x": player_cell.x, "y": player_cell.y}
			var err := gd.save_to(gd.default_save_path())
			gd.save_to(GameData.last_save_path())
			_dialog.show_lines(["Your journey has been recorded." if err == OK else "Could not save (error %d)." % err])
		"Title Screen":
			quit_to_title.emit()
		"Quit Game":
			get_tree().quit()
