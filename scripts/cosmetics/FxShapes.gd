class_name FxShapes
extends RefCounted
## Плоские фигуры косметики: листья, лепестки, шестерни, короны… Один и тот же рисунок идёт
## в частицы и вспышки (3D-меш), в след шара и в значок плитки магазина (2D).
## Фигура — список [многоугольник, краска]; размер ±1, ось Y вверх.
## Краска: 0 — основной цвет предмета, 1 — второй, 2 — белый, 3 — тёмный.

static var _polys := {}
static var _meshes := {}
static var _mats := {}


static func names() -> Array:
	return ["pixel", "leaf", "petal", "star", "star4", "butterfly", "zero", "one", "shard", "snow", "drop", "bolt", "flame",
		"bubble", "note", "gear", "coin", "heart", "gem", "paw", "feather", "spark", "tri", "nut", "puff", "crown", "dragon",
		"katana", "hourglass", "clock", "ring", "hex", "hexring", "fan", "swirl", "hammer", "piston", "rocket", "balloon",
		"splat", "pow", "eye", "ghost", "lotus", "yinyang", "valve", "bar", "kabuto", "laurel", "portal", "bracket", "crack",
		"rays", "planet", "arrow", "plus", "scale", "bone"]


## Список [PackedVector2Array, краска].
static func polys(shape: String) -> Array:
	if not _polys.has(shape):
		_polys[shape] = _make(shape)
	return _polys[shape]


# --- Заготовки ------------------------------------------------------------------

static func _pv(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, a.size(), 2):
		out.append(Vector2(a[i], a[i + 1]))
	return out


static func _disc(c: Vector2, r: float, n: int = 16, sy: float = 1.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		out.append(c + Vector2(cos(a), sin(a) * sy) * r)
	return out


static func _star(n: int, r1: float, r0: float, turn: float = PI * 0.5) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n * 2:
		var a := turn + PI * i / n
		out.append(Vector2(cos(a), sin(a)) * (r1 if i % 2 == 0 else r0))
	return out


## Дуга-полоса из четырёхугольников.
static func _arc(c: Vector2, r: float, w: float, a0: float, a1: float, tint: int, n: int = 10, taper: bool = false) -> Array:
	var out: Array = []
	for i in n:
		var u0 := float(i) / n
		var u1 := float(i + 1) / n
		var d0 := Vector2(cos(lerpf(a0, a1, u0)), sin(lerpf(a0, a1, u0)))
		var d1 := Vector2(cos(lerpf(a0, a1, u1)), sin(lerpf(a0, a1, u1)))
		var w0 := w * (1.0 - u0 if taper else 1.0)
		var w1 := w * (1.0 - u1 if taper else 1.0)
		out.append([PackedVector2Array([c + d0 * (r - w0), c + d0 * (r + w0), c + d1 * (r + w1), c + d1 * (r - w1)]), tint])
	return out


static func _line(a: Vector2, b: Vector2, w: float) -> PackedVector2Array:
	var n := (b - a).orthogonal().normalized() * w
	return PackedVector2Array([a - n, a + n, b + n, b - n])


static func _mirror(list: Array) -> Array:
	var out := list.duplicate()
	for q in list:
		var m := PackedVector2Array()
		for p in q[0]:
			m.append(Vector2(-p.x, p.y))
		m.reverse()
		out.append([m, q[1]])
	return out


static func _move(list: Array, turn: float, k: float, by: Vector2) -> Array:
	var out: Array = []
	for q in list:
		var m := PackedVector2Array()
		for p in q[0]:
			m.append(p.rotated(turn) * k + by)
		out.append([m, q[1]])
	return out


static func _gear(teeth: int, r: float, r0: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in teeth:
		for q in [[-0.32, r0], [-0.2, r], [0.2, r], [0.32, r0]]:
			var a: float = TAU * (i + float(q[0])) / teeth
			out.append(Vector2(cos(a), sin(a)) * float(q[1]))
	return out


static func _make(s: String) -> Array:
	match s:
		"pixel":
			return [[_pv([-0.7, -0.7, 0.7, -0.7, 0.7, 0.7, -0.7, 0.7]), 0], [_pv([-0.7, 0.2, -0.2, 0.2, -0.2, 0.7, -0.7, 0.7]), 2]]
		"leaf":
			return [[_pv([0, -1, 0.42, -0.45, 0.5, 0.1, 0.3, 0.6, 0, 1, -0.3, 0.6, -0.5, 0.1, -0.42, -0.45]), 0], [_line(Vector2(0, -1), Vector2(0, 0.75), 0.05), 1],
				[_line(Vector2(0, -0.2), Vector2(0.32, 0.15), 0.035), 1], [_line(Vector2(0, -0.2), Vector2(-0.32, 0.15), 0.035), 1]]
		"petal":
			return [[_pv([0, -0.9, 0.5, -0.3, 0.62, 0.3, 0.38, 0.85, 0, 0.6, -0.38, 0.85, -0.62, 0.3, -0.5, -0.3]), 0], [_pv([0, -0.8, 0.14, -0.1, 0, 0.35, -0.14, -0.1]), 1]]
		"star":
			return [[_star(5, 1.0, 0.45), 0], [_star(5, 0.5, 0.22), 2]]
		"star4":
			return [[_star(4, 1.0, 0.18), 0], [_star(4, 0.5, 0.12), 2]]
		"butterfly":
			return _mirror([[_pv([0.04, 0.05, 0.35, 0.75, 0.9, 0.85, 0.95, 0.35, 0.55, 0.0]), 0], [_pv([0.04, 0.0, 0.55, -0.05, 0.7, -0.45, 0.45, -0.8, 0.12, -0.45]), 0],
				[_disc(Vector2(0.62, 0.48), 0.17, 8), 1], [_disc(Vector2(0.42, -0.4), 0.12, 8), 1]]) + [[_line(Vector2(0, -0.55), Vector2(0, 0.5), 0.07), 3]]
		"zero":
			return [[_pv([-0.5, 0.6, 0.5, 0.6, 0.5, 0.9, -0.5, 0.9]), 0], [_pv([-0.5, -0.9, 0.5, -0.9, 0.5, -0.6, -0.5, -0.6]), 0],
				[_pv([-0.5, -0.6, -0.2, -0.6, -0.2, 0.6, -0.5, 0.6]), 0], [_pv([0.2, -0.6, 0.5, -0.6, 0.5, 0.6, 0.2, 0.6]), 0]]
		"one":
			return [[_pv([-0.12, -0.6, 0.2, -0.6, 0.2, 0.9, -0.12, 0.9, -0.42, 0.65, -0.42, 0.4, -0.12, 0.55]), 0], [_pv([-0.45, -0.9, 0.5, -0.9, 0.5, -0.6, -0.45, -0.6]), 0]]
		"shard":
			return [[_pv([-0.2, -1, 0.45, -0.2, 0.15, 1, -0.45, 0.2]), 0], [_pv([-0.2, -1, 0.15, 1, -0.45, 0.2]), 2]]
		"snow":
			var out: Array = []
			for i in 3:
				var d := Vector2.from_angle(PI * i / 3.0)
				out.append([_line(-d, d, 0.07), 0])
			for i in 6:
				var d := Vector2.from_angle(PI * i / 3.0)
				for sg in [-0.7, 0.7]:
					out.append([_line(d * 0.55, d * 0.55 + d.rotated(sg) * 0.32, 0.05), 1])
			return out
		"drop":
			return [[_pv([0, 1, 0.35, 0.3, 0.55, -0.2, 0.42, -0.68, 0, -0.9, -0.42, -0.68, -0.55, -0.2, -0.35, 0.3]), 0], [_disc(Vector2(-0.18, -0.35), 0.14, 8), 2]]
		"bolt":
			return [[_pv([0.1, 1, -0.55, -0.1, -0.08, -0.1]), 0], [_pv([0.1, 1, -0.08, -0.1, 0.12, 0.12]), 0], [_pv([-0.12, -1, 0.55, 0.12, 0.12, 0.12]), 0], [_pv([-0.12, -1, 0.12, 0.12, -0.08, -0.1]), 0],
				[_line(Vector2(0.02, 0.65), Vector2(-0.2, 0.05), 0.06), 2]]
		"flame":
			return [[_pv([0, 1, 0.35, 0.35, 0.6, -0.2, 0.42, -0.75, 0, -0.95, -0.42, -0.75, -0.6, -0.2, -0.3, 0.1]), 0], [_pv([0.02, 0.35, 0.28, -0.25, 0.2, -0.65, 0, -0.78, -0.2, -0.65, -0.28, -0.3]), 1]]
		"bubble":
			return _arc(Vector2.ZERO, 0.85, 0.09, 0, TAU, 0, 18) + _arc(Vector2.ZERO, 0.58, 0.07, 1.9, 2.9, 2, 5)
		"note":
			return [[_disc(Vector2(-0.3, -0.6), 0.36, 12, 0.8), 0], [_pv([-0.05, -0.6, 0.1, -0.6, 0.1, 0.9, -0.05, 0.9]), 0], [_pv([0.1, 0.9, 0.65, 0.45, 0.6, 0.1, 0.1, 0.5]), 1]]
		"gear":
			return [[_gear(8, 1.0, 0.76), 0], [_disc(Vector2.ZERO, 0.52, 14), 1], [_disc(Vector2.ZERO, 0.26, 10), 3]]
		"coin":
			return [[_disc(Vector2.ZERO, 0.95, 18), 1], [_disc(Vector2.ZERO, 0.76, 18), 0], [_star(4, 0.5, 0.2), 1]]
		"heart":
			var h := PackedVector2Array()
			for i in 22:
				var a := TAU * i / 22.0
				h.append(Vector2(pow(sin(a), 3.0) * 16.0, 13.0 * cos(a) - 5.0 * cos(2 * a) - 2.0 * cos(3 * a) - cos(4 * a) + 2.5) / 16.5)
			return [[h, 0], [_disc(Vector2(-0.42, 0.4), 0.17, 8), 2]]
		"gem":
			return [[_pv([-0.55, 0.65, 0.55, 0.65, 0.95, 0.2, 0, -0.95, -0.95, 0.2]), 0], [_pv([-0.55, 0.65, 0.0, 0.65, -0.3, 0.2, -0.95, 0.2]), 2],
				[_pv([-0.3, 0.2, 0.3, 0.2, 0, -0.95]), 1]]
		"paw":
			return [[_disc(Vector2(0, -0.35), 0.5, 14, 0.85), 0], [_disc(Vector2(-0.62, 0.2), 0.2, 9, 1.3), 0], [_disc(Vector2(-0.22, 0.55), 0.21, 9, 1.3), 0],
				[_disc(Vector2(0.22, 0.55), 0.21, 9, 1.3), 0], [_disc(Vector2(0.62, 0.2), 0.2, 9, 1.3), 0]]
		"feather":
			return [[_pv([-0.05, -0.6, 0.35, -0.2, 0.42, 0.4, 0.1, 1, -0.3, 0.5, -0.4, -0.1]), 0], [_pv([-0.05, -0.6, 0.1, 1, -0.3, 0.5, -0.4, -0.1]), 1], [_line(Vector2(-0.12, -1), Vector2(0.08, 0.9), 0.045), 2]]
		"spark":
			return [[_pv([0, -1, 0.13, 0, 0, 1, -0.13, 0]), 0], [_pv([0, -0.5, 0.06, 0, 0, 0.5, -0.06, 0]), 2]]
		"tri":
			return [[_pv([0, 0.95, -0.85, -0.6, 0.85, -0.6]), 0], [_pv([0, 0.45, -0.42, -0.35, 0.42, -0.35]), 1]]
		"nut":
			return [[_disc(Vector2.ZERO, 0.95, 6), 0], [_disc(Vector2.ZERO, 0.58, 14), 1], [_disc(Vector2.ZERO, 0.4, 12), 3]]
		"puff":
			return [[_disc(Vector2(-0.45, -0.1), 0.48, 10), 0], [_disc(Vector2(0.45, -0.15), 0.44, 10), 0], [_disc(Vector2(0.02, 0.28), 0.55, 12), 0], [_disc(Vector2(-0.1, 0.35), 0.3, 9), 1]]
		"crown":
			return [[_pv([-0.85, -0.6, 0.85, -0.6, 0.85, -0.2, -0.85, -0.2]), 0], [_pv([-0.85, -0.2, -0.28, -0.2, -0.95, 0.6]), 0], [_pv([-0.5, -0.2, 0.5, -0.2, 0, 0.85]), 0],
				[_pv([0.28, -0.2, 0.85, -0.2, 0.95, 0.6]), 0], [_disc(Vector2(0, 0.85), 0.13, 8), 1], [_disc(Vector2(-0.95, 0.6), 0.13, 8), 1], [_disc(Vector2(0.95, 0.6), 0.13, 8), 1],
				[_disc(Vector2(0, -0.4), 0.14, 8), 1], [_disc(Vector2(-0.5, -0.4), 0.1, 8), 2], [_disc(Vector2(0.5, -0.4), 0.1, 8), 2]]
		"dragon":   # голова дракона в фас: рога, морда, глаза
			return _mirror([[_pv([0.0, 0.45, 0.42, 0.35, 0.55, 0.0, 0.34, -0.35, 0.26, -0.8, 0.0, -0.95]), 0], [_pv([0.25, 0.4, 0.45, 0.3, 0.95, 1.0]), 1],
				[_pv([0.5, 0.05, 0.98, 0.3, 0.82, -0.05, 0.95, -0.35, 0.42, -0.25]), 0], [_pv([0.12, 0.02, 0.42, 0.16, 0.32, -0.08]), 2], [_disc(Vector2(0.12, -0.68), 0.06, 6), 3]]) + [[_pv([-0.1, 0.5, 0.1, 0.5, 0, -0.35]), 1]]
		"katana":
			return [[_pv([-0.95, -0.12, 0.35, -0.02, 0.98, 0.22, 0.3, 0.1, -0.9, 0.02]), 2], [_pv([-0.95, -0.12, 0.35, -0.02, 0.98, 0.22, 0.4, 0.02, -0.92, -0.06]), 0]]
		"hourglass":
			return [[_pv([-0.65, 0.8, 0.65, 0.8, 0.65, 0.98, -0.65, 0.98]), 0], [_pv([-0.65, -0.98, 0.65, -0.98, 0.65, -0.8, -0.65, -0.8]), 0],
				[_pv([-0.5, 0.8, 0, 0, 0.5, 0.8]), 1], [_pv([-0.5, -0.8, 0.5, -0.8, 0, 0]), 1], [_pv([-0.3, 0.48, 0, 0, 0.3, 0.48]), 0], [_pv([-0.44, -0.8, 0.44, -0.8, 0, -0.4]), 0]]
		"clock":
			var out: Array = _arc(Vector2.ZERO, 0.9, 0.08, 0, TAU, 0, 24)
			for i in 12:
				var d := Vector2.from_angle(TAU * i / 12.0)
				out.append([_line(d * (0.6 if i % 3 == 0 else 0.7), d * 0.8, 0.045 if i % 3 == 0 else 0.03), 1])
			out.append([_line(Vector2.ZERO, Vector2(0, 0.58), 0.05), 2])
			out.append([_line(Vector2.ZERO, Vector2(0.36, -0.12), 0.06), 0])
			return out
		"ring":
			return _arc(Vector2.ZERO, 0.88, 0.1, 0, TAU, 0, 26)
		"hex":
			return [[_disc(Vector2.ZERO, 0.95, 6), 0], [_disc(Vector2.ZERO, 0.7, 6), 1]]
		"hexring":   # соты: центральная и шесть соседних
			var out: Array = []
			for i in 7:
				var c := Vector2.ZERO if i == 0 else Vector2.from_angle(PI / 6.0 + PI * i / 3.0) * 0.62
				for j in 6:
					out.append([_line(c + Vector2.from_angle(PI * j / 3.0) * 0.32, c + Vector2.from_angle(PI * (j + 1) / 3.0) * 0.32, 0.035), 0 if i == 0 else 1])
			return out
		"fan":   # веер ар-деко
			var out: Array = []
			for i in 7:
				var a := PI * (0.12 + 0.76 * i / 6.0)
				var d := Vector2.from_angle(a)
				out.append([PackedVector2Array([Vector2(0, -0.6), Vector2(0, -0.6) + d.rotated(-0.13) * 1.35, Vector2(0, -0.6) + d * 1.55, Vector2(0, -0.6) + d.rotated(0.13) * 1.35]), i % 2])
			return out
		"swirl":
			var out: Array = []
			for i in 6:
				out += _arc(Vector2.from_angle(PI * i / 3.0) * 0.45, 0.48, 0.17, PI * i / 3.0 + PI, PI * i / 3.0 + 0.2, i % 2, 7, true)
			return out
		"hammer":
			return [[_pv([-0.6, 0.35, 0.6, 0.35, 0.6, 0.95, -0.6, 0.95]), 0], [_pv([-0.75, 0.42, -0.6, 0.42, -0.6, 0.88, -0.75, 0.88]), 2], [_pv([-0.11, -1, 0.11, -1, 0.11, 0.35, -0.11, 0.35]), 1]]
		"piston":
			return [[_pv([-0.75, -0.95, 0.75, -0.95, 0.75, -0.35, -0.75, -0.35]), 0], [_pv([-0.62, -0.72, 0.62, -0.72, 0.62, -0.58, -0.62, -0.58]), 3], [_pv([-0.16, -0.35, 0.16, -0.35, 0.16, 0.7, -0.16, 0.7]), 2],
				[_disc(Vector2(0, 0.72), 0.27, 12), 1]]
		"rocket":
			return [[_pv([0, 1, 0.3, 0.5, 0.32, -0.45, -0.32, -0.45, -0.3, 0.5]), 2], [_pv([0, 1, 0.3, 0.5, -0.3, 0.5]), 0], [_pv([0.32, -0.05, 0.68, -0.65, 0.32, -0.45]), 0], [_pv([-0.32, -0.45, -0.68, -0.65, -0.32, -0.05]), 0],
				[_disc(Vector2(0, 0.18), 0.15, 10), 3], [_pv([-0.2, -0.45, 0.2, -0.45, 0, -1]), 1]]
		"balloon":
			return [[_disc(Vector2(0, 0.25), 0.62, 16, 1.15), 0], [_pv([-0.12, -0.6, 0.12, -0.6, 0, -0.42]), 0], [_disc(Vector2(-0.22, 0.5), 0.13, 8, 1.4), 2], [_line(Vector2(0, -0.6), Vector2(0.08, -1), 0.025), 2]]
		"splat":
			var out := PackedVector2Array()
			for i in 18:
				var a := TAU * i / 18.0
				out.append(Vector2.from_angle(a) * ([0.95, 0.55, 0.62][i % 3] * (0.85 + 0.15 * float((i * 5) % 4) / 3.0)))
			return [[out, 0], [_disc(Vector2(-0.12, 0.14), 0.24, 9), 1], [_disc(Vector2(0.82, 0.72), 0.12, 7), 0], [_disc(Vector2(-0.88, -0.6), 0.1, 7), 0]]
		"pow":
			return [[_star(11, 1.0, 0.68), 3], [_star(11, 0.9, 0.6), 0], [_star(11, 0.62, 0.44), 1]]
		"eye":
			return [[_pv([-0.95, 0, -0.5, 0.42, 0, 0.56, 0.5, 0.42, 0.95, 0, 0.5, -0.42, 0, -0.56, -0.5, -0.42]), 2], [_disc(Vector2.ZERO, 0.42, 14), 0], [_disc(Vector2.ZERO, 0.2, 10), 3]]
		"ghost":
			return [[_pv([-0.62, 0.3, -0.42, 0.78, 0, 0.98, 0.42, 0.78, 0.62, 0.3, 0.66, -0.9, 0.34, -0.62, 0.02, -0.92, -0.32, -0.62, -0.66, -0.9]), 0],
				[_disc(Vector2(-0.24, 0.35), 0.13, 9, 1.4), 3], [_disc(Vector2(0.24, 0.35), 0.13, 9, 1.4), 3], [_disc(Vector2(0, -0.05), 0.1, 8), 3]]
		"lotus":
			var out: Array = []
			for i in 8:
				out += _move([[_pv([0, 0.15, 0.24, 0.55, 0, 1, -0.24, 0.55]), i % 2]], TAU * i / 8.0, 1.0, Vector2.ZERO)
			out.append([_disc(Vector2.ZERO, 0.22, 12), 2])
			return out
		"yinyang":   # два начала: половины, точки и волна между ними
			var a := PackedVector2Array()
			var b := PackedVector2Array()
			for i in 13:
				a.append(Vector2.from_angle(PI * 0.5 + PI * i / 12.0))
				b.append(Vector2.from_angle(-PI * 0.5 + PI * i / 12.0))
			return [[a, 0], [b, 1], [_disc(Vector2(0, 0.5), 0.5, 18), 0], [_disc(Vector2(0, -0.5), 0.5, 18), 1], [_disc(Vector2(0, 0.5), 0.15, 10), 1], [_disc(Vector2(0, -0.5), 0.15, 10), 0]]
		"valve":
			var out: Array = _arc(Vector2.ZERO, 0.82, 0.15, 0, TAU, 0, 20)
			for i in 5:
				out.append([_line(Vector2.ZERO, Vector2.from_angle(TAU * i / 5.0 + 0.3) * 0.76, 0.08), 1])
			out.append([_disc(Vector2.ZERO, 0.24, 10), 2])
			return out
		"bar":
			return [[_pv([-0.95, -0.16, 0.95, -0.16, 0.95, 0.16, -0.95, 0.16]), 0], [_pv([-0.4, -0.06, 0.6, -0.06, 0.6, 0.06, -0.4, 0.06]), 2]]
		"kabuto":   # самурайский шлем
			return _mirror([[_pv([0, 0.55, 0.45, 0.4, 0.62, 0.0, 0.0, 0.0]), 0], [_pv([0.12, 0.42, 0.5, 0.95, 0.75, 0.98, 0.3, 0.3]), 1], [_pv([0.6, 0.02, 0.95, -0.4, 0.62, -0.3, 0.45, 0.02]), 0],
				[_pv([0, -0.12, 0.48, -0.08, 0.4, -0.6, 0, -0.9]), 3], [_pv([0.1, -0.22, 0.38, -0.12, 0.34, -0.3]), 1]]) + [[_disc(Vector2(0, 0.32), 0.13, 10), 2]]
		"laurel":
			var out: Array = []
			for i in 7:
				var a := -PI * 0.42 + i * PI * 0.135
				out += _move([[_pv([0, -1, 0.42, 0, 0, 1, -0.42, 0]), i % 2]], a - 0.45, 0.24, Vector2(cos(a), sin(a)) * 0.78)
			return _mirror(out)
		"portal":
			var out: Array = _arc(Vector2.ZERO, 0.9, 0.09, 0, TAU, 0, 26)
			for i in 5:
				out += _arc(Vector2.ZERO, 0.62 - 0.03 * i, 0.13, TAU * i / 5.0, TAU * i / 5.0 + 1.5, 1, 6, true)
			out += _arc(Vector2.ZERO, 0.28, 0.06, 0, TAU, 2, 14)
			return out
		"bracket":   # уголки прицела
			var out: Array = []
			for i in 4:
				out += _move([[_pv([0.55, 0.95, 0.95, 0.95, 0.95, 0.82, 0.55, 0.82]), 0], [_pv([0.82, 0.55, 0.95, 0.55, 0.95, 0.82, 0.82, 0.82]), 1]], PI * 0.5 * i, 1.0, Vector2.ZERO)
			return out
		"crack":
			var out: Array = []
			for i in 7:
				var a := TAU * i / 7.0 + 0.4 * (i % 2)
				var m := Vector2.from_angle(a + 0.25) * 0.5
				out.append([_pv([0, 0, m.x + 0.06, m.y, m.x - 0.05, m.y - 0.05]), 0])
				out.append([PackedVector2Array([m + Vector2(0.06, 0), m - Vector2(0.05, 0.05), Vector2.from_angle(a) * (0.75 + 0.25 * (i % 2))]), 1])
			return out
		"rays":
			var out: Array = []
			for i in 12:
				var d := Vector2.from_angle(TAU * i / 12.0)
				var r := 1.0 if i % 2 == 0 else 0.72
				out.append([PackedVector2Array([d.rotated(-0.05) * 0.3, d.rotated(-0.07) * r, d.rotated(0.07) * r, d.rotated(0.05) * 0.3]), i % 2])
			return out
		"planet":
			return [[_disc(Vector2.ZERO, 0.6, 18), 0], [_pv([-0.56, 0.1, 0.56, 0.24, 0.6, 0.02, -0.58, -0.12]), 1]] + _move(_arc(Vector2.ZERO, 0.92, 0.07, -0.35, PI + 0.35, 2, 14), PI + 0.3, 1.0, Vector2.ZERO).map(
				func(q: Array) -> Array: return [_flat(q[0], 0.4), q[1]])
		"arrow":
			return [[_pv([0, 1, 0.65, 0.2, 0.25, 0.2, -0.25, 0.2, -0.65, 0.2]), 0], [_pv([-0.25, -0.9, 0.25, -0.9, 0.25, 0.2, -0.25, 0.2]), 1]]
		"plus":
			return [[_pv([-0.22, -0.9, 0.22, -0.9, 0.22, 0.9, -0.22, 0.9]), 0], [_pv([-0.9, -0.22, 0.9, -0.22, 0.9, 0.22, -0.9, 0.22]), 0]]
		"scale":
			return [[_pv([0, -1, 0.6, -0.2, 0.55, 0.5, 0, 0.8, -0.55, 0.5, -0.6, -0.2]), 0], [_pv([0, -0.55, 0.3, 0, 0, 0.45, -0.3, 0]), 1]]
		"bone":
			return [[_line(Vector2(-0.6, 0), Vector2(0.6, 0), 0.16), 0], [_disc(Vector2(-0.68, 0.18), 0.22, 9), 0], [_disc(Vector2(-0.68, -0.18), 0.22, 9), 0], [_disc(Vector2(0.68, 0.18), 0.22, 9), 0], [_disc(Vector2(0.68, -0.18), 0.22, 9), 0]]
	push_error("[FxShapes] нет фигуры " + s)
	return [[_disc(Vector2.ZERO, 0.8, 8), 0]]


static func _flat(p: PackedVector2Array, k: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v in p:
		out.append(Vector2(v.x, v.y * k))
	return out


static func tint(i: int, c1: Color, c2: Color) -> Color:
	return [c1, c2, Color.WHITE, Color(0.05, 0.04, 0.12)][i]


# --- 2D ---------------------------------------------------------------------------

## Нарисовать на холсте: центр, радиус, поворот. squeeze сжимает по X (взмах, вращение монеты).
static func draw(ci, shape: String, at: Vector2, r: float, turn: float, c1: Color, c2: Color, alpha: float = 1.0, squeeze: float = 1.0) -> void:
	for q in polys(shape):
		var pts := PackedVector2Array()
		for p in q[0]:
			pts.append(at + Vector2(p.x * squeeze, -p.y).rotated(turn) * r)
		if absf(squeeze) < 0.04:
			continue
		var c := tint(q[1], c1, c2)
		c.a *= alpha
		UIKit.fill_poly(ci, pts, c)


# --- 3D ---------------------------------------------------------------------------

## Треугольники фигуры: [точки Vector2, краски int] — для следа, где геометрия строится каждый кадр.
static var _tris := {}


static func tris(shape: String) -> Array:
	if not _tris.has(shape):
		var v := PackedVector2Array()
		var t := PackedInt32Array()
		for q in polys(shape):
			var idx := Geometry2D.triangulate_polygon(q[0])
			for i in idx:
				v.append(q[0][i])
				t.append(q[1])
		_tris[shape] = [v, t]
	return _tris[shape]


## Меш фигуры (или кольца из n фигур радиуса ring) с красками в вершинах.
static func mesh(shape: String, size: float, c1: Color, c2: Color, n: int = 1, ring: float = 0.0) -> ArrayMesh:
	var key := "%s_%.3f_%s_%s_%d_%.2f" % [shape, size, c1.to_html(), c2.to_html(), n, ring]
	if _meshes.has(key):
		return _meshes[key]
	var tr := tris(shape)
	var pts: PackedVector2Array = tr[0]
	var v := PackedVector3Array()
	var c := PackedColorArray()
	for k in n:
		var a := TAU * k / n
		var off := Vector2.from_angle(a + PI * 0.5) * ring
		for i in pts.size():
			var p := pts[i].rotated(a) * size + off
			v.append(Vector3(p.x, p.y, 0.0))   # слои рисунка идут по порядку вершин
			c.append(tint(tr[1][i], c1, c2))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_COLOR] = c
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_meshes[key] = m
	return m


## Материал фигур: цвет вершин × цвет частицы, виден с двух сторон, глубину не пишет.
static func mat() -> StandardMaterial3D:
	if not _mats.has("flat"):
		_mats["flat"] = new_mat()
	return _mats["flat"]


static func new_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.disable_receive_shadows = true
	return m
