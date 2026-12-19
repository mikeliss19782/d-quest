class_name BattleView
extends Control
## Base class for a battle camera view. A view only places and animates the
## pictures (backdrop, monsters, party); the battle screen owns the menus and
## the rules. Every view gets the same events from BattleEngine and reacts in
## its own way.
##
## To add a new view (overhead, over the shoulder...):
##   1. Make a subclass that sets `horizon`, `hud` and overrides _layout().
##   2. Add it to BattleViews.VIEWS with a share setting in BattleRules.
## Nothing else needs to change.

const PEOPLE_TEX := "res://assets/sprites/people.png"

## Where sky meets ground on screen.
var horizon := 100.0
## How the party's numbers are shown: "boxes" (four boxes along the top)
## or "table" (a NAME / HP / MP table bottom right).
var hud := "boxes"
var engine: BattleEngine
var backdrop: BattleBackdrop
var foe_nodes: Array = [] # TextureRect per monster
var hero_nodes: Array = [] # TextureRect per party member (empty if the view hides the party)
var _shadows := _Shadows.new()
var _cursor := RetroTheme.label("v", RetroTheme.ACCENT)
var _home := {} # node -> resting position


func setup(p_engine: BattleEngine, scene_kind: String, art_seed: int) -> void:
	engine = p_engine
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop = BattleBackdrop.new(scene_kind, horizon, art_seed)
	add_child(backdrop)
	add_child(_shadows)
	for f: Dictionary in engine.foes:
		var t := TextureRect.new()
		t.texture = EnemySpriteGen.make_texture(f["sprite"])
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_SCALE
		t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(t)
		foe_nodes.append(t)
	_layout()
	for n: Control in foe_nodes + hero_nodes:
		_home[n] = n.position
	_cursor.visible = false
	add_child(_cursor)
	_update_shadows()


## Place foe_nodes (and make hero_nodes, if the view shows the party).
func _layout() -> void:
	pass


## A party member's picture from the people sheet. facing: 0 down, 1 left, 2 right, 3 up.
func make_hero_node(h: Dictionary, facing: int, scale_k: float) -> TextureRect:
	var at := AtlasTexture.new()
	at.atlas = load(PEOPLE_TEX)
	at.region = Rect2(facing * 2 * 16, int(h["sprite"]) * 16, 16, 16)
	var t := TextureRect.new()
	t.texture = at
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.size = Vector2(16, 16) * scale_k
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.set_meta("facing", facing)
	add_child(t)
	hero_nodes.append(t)
	return t


## Monster size on screen: big when few, smaller in crowds, bosses huge.
func foe_scale(n: int, max_w: float, biggest: float = 3.0) -> float:
	if engine.boss:
		return biggest + 1.0
	return clampf(floorf((max_w / n - 6.0) / 32.0 * 4.0) / 4.0, 1.25, biggest)


## Places monster i with its feet at (cx, feet_y).
func place_foe(i: int, cx: float, feet_y: float, k: float) -> void:
	var t: TextureRect = foe_nodes[i]
	t.size = Vector2(32, 32) * k
	t.position = Vector2(roundf(cx - t.size.x / 2), roundf(feet_y - t.size.y))


func foe_center(i: int) -> Vector2:
	var t: TextureRect = foe_nodes[i]
	return t.position + t.size / 2


## Points the small arrow at monster i (-1 hides it).
func point_at_foe(i: int) -> void:
	_cursor.visible = i >= 0 and i < foe_nodes.size()
	if _cursor.visible:
		var t: TextureRect = foe_nodes[i]
		_cursor.position = Vector2(t.position.x + t.size.x / 2 - 4, t.position.y - 10)


# --- reacting to events ---------------------------------------------------------

## Animates one event from BattleEngine.run_round().
func play(ev: Dictionary) -> void:
	var fx: String = ev.get("fx", "")
	var node := _node(ev.get("side", ""), int(ev.get("idx", -1)))
	var actor := _node(ev.get("actor_side", ""), int(ev.get("actor_idx", -1)))
	if actor and ev.get("actor_side", "") == "hero" and fx in ["hit", "spell", "miss", "run", "buff", "heal"] and actor != node:
		_step_forward(actor)
	match fx:
		"hit":
			if ev["side"] == "hero" and node == null:
				_shake()
			elif node:
				_blink(node)
		"down":
			if node and ev["side"] == "foe":
				var tw := create_tween()
				tw.tween_property(node, "modulate", Color(1, 0.2, 0.2, 0.0), 0.35)
				tw.finished.connect(_update_shadows)
			elif node:
				_set_fallen(node, true)
			else:
				_shake()
		"heal":
			if node:
				_set_fallen(node, false)
				_flash_color(node, Color(0.5, 1.0, 0.5))
		"spell":
			_flash_screen()
		"buff":
			if node:
				_flash_color(node, Color(1.0, 0.85, 0.3))
		"run":
			if ev.get("text", "").ends_with("away!") or ev.get("text", "").ends_with("escapes!"):
				for h: Control in hero_nodes:
					create_tween().tween_property(h, "position:x", h.position.x + 120, 0.4)
	if fx == "hit" and actor and ev.get("actor_side", "") == "foe":
		_lunge(actor)


func _node(side: String, i: int) -> Control:
	if side == "foe" and i >= 0 and i < foe_nodes.size():
		return foe_nodes[i]
	if side == "hero" and i >= 0 and i < hero_nodes.size():
		return hero_nodes[i]
	return null


## Shows fallen party members lying down (greyed and turned).
func sync_heroes() -> void:
	for i in hero_nodes.size():
		_set_fallen(hero_nodes[i], not BattleEngine.alive(engine.heroes[i]))


func _set_fallen(n: Control, fallen: bool) -> void:
	if not hero_nodes.has(n):
		return
	n.pivot_offset = n.size / 2
	n.rotation = -PI / 2 if fallen else 0.0
	n.modulate = Color(0.5, 0.5, 0.6) if fallen else Color.WHITE


func _blink(n: Control) -> void:
	var tw := create_tween()
	for i in 3:
		tw.tween_property(n, "modulate:a", 0.0, 0.05)
		tw.tween_property(n, "modulate:a", 1.0, 0.05)


func _flash_color(n: Control, col: Color) -> void:
	var keep := n.modulate
	var tw := create_tween()
	tw.tween_property(n, "modulate", col, 0.1)
	tw.tween_property(n, "modulate", keep, 0.2)


func _step_forward(n: Control) -> void:
	var home: Vector2 = _home.get(n, n.position)
	var d := _step_dir(n)
	var tw := create_tween()
	tw.tween_property(n, "position", home + d, 0.08)
	tw.tween_interval(0.25)
	tw.tween_property(n, "position", home, 0.08)


## Which way a party member steps when acting (toward the monsters).
func _step_dir(n: Control) -> Vector2:
	match int(n.get_meta("facing", 1)):
		1: return Vector2(-10, 0)
		3: return Vector2(0, -8)
	return Vector2.ZERO


func _lunge(n: Control) -> void:
	var home: Vector2 = _home.get(n, n.position)
	var tw := create_tween()
	tw.tween_property(n, "position", home + _lunge_dir(), 0.06)
	tw.tween_property(n, "position", home, 0.1)


## Which way monsters jump when they attack.
func _lunge_dir() -> Vector2:
	return Vector2(0, 6)


func _shake() -> void:
	var tw := create_tween()
	for i in 4:
		tw.tween_property(self, "position", Vector2(4 if i % 2 == 0 else -4, 0), 0.04)
	tw.tween_property(self, "position", Vector2.ZERO, 0.04)


func _flash_screen() -> void:
	var r := ColorRect.new()
	r.color = Color(1, 1, 1, 0.7)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	var tw := create_tween()
	tw.tween_property(r, "color:a", 0.0, 0.25)
	tw.finished.connect(r.queue_free)


func _update_shadows() -> void:
	var rects: Array = []
	for i in foe_nodes.size():
		if BattleEngine.alive(engine.foes[i]):
			var t: TextureRect = foe_nodes[i]
			rects.append(Rect2(t.position.x + t.size.x * 0.15, t.position.y + t.size.y - 3, t.size.x * 0.7, 6))
	for t: TextureRect in hero_nodes:
		rects.append(Rect2(t.position.x + 2, t.position.y + t.size.y - 3, t.size.x - 4, 5))
	_shadows.rects = rects
	_shadows.queue_redraw()


## Dark ovals under everyone standing on the ground.
class _Shadows extends Control:
	var rects: Array = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		for r: Rect2 in rects:
			var c := r.get_center()
			var pts := PackedVector2Array()
			for i in 16:
				var a := TAU * i / 16
				pts.append(c + Vector2(cos(a) * r.size.x / 2, sin(a) * r.size.y / 2))
			draw_colored_polygon(pts, Color(0, 0, 0, 0.55))
