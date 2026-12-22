class_name FrameFx
extends RefCounted
## Рамка картинки «Поделиться», профиля игрока и предпросмотра в магазине. ci — любой холст.
## u — сотая доля ширины: рамка одинаково выглядит на плитке и на картинке во весь экран.
## Рисунок держится у края (не глубже 12u), чтобы не закрывать содержимое.

const KINDS := ["neon", "gold", "holo", "circuit", "glitch", "stars", "orbit", "burst", "bubbles", "laurel", "fans", "rivets", "hazard"]


static func paint(ci, rect: Rect2, it: Dictionary) -> void:
	var c1: Color = it["c1_c"]
	var c2: Color = it["c2_c"]
	var u := rect.size.x / 100.0
	match str(it.get("fx", "")):
		"gold":
			_border(ci, rect.grow(-0.6 * u), c1, 1.4 * u)
			_border(ci, rect.grow(-2.8 * u), c2, 0.5 * u)
			for p in _corners(rect.grow(-3.2 * u)):
				ci.draw_circle(p, 2.0 * u, c1, true, -1.0, true)
				ci.draw_circle(p, 0.9 * u, c2, true, -1.0, true)
		"holo":
			for i in 5:
				_border(ci, rect.grow(-(0.6 + i * 0.9) * u), c1.lerp(c2, float(i % 2)).lerp(Color("ff7ad9"), i / 8.0), 0.7 * u)
		"circuit": _circuit(ci, rect, c1, c2, u)
		"glitch": _glitch(ci, rect, c1, c2, u)
		"stars": _stars(ci, rect, c1, c2, u)
		"orbit": _orbit(ci, rect, c1, c2, u)
		"burst": _burst(ci, rect, c1, c2, u)
		"bubbles": _bubbles(ci, rect, c1, c2, u)
		"laurel": _laurel(ci, rect, c1, c2, u)
		"fans": _fans(ci, rect, c1, c2, u)
		"rivets": _rivets(ci, rect, c1, c2, u)
		"hazard": _hazard(ci, rect, c1, c2, u)
		_:
			_border(ci, rect.grow(-0.8 * u), c1, 1.0 * u)
			var r := rect.grow(-2.6 * u)
			var l := 14.0 * u
			for p in _corners(r):
				var dx := l if p.x < r.get_center().x else -l
				var dy := l if p.y < r.get_center().y else -l
				ci.draw_line(p, p + Vector2(dx, 0), c2, 1.2 * u, true)
				ci.draw_line(p, p + Vector2(0, dy), c2, 1.2 * u, true)


## Дорожки печатной платы: изломы по углам и контактные площадки.
static func _circuit(ci, rect: Rect2, c1: Color, c2: Color, u: float) -> void:
	_border(ci, rect.grow(-1.0 * u), c1, 0.9 * u)
	for p in _corners(rect.grow(-1.0 * u)):
		var s := _inward(p, rect)
		for i in 3:
			var a := p + Vector2((6 + i * 7) * u * s.x, 0)
			var b := a + Vector2(0, (3.5 + i * 2.6) * u * s.y)
			var d := b + Vector2(3.0, 3.0) * u * s
			var z := d + Vector2((3.0 + (2 - i) * 3.0) * u * s.x, 0)
			ci.draw_polyline(PackedVector2Array([a, b, d, z]), c1, 0.7 * u, true)
			ci.draw_circle(z, 1.3 * u, c2, true, -1.0, true)
			ci.draw_circle(z, 0.5 * u, Color.WHITE, true, -1.0, true)


## Рамка «съехала»: куски разных цветов со сдвигом и полосы помех.
static func _glitch(ci, rect: Rect2, c1: Color, c2: Color, u: float) -> void:
	_border(ci, Rect2(rect.position + Vector2(2.6, 1.2) * u, rect.size - Vector2(3.6, 3.6) * u), Color(c2, 0.9), 0.9 * u)
	_border(ci, Rect2(rect.position + Vector2(1.0, 2.4) * u, rect.size - Vector2(3.6, 3.6) * u), c1, 0.9 * u)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for i in 22:
		var left := i % 2 == 0
		var w := rng.randf_range(3.0, 10.0) * u
		var y := rect.position.y + rng.randf() * (rect.size.y - 4.0 * u)
		var x := rect.position.x + 0.4 * u if left else rect.end.x - w - 0.4 * u
		ci.draw_rect(Rect2(x, y, w, rng.randf_range(0.6, 1.8) * u), [c1, c2, Color.WHITE][rng.randi() % 3])


static func _stars(ci, rect: Rect2, c1: Color, c2: Color, u: float) -> void:
	_border(ci, rect.grow(-0.8 * u), Color(c1, 0.55), 0.5 * u)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var spots := _around(rect.grow(-3.4 * u), 8.4 * u)
	var prev := Vector2.INF
	for i in spots.size():
		var p: Vector2 = spots[i] + Vector2(rng.randf_range(-1.6, 1.6), rng.randf_range(-1.6, 1.6)) * u
		if prev != Vector2.INF and i % 4 != 0:   # созвездия
			ci.draw_line(prev, p, Color(c1, 0.6), 0.35 * u, true)
		prev = p
	rng.seed = 7
	for i in spots.size():
		var p: Vector2 = spots[i] + Vector2(rng.randf_range(-1.6, 1.6), rng.randf_range(-1.6, 1.6)) * u
		FxShapes.draw(ci, "star4", p, (3.4 if i % 4 == 0 else 1.9) * u, 0.0, c2 if i % 4 == 0 else c1, Color.WHITE)


## Две орбиты вдоль края и планеты на них.
static func _orbit(ci, rect: Rect2, c1: Color, c2: Color, u: float) -> void:
	for i in 2:
		ci.draw_polyline(_rounded(rect.grow(-(1.4 + i * 3.6) * u), (12.0 + 5.0 * i) * u), [c1, c2][i], (0.9 - 0.3 * i) * u, true)
	for q in [[0.0, 0.17, 3.6, c1, true], [1.0, 0.72, 2.8, c2, false], [0.0, 0.93, 2.0, c2, false], [1.0, 0.36, 2.2, Color("ffd59a"), false]]:
		var p := Vector2(rect.position.x + 4.4 * u if q[0] == 0.0 else rect.end.x - 4.4 * u, rect.position.y + rect.size.y * q[1])
		if q[4]:
			FxShapes.draw(ci, "planet", p, q[2] * 1.5 * u, -0.3, q[3], c2)
		else:
			ci.draw_circle(p, q[2] * u, q[3], true, -1.0, true)
			ci.draw_circle(p - Vector2(0.8, 0.8) * u * q[2] * 0.4, q[2] * 0.32 * u, Color(1, 1, 1, 0.75), true, -1.0, true)


## Комикс: зубцы взрыва внутрь и чёрный контур.
static func _burst(ci, rect: Rect2, c1: Color, c2: Color, u: float) -> void:
	for pass_i in 2:
		var depth := (6.4 if pass_i == 0 else 4.4) * u
		var col := Color("15101f") if pass_i == 0 else c1
		for side in 4:
			var a := _corners(rect)[side]
			var b := _corners(rect)[(side + 1) % 4]
			var dir := (b - a).normalized()
			var inw := Vector2(-dir.y, dir.x)
			var n := maxi(6, int(a.distance_to(b) / (8.0 * u)))
			for i in n:
				var p := a.lerp(b, i / float(n))
				var z := a.lerp(b, (i + 1) / float(n))
				var tip := p.lerp(z, 0.5) + inw * depth * (1.0 if i % 2 == 0 else 0.62)
				ci.draw_colored_polygon(PackedVector2Array([p, z, tip]), col if pass_i == 0 or i % 2 == 0 else c2)
	_border(ci, rect.grow(-0.9 * u), Color("15101f"), 1.8 * u)


static func _bubbles(ci, rect: Rect2, c1: Color, c2: Color, u: float) -> void:
	_border(ci, rect.grow(-0.7 * u), c1, 0.8 * u)
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	var spots := _around(rect.grow(-3.0 * u), 6.6 * u)
	for i in spots.size():
		var r := rng.randf_range(1.3, 3.9) * u
		var c := c1 if i % 3 else c2
		ci.draw_circle(spots[i], r, Color(c, 0.45), true, -1.0, true)
		ci.draw_arc(spots[i], r, 0, TAU, 20, c, 0.5 * u, true)
		ci.draw_circle(spots[i] - Vector2(0.35, 0.4) * r, r * 0.22, Color.WHITE, true, -1.0, true)


## Лавровые ветви от середины низа вверх по бокам и корона сверху.
static func _laurel(ci, rect: Rect2, c1: Color, c2: Color, u: float) -> void:
	_border(ci, rect.grow(-0.8 * u), c1, 0.8 * u)
	var r := rect.grow(-4.6 * u)
	for s in [-1.0, 1.0]:
		var path := PackedVector2Array([Vector2(r.get_center().x + s * 4 * u, r.end.y), Vector2(r.get_center().x + s * (r.size.x * 0.5 - 6 * u), r.end.y),
				Vector2(r.get_center().x + s * r.size.x * 0.5, r.end.y - 6 * u), Vector2(r.get_center().x + s * r.size.x * 0.5, r.position.y + r.size.y * 0.22)])
		ci.draw_polyline(path, c1.darkened(0.25), 0.6 * u, true)
		for q in _along(path, 5.2 * u):
			for k in [-1.0, 1.0]:
				var d: Vector2 = (q[1] as Vector2).rotated(k * 0.62)
				var o: Vector2 = q[0]
				var n := Vector2(-d.y, d.x) * 0.95 * u
				ci.draw_colored_polygon(PackedVector2Array([o, o + d * 2.4 * u + n, o + d * 5.0 * u, o + d * 2.4 * u - n]), c1 if k > 0 else c2)
	FxShapes.draw(ci, "crown", Vector2(rect.get_center().x, rect.position.y + 5.4 * u), 6.0 * u, 0.0, c1, c2)


## Ар-деко: веера в углах и двойная линия.
static func _fans(ci, rect: Rect2, c1: Color, c2: Color, u: float) -> void:
	_border(ci, rect.grow(-0.7 * u), c1, 1.0 * u)
	_border(ci, rect.grow(-2.4 * u), c2, 0.6 * u)
	for p in _corners(rect.grow(-1.2 * u)):
		var s := _inward(p, rect)
		for i in 5:
			var a0 := i * PI / 10.0 + 0.02
			var a1 := (i + 1) * PI / 10.0 - 0.02
			var l := (15.0 if i % 2 == 0 else 12.0) * u
			ci.draw_colored_polygon(PackedVector2Array([p, p + Vector2(cos(a0), sin(a0)) * s * l, p + Vector2(cos((a0 + a1) * 0.5), sin((a0 + a1) * 0.5)) * s * l * 1.07,
					p + Vector2(cos(a1), sin(a1)) * s * l]), c1 if i % 2 == 0 else c2)
		ci.draw_circle(p, 3.2 * u, Color("1d1a16"), true, -1.0, true)
		ci.draw_circle(p, 1.7 * u, c1, true, -1.0, true)


## Стальная балка с заклёпками.
static func _rivets(ci, rect: Rect2, c1: Color, c2: Color, u: float) -> void:
	_border(ci, rect.grow(-2.4 * u), c1.darkened(0.35), 4.8 * u)
	_border(ci, rect.grow(-1.0 * u), c1.lightened(0.25), 0.8 * u)
	_border(ci, rect.grow(-4.6 * u), c1.darkened(0.6), 0.6 * u)
	var spots := _around(rect.grow(-2.5 * u), 9.0 * u)
	for p in spots:
		ci.draw_circle(p + Vector2(0.2, 0.3) * u, 1.35 * u, c1.darkened(0.7), true, -1.0, true)
		ci.draw_circle(p, 1.2 * u, c1.lightened(0.1), true, -1.0, true)
		ci.draw_circle(p - Vector2(0.35, 0.35) * u, 0.45 * u, Color.WHITE, true, -1.0, true)
	for p in _corners(rect.grow(-2.8 * u)):
		FxShapes.draw(ci, "nut", p, 4.4 * u, 0.3, c2, c1.darkened(0.6))


## Чёрно-жёлтая лента ограждения.
static func _hazard(ci, rect: Rect2, c1: Color, c2: Color, u: float) -> void:
	var w := 4.6 * u
	_border(ci, rect.grow(-w * 0.5), c1, w)
	var step := 6.4 * u
	for side in 4:
		var a := _corners(rect)[side]
		var b := _corners(rect)[(side + 1) % 4]
		var dir := (b - a).normalized()
		var inw := Vector2(-dir.y, dir.x)
		var n := int((a.distance_to(b) - w * 2.0) / step)
		var off := (a.distance_to(b) - n * step) * 0.5
		for i in n:
			var p := a + dir * (off + i * step)
			ci.draw_colored_polygon(PackedVector2Array([p, p + dir * step * 0.5, p + dir * (step * 0.5 + w * 0.7) + inw * w, p + dir * w * 0.7 + inw * w]), c2)
	_border(ci, rect.grow(-w - 0.4 * u), c2, 0.8 * u)
	for p in _corners(rect.grow(-w * 0.5)):
		ci.draw_circle(p, 3.0 * u, c2, true, -1.0, true)
		ci.draw_circle(p, 1.6 * u, c1, true, -1.0, true)


# --- Помощники ----------------------------------------------------------------

static func _corners(r: Rect2) -> Array[Vector2]:
	return [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]


static func _inward(p: Vector2, r: Rect2) -> Vector2:
	var c := r.get_center()
	return Vector2(1.0 if p.x < c.x else -1.0, 1.0 if p.y < c.y else -1.0)


static func _border(ci, r: Rect2, c: Color, w: float) -> void:
	var pts := _corners(r)
	for i in 4:
		ci.draw_line(pts[i], pts[(i + 1) % 4], c, w, true)


## Точки по периметру через равный шаг.
static func _around(r: Rect2, step: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var pts := _corners(r)
	for i in 4:
		var a := pts[i]
		var b := pts[(i + 1) % 4]
		var n := maxi(1, roundi(a.distance_to(b) / step))
		for k in n:
			out.append(a.lerp(b, k / float(n)))
	return out


## Точки вдоль ломаной: [точка, направление].
static func _along(path: PackedVector2Array, step: float) -> Array:
	var out: Array = []
	var left := step * 0.5
	for i in path.size() - 1:
		var len := path[i].distance_to(path[i + 1])
		var dir := (path[i + 1] - path[i]).normalized()
		while left < len:
			out.append([path[i] + dir * left, dir])
			left += step
		left -= len
	return out


static func _rounded(r: Rect2, rad: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var centers := [r.position + Vector2(rad, rad), Vector2(r.end.x - rad, r.position.y + rad), r.end - Vector2(rad, rad), Vector2(r.position.x + rad, r.end.y - rad)]
	for i in 4:
		for k in 9:
			var a := PI + i * PI * 0.5 + k * PI / 16.0
			out.append(centers[i] + Vector2(cos(a), sin(a)) * rad)
	out.append(out[0])
	return out
