class_name IconRec
extends RefCounted
## v10: «объёмный» значок. Записывает, что рисует UIKit.draw_icon (как холст: те же draw_*),
## а потом повторяет это на настоящем холсте в несколько слоёв:
##   тень → тёмный контур (вокруг низа и верха) → боковина (тот же рисунок темнее, сдвинут вниз)
##   → сам значок сверху.
## Получается мультяшный 3D-значок с толщиной, как в мобильных играх. Полупрозрачные детали
## (свечения, подложки) идут только в верхний слой. Работает и для SvgPen (пак графики).

var _ops: Array = []


func draw_circle(position: Vector2, radius: float, color: Color, filled: bool = true, width: float = -1.0, _aa: bool = false) -> void:
	_ops.append(["circle", position, radius, color, filled, width])


func draw_rect(rect: Rect2, color: Color, filled: bool = true, width: float = -1.0, _aa: bool = false) -> void:
	_ops.append(["rect", rect, color, filled, width])


func draw_line(from: Vector2, to: Vector2, color: Color, width: float = -1.0, _aa: bool = false) -> void:
	_ops.append(["polyline", PackedVector2Array([from, to]), color, width])


func draw_polyline(points: PackedVector2Array, color: Color, width: float = -1.0, _aa: bool = false) -> void:
	_ops.append(["polyline", points, color, width])


func draw_arc(center: Vector2, radius: float, start_angle: float, end_angle: float, point_count: int, color: Color,
		width: float = -1.0, _aa: bool = false) -> void:
	var pts := PackedVector2Array()
	for i in point_count + 1:
		var a := lerpf(start_angle, end_angle, float(i) / point_count)
		pts.append(center + Vector2(cos(a), sin(a)) * radius)
	_ops.append(["polyline", pts, color, width])


func draw_colored_polygon(points: PackedVector2Array, color: Color, _uvs: PackedVector2Array = PackedVector2Array(),
		_texture: Texture2D = null) -> void:
	_ops.append(["poly", points, color])


func draw_polygon(points: PackedVector2Array, colors: PackedColorArray, _uvs: PackedVector2Array = PackedVector2Array(),
		_texture: Texture2D = null) -> void:
	if not colors.is_empty():
		_ops.append(["poly", points, colors[0]])


func draw_string(font: Font, pos: Vector2, text: String, alignment: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0,
		font_size: int = 16, modulate: Color = Color.WHITE, _jf: int = 3, _dir: int = 0, _orient: int = 0) -> void:
	_ops.append(["text", font, pos, text, alignment, width, font_size, modulate])


func draw_texture_rect(texture: Texture2D, rect: Rect2, tile: bool, modulate: Color = Color.WHITE, _transpose: bool = false) -> void:
	_ops.append(["tex", texture, rect, tile, modulate])


## Нарисовать записанное на ci объёмным. s — размер значка (толщина, контур и тень — от него).
func replay_3d(ci, s: float, outline: Color) -> void:
	var d := maxf(1.5, s * 0.055)        # толщина (боковина)
	var w := maxf(1.2, s * 0.04)         # контур
	var down := Vector2(0, d)
	# тень
	_pass(ci, down + Vector2(0, maxf(1.0, s * 0.035)), w, func(c: Color) -> Color: return Color(0, 0, 0, 0.28 * c.a), true)
	# контур вокруг низа и верха
	var oc := func(c: Color) -> Color: return Color(outline, outline.a * c.a)
	_pass(ci, down, w, oc, true)
	_pass(ci, Vector2.ZERO, w, oc, true)
	# боковина
	var side := func(c: Color) -> Color: return Color(c.darkened(0.42), c.a)
	_pass(ci, down, 0.0, side, true)
	_pass(ci, down * 0.5, 0.0, side, true)
	# сам значок
	_pass(ci, Vector2.ZERO, 0.0, func(c: Color) -> Color: return c, false)


func _pass(ci, off: Vector2, grow: float, col: Callable, solid_only: bool) -> void:
	for op in _ops:
		var kind: String = op[0]
		match kind:
			"circle":
				var c: Color = op[3]
				if solid_only and c.a < 0.5:
					continue
				var cc: Color = col.call(c)
				if op[4]:
					ci.draw_circle(op[1] + off, op[2] + grow, cc, true, -1.0, true)
				else:
					ci.draw_circle(op[1] + off, op[2], cc, false, maxf(1.0, op[5]) + grow * 2.0, true)
			"rect":
				var c: Color = op[2]
				if solid_only and c.a < 0.5:
					continue
				var r: Rect2 = op[1]
				r.position += off
				if op[3]:
					if grow > 0.0:
						# скруглённый контур прямоугольника: прямоугольник + круги по углам
						ci.draw_rect(r.grow_individual(grow, 0, grow, 0), col.call(c))
						ci.draw_rect(r.grow_individual(0, grow, 0, grow), col.call(c))
						for p in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
							ci.draw_circle(p, grow, col.call(c), true, -1.0, true)
					else:
						ci.draw_rect(r, col.call(c))
				else:
					ci.draw_rect(r.grow(grow), col.call(c), false, maxf(1.0, op[4]) + grow * 2.0)
			"polyline":
				var c: Color = op[2]
				if solid_only and c.a < 0.5:
					continue
				var pts: PackedVector2Array = op[1]
				var moved := PackedVector2Array()
				for p in pts:
					moved.append(p + off)
				var lw := maxf(1.0, op[3]) + grow * 2.0
				ci.draw_polyline(moved, col.call(c), lw, true)
				if grow > 0.0:
					# скруглённые концы (у линий Godot концы плоские — контур бы их не закрыл)
					for p in [moved[0], moved[moved.size() - 1]]:
						ci.draw_circle(p, lw * 0.5, col.call(c), true, -1.0, true)
			"poly":
				var c: Color = op[2]
				if solid_only and c.a < 0.5:
					continue
				var pts: PackedVector2Array = op[1]
				var moved := PackedVector2Array()
				for p in pts:
					moved.append(p + off)
				if grow > 0.0:
					for poly in Geometry2D.offset_polygon(moved, grow, Geometry2D.JOIN_ROUND):
						UIKit.fill_poly(ci, poly, col.call(c))
				else:
					UIKit.fill_poly(ci, moved, col.call(c))
			"text":
				var c: Color = op[7]
				if solid_only and c.a < 0.5:
					continue
				if grow > 0.0:
					ci.draw_string_outline(op[1], op[2] + off, op[3], op[4], op[5], op[6], int(grow * 2.0), col.call(c))
				ci.draw_string(op[1], op[2] + off, op[3], op[4], op[5], op[6], col.call(c))
			"tex":
				if not solid_only:
					ci.draw_texture_rect(op[1], Rect2(op[2].position + off, op[2].size), op[3], op[4])
