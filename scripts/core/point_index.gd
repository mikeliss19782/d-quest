class_name PointIndex
extends RefCounted
## Fast "which point is nearest?" lookups over a world, used for named regions
## and continents (each is the area closest to its center point). Works with
## wrapped edges and with worlds of any size, because nothing is stored per
## tile: a coarse grid remembers which few points could be nearest in each cell.

const GRID := 32

var w := 1
var h := 1
var wrap_x := false
var wrap_y := false
var pts := PackedVector2Array()
var _cells: Array = [] # GRID*GRID PackedInt32Array of candidate point indexes
var _gx := 1
var _gy := 1


static func make(points: PackedVector2Array, p_w: int, p_h: int, p_wrap_x: bool, p_wrap_y: bool) -> PointIndex:
	var pi := PointIndex.new()
	pi.pts = points
	pi.w = p_w
	pi.h = p_h
	pi.wrap_x = p_wrap_x
	pi.wrap_y = p_wrap_y
	pi._build()
	return pi


func _build() -> void:
	_gx = mini(GRID, w)
	_gy = mini(GRID, h)
	_cells.resize(_gx * _gy)
	var cw := float(w) / _gx
	var ch := float(h) / _gy
	var half_diag := sqrt(cw * cw + ch * ch) * 0.5
	for gy in _gy:
		for gx in _gx:
			var c := Vector2((gx + 0.5) * cw, (gy + 0.5) * ch)
			var d := PackedFloat32Array()
			d.resize(pts.size())
			var d1 := INF
			var d2 := INF
			for i in pts.size():
				d[i] = dist(c, pts[i])
				if d[i] < d1:
					d2 = d1
					d1 = d[i]
				elif d[i] < d2:
					d2 = d[i]
			# Any point that could be first or second nearest somewhere in the cell.
			var cand := PackedInt32Array()
			for i in pts.size():
				if d[i] <= d2 + 2.0 * half_diag:
					cand.append(i)
			_cells[gy * _gx + gx] = cand


## Shortest offset from a to b, going across wrapped edges when that is shorter.
func delta(a: Vector2, b: Vector2) -> Vector2:
	var dx := b.x - a.x
	var dy := b.y - a.y
	if wrap_x:
		dx = fposmod(dx + w * 0.5, w) - w * 0.5
	if wrap_y:
		dy = fposmod(dy + h * 0.5, h) - h * 0.5
	return Vector2(dx, dy)


func dist(a: Vector2, b: Vector2) -> float:
	return delta(a, b).length()


## Returns Vector3(index of nearest point, distance to it, distance to the
## second nearest). x is -1 when there are no points.
func nearest2(x: float, y: float) -> Vector3:
	if pts.is_empty():
		return Vector3(-1, INF, INF)
	var gx := clampi(int(fposmod(x, w) * _gx / w), 0, _gx - 1)
	var gy := clampi(int(fposmod(y, h) * _gy / h), 0, _gy - 1)
	var p := Vector2(x, y)
	var best := -1
	var d1 := INF
	var d2 := INF
	for i: int in _cells[gy * _gx + gx]:
		var d := dist(p, pts[i])
		if d < d1:
			d2 = d1
			d1 = d
			best = i
		elif d < d2:
			d2 = d
	return Vector3(best, d1, d2)


func nearest(x: float, y: float) -> int:
	return int(nearest2(x, y).x)
