class_name RetroTheme
extends RefCounted
## The classic look: black windows with a white rounded border and a
## pixel font. Built in code so it's easy to tweak colors in one place.

const BG := Color(0, 0, 0, 1)
const FG := Color(0.99, 0.99, 0.99)
const ACCENT := Color(0.97, 0.72, 0.0)
const DIM := Color(0.55, 0.55, 0.55)
const FONT_SIZE := 8

static var _theme: Theme


static func font() -> Font:
	return load("res://assets/fonts/PressStart2P.woff")


static func get_theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = FONT_SIZE
	t.set_stylebox("panel", "PanelContainer", window_style())
	t.set_stylebox("panel", "Panel", window_style())
	t.set_color("font_color", "Label", FG)
	t.set_color("default_color", "RichTextLabel", FG)
	t.set_constant("line_spacing", "Label", 4)
	t.set_constant("line_separation", "RichTextLabel", 4)
	var edit := window_style()
	edit.border_color = ACCENT
	t.set_stylebox("normal", "LineEdit", edit)
	t.set_stylebox("focus", "LineEdit", edit)
	t.set_color("font_color", "LineEdit", FG)
	t.set_color("caret_color", "LineEdit", ACCENT)
	_theme = t
	return t


static func window_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = BG
	s.border_color = FG
	s.set_border_width_all(2)
	s.set_corner_radius_all(3)
	s.set_content_margin_all(7)
	s.anti_aliasing = false
	return s


## A plain label using the theme.
static func label(text: String, color: Color = FG, size: int = FONT_SIZE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", color)
	if size != FONT_SIZE:
		l.add_theme_font_size_override("font_size", size)
	return l
