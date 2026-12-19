class_name BattleBackdrop
extends Control
## The scenery behind a battle, drawn with flat color bands like the old
## consoles: sky, a horizon silhouette (trees, hills, dunes, cave rock) and
## the ground. Picked from where the fight started. horizon is the screen
## row where sky meets ground, so each battle view can frame it differently.
##
## Placeholder art: the 32-bit art upgrade will replace this with painted
## backdrops per terrain and region tone.

## kind -> [sky top, sky bottom, far silhouette, near silhouette, ground, ground detail]
const LOOKS := {
	"grass":    ["#2038ec", "#7cb0f8", "#4c6c8c", "#3c8c3c", "#3c9c2c", "#2c7c1c"],
	"forest":   ["#2038ec", "#7cb0f8", "#1c5c2c", "#0c4c1c", "#2c7c2c", "#1c5c1c"],
	"hills":    ["#2c48d8", "#88b8f0", "#6c7c8c", "#5c8c3c", "#6c8c3c", "#4c6c2c"],
	"mountain": ["#2c48d8", "#88b8f0", "#6c7c8c", "#5c6c5c", "#6c7c4c", "#4c5c3c"],
	"desert":   ["#3c78f8", "#c8e0f8", "#d8a058", "#e8b868", "#f0c878", "#d0a050"],
	"beach":    ["#3c78f8", "#c8e0f8", "#2c5cc8", "#2c78e8", "#f0d898", "#d8b878"],
	"snow":     ["#7898c8", "#d8e8f8", "#a8b8c8", "#c8d8e8", "#e8f0f8", "#b8c8d8"],
	"swamp":    ["#38506c", "#8ca08c", "#3c4c2c", "#2c3c1c", "#4c5c2c", "#3c4c24"],
	"waste":    ["#4c2c3c", "#b8786c", "#3c2c2c", "#2c2424", "#5c4c44", "#443834"],
	"cave":     ["#000000", "#140c0c", "#2c2424", "#3c3030", "#3c3430", "#2c2420"],
}

var kind := "grass"
var horizon := 100.0
var art_seed := 1


func _init(p_kind: String = "grass", p_horizon: float = 100.0, p_seed: int = 1) -> void:
	kind = p_kind if LOOKS.has(p_kind) else "grass"
	horizon = p_horizon
	art_seed = p_seed
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Which backdrop fits a spot of a map.
static func kind_for(map: Dictionary, x: int, y: int) -> String:
	if map.get("type", "") == "dungeon":
		return "cave"
	var td := ContentDB.tile_by_char(GameData.tile_at(map, x, y))
	var fam: String = td.get("family", "")
	if fam == "water" or fam == "deep":
		return "beach"
	return fam if LOOKS.has(fam) else "grass"


func _draw() -> void:
	var c: Array = LOOKS[kind].map(func(h: String) -> Color: return Color(h))
	var w := 320.0
	var rng := RandomNumberGenerator.new()
	rng.seed = art_seed
	# Sky in 6 flat bands, darkest at the top.
	var bands := 6
	for i in bands:
		var y0 := horizon * i / bands
		draw_rect(Rect2(0, y0, w, horizon / bands + 1), (c[0] as Color).lerp(c[1], float(i) / (bands - 1)))
	if kind == "cave":
		_draw_cave(c, rng)
	else:
		if kind in ["grass", "hills", "desert", "beach", "snow"]:
			for i in 3:
				_cloud(Vector2(rng.randf_range(10, 300), rng.randf_range(8, horizon * 0.45)), rng)
		_draw_far(c[2], rng)
		_draw_near(c[3], rng)
		draw_rect(Rect2(0, horizon, w, 240 - horizon), c[4])
	# Ground speckles and rows that get closer together toward the horizon.
	for i in 7:
		var y := horizon + pow(float(i + 1) / 7.0, 1.7) * (240 - horizon)
		draw_rect(Rect2(0, y, w, 1), c[5])
	for i in 90:
		var y := rng.randf_range(horizon + 2, 240)
		draw_rect(Rect2(rng.randf_range(0, w), y, 2, 1), c[5])


func _cloud(p: Vector2, rng: RandomNumberGenerator) -> void:
	var col := Color(0.97, 0.97, 1.0)
	var wd := rng.randf_range(24, 44)
	draw_rect(Rect2(p.x, p.y + 4, wd, 6), col)
	draw_rect(Rect2(p.x + 6, p.y, wd - 14, 5), col)


## Far silhouette: mountains, dunes or a sea line.
func _draw_far(col: Color, rng: RandomNumberGenerator) -> void:
	if kind == "beach":
		draw_rect(Rect2(0, horizon - 14, 320, 14), col)
		return
	var peaks := 7 if kind in ["hills", "mountain", "snow", "waste"] else 4
	var pts := PackedVector2Array([Vector2(0, horizon)])
	var x := 0.0
	while x < 320:
		var hgt := rng.randf_range(10, 30 if peaks > 4 else 16)
		pts.append(Vector2(x, horizon - hgt * 0.4))
		pts.append(Vector2(x + 320.0 / peaks * 0.5, horizon - hgt))
		x += 320.0 / peaks
	pts.append(Vector2(320, horizon - 6))
	pts.append(Vector2(320, horizon))
	draw_colored_polygon(pts, col)
	if kind in ["snow", "mountain"]:
		for i in range(2, pts.size() - 2, 2):
			var top: Vector2 = pts[i]
			draw_colored_polygon(PackedVector2Array([top, top + Vector2(-4, 4), top + Vector2(4, 4)]), Color("#f0f8ff"))


## Near silhouette: a tree line, reeds, dunes or rocks.
func _draw_near(col: Color, rng: RandomNumberGenerator) -> void:
	match kind:
		"forest", "swamp":
			var x := -6.0
			while x < 326:
				var hgt := rng.randf_range(18, 34)
				var wd := rng.randf_range(10, 16)
				draw_colored_polygon(PackedVector2Array([Vector2(x, horizon), Vector2(x + wd / 2, horizon - hgt), Vector2(x + wd, horizon)]), col)
				x += wd * 0.7
		"grass", "hills":
			var x := 0.0
			while x < 320:
				var r := rng.randf_range(6, 12)
				draw_circle(Vector2(x, horizon - r * 0.4), r, col)
				x += rng.randf_range(18, 60)
		"desert":
			draw_colored_polygon(PackedVector2Array([Vector2(0, horizon), Vector2(90, horizon - 8), Vector2(200, horizon - 3), Vector2(320, horizon - 10), Vector2(320, horizon)]), col)
		"waste", "snow", "mountain":
			for i in 6:
				var x := rng.randf_range(0, 320)
				var hgt := rng.randf_range(4, 10)
				draw_rect(Rect2(x, horizon - hgt, rng.randf_range(6, 14), hgt), col)


func _draw_cave(c: Array, rng: RandomNumberGenerator) -> void:
	draw_rect(Rect2(0, horizon, 320, 240 - horizon), c[4])
	# Rock wall with stalactites, a darker opening in the middle.
	draw_rect(Rect2(0, 0, 320, horizon), c[2])
	draw_rect(Rect2(90, horizon * 0.35, 140, horizon * 0.65), Color("#080404"))
	var x := 0.0
	while x < 320:
		var hgt := rng.randf_range(6, 26)
		var wd := rng.randf_range(8, 18)
		draw_colored_polygon(PackedVector2Array([Vector2(x, 0), Vector2(x + wd / 2, hgt), Vector2(x + wd, 0)]), c[3])
		x += wd
	for i in 8:
		var bx := rng.randf_range(0, 300)
		draw_rect(Rect2(bx, horizon - rng.randf_range(4, 12), rng.randf_range(10, 24), 14), c[3])
