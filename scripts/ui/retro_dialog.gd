class_name RetroDialog
extends PanelContainer
## A message window with a choice menu, e.g. "Delete this world? Yes / No".
## Emits answered(index, item); X/Esc or right-click answers with -1.

signal answered(index: int, item: String)

var menu: RetroMenu
## Only an active dialog listens to the keyboard.
var active := true:
	set(v):
		active = v
		if menu:
			menu.active = v


func _init(message: String, choices: Array = ["OK"], width: int = 260) -> void:
	theme = RetroTheme.get_theme()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	var l := RetroTheme.label(message)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(width, 0)
	v.add_child(l)
	menu = RetroMenu.new(choices)
	menu.chosen.connect(func(i: int, it: String) -> void: answered.emit(i, it))
	menu.cancelled.connect(func() -> void: answered.emit(-1, ""))
	v.add_child(menu)
	add_child(v)


## Opens a dialog centered over a parent control and returns it.
static func open(parent: Control, message: String, choices: Array = ["OK"], width: int = 260) -> RetroDialog:
	var d := RetroDialog.new(message, choices, width)
	parent.add_child(d)
	d.reset_size()
	d.position = ((Vector2(320, 240) - d.size) * 0.5).floor()
	return d
