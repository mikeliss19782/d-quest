class_name DialogBox
extends PanelContainer
## The message window at the bottom of the screen. Text types out letter by
## letter; Z/Enter finishes the line or moves to the next one.
## Can also show a picture (used for the enemy preview).

signal finished

const CHARS_PER_SEC := 60.0

var _lines: Array = []
var _text := RichTextLabel.new()
var _picture := TextureRect.new()
var _typing := 0.0
var _arrow := RetroTheme.label("v", RetroTheme.ACCENT)


func _init() -> void:
	theme = RetroTheme.get_theme()
	var vb := VBoxContainer.new()
	add_child(vb)
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	_picture.custom_minimum_size = Vector2(0, 96)
	_picture.visible = false
	vb.add_child(_picture)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.custom_minimum_size = Vector2(0, 44)
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(_text)
	_arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vb.add_child(_arrow)
	visible = false


## Shows lines one after another. speaker is printed above the first line.
func show_lines(lines: Array, speaker: String = "", picture: Texture2D = null) -> void:
	_lines = lines.duplicate()
	if speaker != "" and not _lines.is_empty():
		_lines[0] = "[color=#f8b800]%s[/color]\n%s" % [speaker, _lines[0]]
	_picture.texture = picture
	_picture.visible = picture != null
	visible = true
	_next()


func is_open() -> bool:
	return visible


func _next() -> void:
	if _lines.is_empty():
		visible = false
		finished.emit()
		return
	_text.text = str(_lines.pop_front())
	_text.visible_characters = 0
	_typing = 0.0


func _process(delta: float) -> void:
	if not visible:
		return
	var total := _text.get_total_character_count()
	if _text.visible_characters < total:
		_typing += delta * CHARS_PER_SEC
		_text.visible_characters = mini(int(_typing), total)
	_arrow.visible = _text.visible_characters >= total and int(Time.get_ticks_msec() / 300) % 2 == 0


## Clicking anywhere on the box works like pressing Z.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		accept_event()
		_advance()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_advance()


func _advance() -> void:
	if _text.visible_characters < _text.get_total_character_count():
		_text.visible_characters = _text.get_total_character_count()
		_typing = 99999.0
	else:
		_next()
