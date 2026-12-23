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
	"neon": ["10163a", "ff6d1a", "ffd84a"], "space": ["2a1458", "ff8a2a", "ffe9c8"],
	"toon": ["ffb800", "160f2c", "fff6c8"], "deco": ["12100f", "f8be56", "ff5a3c"],
	"plastic": ["566375", "ffc414", "ff7a1a"],
}

## Детали, которые не бьют: ворота миров, рельсы, щиты. Им цвет опасности не положен.
const SAFE := {"space": ["2a1458", "aa80ff", "dff8ff"], "toon": ["ff3d5a", "160f2c", "ffd128"]}
const SAFE_PARTS := ["arch", "portal", "gate", "rail", "gift", "pad", "ferry", "shield0", "shield1", "mplate", "belt", "mring"]
const POLE_C := ["12b8ff", "ff1f45"]      # N и S: те же цвета, что у ворот и рельсов
## Дальний план и украшения событий: шейдер приглушает их, как дома (shaders/calm.gdshaderinc).
const SCENERY := ["giant", "board", "set_", "bridge", "car"]

## Насколько металл мира блестит: комикс матовый, золото и сталь — нет.
const METAL := {"neon": 0.7, "space": 0.85, "toon": 0.0, "deco": 1.0, "plastic": 0.8}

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
		var far := _is(part, SCENERY)
		var set3: Array = SAFE.get(kind, HAZARD[kind]) if far or _is(part, SAFE_PARTS) else HAZARD[kind]
		b.body = set3[0]
		b.edge = set3[1]
		b.hot = set3[2]
		b.call("_" + part)
		b._uv.fill(Vector2(METAL[kind], KINDS.find(kind) + 1 if far else 0))
		_cache[key] = b.finish()
	return _cache[key]


static func _is(part: String, list: Array) -> bool:
	for p: String in list:
		if part.begins_with(p):
			return true
	return false


## Собрать узел препятствия. Подвижные части — отдельные дети: Spin, Head, Rise.
static func make(kind: String, ob: String, variant: int) -> Node3D:
	var root := Node3D.new()
	match ob:
		"block":
			if variant < 2:
				_part(root, kind, "block%d" % variant)
			else:   # живой механизм: у каждого мира свой
				_part(root, kind, "engine_base")
				match kind:
					"neon":
						_moving(root, kind, "engine_a", Vector3(0, 0, 0.62), "rz", 3.4)
						_moving(root, kind, "engine_a", Vector3(0, 0, 1.12), "rz", -4.6)
					"space":
						_moving(root, kind, "engine_a", Vector3(0, 0, 1.0), "rz", 1.7, 0.14)
						_moving(root, kind, "engine_b", Vector3(0, 0, 1.0), "ry", 2.4)
					"toon":
						_moving(root, kind, "engine_a", Vector3(0, 0, 1.12), "bob", 6.5, 0.24)
					"deco":
						_moving(root, kind, "engine_a", Vector3(-0.2, -0.3, 1.02), "ry", 1.9)
						_moving(root, kind, "engine_b", Vector3(0.38, -0.34, 0.5), "ry", -3.1)
					_:
						_moving(root, kind, "engine_a", Vector3(-0.36, 0, 0.95), "bob", 9.0, 0.26)
						_moving(root, kind, "engine_a", Vector3(0.36, 0, 0.95), "bob", -9.0, 0.26)
		"wide":
			if variant < 2:
				_part(root, kind, "wide%d" % variant)
			else:
				_part(root, kind, "drum_frame")
				_moving(root, kind, "drum", Vector3(0, 0, 0.72), "rx", 5.0)
		"mover":
			if variant % 2 == 0:
				_part(root, kind, "mover")
			else:   # маятник-молот: качается ровно туда, где удар
				_part(root, kind, "swing_frame", "Frame")   # стойки — за краями дороги, см. RunStage._pose
				_part(root, kind, "swing_marks", "Marks")
				_moving(root, kind, "swing", Vector3(0, 0, SWING_Z), "pend", 0.0)
		"crate":
			_part(root, kind, "crate_frame").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var pane := _part(root, kind, "crate_pane", "Pane")
			pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if kind in ["neon", "space", "deco"]:
				pane.material_override = glass()
		"bridge":
			_moving(root, kind, "bridge", Vector3.ZERO, "open", 1.0)
			var r := _moving(root, kind, "bridge", Vector3.ZERO, "open", -1.0)
			r.rotation.z = PI
			_moving(root, kind, "bridge_car", Vector3(0, 0, 0.55), "run", 9.0, 13.0)
		"set":
			_event_set(root, kind)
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
		"shield":     # 0 — N, 1 — S, 2 — глухой
			_part(root, kind, "shield%d" % variant)
			if variant < 2:
				var veil := _part(root, kind, "shield_veil%d" % variant, "Veil")
				veil.material_override = glass()
				veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_letter(root, variant, Vector3(0, -0.16, 1.15), 0.017)
		"mplate":
			_part(root, kind, "mplate%d" % variant).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_letter(root, variant, Vector3(0, 0, 0.05), 0.014, true)
		"pcrate":
			_part(root, kind, "pcrate%d" % variant)
			_letter(root, variant, Vector3(0, -0.62, 0.72), 0.0155)
		"bolt":
			_part(root, kind, "bolt_mark").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_part(root, kind, "bolt", "Strike").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		"train":      # 0 — вагон, 1 — локомотив у начала занятой полосы
			_part(root, kind, "train_bed").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_part(root, kind, "train_car", "Car")
			if variant == 1:
				_part(root, kind, "train_sign", "Sign").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		"mring":      # кольцо: рамка и яркий обод, который горит, когда полюс подходит
			_part(root, kind, "mring%d" % variant).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_part(root, kind, "mring_lit%d" % variant, "Lit").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for a in [-1.0, 1.0]:
				_letter(root, variant, Vector3(a * 3.55, -0.36, 2.35), 0.0125)
		"rotor":
			_part(root, kind, "rotor_frame")
			var disc := _part(root, kind, "rotor", "Wheel")
			disc.position.z = ROTOR_Z
			disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		"auto", "cargo":
			_part(root, kind, ob)
		"belt":
			_part(root, kind, "belt%d" % variant).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root


static var _letters := {}


## Буква полюса. Сетка одна на все миры; flat — лежит на дороге.
static func _letter(root: Node3D, pole: int, at: Vector3, px: float, flat: bool = false) -> void:
	var key := "%d_%.4f" % [pole, px]
	if not _letters.has(key):
		var tm := TextMesh.new()
		tm.text = "N" if pole == 0 else "S"
		tm.font = Loc.sign_font("N")
		tm.font_size = 96
		tm.pixel_size = px
		tm.depth = 0.05
		tm.curve_step = 1.0
		_letters[key] = tm
	if not _letters.has("mat"):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color.WHITE
		_letters["mat"] = m
	var l := MeshInstance3D.new()
	l.name = "Letter"
	l.mesh = _letters[key]
	l.material_override = _letters["mat"]
	l.position = at
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not flat:
		l.rotation.x = PI * 0.5
	root.add_child(l)


const SWING_Z := 5.0      # высота оси маятника
const SWING_L := 4.2      # длина его плеча


## Подвижная деталь. what: rx/ry/rz — вращение вокруг своей оси, bob — ход вверх-вниз, stamp — удар
## сверху, pop — выпрыгивание, pend — маятник по правилам забега, open — половина моста, run — вагон.
static func _moving(root: Node3D, kind: String, part: String, at: Vector3, what: String, speed: float, amp: float = 0.0) -> MeshInstance3D:
	var m := _part(root, kind, part, part.to_pascal_case())
	m.position = at
	var list: Array = root.get_meta("anims", [])
	list.append([m, what, speed, amp, at])
	root.set_meta("anims", list)
	return m


## Декорация события: стоит вдоль всей дороги, пока оно идёт.
static func _event_set(root: Node3D, kind: String) -> void:
	match kind:
		"neon":
			_part(root, kind, "set_tube")
			_moving(root, kind, "set_ring", Vector3(0, 0, 1.6), "pulse", 7.0, 0.05)
		"space":
			for s in [-1.0, 1.0]:
				_moving(root, kind, "set_cube", Vector3(s * 7.6, 0, 3.4), "tumble", 0.9 * s, 0.5)
			_moving(root, kind, "set_ring", Vector3(0, 0, 1.4), "ry", 0.5)
		"toon":
			for s in [-1.0, 1.0]:
				_moving(root, kind, "set_burst", Vector3(s * 6.4, 0, 3.6), "pop", 0.55, 0.5 if s > 0.0 else 0.0)
		"deco":
			_moving(root, kind, "set_ring", Vector3(0, 0, 1.2), "ry", 0.9)
			_moving(root, kind, "set_inner", Vector3(0, -0.4, 1.2), "ry", -1.5)
		_:
			_part(root, kind, "set_frame")
			for s in [-1.0, 1.0]:
				_moving(root, kind, "set_head", Vector3(s * 5.7, 0, 0.3), "stamp", 0.75, 0.45 if s > 0.0 else 0.0)
	for c in root.get_children():
		(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static var _glass: ShaderMaterial


static func glass() -> ShaderMaterial:
	if _glass == null:
		_glass = ShaderMaterial.new()
		_glass.shader = preload("res://shaders/run_glass.gdshader")
	return _glass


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
			box(top, Vector3(size.x + 0.06, size.y + 0.06, 0.14), edge, 1.1)
			box(p - Vector3(0, 0, h.z - 0.05), Vector3(size.x + 0.06, size.y + 0.06, 0.1), edge, 0.9)
			for a in [-1.0, 1.0]:
				box(f + Vector3(a * (h.x - 0.05), 0, 0), Vector3(0.14, 0.06, size.z), edge, 1.1)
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
				ring(Vector3(0, 0, 0.1 + 1.3 * t), r + 0.04, r, 0.2, INK if j != 3 else "ff6d1a", 16, 0.05 if j != 3 else 0.35)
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
		box(Vector3(a, 0, 0.75), Vector3(0.34, 0.5, 1.5), body)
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
			face_ring(Vector3(0, -0.08, 0), 0.78, 0.77, 0.06, body, 20, 0.2, 0.7)
			face_ring(Vector3(0, -0.13, 0), 0.42, 0.41, 0.05, hot, 20, 0.35, 0.7)
		_:
			var rim := edge if k == "deco" else STEEL
			face_ring(Vector3.ZERO, 0.68, 0.2, 0.2, rim, 24, 0.15)
			for i in 10:
				var a := TAU * i / 10.0
				var at := _v.size()
				box(Vector3(0, 0, 0.76), Vector3(0.2, 0.2, 0.2), hot, 0.8)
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
				spike(Vector3((i - 2) * 0.27, 0.1 * (i % 2), 0), 0.18, 1.7 - absf(i - 2.0) * 0.28, hot if i % 2 == 0 else edge, 0.45, 4)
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
	var red := "ff5a1a"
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


# --- Полярные препятствия и события версии 2 -------------------------------------------------

func _shield(c: String) -> void:
	for a in [-0.84, 0.84]:
		box(Vector3(a, 0, 0.98), Vector3(0.14, 0.26, 1.96), c, 1.0)
	box(Vector3(0, 0, 1.98), Vector3(1.82, 0.26, 0.14), c, 1.0)
	box(Vector3(0, 0, 0.05), Vector3(1.82, 0.34, 0.1), c, 0.8)


func _shield0() -> void:
	_shield(POLE_C[0])


func _shield1() -> void:
	_shield(POLE_C[1])


## Глухой щит: цвета опасности, без буквы.
func _shield2() -> void:
	slab(Vector3(0, 0, 1.0), Vector3(1.6, 0.4, 1.9))


func _shield_veil0() -> void:
	box(Vector3(0, 0, 1.0), Vector3(1.6, 0.05, 1.86), POLE_C[0], 0.3)


func _shield_veil1() -> void:
	box(Vector3(0, 0, 1.0), Vector3(1.6, 0.05, 1.86), POLE_C[1], 0.3)


## Плита магнитного моста: единичная длина и половина ширины 3, сцена растягивает.
func _mplate(c: String) -> void:
	box(Vector3(0, 0, -0.12), Vector3(6.0, 0.94, 0.2), Color(c).darkened(0.55).to_html(false), 0.25)
	for a in [-1.0, 1.0]:
		box(Vector3(a * 2.86, 0, -0.02), Vector3(0.22, 0.94, 0.12), c, 1.2)
		box(Vector3(0, a * 0.44, -0.02), Vector3(5.8, 0.05, 0.1), c, 1.0)


func _mplate0() -> void:
	_mplate(POLE_C[0])


func _mplate1() -> void:
	_mplate(POLE_C[1])


func _pcrate(c: String) -> void:
	box(Vector3(0, 0, 0.72), Vector3(1.42, 1.1, 1.36), Color(c).darkened(0.25).to_html(false), 0.25)
	for a in [-1.0, 1.0]:
		for q in [-1.0, 1.0]:
			box(Vector3(a * 0.68, q * 0.52, 0.72), Vector3(0.16, 0.16, 1.44), body if k != "toon" else INK)
		box(Vector3(0, -0.54, 0.72 + a * 0.66), Vector3(1.5, 0.14, 0.14), body if k != "toon" else INK)
	# магнитная подушка: ящик едет навстречу
	box(Vector3(0, 0, 0.03), Vector3(1.3, 1.0, 0.05), c, 1.2)


func _pcrate0() -> void:
	_pcrate(POLE_C[0])


func _pcrate1() -> void:
	_pcrate(POLE_C[1])


## Метка на полосе, куда бьёт молния: рамка и штрихи цвета опасности.
func _bolt_mark() -> void:
	var c := "ff8a1a"
	for a in [-1.0, 1.0]:
		box(Vector3(a * 0.82, 0, 0.03), Vector3(0.1, 3.2, 0.04), c, 1.2)
		box(Vector3(0, a * 1.56, 0.03), Vector3(1.7, 0.1, 0.04), c, 1.2)
	for i in 4:
		beam(Vector3(-0.6, -1.2 + i * 0.75, 0.03), Vector3(0.6, -0.85 + i * 0.75, 0.03), 0.14, c, 0.7)


## Сама молния: ломаный столб от неба до дороги.
func _bolt() -> void:
	motion = FLASH
	var p := Vector3(0.3, 0, 9.0)
	for i in 6:
		var q := Vector3([-0.5, 0.45, -0.3, 0.5, -0.35, 0.0][i], 0.1 * (i % 2), 7.4 - i * 1.48)
		beam(p, q, 0.3 - 0.02 * i, "fff3c4", 1.6)
		p = q
	for i in 6:
		var a := TAU * i / 6.0
		beam(Vector3(0, 0, 0.1), Vector3(cos(a) * 0.8, sin(a) * 1.2, 0.12), 0.1, "ffd45a", 1.4)
	motion = STATIC


func _train_bed() -> void:
	for a in [-0.55, 0.55]:
		box(Vector3(a, 0, 0.03), Vector3(0.1, 9.0, 0.06), "ff8a1a", 0.8)
	for i in 6:
		box(Vector3(0, -3.75 + i * 1.5, 0.015), Vector3(1.5, 0.24, 0.03), DARK)


## Вагон длиной 8.6: сцена гонит его по полосе навстречу шару.
func _train_car() -> void:
	box(Vector3(0, 0, 1.0), Vector3(1.55, 8.4, 1.5), body if k != "toon" else "ffb800")
	box(Vector3(0, 0, 1.8), Vector3(1.3, 8.0, 0.14), edge, 0.5)
	box(Vector3(0, 0, 0.2), Vector3(1.3, 8.2, 0.26), DARK)
	for a in [-1.0, 1.0]:
		box(Vector3(a * 0.79, 0, 1.22), Vector3(0.04, 7.6, 0.4), "ffe9b0", 0.9)
		box(Vector3(a * 0.79, 0, 0.62), Vector3(0.05, 8.2, 0.12), edge, 0.9)
		box(Vector3(a * 0.45, -4.24, 0.7), Vector3(0.36, 0.08, 0.26), "fff6d0", 1.6)
	box(Vector3(0, -4.24, 1.32), Vector3(1.2, 0.06, 0.42), "2a3350", 0.2)


## Светофор у начала занятой полосы и полоса света перед ним.
func _train_sign() -> void:
	motion = FLASH
	box(Vector3(0, -4.7, 0.03), Vector3(1.7, 0.3, 0.05), "ff5a1a", 1.4)
	for i in 4:
		beam(Vector3(-0.6, -9.5 + i * 1.2, 0.04), Vector3(0, -9.0 + i * 1.2, 0.04), 0.16, "ff8a1a", 1.2)
		beam(Vector3(0.6, -9.5 + i * 1.2, 0.04), Vector3(0, -9.0 + i * 1.2, 0.04), 0.16, "ff8a1a", 1.2)
	motion = STATIC


const ROTOR_Z := 2.36     # ось колеса: соседние полосы видны из неё под углом 45°


## Магнитное кольцо вокруг дороги. Внутри пусто: сквозь него всегда можно проехать.
func _mring(c: String) -> void:
	face_ring(Vector3(0, 0.05, 1.2), 4.0, 0.34, 0.4, body if k != "toon" else INK, 28)
	face_ring(Vector3(0, -0.12, 1.2), 3.86, 0.12, 0.1, Color(c).darkened(0.35).to_html(false), 28, 0.35)
	for a in [-1.0, 1.0]:
		box(Vector3(a * 3.55, -0.1, 2.35), Vector3(0.86, 0.4, 0.86), body if k != "toon" else INK)
		box(Vector3(a * 3.55, -0.31, 2.35), Vector3(0.74, 0.03, 0.74), Color(c).darkened(0.45).to_html(false), 0.3)


func _mring0() -> void:
	_mring(POLE_C[0])


func _mring1() -> void:
	_mring(POLE_C[1])


func _mring_lit(c: String) -> void:
	face_ring(Vector3(0, -0.2, 1.2), 3.92, 0.24, 0.12, c, 28, 1.3)
	for i in 6:
		var from := _v.size()
		box(Vector3(0, -0.2, 3.56), Vector3(0.16, 0.12, 0.34), c, 1.6)
		turn(from, Transform3D(Basis(Vector3(0, 1, 0), (i - 2.5) * 0.52), Vector3(0, 0, 1.2)))


func _mring_lit0() -> void:
	_mring_lit(POLE_C[0])


func _mring_lit1() -> void:
	_mring_lit(POLE_C[1])


func _rotor_frame() -> void:
	for a in [-1.0, 1.0]:
		box(Vector3(a * 3.62, 0.25, 1.2), Vector3(0.36, 0.5, 2.5), body if k != "toon" else INK)
		box(Vector3(a * 3.62, 0.25, 2.48), Vector3(0.5, 0.62, 0.16), edge if k != "toon" else hot, 0.7)


## Колесо из восьми секторов. Семь закрыты, восьмой (вниз) открыт и подсвечен мятным — «сюда».
func _rotor() -> void:
	var go := "3dffb0"
	var r0 := 1.3
	var r1 := 3.3
	for i in range(1, 8):
		for half in 2:
			var a := -PI * 0.5 + (i + (half - 1) * 0.5) * PI * 0.25
			var b := a + PI * 0.125
			if half == 0:
				a += 0.025
			else:
				b -= 0.025
			var u := Vector3(cos(a), 0, sin(a))
			var w := Vector3(cos(b), 0, sin(b))
			var f := Vector3(0, -0.2, 0)
			quad(u * r0 + f, w * r0 + f, w * r1 + f, u * r1 + f, body if i % 2 or k != "toon" else "e08a00", 0.06 if k != "toon" else 0.3)
			quad(w * r0 - f, u * r0 - f, u * r1 - f, w * r1 - f, body)
			for rr: Vector2 in [Vector2(r0, r0 + 0.16), Vector2(r1 - 0.2, r1)]:
				var g := Vector3(0, -0.24, 0)
				quad(u * rr.x + g, w * rr.x + g, w * rr.y + g, u * rr.y + g, edge, 0.9 if k != "toon" else 0.0)
		# значок опасности посередине сектора: шеврон к оси
		var from := _v.size()
		beam(Vector3(-0.36, 0, 0), Vector3(0, 0.3, 0), 0.13, hot, 0.8)
		beam(Vector3(0.36, 0, 0), Vector3(0, 0.3, 0), 0.13, hot, 0.8)
		var c := -PI * 0.5 + i * PI * 0.25
		var out := Vector3(cos(c), 0, sin(c))
		turn(from, Transform3D(Basis(Vector3(-out.z, 0, out.x), -out, Vector3(0, -1, 0)), out * 2.3 + Vector3(0, -0.24, 0)))
	for s: float in [-1.0, 1.0]:
		var a := -PI * 0.5 + s * PI * 0.125
		var d := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-d.z, 0, d.x) * 0.09
		var f := Vector3(0, -0.28, 0)
		quad(d * r0 - side + f, d * r0 + side + f, d * r1 + side + f, d * r1 - side + f, go, 1.3)
	face_ring(Vector3(0, -0.1, 0), r0 + 0.02, 0.1, 0.24, body if k != "toon" else INK, 24)


## Попутная машина «Неонового шоссе»: игрок видит её сзади.
func _auto() -> void:
	box(Vector3(0, 0, 0.5), Vector3(1.42, 2.5, 0.52), body)
	box(Vector3(0, 0.1, 0.92), Vector3(1.1, 1.3, 0.42), "1c2a66", 0.1)
	box(Vector3(0, -0.57, 0.94), Vector3(0.96, 0.04, 0.26), "3a5bd0", 0.4)
	box(Vector3(0, 0, 0.78), Vector3(1.48, 2.56, 0.07), edge, 1.0)
	for a in [-1.0, 1.0]:
		box(Vector3(a * 0.73, 0, 0.4), Vector3(0.07, 2.3, 0.12), edge, 0.9)
		box(Vector3(a * 0.46, -1.28, 0.55), Vector3(0.42, 0.06, 0.2), hot, 1.5)
	box(Vector3(0, -1.28, 0.32), Vector3(1.36, 0.06, 0.08), edge, 1.1)
	box(Vector3(0, -1.05, 1.02), Vector3(1.44, 0.24, 0.08), body)
	box(Vector3(0, 0, 0.12), Vector3(1.1, 2.1, 0.08), edge, 0.8)


## Груз на ленте конвейера.
func _cargo() -> void:
	slab(Vector3(0, 0, 0.74), Vector3(1.32, 1.05, 1.2))
	box(Vector3(0, 0, 0.07), Vector3(1.4, 1.15, 0.12), DARK)


func _belt(c: String, dir: float) -> void:
	for i in 3:
		var y := (i - 1) * 1.3
		for a in [-1.0, 1.0]:
			beam(Vector3(a * 0.55, y - 0.35 * dir, 0.03), Vector3(0, y + 0.35 * dir, 0.03), 0.2, c, 0.9)


## Лента вперёд — мятная, назад — серая: обе безопасны, меняется только скорость.
func _belt0() -> void:
	_belt("3dffb0", 1.0)


func _belt1() -> void:
	_belt("c9d2e6", -1.0)


## Подарок: награда сверху.
func _gift() -> void:
	box(Vector3(0, 0, 0), Vector3(0.5, 0.5, 0.44), "7a3dff", 0.3)
	box(Vector3(0, 0, 0.25), Vector3(0.58, 0.58, 0.14), "9a63ff", 0.3)
	for a in [Vector3(0.12, 0.6, 0.6), Vector3(0.6, 0.12, 0.6)]:
		box(Vector3(0, 0, 0.03), a, LEMON, 0.5)
	for a in [-0.13, 0.13]:
		face_ring(Vector3(a, 0, 0.43), 0.14, 0.06, 0.08, LEMON, 10, 0.5)


# --- Живые механизмы ---------------------------------------------------------------------------

func _engine_base() -> void:
	match k:
		"neon":   # реактор: вокруг колонны бегут кольца
			box(Vector3(0, 0, 0.16), Vector3(1.4, 0.95, 0.32), body)
			box(Vector3(0, 0, 0.34), Vector3(1.44, 0.99, 0.06), edge, 1.0)
			box(Vector3(0, 0, 0.85), Vector3(0.36, 0.36, 1.1), "2a3a78", 0.1)
			box(Vector3(0, -0.19, 0.85), Vector3(0.14, 0.04, 0.95), hot, 1.5)
			box(Vector3(0, 0, 1.46), Vector3(0.7, 0.6, 0.16), body)
			box(Vector3(0, 0, 1.56), Vector3(0.74, 0.64, 0.05), edge, 1.0)
		"space":
			for i in 5:
				var a := TAU * i / 5.0
				spike(Vector3(cos(a) * 0.45, sin(a) * 0.32, 0), 0.2, 0.62, body if i % 2 else edge, 0.4, 4, Vector3(cos(a) * 0.2, sin(a) * 0.12, 0))
			box(Vector3(0, 0, 0.1), Vector3(1.0, 0.7, 0.2), body)
		"toon":   # чёртик из табакерки
			box(Vector3(0, 0, 0.42), Vector3(1.34, 0.9, 0.8), body, 0.12)
			ink(Vector3(0, 0, 0.42), Vector3(1.34, 0.9, 0.8))
			face_ring(Vector3(0, -0.5, 0.42), 0.3, 0.29, 0.05, hot, 10, 0.4, 0.5)
		"deco":
			box(Vector3(0, 0, 0.16), Vector3(1.4, 0.95, 0.32), body)
			box(Vector3(0, 0, 0.34), Vector3(1.46, 1.0, 0.06), edge, 0.35)
			box(Vector3(0, 0.12, 0.85), Vector3(1.1, 0.5, 1.1), "2a2320")
			for x in [-0.55, 0.55]:
				box(Vector3(x, 0.05, 0.85), Vector3(0.1, 0.62, 1.2), edge, 0.3)
			for j in 3:
				box(Vector3(0, 0.12, 1.42 + j * 0.1), Vector3(1.16 - j * 0.3, 0.56 - j * 0.12, 0.1), edge if j % 2 == 0 else BRASS, 0.3)
		_:   # двигатель с двумя поршнями
			box(Vector3(0, 0, 0.34), Vector3(1.4, 0.95, 0.68), body)
			box(Vector3(0, 0, 0.7), Vector3(1.46, 1.0, 0.1), DARK)
			for i in 5:
				box(Vector3((i - 2) * 0.28, -0.49, 0.36), Vector3(0.14, 0.04, 0.44), edge if i % 2 == 0 else INK, 0.3 if i % 2 == 0 else 0.0)
			for x in [-0.62, 0.62]:
				box(Vector3(x, 0.3, 1.0), Vector3(0.12, 0.16, 1.1), STEEL)


func _engine_a() -> void:
	match k:
		"neon":
			ring(Vector3(0, 0, 0.05), 0.66, 0.1, 0.12, edge, 18, 0.9)
			for i in 3:
				var a := TAU * i / 3.0
				box(Vector3(cos(a), sin(a), 0) * 0.62, Vector3(0.24, 0.24, 0.24), hot, 1.4, a)
		"space":
			spike(Vector3.ZERO, 0.4, 0.7, edge, 0.75, 6)
			spike(Vector3.ZERO, 0.4, -0.55, hot, 0.5, 6)
		"toon":
			for j in 3:
				ring(Vector3(0, 0, -0.12 - j * 0.14), 0.2, 0.06, 0.05, INK, 10)
			face_ring(Vector3(0, 0.03, 0.28), 0.56, 0.55, 0.1, INK, 16, 0.0, 0.62)
			face_ring(Vector3(0, -0.05, 0.28), 0.46, 0.45, 0.06, hot, 16, 0.45, 0.62)
			for x in [-0.12, 0.12]:
				box(Vector3(x, -0.12, 0.34), Vector3(0.08, 0.04, 0.16), INK)
			box(Vector3(0, -0.12, 0.17), Vector3(0.28, 0.04, 0.06), INK)
		"deco":
			_toothed(0.46, 10, edge, BRASS)
		_:
			box(Vector3(0, 0, 0.12), Vector3(0.5, 0.56, 0.42), "9fa7b4", 0.05)
			box(Vector3(0, 0, 0.34), Vector3(0.56, 0.62, 0.08), hot, 0.9)
			box(Vector3(0, 0, -0.2), Vector3(0.16, 0.16, 0.4), STEEL)


func _engine_b() -> void:
	if k == "space":
		face_ring(Vector3.ZERO, 0.68, 0.07, 0.07, hot, 12, 1.0)
		for i in 2:
			box(Vector3(0.65 * (1.0 if i else -1.0), 0, 0), Vector3(0.16, 0.16, 0.16), edge, 1.2)
	else:
		_toothed(0.28, 8, BRASS, edge)


## Шестерня лицом к игроку, центр в нуле.
func _toothed(r: float, teeth: int, rim: String, inner: String) -> void:
	face_ring(Vector3.ZERO, r, r * 0.4, 0.14, rim, teeth * 2, 0.2)
	for i in teeth:
		var from := _v.size()
		box(Vector3(0, 0, r * 1.1), Vector3(r * 0.34, 0.14, r * 0.3), rim, 0.2)
		if i % 2 == 0:
			box(Vector3(0, 0, r * 0.4), Vector3(r * 0.16, 0.1, r * 0.6), inner, 0.2)
		turn(from, Transform3D(Basis(Vector3(0, 1, 0), TAU * i / teeth), Vector3.ZERO))
	face_ring(Vector3(0, -0.08, 0), r * 0.26, r * 0.25, 0.1, hot, 8, 0.9)


func _drum_frame() -> void:
	for a in [-1.52, 1.52]:
		box(Vector3(a, 0, 0.62), Vector3(0.3, 0.56, 1.24), body if k != "toon" else INK)
		box(Vector3(a, 0, 1.28), Vector3(0.4, 0.66, 0.12), edge if k != "toon" else hot, 0.8)
		face_ring(Vector3(a, -0.3, 0.72), 0.13, 0.12, 0.05, hot, 8, 1.0)


## Барабан поперёк двух полос: крутится навстречу, зубья — цвета опасности мира.
func _drum() -> void:
	for i in 8:
		var from := _v.size()
		box(Vector3(0, 0, 0.34), Vector3(2.7, 0.3, 0.12), body if i % 2 else (edge if k == "toon" else "2b3350"), 0.05)
		for j in 5:
			if (i + j) % 2 == 0:
				var x := (j - 2) * 0.56
				if k in ["space", "deco"]:
					spike(Vector3(x, 0, 0.36), 0.12, 0.24, edge, 0.8, 4)
				else:
					box(Vector3(x, 0, 0.45), Vector3(0.24, 0.14, 0.16), edge if k != "toon" else hot, 0.9)
		turn(from, Transform3D(Basis(Vector3(1, 0, 0), TAU * i / 8.0), Vector3.ZERO))


func _swing_frame() -> void:
	var c := body if k != "toon" else "5b46a8"
	for a in [-1.0, 1.0]:   # ширина единичная: рамку растягивает сцена
		box(Vector3(a, 0.2, 2.6), Vector3(0.07, 0.4, 5.2), c)
		for j in 4:
			box(Vector3(a, -0.02, 0.6 + j * 1.2), Vector3(0.09, 0.06, 0.14), edge, 0.7 if k != "toon" else 0.0)
	box(Vector3(0, 0.2, 5.2), Vector3(2.1, 0.5, 0.36), c)
	box(Vector3(0, -0.06, 5.2), Vector3(1.98, 0.05, 0.1), edge, 0.9)


func _swing_marks() -> void:
	box(Vector3(0, -0.1, SWING_Z), Vector3(0.4, 0.3, 0.4), hot, 0.6)
	# дорожка на полу показывает, докуда достаёт молот
	motion = FLASH
	for a in [-1.7, 1.7]:
		box(Vector3(a, 0, 0.03), Vector3(0.1, 1.2, 0.05), hot, 1.1)
	motion = STATIC


func _swing() -> void:
	var z := -SWING_L
	box(Vector3(0, 0, z * 0.5), Vector3(0.13, 0.13, SWING_L - 0.6), STEEL if k != "deco" else edge, 0.1)
	match k:
		"space":
			for i in 6:
				var from := _v.size()
				spike(Vector3.ZERO, 0.24, 0.74, edge if i % 2 else hot, 0.7, 4)
				turn(from, Transform3D(Basis(Vector3(0, 1, 0), TAU * i / 6.0), Vector3(0, 0, z)))
			spike(Vector3(0, 0, z), 0.4, 0.5, hot, 0.8, 6)
		"toon":
			face_ring(Vector3(0, 0.12, z), 0.76, 0.75, 0.5, INK, 18)
			face_ring(Vector3(0, -0.16, z), 0.66, 0.65, 0.1, "ff3d5a", 18, 0.25)
			face_ring(Vector3(0, -0.24, z), 0.42, 0.41, 0.06, hot, 12, 0.45, 0.6)
		"deco":
			face_ring(Vector3(0, 0.1, z), 0.72, 0.71, 0.36, body, 16)
			face_ring(Vector3(0, -0.12, z), 0.74, 0.16, 0.2, edge, 16, 0.45)
			face_ring(Vector3(0, -0.2, z), 0.3, 0.29, 0.1, hot, 8, 0.9)
		_:
			slab(Vector3(0, 0, z), Vector3(1.36, 0.9, 1.0))


# --- Хрупкие предметы -----------------------------------------------------------------------------

## Зелёная рамка везде значит «безопасно»: так же помечены платформы и разгонные плиты.
func _crate_frame() -> void:
	for a in [-0.8, 0.8]:
		box(Vector3(a, 0, 0.72), Vector3(0.09, 0.12, 1.44), "2be07f", 0.12)
	box(Vector3(0, 0, 1.46), Vector3(1.69, 0.12, 0.08), "2be07f", 0.25)
	box(Vector3(0, 0, 0.04), Vector3(1.69, 0.16, 0.08), "1f8a58", 0.3)


func _crate_pane() -> void:
	match k:
		"neon":   # энергетический барьер
			for i in 3:
				box(Vector3((i - 1) * 0.5, 0, 0.74), Vector3(0.46, 0.05, 1.3), "7be9ff", 0.4)
		"space":   # хрупкие кристаллы
			for i in 5:
				spike(Vector3((i - 2) * 0.3, 0.05 * (i % 2), 0.04), 0.19, 1.3 - 0.16 * absf(i - 2.0), "bff4ff" if i % 2 else "cf9dff", 0.6, 5)
		"toon":   # картонные блоки
			for q in [Vector3(-0.37, 0, 0.42), Vector3(0.37, 0, 0.42), Vector3(0, 0, 1.08)]:
				box(q, Vector3(0.64, 0.4, 0.6), "35c4ff" if q.x < 0.0 else ("fff066" if q.x > 0.0 else "7dff9a"), 0.25)
				ink(q, Vector3(0.64, 0.4, 0.6), 0.06)
		"deco":   # витраж
			for i in 7:
				var a := (i - 3) * 0.42
				var from := _v.size()
				box(Vector3(0, 0, 0.62), Vector3(0.22, 0.04, 1.1), ["ffd98a", "8fe8c8", "ffb46a"][i % 3], 0.45)
				turn(from, Transform3D(Basis(Vector3(0, 1, 0), a * 0.55), Vector3(0, 0, 0.1)))
		_:   # панель из тонкого листа
			for i in 4:
				box(Vector3((i - 1.5) * 0.38, 0, 0.74), Vector3(0.36, 0.05, 1.32), "aeb8c6" if i % 2 else "8d97a8", 0.08)
				for j in 3:
					box(Vector3((i - 1.5) * 0.38, -0.03, 0.36 + j * 0.38), Vector3(0.12, 0.02, 0.12), "3dff9a", 0.4)


## Осколок для обломков: у каждого мира свой.
func _shard() -> void:
	match k:
		"neon":
			quad(Vector3(-0.5, 0, -0.4), Vector3(0.5, 0, -0.3), Vector3(0.1, 0.05, 0.55), Vector3(0.1, 0.05, 0.55), "ffffff", 0.9)
			quad(Vector3(-0.3, 0.02, 0.1), Vector3(0.2, 0.02, -0.5), Vector3(0.45, 0.06, 0.3), Vector3(0.45, 0.06, 0.3), "ffffff", 0.5)
		"space":
			spike(Vector3(0, 0, -0.1), 0.24, 0.8, "ffffff", 0.7, 4)
			spike(Vector3(0, 0, 0.1), 0.24, -0.5, "ffffff", 0.4, 4)
		"toon":
			box(Vector3.ZERO, Vector3(0.6, 0.6, 0.6), "ffffff", 0.3)
			ink(Vector3.ZERO, Vector3(0.6, 0.6, 0.6), 0.14)
		"deco":
			face_ring(Vector3.ZERO, 0.5, 0.26, 0.16, "ffffff", 12, 0.5, 0.78)
		_:
			box(Vector3.ZERO, Vector3(0.9, 0.08, 0.5), "ffffff", 0.25)
			box(Vector3(0.2, 0, 0.3), Vector3(0.12, 0.12, 0.5), "ffffff", 0.1)


# --- Транспорт, мосты, вывески ----------------------------------------------------------------------

func _car() -> void:
	match k:
		"neon":   # летающее такси, нос к −Y
			box(Vector3.ZERO, Vector3(0.95, 2.2, 0.36), "26356e")
			box(Vector3(0, 0.1, 0.3), Vector3(0.74, 1.05, 0.3), "0e1838")
			box(Vector3(0, 0, -0.2), Vector3(1.05, 1.9, 0.07), CYAN, 1.2)
			for a in [-0.33, 0.33]:
				box(Vector3(a, -1.12, 0.0), Vector3(0.2, 0.06, 0.12), "fffbe0", 2.0)
				box(Vector3(a, 1.12, 0.0), Vector3(0.22, 0.08, 0.12), PINK, 1.8)
		"space":   # разведчик с крыльями-лезвиями
			spike(Vector3(0, 0, -0.1), 0.36, 0.7, "8f7bff", 0.3, 6)
			for a in [-1.0, 1.0]:
				quad(Vector3(0, -1.3, 0), Vector3(a * 1.5, 0.9, 0.12), Vector3(a * 0.3, 0.8, 0), Vector3(a * 0.3, 0.8, 0), "dff8ff", 0.35)
				box(Vector3(a * 0.4, 0.95, 0), Vector3(0.2, 0.5, 0.2), CYAN, 1.8)
			ring(Vector3(0, 0.1, 0), 0.95, 0.08, 0.07, "ff62ee", 12, 1.1)
		"toon":   # ракета
			for j in 5:
				var from := _v.size()
				var r: float = [0.2, 0.42, 0.5, 0.48, 0.34][j]
				ring(Vector3.ZERO, r + 0.05, r + 0.04, 0.5, INK if j == 4 else ["ff3d5a", "fff6c8", "fff6c8", "35b6ff"][mini(j, 3)], 10, 0.2)
				turn(from, Transform3D(Basis(Vector3.RIGHT, Vector3(0, 0, 1), Vector3(0, -1, 0)), Vector3(0, -1.0 + j * 0.48, 0)))
			for a in [-1.0, 1.0]:
				box(Vector3(a * 0.62, 1.0, 0), Vector3(0.5, 0.6, 0.1), "ff3d5a", 0.2)
			box(Vector3(0, 1.6, 0), Vector3(0.36, 0.7, 0.36), LEMON, 1.2)
		"deco":   # дирижабль
			for j in 6:
				var from := _v.size()
				var r := 0.75 * sin(PI * (j + 0.7) / 6.6)
				ring(Vector3.ZERO, r, r - 0.01, 0.62, GOLD if j % 2 else BRASS, 10, 0.22)
				turn(from, Transform3D(Basis(Vector3.RIGHT, Vector3(0, 0, 1), Vector3(0, -1, 0)), Vector3(0, -1.5 + j * 0.6, 0)))
			box(Vector3(0, 0, -0.9), Vector3(0.4, 1.1, 0.34), "2a1c14")
			box(Vector3(0, -0.56, -0.86), Vector3(0.3, 0.04, 0.16), IVORY, 1.6)
			for a in [-1.0, 1.0]:
				box(Vector3(a * 0.55, 1.7, 0), Vector3(0.7, 0.4, 0.06), GOLD, 0.3)
		_:   # грузовой дрон с ящиком
			box(Vector3.ZERO, Vector3(0.8, 0.8, 0.22), "3a3f4d")
			for a in [-1.0, 1.0]:
				for b in [-1.0, 1.0]:
					beam(Vector3(0, 0, 0.05), Vector3(a * 0.85, b * 0.85, 0.05), 0.09, STEEL)
					ring(Vector3(a * 0.85, b * 0.85, 0.12), 0.42, 0.06, 0.05, LEMON, 10, 0.5)
			box(Vector3(0, 0, -0.75), Vector3(0.8, 0.8, 0.7), "d9541e", 0.1)
			box(Vector3(0, -0.42, -0.75), Vector3(0.5, 0.04, 0.12), LEMON, 0.6)
			box(Vector3(0, -0.42, 0.0), Vector3(0.5, 0.04, 0.1), "ff4a2a", 1.8)


## Половина моста над трассой: от середины вправо. Вторая — такая же, повёрнутая.
func _bridge() -> void:
	var c: String = {"neon": "1a2658", "space": "2a1458", "toon": "ff3d5a", "deco": "17120f", "plastic": "3a3f4d"}[k]
	var l: String = {"neon": CYAN, "space": "ff62ee", "toon": INK, "deco": GOLD, "plastic": "ffc414"}[k]
	var li := 0.0 if k == "toon" else 0.9
	box(Vector3(8.0, 0, 0), Vector3(16.0, 2.4, 0.5), c, 0.05)
	for y in [-1.2, 1.2]:
		box(Vector3(8.0, y, 0.3), Vector3(16.0, 0.1, 0.12), l, li)
	box(Vector3(8.0, -1.24, -0.18), Vector3(16.0, 0.06, 0.08), l, li * 0.7)
	for i in 7:
		var x := 1.2 + i * 2.3
		beam(Vector3(x - 0.9, 0, -0.35), Vector3(x + 0.9, 0, -0.35), 0.22, l, li * 0.3)
		box(Vector3(x, -1.2, 0.55), Vector3(0.1, 0.1, 0.6), c, 0.1)
	box(Vector3(0.12, 0, 0), Vector3(0.24, 2.6, 0.7), hot, 0.9)
	box(Vector3(14.5, 0, -9.0), Vector3(1.4, 1.8, 18.0), c, 0.05)
	motion = FLASH
	box(Vector3(0.12, -1.35, 0.1), Vector3(0.3, 0.1, 0.3), "ff4a3a", 1.6)
	motion = STATIC


func _bridge_car() -> void:
	var c: String = {"neon": "becfff", "space": "dff8ff", "toon": LEMON, "deco": GOLD, "plastic": "d9541e"}[k]
	for i in 3:
		box(Vector3((i - 1) * 1.9, 0, 0.25), Vector3(1.7, 1.0, 0.8), c, 0.1)
		box(Vector3((i - 1) * 1.9, -0.52, 0.36), Vector3(1.3, 0.04, 0.3), "fff3c0" if k != "neon" else CYAN, 1.2)


## Рамка рекламного щита 5.4×1.35 на мачте. Сам экран — отдельной поверхностью.
func _board() -> void:
	var w := 5.6
	var c: String = {"neon": DARK, "space": "2a1458", "toon": INK, "deco": "17120f", "plastic": "20242e"}[k]
	box(Vector3(0, 0.14, 0), Vector3(w + 0.3, 0.24, 1.75), c)
	for z in [-0.88, 0.88]:
		box(Vector3(0, 0, z), Vector3(w + 0.36, 0.2, 0.08), edge if k != "toon" else hot, 0.9)
	for x in [-1.0, 1.0]:
		box(Vector3(x * (w * 0.5 + 0.18), 0, 0), Vector3(0.08, 0.2, 1.84), edge if k != "toon" else hot, 0.9)
		if k == "deco":
			for j in 3:
				box(Vector3(x * (1.5 - j * 0.4), 0.1, 1.05 + j * 0.16), Vector3(1.9 - j * 0.5, 0.2, 0.14), GOLD, 0.35)


func _board_mast() -> void:
	_board()
	var c: String = {"neon": "1a2658", "space": "3a2478", "toon": INK, "deco": "2a2320", "plastic": STEEL}[k]
	box(Vector3(0, 0.3, -6.0), Vector3(0.36, 0.36, 10.4), c)
	motion = FLASH
	box(Vector3(0, 0.1, 1.06), Vector3(0.2, 0.2, 0.2), "ff4a3a", 1.4)
	motion = STATIC


## Большой щит над дорогой.
func _board_gate() -> void:
	_board()
	var c: String = {"neon": "1a2658", "space": "3a2478", "toon": INK, "deco": "2a2320", "plastic": STEEL}[k]
	for x in [-1.0, 1.0]:
		box(Vector3(x * 4.6, 0.3, -4.4), Vector3(0.4, 0.5, 11.0), c)
		box(Vector3(x * 3.7, 0.3, 0.0), Vector3(1.9, 0.3, 0.3), c)
		box(Vector3(x * 4.6, 0.02, -3.4), Vector3(0.12, 0.06, 6.0), edge, 0.9 if k != "toon" else 0.0)


# --- Декорации событий --------------------------------------------------------------------------------

func _set_ring() -> void:
	match k:
		"neon":
			face_ring(Vector3.ZERO, 6.9, 0.22, 0.3, CYAN, 6, 1.4)
			face_ring(Vector3(0, -0.1, 0), 6.5, 0.1, 0.2, PINK, 6, 1.6)
		"space":
			face_ring(Vector3.ZERO, 9.5, 0.16, 0.2, "aa80ff", 40, 1.0)
			for i in 10:
				var a := TAU * i / 10.0
				spike(Vector3(cos(a) * 9.4, 0, sin(a) * 9.4), 0.3, 1.1, "dff8ff" if i % 2 else "ff62ee", 0.8, 4)
		_:   # золотая шестерня вокруг всей дороги
			face_ring(Vector3.ZERO, 7.2, 0.7, 0.5, BRASS, 40, 0.15)
			face_ring(Vector3(0, -0.28, 0), 7.0, 0.12, 0.1, GOLD, 40, 0.9)
			face_ring(Vector3(0, -0.28, 0), 6.6, 0.08, 0.1, IVORY, 40, 0.8)
			for i in 20:
				var from := _v.size()
				box(Vector3(0, 0, 7.45), Vector3(0.9, 0.5, 0.7), GOLD, 0.3)
				turn(from, Transform3D(Basis(Vector3(0, 1, 0), TAU * i / 20.0), Vector3.ZERO))


func _set_inner() -> void:
	face_ring(Vector3.ZERO, 6.15, 0.14, 0.2, GOLD, 32, 0.7)
	for i in 8:
		var a := TAU * i / 8.0
		box(Vector3(cos(a) * 6.1, -0.1, sin(a) * 6.1), Vector3(0.42, 0.42, 0.42), hot if i % 2 == 0 else IVORY, 1.0)


## Стенки неонового тоннеля: световые линии вдоль рёбер шестигранника.
func _set_tube() -> void:
	for i in 6:
		var a := TAU * i / 6.0
		var p := Vector3(cos(a) * 6.8, 4.0, 1.6 + sin(a) * 6.8)
		box(p, Vector3(0.12, 8.0, 0.12), CYAN if i % 2 == 0 else PINK, 1.3)
		var b := TAU * (i + 0.5) / 6.0
		if sin(b) > -0.3:   # полупрозрачных стен нет: только частые бегущие штрихи
			motion = FLASH
			for j in 4:
				box(Vector3(cos(b) * 6.0, j * 2.0 + 1.0, 1.6 + sin(b) * 6.0), Vector3(0.1, 0.9, 0.1), "a978ff", 1.2)
			motion = STATIC


func _set_cube() -> void:
	var h := 1.3
	for a in [-1.0, 1.0]:
		for b in [-1.0, 1.0]:
			box(Vector3(0, a * h, b * h), Vector3(h * 2.0, 0.12, 0.12), CYAN, 0.55)
			box(Vector3(a * h, 0, b * h), Vector3(0.12, h * 2.0, 0.12), "ff62ee", 0.55)
			box(Vector3(a * h, b * h, 0), Vector3(0.12, 0.12, h * 2.0), "aa80ff", 0.6)
	spike(Vector3.ZERO, 0.5, 0.9, "b9a4ff", 0.35, 5)
	spike(Vector3.ZERO, 0.5, -0.9, "7ad8ff", 0.3, 5)


func _set_burst() -> void:
	face_ring(Vector3(0, 0.12, 0), 2.7, 2.69, 0.1, INK, 26, 0.0, 0.62)
	face_ring(Vector3(0, 0, 0), 2.4, 2.39, 0.1, "ff3d5a", 26, 0.4, 0.62)
	face_ring(Vector3(0, -0.12, 0), 1.75, 1.74, 0.1, LEMON, 22, 0.55, 0.64)
	face_ring(Vector3(0, -0.24, 0), 1.0, 0.99, 0.1, "fff6c8", 18, 0.7, 0.7)
	for i in 6:
		var a := TAU * (i + 0.5) / 6.0
		box(Vector3(cos(a) * 3.0, -0.1, sin(a) * 3.0), Vector3(0.4, 0.4, 0.4), ["35b6ff", LEMON, "ff3d5a"][i % 3], 0.4)


func _set_frame() -> void:
	for s in [-1.0, 1.0]:
		for x in [4.5, 6.9]:
			box(Vector3(s * x, 0, 2.6), Vector3(0.36, 0.8, 8.4), "3a3f4d")
		box(Vector3(s * 5.7, 0, 0.1), Vector3(2.2, 1.5, 0.5), "20242e")
	box(Vector3(0, 0, 6.8), Vector3(14.6, 1.1, 0.8), "566375")
	box(Vector3(0, -0.58, 6.8), Vector3(14.0, 0.06, 0.24), "ffc414", 0.5)
	motion = FLASH
	for i in 5:
		box(Vector3((i - 2) * 2.9, -0.6, 6.3), Vector3(0.4, 0.2, 0.22), AMBER, 1.6)
	motion = STATIC


func _set_head() -> void:
	box(Vector3(0, 0, 0.85), Vector3(1.9, 1.3, 1.3), "cc5a19", 0.08)
	box(Vector3(0, -0.68, 0.85), Vector3(1.6, 0.06, 0.3), LEMON, 0.7)
	box(Vector3(0, 0, 0.2), Vector3(2.0, 1.4, 0.16), "9fa7b4", 0.1)
	box(Vector3(0, 0, 3.6), Vector3(0.44, 0.44, 4.4), "9fa7b4", 0.05)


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
