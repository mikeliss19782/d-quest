class_name SettingsList
extends PanelContainer
## A window of settings rows, each "Name   < value >", in the retro style.
## Keyboard: Up/Down pick a row, Left/Right change it, Z/Enter opens the
## number picker (type the number, or click through ranges) or runs an action
## row, X/Esc closes. Mouse: click "<" or ">" to step, click the number (or
## the name) to open the number picker, wheel to scroll. A help line explains
## the selected row.
##
## Row kinds: int, percent, choice (with "choices" and "labels"), preset
## (size presets + Custom), toggle, text (shown, edited through a prompt),
## action (a command such as "Save to Library").

signal changed(key: String, value: Variant)
signal action(key: String)
signal edit_text(key: String)
signal cancelled

const NAME_W := 11

var rows: Array = []
var values: Dictionary = {}
var help: Dictionary = {}
var index := 0
var top := 0
var max_visible := 11
var active := true
var title := ""

var _box := VBoxContainer.new()
var _title := RetroTheme.label("", RetroTheme.ACCENT)
var _labels: Array = []
var _help := RetroTheme.label("", RetroTheme.DIM)
var _prompt: Control
var _blink := 0.0


func _init(p_rows: Array = [], p_values: Dictionary = {}, p_help: Dictionary = {}) -> void:
	theme = RetroTheme.get_theme()
	rows = p_rows
	values = p_values
	help = p_help
	_box.add_theme_constant_override("separation", 5)
	add_child(_box)
	_box.add_child(_title)
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help.custom_minimum_size = Vector2(290, 34)
	_help.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM


func _ready() -> void:
	_rebuild()


func set_rows(p_rows: Array, p_values: Dictionary) -> void:
	rows = p_rows
	values = p_values
	index = clampi(index, 0, maxi(0, rows.size() - 1))
	_rebuild()


func _rebuild() -> void:
	for l: Label in _labels:
		_box.remove_child(l) # now, so the window can shrink right away
		l.queue_free()
	_labels.clear()
	if _help.get_parent():
		_box.remove_child(_help)
	_title.text = title
	_title.visible = title != ""
	for i in rows.size():
		var l := RetroTheme.label("")
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		l.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		l.gui_input.connect(_on_row_input.bind(i))
		_box.add_child(l)
		_labels.append(l)
	_box.add_child(_help)
	_refresh()
	reset_size.call_deferred()


func value_text(row: Dictionary) -> String:
	var key: String = row["key"]
	var v: Variant = values.get(key, 0)
	match row.get("kind", "int"):
		"percent":
			var lo: float = row.get("min", 0)
			var hi: float = row.get("max", 100)
			var filled := int(round((float(v) - lo) / maxf(1.0, hi - lo) * 10.0))
			return "%s%s %d" % ["#".repeat(filled), ".".repeat(10 - filled), int(v)]
		"choice":
			return str(row.get("labels", {}).get(v, v))
		"preset":
			return str(v)
		"toggle":
			return "Yes" if v else "No"
		"text":
			return str(v).left(18)
		"action":
			return ""
		_:
			if row.get("auto", false) and int(v) == 0:
				return "Auto"
			return str(v)


func _refresh() -> void:
	_title.text = title
	var scrolling := rows.size() > max_visible
	if scrolling:
		top = clampi(top, maxi(0, index - max_visible + 1), mini(index, rows.size() - max_visible))
	else:
		top = 0
	for i in _labels.size():
		var row: Dictionary = rows[i]
		var l: Label = _labels[i]
		l.visible = i >= top and i < top + max_visible
		var cur := i == index and (not active or int(_blink * 3.0) % 2 == 0)
		var line := ("> " if cur else "  ")
		if row.get("kind", "") == "action":
			line += str(row["label"])
			l.add_theme_color_override("font_color", RetroTheme.ACCENT)
		else:
			line += "%s < %s >" % [str(row["label"]).rpad(NAME_W).left(NAME_W), value_text(row)]
			var dim: bool = row.get("disabled", false)
			l.add_theme_color_override("font_color", RetroTheme.DIM if dim else RetroTheme.FG)
		l.text = line
	var more := ""
	if scrolling:
		more = "(%d/%d, wheel or arrows to scroll) " % [index + 1, rows.size()]
	var key: String = rows[index]["key"] if index < rows.size() else ""
	_help.text = more + str(help.get(key, rows[index].get("help", "") if index < rows.size() else ""))


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_blink += delta
		_refresh()


## Changes the selected row's value by d steps (or to the next/previous choice).
func bump(i: int, d: int) -> void:
	var row: Dictionary = rows[i]
	if row.get("disabled", false):
		return
	var key: String = row["key"]
	var v: Variant = values.get(key, 0)
	match row.get("kind", "int"):
		"int", "percent":
			var step: int = row.get("step", 1 if row.get("kind") == "int" else 5)
			# Big numbers move faster: steps grow with the value.
			if step >= 64 and int(v) >= 1024:
				step = maxi(step, int(pow(2.0, floor(log(float(v)) / log(2.0)) - 3)))
			v = clampi(int(v) + d * step, int(row.get("min", 0)), int(row.get("max", 100)))
		"choice":
			var ch: Array = row["choices"]
			v = ch[posmod(ch.find(v) + d, ch.size())]
		"preset":
			var names: Array = WorldOptions.preset_names() + ["Custom"]
			v = names[posmod(names.find(v) + d, names.size())]
		"toggle":
			v = not bool(v)
		_:
			return
	values[key] = v
	changed.emit(key, v)
	_refresh()


func _activate(i: int) -> void:
	var row: Dictionary = rows[i]
	match row.get("kind", "int"):
		"action":
			action.emit(row["key"])
		"text":
			edit_text.emit(row["key"])
		"int", "percent":
			if row.get("disabled", false):
				return
			_ask_number(i)
		_:
			bump(i, 1)


func _ask_number(i: int) -> void:
	var row: Dictionary = rows[i]
	var picker := NumberPicker.new(str(row["label"]), int(row.get("min", 0)), int(row.get("max", 100)), int(values.get(row["key"], 0)))
	picker.position = Vector2(8, 24)
	active = false
	picker.picked.connect(_on_number_picked.bind(row))
	picker.cancelled.connect(_close_prompt)
	_prompt = picker
	add_sibling(picker)


func _on_number_picked(v: int, row: Dictionary) -> void:
	values[row["key"]] = v
	changed.emit(row["key"], v)
	_close_prompt()


func _close_prompt() -> void:
	if _prompt:
		_prompt.queue_free()
		_prompt = null
	# Wait a frame so the key that closed the prompt doesn't also hit the list.
	await get_tree().process_frame
	active = true


func _on_row_input(event: InputEvent, i: int) -> void:
	if not active:
		return
	if event is InputEventMouseMotion and index != i:
		index = i
		_blink = 0.0
	elif event is InputEventMouseButton and event.pressed:
		accept_event()
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				index = maxi(0, index - 1)
			MOUSE_BUTTON_WHEEL_DOWN:
				index = mini(rows.size() - 1, index + 1)
			MOUSE_BUTTON_RIGHT:
				cancelled.emit()
			MOUSE_BUTTON_LEFT:
				index = i
				_click_row(i, int(event.position.x / RetroTheme.FONT_SIZE))


## A click at character column col of row i: "<" steps down, ">" steps up,
## the name or the value opens it (number picker, text box, next choice).
func _click_row(i: int, col: int) -> void:
	var row: Dictionary = rows[i]
	var kind: String = row.get("kind", "int")
	if kind == "action" or kind == "text":
		_activate(i)
		return
	var lt := 2 + NAME_W + 1 # column of "<"
	var gt := lt + 2 + value_text(row).length() + 1 # column of ">"
	if col >= lt - 1 and col <= lt:
		bump(i, -1)
	elif col >= gt:
		bump(i, 1)
	else:
		_activate(i)


func _gui_input(event: InputEvent) -> void:
	if active and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		accept_event()
		cancelled.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and (event.shift_pressed or event.ctrl_pressed):
		return # Shift/Ctrl + keys belong to the builder's map and undo
	if not active or not is_visible_in_tree() or rows.is_empty():
		return
	if event.is_action_pressed("ui_down"):
		index = (index + 1) % rows.size()
	elif event.is_action_pressed("ui_up"):
		index = (index - 1 + rows.size()) % rows.size()
	elif event.is_action_pressed("ui_left"):
		bump(index, -1)
	elif event.is_action_pressed("ui_right"):
		bump(index, 1)
	elif event.is_action_pressed("ui_accept"):
		_activate(index)
	elif event.is_action_pressed("ui_cancel"):
		cancelled.emit()
	else:
		return
	_blink = 0.0
	get_viewport().set_input_as_handled()
