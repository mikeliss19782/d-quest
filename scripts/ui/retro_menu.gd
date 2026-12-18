class_name RetroMenu
extends PanelContainer
## A keyboard menu in a window with a blinking ">" cursor, like old console
## RPG command menus. Up/Down to move, Z/Enter to pick, X/Esc to cancel.

signal chosen(index: int, item: String)
signal cancelled

var items: Array = []
var index := 0
var cancellable := true
var _labels: Array = []
var _box := VBoxContainer.new()
var _blink := 0.0


func _init(p_items: Array = [], p_cancellable: bool = true) -> void:
	items = p_items
	cancellable = p_cancellable
	theme = RetroTheme.get_theme()
	_box.add_theme_constant_override("separation", 6)
	add_child(_box)
	_rebuild()


func set_items(p_items: Array) -> void:
	items = p_items
	index = clampi(index, 0, maxi(0, items.size() - 1))
	_rebuild()


func _rebuild() -> void:
	for l: Label in _labels:
		l.queue_free()
	_labels.clear()
	for i in items.size():
		var l := RetroTheme.label("  " + str(items[i]))
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		l.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		l.gui_input.connect(_on_item_input.bind(i))
		_box.add_child(l)
		_labels.append(l)
	_refresh()


func _refresh() -> void:
	for i in _labels.size():
		var on := i == index and int(_blink * 3.0) % 2 == 0
		(_labels[i] as Label).text = ("> " if on else "  ") + str(items[i])


func _on_item_input(event: InputEvent, i: int) -> void:
	if event is InputEventMouseMotion and index != i:
		index = i
		_blink = 0.0
		_refresh()
	elif event is InputEventMouseButton and event.pressed:
		accept_event()
		if event.button_index == MOUSE_BUTTON_LEFT:
			index = i
			chosen.emit(index, items[index])
		elif event.button_index == MOUSE_BUTTON_RIGHT and cancellable:
			cancelled.emit()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and cancellable:
		accept_event()
		cancelled.emit()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_blink += delta
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or items.is_empty():
		return
	if event.is_action_pressed("ui_down"):
		index = (index + 1) % items.size()
		_blink = 0.0
	elif event.is_action_pressed("ui_up"):
		index = (index - 1 + items.size()) % items.size()
		_blink = 0.0
	elif event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		chosen.emit(index, items[index])
		return
	elif event.is_action_pressed("ui_cancel") and cancellable:
		get_viewport().set_input_as_handled()
		cancelled.emit()
		return
	else:
		return
	get_viewport().set_input_as_handled()
	_refresh()
