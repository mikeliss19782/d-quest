class_name RetroMenu
extends PanelContainer
## A keyboard menu in a window with a blinking ">" cursor, like old console
## RPG command menus. Up/Down to move, Z/Enter to pick, X/Esc to cancel.
## Mouse: hover to point, left-click to pick, right-click to cancel, wheel to
## scroll long lists. Only an "active" menu listens to the keyboard, so
## several menus can be on screen at once.

signal chosen(index: int, item: String)
signal cancelled
signal moved(index: int)

var items: Array = []
var index := 0
var cancellable := true
var active := true
## Long lists show this many rows at a time and scroll (0 = show all).
var max_visible := 0
var top := 0
var _labels: Array = []
var _box := VBoxContainer.new()
var _header := RetroTheme.label("", RetroTheme.ACCENT)
var _up := RetroTheme.label("  ^ more", RetroTheme.DIM)
var _down := RetroTheme.label("  v more", RetroTheme.DIM)
var _blink := 0.0


func _init(p_items: Array = [], p_cancellable: bool = true, p_max_visible: int = 0) -> void:
	items = p_items
	cancellable = p_cancellable
	max_visible = p_max_visible
	theme = RetroTheme.get_theme()
	_box.add_theme_constant_override("separation", 6)
	add_child(_box)
	for arrow: Label in [_up, _down]:
		arrow.mouse_filter = Control.MOUSE_FILTER_STOP
		arrow.gui_input.connect(_on_arrow_input.bind(arrow == _down))
	_header.visible = false
	_box.add_child(_header)
	_box.add_child(_up)
	_rebuild()


func _ready() -> void:
	# Sizes are only right once the font is known (in the tree).
	reset_size.call_deferred()


## A title line shown above the items.
func set_header(text: String) -> void:
	_header.text = text
	_header.visible = text != ""


func set_items(p_items: Array) -> void:
	items = p_items
	index = clampi(index, 0, maxi(0, items.size() - 1))
	_rebuild()


func current() -> String:
	return str(items[index]) if index < items.size() else ""


func _rebuild() -> void:
	for l: Label in _labels:
		_box.remove_child(l) # now, so the window can shrink right away
		l.queue_free()
	_labels.clear()
	if _down.get_parent():
		_box.remove_child(_down)
	for i in items.size():
		var l := RetroTheme.label("  " + str(items[i]))
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		l.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		l.gui_input.connect(_on_item_input.bind(i))
		_box.add_child(l)
		_labels.append(l)
	_box.add_child(_down)
	_scroll_to_index()
	_refresh()
	reset_size.call_deferred()


func _scroll_to_index() -> void:
	if max_visible <= 0 or items.size() <= max_visible:
		top = 0
		return
	if index < top:
		top = index
	elif index >= top + max_visible:
		top = index - max_visible + 1
	top = clampi(top, 0, items.size() - max_visible)


func _refresh() -> void:
	var scrolling := max_visible > 0 and items.size() > max_visible
	_up.visible = scrolling
	_down.visible = scrolling
	if scrolling:
		_up.modulate.a = 1.0 if top > 0 else 0.3
		_down.modulate.a = 1.0 if top + max_visible < items.size() else 0.3
	for i in _labels.size():
		var l: Label = _labels[i]
		l.visible = not scrolling or (i >= top and i < top + max_visible)
		var on := i == index and (not active or int(_blink * 3.0) % 2 == 0)
		l.text = ("> " if on else "  ") + str(items[i])


func _on_arrow_input(event: InputEvent, down: bool) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_scroll(1 if down else -1)


func _scroll(d: int) -> void:
	if max_visible <= 0 or items.size() <= max_visible:
		return
	top = clampi(top + d, 0, items.size() - max_visible)
	index = clampi(index, top, top + max_visible - 1)
	_refresh()


func _on_item_input(event: InputEvent, i: int) -> void:
	if event is InputEventMouseMotion and index != i:
		index = i
		_blink = 0.0
		_refresh()
		moved.emit(index)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			accept_event()
			_scroll(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
			return
		accept_event()
		if event.button_index == MOUSE_BUTTON_LEFT:
			index = i
			chosen.emit(index, items[index])
		elif event.button_index == MOUSE_BUTTON_RIGHT and cancellable:
			cancelled.emit()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT and cancellable:
			accept_event()
			cancelled.emit()
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			accept_event()
			_scroll(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_blink += delta
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and (event.shift_pressed or event.ctrl_pressed):
		return # Shift/Ctrl + keys belong to the builder's map and undo
	if not active or not is_visible_in_tree() or items.is_empty():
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
	_scroll_to_index()
	_refresh()
	moved.emit(index)
