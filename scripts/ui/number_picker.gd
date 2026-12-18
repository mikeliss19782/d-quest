class_name NumberPicker
extends PanelContainer
## Pick a number fast, two ways:
##   - type it: digits go straight into the box, Enter (or OK) picks it;
##   - or cascade: the window shows ranges ("100-199", "200-299"...); click a
##     range to open it, and keep going until you see the exact numbers.
## Keyboard: arrows move, Z/Enter opens or picks, X/Esc goes back a level
## (or closes), Backspace deletes a typed digit.

signal picked(value: int)
signal cancelled

const MAX_CELLS := 20
const EXACT_AT := 60 # ranges this small show every number

var lo := 0
var hi := 100
var active := true
var _levels: Array = [] # [from, to] ranges, the last is shown
var _cells: Array = [] # [{label, from, to}] (from == to: a single number)
var _index := 0
var _labels: Array = []
var _grid := GridContainer.new()
var _edit := LineEdit.new()
var _where := RetroTheme.label("", RetroTheme.DIM)
var _blink := 0.0


func _init(title: String, p_lo: int, p_hi: int, current: int) -> void:
	theme = RetroTheme.get_theme()
	lo = p_lo
	hi = p_hi
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	v.add_child(RetroTheme.label("%s (%d-%d)" % [title, lo, hi], RetroTheme.ACCENT))
	var row := HBoxContainer.new()
	row.add_child(RetroTheme.label("Type:"))
	_edit.text = str(current)
	_edit.custom_minimum_size = Vector2(110, 0)
	_edit.max_length = 7
	_edit.focus_mode = Control.FOCUS_CLICK
	_edit.text_submitted.connect(func(_t: String) -> void: _submit_typed())
	row.add_child(_edit)
	var ok := RetroTheme.label(" [OK]", RetroTheme.ACCENT)
	ok.mouse_filter = Control.MOUSE_FILTER_STOP
	ok.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	ok.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_submit_typed())
	row.add_child(ok)
	v.add_child(row)
	v.add_child(_where)
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 4)
	v.add_child(_grid)
	var hint := RetroTheme.label("Click a range to open it, a number to pick it. Esc = back.", RetroTheme.DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(290, 0)
	v.add_child(hint)
	add_child(v)
	_levels = [[lo, hi]]
	_typed_fresh = true
	_build()


var _typed_fresh := true # first digit typed replaces the old value


func _ready() -> void:
	reset_size.call_deferred()


static func nice_step(span: float) -> int:
	var p := pow(10.0, floor(log(maxf(span, 1.0)) / log(10.0)))
	for m in [1.0, 2.0, 2.5, 5.0, 10.0]:
		if p * m >= span:
			return maxi(1, int(p * m))
	return maxi(1, int(p * 10.0))


func _build() -> void:
	var r: Array = _levels.back()
	var a: int = r[0]
	var b: int = r[1]
	_cells.clear()
	if _levels.size() > 1:
		_cells.append({"label": "Back", "from": -1, "to": -1})
	if b - a + 1 <= EXACT_AT:
		for n in range(a, b + 1):
			_cells.append({"label": str(n), "from": n, "to": n})
	else:
		var step := nice_step(float(b - a + 1) / MAX_CELLS)
		var start := int(floor(a / float(step))) * step
		var n := start
		while n <= b:
			var f := maxi(n, a)
			var t := mini(n + step - 1, b)
			_cells.append({"label": "%d-%d" % [f, t] if t > f else str(f), "from": f, "to": t})
			n += step
	_where.text = "Showing %d-%d" % [a, b]
	var longest := 1
	for c: Dictionary in _cells:
		longest = maxi(longest, (c["label"] as String).length())
	_grid.columns = clampi(290 / ((longest + 3) * 8), 1, 8)
	for l: Label in _labels:
		_grid.remove_child(l)
		l.queue_free()
	_labels.clear()
	for i in _cells.size():
		var l := RetroTheme.label("")
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		l.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		l.gui_input.connect(_on_cell_input.bind(i))
		_grid.add_child(l)
		_labels.append(l)
	_index = 1 if _levels.size() > 1 and _cells.size() > 1 else 0
	_refresh()
	reset_size.call_deferred()


func _refresh() -> void:
	for i in _labels.size():
		var on := i == _index and (not active or int(_blink * 3.0) % 2 == 0)
		var c: Dictionary = _cells[i]
		var l: Label = _labels[i]
		l.text = ("> " if on else "  ") + str(c["label"])
		var color := RetroTheme.ACCENT if c["from"] < 0 or c["from"] != c["to"] else RetroTheme.FG
		l.add_theme_color_override("font_color", color)


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_blink += delta
		_refresh()


func _choose(i: int) -> void:
	var c: Dictionary = _cells[i]
	if c["from"] < 0:
		_back()
	elif c["from"] == c["to"]:
		picked.emit(int(c["from"]))
	else:
		_levels.append([c["from"], c["to"]])
		_build()


func _back() -> void:
	if _levels.size() > 1:
		_levels.pop_back()
		_build()
	else:
		cancelled.emit()


func _submit_typed() -> void:
	var t := _edit.text.strip_edges()
	if t.is_valid_int():
		picked.emit(clampi(int(t), lo, hi))


func _on_cell_input(event: InputEvent, i: int) -> void:
	if event is InputEventMouseMotion and _index != i:
		_index = i
		_blink = 0.0
	elif event is InputEventMouseButton and event.pressed:
		accept_event()
		if event.button_index == MOUSE_BUTTON_LEFT:
			_choose(i)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_back()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		accept_event()
		_back()


func _unhandled_input(event: InputEvent) -> void:
	if not active or not is_visible_in_tree() or not (event is InputEventKey) or not event.pressed:
		return
	var k := event as InputEventKey
	var cols := maxi(1, _grid.columns)
	if k.keycode >= KEY_0 and k.keycode <= KEY_9 or k.keycode >= KEY_KP_0 and k.keycode <= KEY_KP_9:
		var digit := (k.keycode - KEY_0) if k.keycode <= KEY_9 else (k.keycode - KEY_KP_0)
		_edit.text = ("" if _typed_fresh else _edit.text) + str(digit)
		_typed_fresh = false
	elif k.keycode == KEY_BACKSPACE:
		_edit.text = _edit.text.left(-1)
		_typed_fresh = false
	elif (k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER) and not _typed_fresh:
		_submit_typed()
	elif event.is_action_pressed("ui_right"):
		_index = mini(_index + 1, _cells.size() - 1)
	elif event.is_action_pressed("ui_left"):
		_index = maxi(_index - 1, 0)
	elif event.is_action_pressed("ui_down"):
		_index = mini(_index + cols, _cells.size() - 1)
	elif event.is_action_pressed("ui_up"):
		_index = maxi(_index - cols, 0)
	elif event.is_action_pressed("ui_accept"):
		_choose(_index)
	elif event.is_action_pressed("ui_cancel"):
		_back()
	else:
		return
	_blink = 0.0
	get_viewport().set_input_as_handled()
