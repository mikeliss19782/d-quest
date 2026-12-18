class_name MapOverview
extends Control
## The builder's bird's-eye map. Shows the whole world at once or zooms in to
## single tiles; huge worlds are sampled, so it stays fast at any size.
## Mouse: wheel zooms at the pointer, drag pans, click picks a spot.
## Keys (handled by the builder): Q / E zoom, Shift + arrows pan.
## Dots: yellow castle, red towns, black caves, purple warp shrines.
## Region centers: white squares are locked (kept) regions.

signal cell_clicked(cell: Vector2i)
signal cell_hovered(cell: Vector2i)

const ROWS_PER_FRAME := 20

var map: Dictionary = {}
var origin := Vector2.ZERO # world tile at the top-left pixel
var zoom_scale := 1.0 # tiles per pixel
var mode := MapPainter.PLAIN
var selected := Vector2i(-1, -1)

var _img: Image
var _tex: ImageTexture
var _next_row := 0
var _dragging := false
var _drag_from := Vector2.ZERO
var _drag_origin := Vector2.ZERO
var _press_pos := Vector2.ZERO


func _init(p_size: Vector2i = Vector2i(200, 200)) -> void:
	custom_minimum_size = p_size
	size = p_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	_img = Image.create(p_size.x, p_size.y, false, Image.FORMAT_RGB8)
	_img.fill(Color.BLACK)
	_tex = ImageTexture.create_from_image(_img)


func set_map(p_map: Dictionary, keep_view: bool = false) -> void:
	var same_size := not map.is_empty() and int(map["width"]) == int(p_map["width"]) and int(map["height"]) == int(p_map["height"])
	map = p_map
	if not (keep_view and same_size):
		fit()
	redraw()


func fit_scale() -> float:
	return maxf(float(map["width"]) / size.x, float(map["height"]) / size.y)


## Show the whole world.
func fit() -> void:
	zoom_scale = fit_scale()
	origin = Vector2((float(map["width"]) - size.x * zoom_scale) * 0.5, (float(map["height"]) - size.y * zoom_scale) * 0.5)


## Center the view on a world cell, optionally at a new zoom.
func center_on(cell: Vector2, p_scale: float = -1.0) -> void:
	if p_scale > 0.0:
		zoom_scale = clampf(p_scale, 0.25, fit_scale())
	origin = cell - size * zoom_scale * 0.5
	_clamp()
	redraw()


func zoom(factor: float, at_px: Vector2 = Vector2(-1, -1)) -> void:
	if at_px.x < 0:
		at_px = size * 0.5
	var world := origin + at_px * zoom_scale
	zoom_scale = clampf(zoom_scale * factor, 0.25, fit_scale())
	origin = world - at_px * zoom_scale
	_clamp()
	redraw()


func pan(d_px: Vector2) -> void:
	origin += d_px * zoom_scale
	_clamp()
	redraw()


func _clamp() -> void:
	var w := float(map["width"])
	var h := float(map["height"])
	var wrap: String = map.get("wrap", "border")
	var view := size * zoom_scale
	if wrap == "border" or view.x >= w:
		origin.x = clampf(origin.x, minf(0.0, (w - view.x) * 0.5), maxf((w - view.x) * 0.5, w - view.x))
	else:
		origin.x = fposmod(origin.x, w)
	if wrap != "torus" or view.y >= h:
		origin.y = clampf(origin.y, minf(0.0, (h - view.y) * 0.5), maxf((h - view.y) * 0.5, h - view.y))
	else:
		origin.y = fposmod(origin.y, h)


## Repaints the picture a few rows per frame so the screen never freezes.
func redraw() -> void:
	_next_row = 0
	queue_redraw()


func _process(_delta: float) -> void:
	if map.is_empty() or _next_row >= int(size.y):
		return
	var y1 := mini(_next_row + ROWS_PER_FRAME, int(size.y))
	MapPainter.paint_rows(_img, map, origin, zoom_scale, _next_row, y1, mode)
	_next_row = y1
	_tex.update(_img)
	queue_redraw()


func busy() -> bool:
	return _next_row < int(size.y)


func cell_at(px: Vector2) -> Vector2i:
	var c := Vector2i((origin + px * zoom_scale).floor())
	var wrap: String = map.get("wrap", "border")
	if wrap != "border":
		c.x = posmod(c.x, int(map["width"]))
	if wrap == "torus":
		c.y = posmod(c.y, int(map["height"]))
	return c


## Pixel position of a world cell (nearest copy on wrapped maps).
func px_of(cell: Vector2) -> Vector2:
	var d := cell + Vector2(0.5, 0.5) - origin
	var wrap: String = map.get("wrap", "border")
	var w := float(map["width"])
	var h := float(map["height"])
	if wrap != "border":
		d.x = fposmod(d.x, w)
	if wrap == "torus":
		d.y = fposmod(d.y, h)
	return d / zoom_scale


func _draw() -> void:
	draw_texture(_tex, Vector2.ZERO)
	if map.is_empty():
		return
	var r := Rect2(Vector2.ZERO, size)
	var dot := 3.0 if zoom_scale < 4.0 else 2.0
	var colors := {"castle": Color(1, 0.8, 0), "town": Color(0.95, 0.15, 0.1), "cave": Color(0.05, 0.05, 0.05), "shrine": Color(0.75, 0.5, 1)}
	for s: Dictionary in map.get("sites", []):
		var p := px_of(Vector2(s["x"], s["y"]))
		if r.has_point(p):
			var c: Color = colors.get(s["kind"], Color.WHITE)
			draw_rect(Rect2(p - Vector2(dot, dot) * 0.5 - Vector2.ONE * 0.5, Vector2(dot + 1, dot + 1)), Color.BLACK)
			draw_rect(Rect2(p - Vector2(dot, dot) * 0.5, Vector2(dot, dot)), c)
	for reg: Dictionary in map.get("regions", []):
		var p := px_of(Vector2(reg["x"], reg["y"]))
		if r.has_point(p) and reg.get("locked", false):
			draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), Color.WHITE, false, 1.0)
	if selected.x >= 0:
		var p := px_of(Vector2(selected))
		if r.has_point(p):
			var k := maxf(2.0, 1.0 / zoom_scale)
			draw_line(p - Vector2(6, 0), p - Vector2(k, 0), Color.WHITE)
			draw_line(p + Vector2(k, 0), p + Vector2(6, 0), Color.WHITE)
			draw_line(p - Vector2(0, 6), p - Vector2(0, k), Color.WHITE)
			draw_line(p + Vector2(0, k), p + Vector2(0, 6), Color.WHITE)
	if busy():
		draw_rect(Rect2(0, size.y - 2, size.x * _next_row / size.y, 2), RetroTheme.ACCENT)


func _gui_input(event: InputEvent) -> void:
	if map.is_empty():
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			accept_event()
			zoom(0.5, mb.position)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			accept_event()
			zoom(2.0, mb.position)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			if mb.pressed:
				_dragging = true
				_drag_from = mb.position
				_press_pos = mb.position
				_drag_origin = origin
			else:
				_dragging = false
				if mb.position.distance_to(_press_pos) < 3.0:
					selected = cell_at(mb.position)
					queue_redraw()
					cell_clicked.emit(selected)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging and mm.position.distance_to(_press_pos) >= 3.0:
			origin = _drag_origin - (mm.position - _drag_from) * zoom_scale
			_clamp()
			redraw()
		cell_hovered.emit(cell_at(mm.position))
