class_name SavedWorlds
extends Control
## The Saved Worlds menu off the title screen: every world you have saved,
## newest first. Pick one to Play it (from your last save point), open it in
## the Builder, or Delete it (asks twice, because it can't be undone).

signal play(gd: GameData)
signal edit(gd: GameData)
signal back

var _list: RetroMenu
var _info := RetroTheme.label("", RetroTheme.FG)
var _entries: Array = []
var _dialog: RetroDialog


func _ready() -> void:
	theme = RetroTheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var head := RetroTheme.label("SAVED WORLDS", RetroTheme.ACCENT)
	head.position = Vector2(10, 8)
	add_child(head)

	_list = RetroMenu.new([], true, 8)
	_list.position = Vector2(6, 22)
	_list.custom_minimum_size = Vector2(308, 0)
	_list.chosen.connect(_on_pick)
	_list.cancelled.connect(func() -> void: back.emit())
	_list.moved.connect(func(_i: int) -> void: _show_info())
	add_child(_list)

	var info_box := PanelContainer.new()
	info_box.position = Vector2(6, 178)
	info_box.custom_minimum_size = Vector2(308, 56)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_box.add_child(_info)
	add_child(info_box)
	_reload()


func _reload() -> void:
	_entries = WorldStore.list()
	var items: Array = []
	var last := WorldStore.last_played()
	for e: Dictionary in _entries:
		var star := "*" if e["path"] == last else ""
		items.append(("%s%s" % [star, e["title"]]).left(26).rpad(27) + _short_size(int(e["width"])))
	items.append("Back to Title")
	_list.set_items(items)
	_show_info()


func _short_size(n: int) -> String:
	return "%dk" % (n / 1000) if n >= 10000 else str(n)


func _show_info() -> void:
	if _list.index >= _entries.size():
		_info.text = "No saved worlds yet." if _entries.is_empty() else "* = your last game (Continue Last Game)"
		return
	var e: Dictionary = _entries[_list.index]
	_info.text = "%s\n%dx%d  seed %d\nSaved %s%s" % [e["title"], int(e["width"]), int(e["height"]), int(e["seed"]),
		str(e.get("saved_at", "?")).replace("T", " ").left(16), "  (in progress)" if e.get("has_save", false) else ""]


func _on_pick(i: int, _item: String) -> void:
	if i >= _entries.size():
		back.emit()
		return
	var e: Dictionary = _entries[i]
	_ask(e["title"], ["Play", "Open in Builder", "Delete", "Back"], _on_world_action.bind(e))


func _on_world_action(_j: int, choice: String, e: Dictionary) -> void:
	if choice == "Play" or choice == "Open in Builder":
		var gd := GameData.load_from(e["path"])
		if gd == null:
			return
		if choice == "Play":
			WorldStore.set_last_played(e["path"])
			play.emit(gd)
		else:
			edit.emit(gd)
	elif choice == "Delete":
		_ask("Delete \"%s\"?" % e["title"], ["No", "Yes, delete"], _on_delete_first.bind(e))


func _on_delete_first(_j: int, choice: String, e: Dictionary) -> void:
	if choice == "Yes, delete":
		_ask("Are you really sure? \"%s\" will be gone for good." % e["title"], ["No, keep it", "Delete forever"], _on_delete_second.bind(e))


func _on_delete_second(_j: int, choice: String, e: Dictionary) -> void:
	if choice == "Delete forever":
		WorldStore.delete(e["path"])
		_reload()


## Shows a dialog; the list is paused until it is answered.
func _ask(message: String, choices: Array, then: Callable) -> void:
	_list.active = false
	_dialog = RetroDialog.open(self, message, choices)
	_dialog.answered.connect(_on_answer.bind(then))


func _on_answer(i: int, item: String, then: Callable) -> void:
	_dialog.queue_free()
	_dialog = null
	await get_tree().process_frame
	if i >= 0:
		then.call(i, item)
	if _dialog == null:
		_list.active = true
