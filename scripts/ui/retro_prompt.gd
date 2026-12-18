class_name RetroPrompt
extends PanelContainer
## A small window asking for a line of text or a number.
## Enter (or OK) submits, Esc (or Back, or right-click) cancels.

signal submitted(text: String)
signal cancelled

var _edit := LineEdit.new()
var _menu: RetroMenu


func _init(question: String, initial: String = "", numbers_only: bool = false) -> void:
	theme = RetroTheme.get_theme()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	var q := RetroTheme.label(question)
	q.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	q.custom_minimum_size = Vector2(250, 0)
	v.add_child(q)
	_edit.text = initial
	_edit.custom_minimum_size = Vector2(250, 0)
	_edit.max_length = 10 if numbers_only else 32
	_edit.text_submitted.connect(func(t: String) -> void: submitted.emit(t))
	v.add_child(_edit)
	_menu = RetroMenu.new(["OK", "Back"])
	_menu.active = false # the text box has the keyboard
	_menu.chosen.connect(func(i: int, _it: String) -> void:
		if i == 0:
			submitted.emit(_edit.text)
		else:
			cancelled.emit())
	_menu.cancelled.connect(func() -> void: cancelled.emit())
	v.add_child(_menu)
	add_child(v)


func _ready() -> void:
	_edit.grab_focus()
	_edit.select_all()
	_edit.caret_column = _edit.text.length()


func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		cancelled.emit()
