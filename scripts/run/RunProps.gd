class_name RunProps
extends "res://scripts/view3d/DistrictMesh.gd"
## Модели INFINITE RUN: препятствия, арки, плиты — в стиле каждого из пяти миров.
## Строятся кодом из тех же «кубиков», что и кварталы миров, и хранятся по одной на вид:
## сотни препятствий забега используют одни и те же поверхности и один материал.
##
## Размеры в метрах режима: полоса 1.9, шар 0.46. X — вправо, Y — вперёд, Z — вверх,
## к игроку повёрнута сторона −Y.

const KINDS := ["neon", "space", "toon", "deco", "plastic"]
## Цвет опасности мира: корпус, кромка, акцент. С цветами N и S не совпадает нарочно.
const HAZARD := {
	"neon": ["141c40", "ff6d1a", "ffd84a"], "space": ["2a1458", "ff62ee", "dff8ff"],
	"toon": ["ff3d5a", "160f2c", "ffd128"], "deco": ["12100f", "f8be56", "ff5a3c"],
	"plastic": ["566375", "ffc414", "ff7a1a"],
}

static var _cache := {}
static var _mat: ShaderMaterial

var k := "neon"
var body := ""
var edge := ""
var hot := ""


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://shaders/run_prop.gdshader")
	return _mat


## Готовая поверхность детали (собирается один раз на мир).
static func mesh(kind: String, part: String) -> ArrayMesh:
	var key := kind + "/" + part
	if not _cache.has(key):
		var b := RunProps.new()
		b.k = kind
		b.body = HAZARD[kind][0]
		b.edge = HAZARD[kind][1]
		b.hot = HAZARD[kind][2]
		b.call("_" + part)
		_cache[key] = b.finish()
	return _cache[key]


## Собрать узел препятствия. Подвижные части — отдельные дети: Spin, Head, Rise.
static func make(kind: String, ob: String, variant: int) -> Node3D:
	var root := Node3D.new()
	match ob:
		"block":
			_part(root, kind, "block%d" % variant)
		"wide":
			_part(root, kind, "wide%d" % variant)
		"mover":
			_part(root, kind, "mover")
		"spinner":
			_part(root, kind, "spin_base")
			var w := _part(root, kind, "saw", "Spin")
			w.position.z = 0.85
		"press":
			_part(root, kind, "press_frame")
			_part(root, kind, "press_head", "Head")
		"riser":
			_part(root, kind, "riser_base")
			_part(root, kind, "riser", "Rise")
		"laser":
			_part(root, kind, "laser")
		"ferry":
			_part(root, kind, "ferry")
		"pad":
			_part(root, kind, "pad")
	return root


static func _part(root: Node3D, kind: String, part: String, nm: String = "Body") -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = nm
	m.mesh = mesh(kind, part)
	m.material_override = material()
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if part != "pad" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(m)
	return m


# --- Кубики ------------------------------------------------------------------------------

## Повернуть всё, что добавлено начиная с вершины from (чтобы ставить кольца лицом к игроку).
func turn(from: int, t: Transform3D) -> void:
	for i in range(from, _v.size()):
		_v[i] = t * _v[i]
		_n[i] = (t.basis * _n[i]).normalized()


## Кольцо или звезда лицом к игроку.
func face_ring(p: Vector3, r: float, width: float, depth: float, tint: String, count := 20, light := 0.0, star := 1.0) -> void:
	var at := _v.size()
	ring(Vector3.ZERO, r, width, depth, tint, count, light, star)
	turn(at, Transform3D(Basis(Vector3.RIGHT, Vector3(0, 0, 1), Vector3(0, -1, 0)), p))


func spike(p: Vector3, r: float, h: float, tint: String, light := 0.0, sides := 5, tip := Vector3.ZERO) -> void:
	var top := p + Vector3(0, 0, h) + tip
	var mid := h * 0.25
	for j in sides:
		var a := TAU * j / sides
		var b := TAU * (j + 1) / sides
		var u := p + Vector3(cos(a), sin(a), 0) * r + Vector3(0, 0, mid)
		var v := p + Vector3(cos(b), sin(b), 0) * r + Vector3(0, 0, mid)
		quad(p, p, v, u, tint, light * 0.6)
		quad(u, v, top, top, tint, light * (1.0 if j % 2 == 0 else 0.6))


## Чёрный контур комикса по рёбрам ящика.
func ink(p: Vector3, size: Vector3, w := 0.1) -> void:
	var h := size * 0.5
	for a in [-1.0, 1.0]:
		for b in [-1.0, 1.0]:
			box(p + Vector3(0, a * h.y, b * h.z), Vector3(size.x + w, w, w), INK)
			box(p + Vector3(a * h.x, 0, b * h.z), Vector3(w, size.y + w, w), INK)
			box(p + Vector3(a * h.x, b * h.y, 0), Vector3(w, w, size.z + w), INK)


## Тело препятствия в стиле мира: ящик с кромкой и рисунком на лицевой стороне.
func slab(p: Vector3, size: Vector3) -> void:
	var h := size * 0.5
	var f := p + Vector3(0, -h.y - 0.02, 0)      # лицевая сторона
	var top := p + Vector3(0, 0, h.z)
	match k:
		"neon":
			box(p, size, body)
			box(top, Vector3(size.x + 0.06, size.y + 0.06, 0.1), edge, 1.0)
			box(p - Vector3(0, 0, h.z - 0.05), Vector3(size.x + 0.06, size.y + 0.06, 0.07), edge, 0.7)
			for a in [-1.0, 1.0]:
				box(f + Vector3(a * (h.x - 0.05), 0, 0), Vector3(0.09, 0.06, size.z), edge, 1.0)
			var n := maxi(1, int(size.x / 0.75))
			for i in n:
				var x := (i - (n - 1) * 0.5) * 0.72
				box(f + Vector3(x, 0, 0.05), Vector3(0.44, 0.05, 0.13), hot, 1.2)
				box(f + Vector3(x, 0, -0.2), Vector3(0.3, 0.05, 0.08), hot, 0.7)
		"space":
			box(p - Vector3(0, 0, h.z * 0.55), Vector3(size.x, size.y, size.z * 0.45), body)
			box(p - Vector3(0, 0, h.z * 0.08), Vector3(size.x + 0.05, size.y + 0.05, 0.08), edge, 1.0)
			var n := maxi(2, int(size.x / 0.42))
			for i in n:
				var x := (i - (n - 1) * 0.5) * (size.x - 0.4) / maxf(1.0, n - 1)
				var tall := size.z * (0.75 + 0.35 * absf(sin(i * 2.4 + 1.0)))
				spike(p + Vector3(x, 0.12 * sin(i * 3.0), -h.z * 0.1), 0.24, tall, edge if i % 2 == 0 else hot, 0.55, 5, Vector3(0.12 * sin(i * 5.0), 0, 0))
		"toon":
			box(p, size, body, 0.12)
			ink(p, size)
			var r := minf(size.z * 0.42, 0.55)
			var n := maxi(1, int(size.x / 1.5))
			for i in n:
				var x := (i - (n - 1) * 0.5) * 1.6
				face_ring(f + Vector3(x, -0.05, 0), r * 1.2, r * 1.19, 0.04, INK, 18, 0.0, 0.66)
				face_ring(f + Vector3(x, -0.09, 0), r, r * 0.99, 0.04, hot, 18, 0.3, 0.66)
				box(f + Vector3(x, -0.15, r * 0.14), Vector3(0.13, 0.05, r * 0.72), INK)
				box(f + Vector3(x, -0.15, -r * 0.42), Vector3(0.14, 0.05, 0.14), INK)
		"deco":
			box(p, size, body)
			for j in 3:
				box(top + Vector3(0, 0, 0.05 + j * 0.1), Vector3(size.x * (1.04 - j * 0.2), size.y * (1.05 - j * 0.2), 0.1), edge if j != 1 else BRASS, 0.25)
			box(p - Vector3(0, 0, h.z - 0.06), Vector3(size.x + 0.08, size.y + 0.08, 0.12), edge, 0.2)
			var n := int(size.x / 0.24)
			for i in n:
				var x := (i - (n - 1) * 0.5) * 0.24
				box(f + Vector3(x, 0, -0.04), Vector3(0.06, 0.05, size.z * (0.82 - 0.5 * absf(x) / size.x)), edge, 0.2)
			face_ring(f + Vector3(0, -0.05, 0.05), 0.24, 0.23, 0.05, hot, 4, 0.8)
		_:
			box(p, size, body)
			box(top, Vector3(size.x + 0.1, size.y + 0.1, 0.14), DARK)
			box(p - Vector3(0, 0, h.z - 0.08), Vector3(size.x + 0.1, size.y + 0.1, 0.16), DARK)
			var n := int(size.x / 0.3)
			for i in n:
				var x := (i - (n - 1) * 0.5) * 0.3
				var q := f + Vector3(x, 0, 0)
				var tint := edge if i % 2 == 0 else INK
				quad(q + Vector3(-0.23, 0, -0.26), q + Vector3(0.07, 0, -0.26), q + Vector3(0.23, 0, 0.26), q + Vector3(-0.07, 0, 0.26), tint, 0.35 if i % 2 == 0 else 0.0)
			motion = FLASH
			for a in [-1.0, 1.0]:
				box(top + Vector3(a * (h.x - 0.16), 0, 0.14), Vector3(0.2, 0.2, 0.16), hot, 1.3)
			motion = STATIC


# --- Препятствия -----------------------------------------------------------------------------

func _block0() -> void:
	slab(Vector3(0, 0, 0.68), Vector3(1.4, 0.95, 1.3))


## Второй вид блока у каждого мира свой.
func _block1() -> void:
	match k:
		"neon":   # пара генераторных колонн с дугой
			for a in [-0.5, 0.5]:
				box(Vector3(a, 0, 0.8), Vector3(0.36, 0.5, 1.6), body)
				for j in 4:
					box(Vector3(a, 0, 0.28 + j * 0.38), Vector3(0.44, 0.58, 0.09), edge, 1.0)
			motion = FLASH
			for j in 3:
				box(Vector3(0, 0, 0.45 + j * 0.42), Vector3(0.66, 0.07, 0.07), hot, 1.5)
			motion = STATIC
		"space":   # осколок-астероид
			for i in 7:
				var a := i * TAU / 7.0
				spike(Vector3(cos(a) * 0.32, sin(a) * 0.22, 0.02), 0.32, 1.0 + 0.5 * absf(sin(i * 1.7)), edge if i % 2 else body, 0.5, 5, Vector3(cos(a) * 0.35, sin(a) * 0.2, 0))
			spike(Vector3.ZERO, 0.36, 1.9, hot, 0.6, 6)
		"toon":   # бомба
			for j in 7:
				var t := (j + 0.5) / 7.0
				var r := 0.66 * sin(PI * t)
				ring(Vector3(0, 0, 0.1 + 1.3 * t), r + 0.04, r, 0.2, INK if j != 3 else "ff3d5a", 16, 0.05 if j != 3 else 0.35)
			box(Vector3(0, 0, 1.45), Vector3(0.26, 0.26, 0.2), "8a7fb0")
			motion = FLASH
			spike(Vector3(0.05, 0, 1.5), 0.2, 0.5, hot, 1.2, 6)
			motion = STATIC
			face_ring(Vector3(0, -0.68, 0.76), 0.34, 0.33, 0.03, hot, 14, 0.5, 0.6)
		"deco":   # ступенчатый обелиск
			for j in 5:
				var w := 1.36 - j * 0.22
				box(Vector3(0, 0, 0.18 + j * 0.34), Vector3(w, w * 0.8, 0.32), body if j % 2 == 0 else "2a2320")
				box(Vector3(0, 0, 0.35 + j * 0.34), Vector3(w + 0.05, w * 0.8 + 0.05, 0.05), edge, 0.35)
			spike(Vector3(0, 0, 1.7), 0.2, 0.6, hot, 0.8, 4)
		_:   # бочки
			for q in [Vector3(-0.36, 0, 0), Vector3(0.36, 0.05, 0), Vector3(0, -0.1, 0.92)]:
				ring(q + Vector3(0, 0, 0.9), 0.37, 0.36, 0.9, "d9541e", 12, 0.05)
				ring(q + Vector3(0, 0, 0.62), 0.4, 0.05, 0.1, edge, 12, 0.4)
				ring(q + Vector3(0, 0, 0.32), 0.4, 0.05, 0.1, edge, 12, 0.4)
			motion = FLASH
			box(Vector3(0, -0.1, 1.86), Vector3(0.16, 0.16, 0.14), hot, 1.3)
			motion = STATIC


func _wide0() -> void:
	slab(Vector3(0, 0, 0.62), Vector3(3.3, 0.7, 1.15))


func _wide1() -> void:
	# барьер на стойках: энергетические полосы между столбами
	for a in [-1.5, 1.5]:
		box(Vector3(a, 0, 0.75), Vector3(0.34, 0.5, 1.5), body if k != "toon" else "ff3d5a")
		box(Vector3(a, 0, 1.52), Vector3(0.44, 0.6, 0.12), edge, 0.8 if k != "toon" else 0.0)
		if k == "toon":
			ink(Vector3(a, 0, 0.75), Vector3(0.34, 0.5, 1.5), 0.08)
	match k:
		"deco":
			for i in 13:
				var x := (i - 6) * 0.22
				box(Vector3(x, 0, 0.62), Vector3(0.07, 0.12, 1.1 - 0.35 * absf(x) / 1.4), edge, 0.3)
			for z in [0.2, 1.1]:
				box(Vector3(0, 0, z), Vector3(2.8, 0.2, 0.1), BRASS, 0.2)
		"plastic":
			for z in [0.4, 0.95]:
				for i in 10:
					box(Vector3((i - 4.5) * 0.28, 0, z), Vector3(0.28, 0.2, 0.26), edge if i % 2 == 0 else INK, 0.3 if i % 2 == 0 else 0.0)
		_:
			motion = FLASH
			for z in [0.3, 0.72, 1.14]:
				box(Vector3(0, 0, z), Vector3(2.75, 0.1, 0.15), hot if k != "space" else edge, 1.1)
			motion = STATIC


func _mover() -> void:
	# ходит поперёк дороги: тележка с раструбами-стрелками по бокам
	slab(Vector3(0, 0, 0.78), Vector3(1.24, 0.9, 1.1))
	box(Vector3(0, 0, 0.14), Vector3(1.1, 0.7, 0.16), DARK if k != "deco" else BRASS)
	for a in [-1.0, 1.0]:
		for j in 2:
			spike_side(Vector3(a * (0.72 + j * 0.0), 0, 0.5 + j * 0.55), a, hot)


func spike_side(p: Vector3, dir: float, tint: String) -> void:
	var at := _v.size()
	spike(Vector3.ZERO, 0.2, 0.32, tint, 0.9, 4)
	turn(at, Transform3D(Basis(Vector3(0, 0, -dir), Vector3(0, 1, 0), Vector3(dir, 0, 0)), p))


func _spin_base() -> void:
	box(Vector3(0, 0, 0.1), Vector3(1.5, 0.5, 0.2), body if k != "toon" else INK)
	box(Vector3(0, 0, 0.21), Vector3(1.3, 0.16, 0.05), edge, 0.8 if k != "toon" else 0.0)
	box(Vector3(0, 0.24, 0.5), Vector3(0.22, 0.16, 0.8), body if k != "toon" else INK)


## Вертикальная пила: в каждом мире своя — диск, кристальная звезда, комикс-звезда, шестерня.
func _saw() -> void:
	match k:
		"neon":
			face_ring(Vector3(0, -0.02, 0), 0.82, 0.12, 0.12, edge, 24, 1.1, 0.86)
			face_ring(Vector3(0, 0.02, 0), 0.7, 0.5, 0.1, body, 24)
			for i in 3:
				var a := TAU * i / 3.0
				_spoke(a, 0.68, 0.1, hot, 1.2)
		"space":
			for i in 6:
				var at := _v.size()
				spike(Vector3.ZERO, 0.16, 0.86, edge if i % 2 else hot, 0.7, 4)
				turn(at, Transform3D(Basis(Vector3.UP, 0.0).rotated(Vector3(0, 1, 0), TAU * i / 6.0), Vector3.ZERO))
			face_ring(Vector3(0, -0.12, 0), 0.26, 0.25, 0.2, hot, 6, 0.9)
		"toon":
			face_ring(Vector3(0, 0.02, 0), 0.9, 0.89, 0.12, INK, 20, 0.0, 0.7)
			face_ring(Vector3(0, -0.08, 0), 0.78, 0.77, 0.06, "ff3d5a", 20, 0.2, 0.7)
			face_ring(Vector3(0, -0.13, 0), 0.42, 0.41, 0.05, hot, 20, 0.35, 0.7)
		_:
			var rim := edge if k == "deco" else STEEL
			face_ring(Vector3.ZERO, 0.68, 0.2, 0.2, rim, 24, 0.15)
			for i in 10:
				var a := TAU * i / 10.0
				var at := _v.size()
				box(Vector3(0, 0, 0.76), Vector3(0.2, 0.2, 0.2), hot if i % 5 == 0 else rim, 0.8 if i % 5 == 0 else 0.1)
				turn(at, Transform3D(Basis(Vector3(0, 1, 0), a), Vector3.ZERO))
			for i in 4:
				_spoke(TAU * i / 4.0, 0.56, 0.14, BRASS if k == "deco" else LEMON, 0.1)
			face_ring(Vector3(0, -0.06, 0), 0.2, 0.19, 0.26, hot, 12, 0.8)


func _spoke(a: float, r: float, w: float, tint: String, light: float) -> void:
	var at := _v.size()
	box(Vector3(0, 0, r * 0.5), Vector3(w, w, r), tint, light)
	turn(at, Transform3D(Basis(Vector3(0, 1, 0), a), Vector3.ZERO))


func _press_frame() -> void:
	var c := body if k != "toon" else "5b46a8"
	for a in [-0.86, 0.86]:
		box(Vector3(a, 0.1, 1.5), Vector3(0.2, 0.34, 3.0), c)
		for j in 4:
			box(Vector3(a, -0.08, 0.5 + j * 0.7), Vector3(0.24, 0.06, 0.1), edge, 0.8 if k != "toon" else 0.0)
	box(Vector3(0, 0.1, 3.05), Vector3(2.0, 0.6, 0.34), c)
	box(Vector3(0, 0.1, 3.24), Vector3(2.06, 0.66, 0.07), edge, 0.6 if k != "toon" else 0.0)
	box(Vector3(0, 0, 0.03), Vector3(1.5, 1.3, 0.06), hot, 0.35)
	if k == "toon":
		ink(Vector3(0, 0.1, 3.05), Vector3(2.0, 0.6, 0.34), 0.08)


## Молот пресса: ноль — низ у самого пола.
func _press_head() -> void:
	slab(Vector3(0, 0, 0.55), Vector3(1.4, 1.1, 0.9))
	box(Vector3(0, 0, 1.9), Vector3(0.3, 0.3, 1.8), STEEL if k != "deco" else BRASS)


func _riser_base() -> void:
	box(Vector3(0, 0, 0.03), Vector3(1.56, 1.3, 0.06), body if k != "toon" else INK)
	motion = FLASH
	for a in [-0.66, 0.66]:
		box(Vector3(a, 0, 0.07), Vector3(0.12, 1.2, 0.05), hot, 1.2)
		box(Vector3(0, a * 0.8, 0.07), Vector3(1.4, 0.12, 0.05), hot, 1.2)
	motion = STATIC


func _riser() -> void:
	match k:
		"neon", "plastic":
			slab(Vector3(0, 0, 0.72), Vector3(1.24, 0.9, 1.4))
		"deco":
			for i in 5:
				spike(Vector3((i - 2) * 0.27, 0.1 * (i % 2), 0), 0.18, 1.7 - absf(i - 2.0) * 0.28, edge if i % 2 == 0 else BRASS, 0.3, 4)
		"toon":
			for i in 3:
				spike(Vector3((i - 1) * 0.44, 0.1, 0), 0.32, 1.6 - 0.3 * absf(i - 1.0), INK, 0.0, 6)
				spike(Vector3((i - 1) * 0.44, -0.1, 0), 0.26, 1.4 - 0.3 * absf(i - 1.0), body if i % 2 == 0 else hot, 0.25, 6)
		_:
			for i in 5:
				spike(Vector3((i - 2) * 0.28, 0.14 * (i % 2), 0), 0.2, 1.75 - absf(i - 2.0) * 0.3, edge if i % 2 == 0 else hot, 0.6, 5)


func _laser() -> void:
	for a in [-1.78, 1.78]:
		slab(Vector3(a, 0, 0.8), Vector3(0.42, 0.5, 1.5))
	var red := "ff2d2d" if k != "toon" else "ff3d5a"
	motion = FLASH
	for z in [0.35, 0.8, 1.25]:
		box(Vector3(0, 0, z), Vector3(3.2, 0.07, 0.07), "ffe9e0", 1.4)
		box(Vector3(0, 0.02, z), Vector3(3.2, 0.13, 0.15), red, 1.0)
	motion = STATIC


func _ferry() -> void:
	# единичная длина по Y: сцена растягивает под разрыв
	var c := body if k != "toon" else "35c4ff"
	box(Vector3(0, 0, -0.14), Vector3(1.8, 1.0, 0.24), c)
	box(Vector3(0, 0, -0.01), Vector3(1.5, 0.94, 0.02), "2b3f78" if k != "toon" else "8fe3ff")
	for a in [-1.0, 1.0]:
		box(Vector3(a * 0.86, 0, 0.0), Vector3(0.12, 1.0, 0.08), "3dff9a", 0.9)
		box(Vector3(0, a * 0.48, 0.0), Vector3(1.7, 0.03, 0.06), "3dff9a", 0.9)
	for j in 3:
		box(Vector3((j - 1) * 0.5, 0, 0.01), Vector3(0.16, 0.5, 0.03), "3dff9a", 0.7)


func _pad() -> void:
	for a in 3:
		var y := -0.9 + a * 0.75
		for d in [-1.0, 1.0]:
			beam(Vector3(d * 2.4, y - 0.7, 0.06), Vector3(0, y + 0.35, 0.06), 0.2, "5dffb0" if k != "deco" else edge, 1.1)
	box(Vector3(0, 1.45, 0.08), Vector3(6.0, 0.22, 0.16), "eafff4", 1.0)


## Арка туннеля и рамка ворот. Ширина прохода 6.2 — под три полосы.
func _arch() -> void:
	var at := _v.size()
	arch(k, 6.6, 4.4)
	turn(at, Transform3D(Basis(Vector3.RIGHT, Vector3(0, 0, 1), Vector3(0, -1, 0)), Vector3.ZERO))


## Портал следующего мира: кольцо во всю дорогу.
func _portal() -> void:
	var sides: int = {"neon": 6, "space": 8, "toon": 24, "deco": 8, "plastic": 24}[k]
	var star := 0.86 if k == "toon" else 1.0
	face_ring(Vector3(0, 0, 1.6), 5.1, 0.75, 0.9, body if k != "toon" else INK, sides, 0.0, star)
	face_ring(Vector3(0, -0.06, 1.6), 4.9, 0.22, 0.2, edge if k != "toon" else hot, sides, 1.0, star)
	face_ring(Vector3(0, -0.06, 1.6), 4.5, 0.1, 0.2, hot, sides, 1.0, star)
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		box(Vector3(cos(a) * 4.75, -0.1, 1.6 + sin(a) * 4.75), Vector3(0.45, 0.5, 0.45), edge, 0.8)


func _gate(c: String) -> void:
	for a in [-1.0, 1.0]:
		box(Vector3(a * 3.42, 0, 1.75), Vector3(0.42, 0.6, 3.5), body if k != "toon" else INK)
		for j in 5:
			box(Vector3(a * 3.42, 0, 0.35 + j * 0.7), Vector3(0.5, 0.68, 0.16), c, 1.2)
	box(Vector3(0, 0, 3.55), Vector3(7.3, 0.6, 0.4), body if k != "toon" else INK)
	box(Vector3(0, -0.32, 3.55), Vector3(6.6, 0.05, 0.14), c, 1.3)


func _gate0() -> void:
	_gate("12b8ff")


func _gate1() -> void:
	_gate("ff1f45")


func _rail(c: String) -> void:
	for a in [-0.62, 0.62]:
		box(Vector3(a, 0, 0.05), Vector3(0.12, 1.02, 0.1), c, 1.2)
	box(Vector3(0, 0, 0.02), Vector3(1.1, 1.02, 0.02), Color(c).darkened(0.72).to_html(false), 0.1)
	for d in [-1.0, 1.0]:
		beam(Vector3(d * 0.42, -0.25, 0.06), Vector3(0, 0.12, 0.06), 0.1, "ffffff", 0.8)


func _rail0() -> void:
	_rail("12b8ff")


func _rail1() -> void:
	_rail("ff1f45")


## Подарок: награда сверху.
func _gift() -> void:
	box(Vector3(0, 0, 0), Vector3(0.5, 0.5, 0.44), "7a3dff", 0.3)
	box(Vector3(0, 0, 0.25), Vector3(0.58, 0.58, 0.14), "9a63ff", 0.3)
	for a in [Vector3(0.12, 0.6, 0.6), Vector3(0.6, 0.12, 0.6)]:
		box(Vector3(0, 0, 0.03), a, LEMON, 0.5)
	for a in [-0.13, 0.13]:
		face_ring(Vector3(a, 0, 0.43), 0.14, 0.06, 0.08, LEMON, 10, 0.5)


# --- Дальний план ------------------------------------------------------------------------------

## Огромные сооружения по сторонам дороги: по ним видно, как быстро летит шар.
func _giant0() -> void:
	_giants(0)


func _giant1() -> void:
	_giants(1)


func _giants(v: int) -> void:
	rng.seed = 77 + v * 31
	for s in [-1.0, 1.0]:
		var n := 3
		for i in n:
			var x: float = s * (15.0 + i * 5.5 + rng.randf() * 3.0)
			var y := rng.randf_range(-7.0, 7.0)
			var h := rng.randf_range(9.0, 15.0) + i * 3.0
			match k:
				"neon": _tower(Vector3(x, y, 0), h, [CYAN, PINK, "a978ff"][(i + v) % 3])
				"space": _isle(Vector3(x, y, rng.randf_range(-3.0, 9.0)), 2.0 + rng.randf() * 1.6, [CYAN, "aa80ff", PINK][(i + v) % 3])
				"toon": _comic(Vector3(x, y, 0), h * 0.75, i + v)
				"deco": _empire(Vector3(x, y, 0), h * 1.15)
				_: _stack(Vector3(x, y, 0), h, i + v)


func _tower(p: Vector3, h: float, tint: String) -> void:
	var w := rng.randf_range(3.2, 4.6)
	box(p + Vector3(0, 0, h * 0.5 - 8.0), Vector3(w, w, h + 16.0), "101a40")
	box(p + Vector3(0, 0, h), Vector3(w + 0.2, w + 0.2, 0.3), tint, 0.9)
	box(p + Vector3(0, 0, h * 0.62), Vector3(w + 0.12, w + 0.12, 0.16), tint, 0.6)
	box(p + Vector3(0, 0, h + 1.2), Vector3(w * 0.55, w * 0.55, 2.4), "1a2658")
	box(p + Vector3(0, 0, h + 4.2), Vector3(0.14, 0.14, 4.0), tint, 1.0)
	for r in int(h / 1.1):
		for c in 4:
			if rng.randf() < 0.55:
				box(p + Vector3((c - 1.5) * w * 0.23, -w * 0.5 - 0.02, 0.4 + r * 1.1), Vector3(w * 0.13, 0.05, 0.5), "7cc4ff" if rng.randf() < 0.7 else tint, 0.5)
	if rng.randf() < 0.6:   # вывеска
		motion = FLASH
		box(p + Vector3(0, -w * 0.5 - 0.2, h * 0.75), Vector3(w * 0.7, 0.2, 1.6), tint, 0.8)
		motion = STATIC


func _isle(p: Vector3, r: float, tint: String) -> void:
	for i in 5:
		var a := TAU * i / 5.0
		spike(p + Vector3(cos(a), sin(a), 0) * r * 0.45, r * 0.4, r * rng.randf_range(1.0, 2.2), tint if i % 2 else "dff8ff", 0.35, 5)
	spike(p + Vector3(0, 0, 0.2), r * 1.1, -r * 1.9, "2a1458", 0.1, 7)
	ring(p, r * 1.7, 0.14, 0.14, tint, 28, 0.9)
	ring(p + Vector3(0, 0, r * 0.5), r * 1.25, 0.1, 0.1, "dff8ff", 24, 0.7)


func _comic(p: Vector3, h: float, i: int) -> void:
	var c: String = ["ff3d5a", "35b6ff", "ffd128", "9b5cff"][i % 4]
	if i % 2 == 0:
		var s := Vector3(4.4, 4.0, h + 12.0)
		box(p + Vector3(0, 0, h * 0.5 - 6.0), s, c, 0.15)
		ink(p + Vector3(0, 0, h * 0.5 - 6.0), s, 0.3)
		for r in int(h / 1.8):
			for q in 3:
				box(p + Vector3((q - 1) * 1.25, -2.05, 0.6 + r * 1.8), Vector3(0.7, 0.1, 1.0), INK if (r + q) % 3 else "fff6c8", 0.3 if (r + q) % 3 == 0 else 0.0)
	else:   # облако-«бабах» на столбе
		box(p + Vector3(0, 0, h * 0.5 - 6.0), Vector3(0.6, 0.6, h + 12.0), INK)
		face_ring(p + Vector3(0, -0.2, h), 3.4, 3.38, 0.3, INK, 22, 0.0, 0.66)
		face_ring(p + Vector3(0, -0.4, h), 2.95, 2.93, 0.2, c, 22, 0.3, 0.66)
		face_ring(p + Vector3(0, -0.5, h), 1.6, 1.59, 0.1, "fff6c8", 22, 0.35, 0.7)


func _empire(p: Vector3, h: float) -> void:
	var w := rng.randf_range(3.6, 4.8)
	var z := -10.0
	var step := (h + 10.0) * 0.42
	for j in 4:
		box(p + Vector3(0, 0, z + step * 0.5), Vector3(w, w, step), "17120f" if j % 2 == 0 else JADE)
		box(p + Vector3(0, 0, z + step), Vector3(w + 0.25, w + 0.25, 0.3), GOLD, 0.35)
		for c in 4:
			box(p + Vector3((c - 1.5) * w * 0.24, -w * 0.5 - 0.04, z + step * 0.5), Vector3(0.16, 0.1, step * 0.94), GOLD, 0.3)
			for r in int(step / 1.4):
				if rng.randf() < 0.4:
					box(p + Vector3((c - 1.0) * w * 0.24 - w * 0.12, -w * 0.5 - 0.03, z + 0.6 + r * 1.4), Vector3(0.36, 0.06, 0.7), IVORY, 0.5)
		z += step
		step *= 0.55
		w *= 0.74
	spike(p + Vector3(0, 0, z), w * 0.5, 4.0, GOLD, 0.6, 4)


func _stack(p: Vector3, h: float, i: int) -> void:
	if i % 3 == 0:   # цех с окнами
		box(p + Vector3(0, 0, h * 0.25 - 7.0), Vector3(6.0, 6.0, h * 0.5 + 14.0), "3a3f4d")
		box(p + Vector3(0, 0, h * 0.5), Vector3(6.3, 6.3, 0.4), "20242e")
		for r in 3:
			for c in 4:
				box(p + Vector3((c - 1.5) * 1.35, -3.05, h * 0.5 - 1.4 - r * 1.7), Vector3(0.95, 0.1, 1.0), AMBER if rng.randf() < 0.6 else "20242e", 0.7 if rng.randf() < 0.8 else 0.0)
	else:   # труба
		ring(p + Vector3(0, 0, h), 1.5, 0.35, h + 12.0, "6b5148", 14)
		for j in 3:
			ring(p + Vector3(0, 0, h - 0.4 - j * 2.2), 1.56, 0.3, 0.9, LEMON if j % 2 == 0 else "20242e", 14, 0.2)
		motion = FLASH
		ring(p + Vector3(0, 0, h + 0.1), 1.2, 1.19, 0.05, AMBER, 14, 1.2)
		motion = STATIC
