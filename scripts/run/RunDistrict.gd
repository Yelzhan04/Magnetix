class_name RunDistrict
extends RunProps
## Кварталы INFINITE RUN: те же, что в уровнях мира, плюс живые детали — экраны, маяки, шестерни,
## маятники, прессы, пар и искры. Всё в одной поверхности на кусок: движет вершины видеокарта
## (shaders/run_decor.gdshader), поэтому живой город не добавляет вызовов отрисовки.
##
## Опорная точка и параметр движения лежат в CUSTOM0. Размеры живых деталей — в метрах режима
## (сами кварталы сцена вытягивает по высоте, живые детали — нет).

const FIXED := 9         # стоит, но в метрах режима
const FACE_SPIN := 10    # крутится лицом к игроку; параметр — скорость
const SWING := 11        # маятник вокруг опоры; параметр — размах
const PUFF := 12         # клуб пара или дыма поднимается и тает; параметр — фаза
const SPARK := 13        # искра летит дугой; параметр — фаза
const SLIDE := 14        # едет вдоль куска; параметр — скорость
const SCREEN := 15       # светящийся экран с бегущим рисунком; параметр — номер рисунка
const POP := 16          # выпрыгивает, как «бабах» в комиксе; параметр — фаза
const ORBIT := 17        # облетает опору по кругу; параметр — скорость
const BLINK := 18        # маяк: короткая вспышка; параметр — фаза
const HAMMER := 19       # тяжёлый удар сверху; параметр — фаза

var _cu := PackedFloat32Array()
var at := Vector3.ZERO
var param := 0.0
var _variant := 0


static func build(kind: String, variant: int, hq: bool) -> ArrayMesh:
	var b := RunDistrict.new()
	b.k = kind
	b.body = HAZARD[kind][0]
	b.edge = HAZARD[kind][1]
	b.hot = HAZARD[kind][2]
	b._variant = variant
	return b.district(kind, variant, hq)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: String, lamp := 0.0) -> void:
	super(a, b, c, d, tint, lamp)
	for i in 4:
		_cu.append_array([at.x, at.y, at.z, param])


func finish() -> ArrayMesh:
	rng.seed = 4111 + _variant * 97
	for s in [-1.0, 1.0]:
		match k:
			"neon": _live_neon(s)
			"space": _live_space(s)
			"toon": _live_toon(s)
			"deco": _live_deco(s)
			"plastic": _live_plastic(s)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_COLOR] = _c
	a[Mesh.ARRAY_TEX_UV] = _uv
	a[Mesh.ARRAY_TEX_UV2] = _fx
	a[Mesh.ARRAY_CUSTOM0] = _cu
	a[Mesh.ARRAY_INDEX] = _idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m


func _to(how: int, p: Vector3 = Vector3.ZERO, q: float = 0.0) -> void:
	motion = how
	at = p
	param = q


# --- Общие детали ------------------------------------------------------------------------

func _puffs(p: Vector3, tint: String, size: float, n: int) -> void:
	for i in n:
		_to(PUFF, p, float(i) / n)
		var r := size * rng.randf_range(0.8, 1.2)
		for a in 3:   # три скрещённых ромба читаются как клуб с любой стороны
			var u := Vector3(cos(PI * a / 3.0), sin(PI * a / 3.0) * 0.3, 0) * r
			var w := Vector3(0, 0, r)
			quad(p - u - w * 0.5, p + u - w * 0.5, p + u * 0.7 + w * 0.6, p - u * 0.7 + w * 0.6, tint, 0.12)
	_to(STATIC)


func _sparks(p: Vector3, tint: String, n: int) -> void:
	for i in n:
		_to(SPARK, p, float(i) / n + rng.randf() * 0.05)
		var w := rng.randf_range(0.035, 0.07)
		quad(p + Vector3(-w, 0, 0), p + Vector3(0, 0, -w * 2.4), p + Vector3(w, 0, 0), p + Vector3(0, 0, w * 2.4), tint, 2.0)
	_to(STATIC)


func _screen(p: Vector3, w: float, h: float, tint: String, picture: int) -> void:
	_to(FIXED)
	box(p + Vector3(0, 0.09, 0), Vector3(w + 0.22, 0.14, h + 0.22), INK if k == "toon" else DARK)
	_to(SCREEN, p, float(picture))
	quad(p + Vector3(-w * 0.5, 0, -h * 0.5), p + Vector3(w * 0.5, 0, -h * 0.5), p + Vector3(w * 0.5, 0, h * 0.5), p + Vector3(-w * 0.5, 0, h * 0.5), tint, 1.0)
	_to(STATIC)


func _beacon(p: Vector3, tint: String, phase: float) -> void:
	_to(BLINK, p, phase)
	box(p, Vector3(0.2, 0.2, 0.2), tint, 2.2)
	_to(STATIC)


func _gear(p: Vector3, r: float, rim: String, face: String, speed: float) -> void:
	_to(FACE_SPIN, p, speed)
	face_ring(p, r, r * 0.28, 0.22, rim, 20 if detailed else 12, 0.15)
	face_ring(p + Vector3(0, -0.05, 0), r * 0.62, r * 0.08, 0.1, face, 16 if detailed else 10, 0.35)
	for i in 10 if detailed else 6:
		var n := 10.0 if detailed else 6.0
		var from := _v.size()
		box(Vector3(0, 0, r * 1.07), Vector3(r * 0.26, 0.22, r * 0.2), rim, 0.12)
		if i % 2 == 0:
			box(Vector3(0, 0.02, r * 0.5), Vector3(r * 0.14, 0.12, r * 0.6), face, 0.1)
		turn(from, Transform3D(Basis(Vector3(0, 1, 0), TAU * i / n), p))
	face_ring(p + Vector3(0, -0.1, 0), r * 0.2, r * 0.19, 0.16, hot, 10, 0.7)
	_to(STATIC)


# --- Пять миров -----------------------------------------------------------------------------

func _live_neon(s: float) -> void:
	var c: String = [CYAN, PINK, "a978ff"][_variant]
	_screen(Vector3(s * 4.35, 3.4, 2.7), 1.25, 2.9, c, _variant)
	_to(FIXED)
	box(Vector3(s * 4.35, 3.55, 0.4), Vector3(0.18, 0.18, 3.2), DARK)
	_beacon(Vector3(s * 4.35, 3.45, 4.5), "ff4a5a", _variant * 0.3)
	if _variant != 1:
		_screen(Vector3(s * 5.4, 12.2, 4.0), 2.6, 1.3, PINK if s < 0 else CYAN, 3)
	_to(FACE_SPIN, Vector3(s * 5.6, 8.4, 5.2), 0.8 * s)   # голограмма над крышей
	face_ring(at, 1.0, 0.08, 0.05, c, 6, 1.2)
	face_ring(at, 0.66, 0.06, 0.05, "eaffff", 3, 1.2)
	if detailed:
		_puffs(Vector3(s * 3.9, 9.6, -0.6), "4d64ad", 0.34, 5)
		_beacon(Vector3(s * 6.4, 14.0, 5.6), "ffffff", 0.55)
		_to(ORBIT, Vector3(s * 4.9, 14.6, 0.0), 1.6)      # антенна локатора
		box(at + Vector3(0, 0, 3.1), Vector3(1.2, 0.12, 0.36), "9fb4ff", 0.2)
		box(at + Vector3(0.5, 0, 3.1), Vector3(0.12, 0.2, 0.42), c, 1.2)
		_to(STATIC)


func _live_space(s: float) -> void:
	var p := Vector3(s * 5.2, 5.0 + _variant * 1.5, 2.9)
	for i in 6 if detailed else 3:   # осколки кружат вокруг ядра
		_to(ORBIT, p, (0.7 + 0.12 * i) * s)
		var a := TAU * i / 6.0
		var q := p + Vector3(cos(a) * 1.35, sin(a) * 1.35, 0.5 * sin(i * 2.1))
		spike(q - Vector3(0, 0, 0.3), 0.15, 0.75, "dff8ff" if i % 2 else "ff62ee", 0.7, 4)
	_to(FACE_SPIN, p, 0.9)
	face_ring(p, 0.72, 0.7, 0.12, "8f5bff", 6, 0.9)
	_to(FACE_SPIN, p, -0.6)
	face_ring(p + Vector3(0, -0.1, 0), 1.05, 0.07, 0.06, CYAN, 4, 1.3)
	for i in 5 if detailed else 2:   # искры энергии поднимаются по колонне
		_to(PUFF, Vector3(s * 4.2, 12.0, -1.0), i / 5.0)
		box(at, Vector3(0.1, 0.1, 0.34), CYAN, 1.8)
	_to(FIXED)
	if _variant == 1:
		_screen(Vector3(s * 5.6, 13.6, 3.4), 2.0, 1.5, "b98cff", 4)
	_to(STATIC)


func _live_toon(s: float) -> void:
	var p := Vector3(s * 4.9, 4.4 + _variant * 2.0, 3.0)
	var c: String = ["ff3d5a", LEMON, "35b6ff"][_variant]
	_to(POP, p, _variant * 0.31 + (0.5 if s > 0 else 0.0))   # «бабах» выпрыгивает из-за домов
	face_ring(p + Vector3(0, 0.06, 0), 1.5, 1.49, 0.06, INK, 18, 0.0, 0.62)
	face_ring(p, 1.28, 1.27, 0.06, c, 18, 0.5, 0.62)
	face_ring(p + Vector3(0, -0.06, 0), 0.72, 0.71, 0.06, "fff6c8", 18, 0.6, 0.66)
	var q := Vector3(s * 5.1, 12.4, 4.6)   # вывеска качается на цепях
	_to(SWING, q, 0.28)
	for a in [-0.5, 0.5]:
		box(q + Vector3(a, 0, -0.45), Vector3(0.06, 0.06, 0.9), INK)
	box(q + Vector3(0, 0, -1.35), Vector3(1.9, 0.2, 1.0), INK)
	box(q + Vector3(0, -0.12, -1.35), Vector3(1.66, 0.06, 0.78), c if _variant != 1 else "ff3d5a", 0.4)
	for a in 3:   # три стрелки
		beam(Vector3(q.x - 0.62 + a * 0.45, q.y - 0.18, q.z - 1.35), Vector3(q.x - 0.32 + a * 0.45, q.y - 0.18, q.z - 1.35), 0.2, "fff6c8", 0.7)
	_to(FIXED)
	box(q + Vector3(0, 0.02, 0.05), Vector3(2.2, 0.2, 0.16), INK)
	box(Vector3(q.x + s * 1.0, q.y, 1.6), Vector3(0.2, 0.2, 6.2), INK)
	if detailed:
		_puffs(Vector3(s * 5.8, 8.8, 1.2), "fff3d8", 0.62, 4)
		_to(FACE_SPIN, Vector3(s * 6.6, 15.0, 4.8), 1.4)
		face_ring(at, 0.95, 0.94, 0.1, INK, 10, 0.0, 0.46)
		face_ring(at + Vector3(0, -0.08, 0), 0.78, 0.77, 0.06, LEMON, 10, 0.6, 0.46)
	_to(STATIC)


func _live_deco(s: float) -> void:
	_gear(Vector3(s * 4.9, 3.0, 2.3), 1.45, GOLD, BRASS, 0.7 * s)
	_gear(Vector3(s * 6.9, 3.15, 3.4), 0.95, BRASS, GOLD, -1.06 * s)
	var q := Vector3(s * 4.55, 10.4, 5.2)   # часовой маятник
	_to(FIXED)
	box(q + Vector3(0, 0.16, 0.15), Vector3(1.5, 0.3, 0.3), "17120f")
	box(q + Vector3(0, 0.16, 0.34), Vector3(1.62, 0.36, 0.08), GOLD, 0.35)
	box(q + Vector3(s * 0.75, 0.3, -3.0), Vector3(0.22, 0.22, 6.2), "17120f")
	_to(SWING, q, 0.42)
	box(q + Vector3(0, 0, -1.5), Vector3(0.09, 0.09, 3.0), GOLD, 0.3)
	face_ring(q + Vector3(0, 0, -3.1), 0.52, 0.51, 0.16, GOLD, 16, 0.35)
	face_ring(q + Vector3(0, -0.1, -3.1), 0.24, 0.23, 0.06, hot, 8, 1.0)
	if detailed:
		for i in 4:   # кабина и противовес бегут по фасаду
			_to(SLIDE, Vector3(0, 0, 0), 2.2 * s)
			box(Vector3(s * 3.75, i * 4.0, 1.05), Vector3(0.2, 0.62, 0.3), GOLD if i % 2 else IVORY, 0.45)
		_puffs(Vector3(s * 5.9, 13.0, 1.6), "8a6d4a", 0.4, 4)
		_beacon(Vector3(s * 6.6, 15.2, 5.4), IVORY, 0.4)
	_to(STATIC)


func _live_plastic(s: float) -> void:
	var p := Vector3(s * 5.0, 4.0 + _variant * 1.2, 0.4)
	_to(FIXED)   # рама бокового пресса
	for a in [-0.85, 0.85]:
		box(p + Vector3(a, 0, 1.7), Vector3(0.24, 0.5, 3.6), "3a3f4d")
	box(p + Vector3(0, 0, 3.55), Vector3(2.1, 0.7, 0.42), "ffc414", 0.15)
	box(p + Vector3(0, 0, 0.0), Vector3(1.7, 0.9, 0.3), "20242e")
	_to(HAMMER, p, _variant * 0.27 + (0.4 if s > 0 else 0.0))
	box(p + Vector3(0, 0, 0.62), Vector3(1.36, 0.8, 0.8), "cc5a19", 0.1)
	box(p + Vector3(0, -0.42, 0.62), Vector3(1.1, 0.05, 0.16), LEMON, 0.6)
	box(p + Vector3(0, 0, 2.0), Vector3(0.26, 0.26, 2.0), "9fa7b4")
	_sparks(p + Vector3(0, -0.3, 0.3), "ffd27a", 12 if detailed else 5)
	_to(FACE_SPIN, Vector3(s * 5.6, 10.6, 3.0), 3.2)   # вентилятор
	for i in 4:
		var from := _v.size()
		box(Vector3(0, 0, 0.55), Vector3(0.34, 0.08, 0.95), "8d97a8", 0.1)
		turn(from, Transform3D(Basis(Vector3(0, 1, 0), TAU * i / 4.0), at))
	_to(FIXED)
	face_ring(Vector3(s * 5.6, 10.66, 3.0), 1.35, 0.2, 0.3, "20242e", 16 if detailed else 10)
	box(Vector3(s * 5.6, 10.9, 0.9), Vector3(0.4, 0.4, 2.4), "3a3f4d")
	_puffs(Vector3(s * 6.2, 14.2, 2.4), "7d6a62", 0.6, 5 if detailed else 3)
	_beacon(p + Vector3(0, 0, 3.95), AMBER, 0.2 * _variant)
	if detailed:
		_to(FIXED)
		box(Vector3(s * 3.62, 8.0, 0.36), Vector3(0.42, 16.0, 0.12), "20242e")
		for i in 4:   # ящики на ленте вдоль дороги
			_to(SLIDE, Vector3.ZERO, -2.6)
			box(Vector3(s * 3.62, i * 4.0 + 1.0, 0.62), Vector3(0.36, 0.5, 0.38), "d9541e" if i % 2 else STEEL, 0.1)
	_to(STATIC)
