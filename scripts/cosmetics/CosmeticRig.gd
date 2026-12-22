class_name CosmeticRig
extends Node3D
## 3D-модели косметики: ауры вокруг шара, компаньоны рядом с ним и навесные детали шаров.
## Только картинка: столкновений нет. Чтобы не закрывать препятствия, компаньон летит позади
## и чуть выше шара, а ауры не выходят за LIMIT радиусов (впереди — за FRONT).
## Оси как у шара: +Y — вперёд, +Z — к камере, единица модели — радиус шара.

const R := BallView3D.R
const LIMIT := 2.4        # радиусов шара от центра
const FRONT := 1.75       # вперёд по ходу
const PET_SCALE := 0.62   # компаньон меньше шара
const PET_SPOT := Vector3(2.3, -2.0, 1.0)   # радиусов: вбок, назад, вверх

var item: Dictionary = {}
var is_pet := false
var free_fly := false     # модель летает сама (эффект победы), место рядом с шаром не держит
var c1 := Color.WHITE
var c2 := Color.WHITE

var _anim: Array[Callable] = []      # func(t, dt)
var _t := 0.0
var _mats: Array[ShaderMaterial] = []
var _side := 1.0
var _hop := 0.0
var _pole := Color.WHITE
var _root := Node3D.new()


static func make(it: Dictionary) -> CosmeticRig:
	var r := CosmeticRig.new()
	r.item = it
	r.is_pet = it.get("cat", "") == "pet"
	r.c1 = it.get("c1_c", it.get("core_c", Color.WHITE))
	r.c2 = it.get("c2_c", it.get("glow_c", Color.WHITE))
	r.add_child(r._root)
	r._root.scale = Vector3.ONE * R * (PET_SCALE if r.is_pet else 1.0)
	var fn := "_" + str(it["model"])
	if r.has_method(fn):
		r.call(fn)
	else:
		push_error("[CosmeticRig] нет модели " + fn)
	return r


## Навесные детали шара (skins.json → parts).
static func parts(sk: Dictionary) -> CosmeticRig:
	var r := CosmeticRig.new()
	r.item = sk
	r.c1 = sk.get("core_c", Color.WHITE)
	r.c2 = sk.get("glow_c", Color.WHITE)
	r.add_child(r._root)
	r._root.scale = Vector3.ONE * R
	for p in sk.get("parts", []):
		r.call("_p_" + str(p))
	return r


func set_pole(c: Color) -> void:
	_pole = c
	for m in _mats:
		m.set_shader_parameter("pole", c)


## Полюс сменился: модель подпрыгивает.
func react() -> void:
	_hop = 1.0


## Каждый кадр. toward — куда сместить компаньона, чтобы он был со стороны свободного места (±1).
func tick(dt: float, pole: Color, toward: Vector3) -> void:
	_t += dt
	_hop = move_toward(_hop, 0.0, dt * 2.6)
	if pole != _pole:
		set_pole(pole)
	for f in _anim:
		f.call(_t, dt)
	if free_fly:
		return
	if is_pet:
		if toward.x != 0.0:
			_side = move_toward(_side, signf(toward.x), dt * 3.5)
		var s := _side
		_root.position = Vector3(PET_SPOT.x * s, PET_SPOT.y - 0.5 * (1.0 - s * s), PET_SPOT.z + 0.22 * sin(_t * 2.6) + 0.7 * sin(_hop * PI)) * R
		_root.rotation = Vector3(0.0, 0.18 * sin(_t * 1.7), -0.22 * s + 0.10 * sin(_t * 1.3))
	else:
		_root.scale = Vector3.ONE * R * (1.0 + 0.10 * sin(_hop * PI))


# --- Помощники --------------------------------------------------------------------

func _node(k: CosmeticKit, holo: bool = false, parent: Node3D = null) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = k.mesh()
	var mat: ShaderMaterial = null
	for x in _mats:
		if x.get_meta("holo") == holo:
			mat = x
	if mat == null:
		mat = ShaderMaterial.new()
		mat.shader = preload("res://shaders/cosmetic_holo.gdshader") if holo else preload("res://shaders/cosmetic.gdshader")
		mat.set_meta("holo", holo)
		if holo:   # строки развёртки — только у голограмм, у газа и света их нет
			mat.set_shader_parameter("lines", 60.0 if str(item.get("model", "")) in ["wings", "shield", "ufo"] else 0.0)
		_mats.append(mat)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent else _root).add_child(m)
	return m


func _k() -> CosmeticKit:
	return CosmeticKit.new()


# --- Ауры -------------------------------------------------------------------------

func _wings() -> void:   # голографические крылья: три пера с каждой стороны
	for s in [-1.0, 1.0]:
		var k := _k()
		for i in 4:
			var a := 0.55 - i * 0.36
			var d := Vector3(s * cos(a), sin(a) - 0.35, 0.0).normalized()
			var side := Vector3(-d.y, d.x, 0) * 0.24
			var l := 1.75 - i * 0.2
			var o := Vector3(s * 0.55, -0.35, 0.0)
			k.poly([o, o + d * l * 0.55 + side, o + d * l, o + d * l * 0.6 - side], c1.lerp(c2, i / 3.0), 0.85 - 0.08 * i)
			k.poly([o, o + d * l * 0.5 + side * 0.25, o + d * l * 0.95, o + d * l * 0.5 - side * 0.25], Color.WHITE, 0.5)
		var w := _node(k, true)
		w.position.z = 0.25
		_anim.append(func(t: float, _dt: float) -> void: w.rotation = Vector3(0.35, -s * (0.35 + 0.38 * sin(t * 5.0)), 0.0))


func _shield() -> void:   # соты на полусфере, вращаются
	var k := _k()
	for i in 26:
		var y := 1.0 - 2.0 * (i + 0.5) / 26.0
		var a := i * 2.39996
		var d := Vector3(cos(a) * sqrt(1 - y * y), sin(a) * sqrt(1 - y * y), y)
		var b := Basis.looking_at(-d, Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT)
		var pts: Array = []
		for j in 6:
			pts.append(d * 1.62 + b * (Vector3(cos(TAU * j / 6.0), sin(TAU * j / 6.0), 0) * 0.30))
		k.poly(pts, c1 if i % 3 else c2, 0.42 if i % 3 else 0.7)
	var m := _node(k, true)
	_anim.append(func(t: float, _dt: float) -> void: m.rotation = Vector3(0.3 * sin(t * 0.7), t * 0.6, t * 0.4))


func _planets() -> void:
	var data := [[1.75, 0.26, c1, 1.7, 0.0], [2.05, 0.20, c2, -1.15, 2.1], [1.55, 0.15, Color("d8f0ff"), 2.4, 4.0]]
	for q in data:
		var piv := Node3D.new()
		_root.add_child(piv)
		piv.rotation = Vector3(0.5 - 0.35 * q[4] / 4.0, 0.25 * sin(q[4]), 0)
		var k := _k().ball(Vector3(q[0], 0, 0), Vector3.ONE * q[1], q[2], 0.25)
		if q[4] == 0.0:
			k.ring(Vector3(q[0], 0, 0), 0.42, 0.035, Color("fff0d0"), 0.5, false, Vector3(1.0, 0.3, 0), 20)
		else:
			k.ball(Vector3(q[0] - q[1] * 0.4, -q[1] * 0.3, q[1] * 0.75), Vector3.ONE * q[1] * 0.35, (q[2] as Color).darkened(0.35))
		var m := _node(k, false, piv)
		_anim.append(func(t: float, _dt: float) -> void: m.rotation.z = q[4] + t * q[3])


func _nebula() -> void:   # два газовых рукава
	var k := _k()
	for arm in 2:
		for i in 26:
			var u := i / 26.0
			var a := arm * PI + u * 3.6
			var r := 1.25 + u * 0.95
			var w := 0.24 * sin(PI * minf(1.0, u * 1.1 + 0.05))
			var a2 := arm * PI + (u + 1.0 / 26.0) * 3.6
			var r2 := r + 0.95 / 26.0
			k.poly([Vector3(cos(a), sin(a), 0) * (r - w), Vector3(cos(a), sin(a), 0.1) * (r + w), Vector3(cos(a2), sin(a2), 0.1) * (r2 + w), Vector3(cos(a2), sin(a2), 0) * (r2 - w)],
					c1.lerp(c2, u), 0.75 * (1.0 - u) + 0.08)
	var m := _node(k, true)
	var s := _k()
	for i in 9:
		var a := i * 2.4
		s.ball(Vector3(cos(a), sin(a), 0.15 * sin(i * 3.0)) * (1.35 + 0.09 * i), Vector3.ONE * 0.05, Color.WHITE, 1.0, false, 6)
	var st := _node(s)
	_anim.append(func(t: float, _dt: float) -> void:
		m.rotation = Vector3(0.45, 0.0, t * 1.1)
		st.rotation = Vector3(0.45, 0.0, t * 0.7))


func _asteroids() -> void:
	var k := _k()
	for i in 12:
		var a := TAU * i / 12.0 + 0.2 * sin(i * 5.0)
		var r := 1.75 + 0.18 * sin(i * 2.7)
		var z := 0.10 + 0.06 * sin(i * 1.9)
		k.ball(Vector3(cos(a) * r, sin(a) * r, 0.14 * sin(i * 3.3)), Vector3(z, z * 1.35, z * 0.9), c1.lerp(c2, 0.5 + 0.5 * sin(i * 4.1)), 0.08, false, 6)
	var m := _node(k)
	_anim.append(func(t: float, _dt: float) -> void: m.rotation = Vector3(0.55, 0.15, t * 0.9))


func _propeller() -> void:   # кепка с пропеллером
	var k := _k()
	for i in 6:
		var a := TAU * i / 6.0
		k.poly([Vector3(0, 0, 1.28), Vector3(cos(a) * 0.74, sin(a) * 0.74, 0.86), Vector3(cos(a + TAU / 6.0) * 0.74, sin(a + TAU / 6.0) * 0.74, 0.86)], c1 if i % 2 else c2, 0.15)
	k.cone(Vector3(0, 0, 0.84), 0.80, 0.76, 0.10, c1.darkened(0.2), 0.1, false, Vector3.ZERO, 18)
	k.cone(Vector3(0, 0, 1.42), 0.05, 0.05, 0.34, Color("dfe6f2"))
	_node(k).rotation.x = -0.55
	var pr := _k().ball(Vector3.ZERO, Vector3(0.10, 0.10, 0.07), c2, 0.3)
	for s in [-1.0, 1.0]:
		pr.poly([Vector3(0, 0, 0), Vector3(s * 0.45, 0.13 * s, 0.05), Vector3(s * 0.85, 0.06 * s, 0.03), Vector3(s * 0.8, -0.10 * s, -0.03)], c2 if s > 0 else c1, 0.3)
	var hold := Node3D.new()
	_root.add_child(hold)
	hold.rotation.x = -0.55
	hold.position = hold.basis * Vector3(0, 0, 1.60)
	var m := _node(pr, false, hold)
	_anim.append(func(_t1: float, dt: float) -> void: m.rotation.z += dt * (13.0 + 26.0 * _hop))


func _cat_ears() -> void:
	for s in [-1.0, 1.0]:
		var k := _k()
		k.cone(Vector3(0, 0, 0.28), 0.36, 0.02, 0.62, c2, 0.05, false, Vector3.ZERO, 4)
		k.cone(Vector3(0, -0.10, 0.25), 0.25, 0.02, 0.48, c1, 0.4, false, Vector3.ZERO, 4)
		var m := _node(k)
		var base := Vector3(-0.15, s * 0.52, 0)
		m.position = Vector3(s * 0.60, 0.28, 0.82)
		_anim.append(func(t: float, _dt: float) -> void: m.rotation = base + Vector3(0, s * 0.14 * maxf(0.0, sin(t * 2.0 + s)) * absf(sin(t * 9.0)), 0))
	var tail := _k()
	for i in 9:
		var u := i / 8.0
		tail.ball(Vector3(0.45 * sin(u * 3.4), -0.95 - u * 1.05, 0.12 + 0.35 * u), Vector3.ONE * (0.15 - 0.05 * u), c2 if i < 7 else c1, 0.1, false, 8)
	var tm := _node(tail)
	_anim.append(func(t: float, _dt: float) -> void: tm.rotation.z = 0.32 * sin(t * 3.4))


func _shades() -> void:   # пиксельные очки: крупные чёрные стёкла с бликом
	var k := _k()
	for s in [-1.0, 1.0]:
		k.box(Vector3(s * 0.42, 0, 0.02), Vector3(0.62, 0.40, 0.10), c1, 0.0)
		k.box(Vector3(s * 0.42 - 0.16, 0.08, 0.09), Vector3(0.11, 0.11, 0.02), Color.WHITE, 0.9)
		k.box(Vector3(s * 0.42 - 0.03, -0.03, 0.09), Vector3(0.11, 0.11, 0.02), Color.WHITE, 0.9)
		k.box(Vector3(s * 0.90, 0.10, -0.25), Vector3(0.09, 0.10, 0.62), c1)
	k.box(Vector3(0, 0.12, 0.02), Vector3(1.75, 0.13, 0.12), c2, 0.45)
	var m := _node(k)
	_anim.append(func(t: float, _dt: float) -> void:
		m.position = Vector3(0, -0.40 + 0.02 * sin(t * 2.0), 1.16 + 0.35 * sin(_hop * PI))
		m.rotation = Vector3(0.85, 0, 0.05 * sin(t * 1.4) + _hop * 0.4))


func _digital_eyes() -> void:   # экранные глаза: моргают, щурятся на смене полюса
	var eyes: Array[MeshInstance3D] = []
	for s in [-1.0, 1.0]:
		var k := _k()
		k.box(Vector3.ZERO, Vector3(0.34, 0.50, 0.05), Color("061222"), 0.0)
		k.box(Vector3(0, 0, 0.03), Vector3(0.26, 0.42, 0.04), c1, 0.9)
		k.box(Vector3(0.05, 0.10, 0.06), Vector3(0.09, 0.12, 0.03), c2, 1.0)
		eyes.append(_node(k))
	_anim.append(func(t: float, _dt: float) -> void:
		var blink := fmod(t, 2.7) < 0.12
		var dx := 0.09 * sin(t * 1.3)
		for i in 2:
			var s := -1.0 if i == 0 else 1.0
			eyes[i].position = Vector3(s * 0.34 + dx, -0.36, 1.22)
			eyes[i].rotation = Vector3(0.85, 0, s * 0.45 * sin(_hop * PI))
			eyes[i].scale = Vector3(1, 0.12 if blink else 1.0 - 0.45 * sin(_hop * PI), 1))


func _crown() -> void:
	var k := _k()
	k.ring(Vector3(0, 0, 0), 0.62, 0.075, c1, 0.18, false, Vector3.ZERO, 24)
	for i in 8:
		var a := TAU * i / 8.0
		var o := Vector3(cos(a), sin(a), 0) * 0.62
		var side := Vector3(-sin(a), cos(a), 0) * 0.20
		var tip := o * 1.22 + Vector3(0, 0, 0.52 if i % 2 == 0 else 0.36)
		k.poly([o - side, o + side, tip], c1, 0.22)
		k.ball(tip, Vector3.ONE * 0.085, c2 if i % 2 == 0 else Color("fff1b8"), 0.6, false, 8)
		k.ball(o * 1.1, Vector3.ONE * 0.06, c2, 0.5, false, 6)
	var m := _node(k)
	_mats[0].set_shader_parameter("metal", 0.75)
	_anim.append(func(t: float, _dt: float) -> void:
		m.position = Vector3(0, 0.22, 1.32 + 0.08 * sin(t * 2.2) + 0.4 * sin(_hop * PI))
		m.rotation = Vector3(-0.22, 0.06 * sin(t * 1.6), t * 0.7))


func _clock() -> void:   # циферблат вокруг шара: римские деления, две стрелки и шестерёнки
	var k := _k()
	k.ring(Vector3.ZERO, 1.72, 0.055, c1, 0.45, false, Vector3.ZERO, 40)
	k.ring(Vector3.ZERO, 1.38, 0.025, c2, 0.5, false, Vector3.ZERO, 40)
	for i in 12:
		var a := TAU * i / 12.0
		var big := i % 3 == 0
		k.box(Vector3(cos(a), sin(a), 0) * 1.55, Vector3(0.24, 0.10 if big else 0.045, 0.05), c2 if big else c1, 0.8, false, Vector3(0, 0, a))
	var face := _node(k)
	var h := _node(_k().box(Vector3(0, 0.62, 0), Vector3(0.10, 1.24, 0.05), c1, 0.7).plate("spark", Vector3(0, 1.2, 0.02), 0.20, c1, c1, 0.8))
	var mm := _node(_k().box(Vector3(0, 0.74, 0), Vector3(0.05, 1.48, 0.05), Color.WHITE, 0.9))
	var g1 := _node(_k().plate("gear", Vector3.ZERO, 0.26, c1, c1.darkened(0.45), 0.25, Vector3.ZERO, 0.05))
	var g2 := _node(_k().plate("gear", Vector3.ZERO, 0.19, c2, c1.darkened(0.3), 0.25, Vector3.ZERO, 0.05))
	g1.position = Vector3(1.72, -0.35, 0.02)
	g2.position = Vector3(-1.70, 0.30, 0.02)
	var spin := [0.0]
	_anim.append(func(t: float, dt: float) -> void:
		spin[0] += dt * (1.0 + 16.0 * sin(_hop * PI))   # на смене полюса стрелки срываются с места
		var tilt := Basis.from_euler(Vector3(0.30 + 0.08 * sin(t), 0.10 * cos(t * 0.8), 0))
		face.basis = tilt * Basis(Vector3.BACK, -t * 0.15)
		mm.basis = tilt * Basis(Vector3.BACK, -spin[0] * 1.6)
		h.basis = tilt * Basis(Vector3.BACK, -spin[0] * 0.24)
		for x in [mm, h]:
			x.position = tilt * Vector3(0, 0, -0.03)
		g1.rotation.z = spin[0] * 1.2
		g2.rotation.z = -spin[0] * 1.6)


func _sunhalo() -> void:   # солнечный нимб ар-деко позади шара
	var k := _k()
	for i in 24:
		var a := TAU * i / 24.0
		var d := Vector3(cos(a), sin(a), 0)
		var s := Vector3(-d.y, d.x, 0)
		var l := 2.05 if i % 2 == 0 else 1.72
		k.poly([d * 1.36 - s * 0.05, d * 1.36 + s * 0.05, d * l + s * 0.02, d * l - s * 0.02], c1 if i % 2 == 0 else c2, 0.6)
	k.ring(Vector3.ZERO, 1.34, 0.04, c1, 0.6, false, Vector3.ZERO, 36)
	var m := _node(k)
	_anim.append(func(t: float, _dt: float) -> void:
		m.position = Vector3(0, 0, -0.5)
		m.rotation = Vector3(0.25, 0, t * 0.35)
		m.scale = Vector3.ONE * (0.92 + 0.05 * sin(t * 2.4)))


func _magnet() -> void:   # два наклонных магнитных кольца: половины N и S
	for j in 2:
		var k := _k()
		for i in 28:
			var a := TAU * i / 28.0
			k.box(Vector3(cos(a), sin(a), 0) * (1.62 + 0.24 * j), Vector3(0.13, 0.40, 0.17), (c1 if i < 14 else c2) if i % 14 else Color.WHITE, 0.25, false, Vector3(0, 0, a))
		var m := _node(k)
		var s := 1.0 if j == 0 else -1.0
		_anim.append(func(t: float, _dt: float) -> void: m.basis = Basis.from_euler(Vector3(1.0 * s + 0.12 * sin(t), 0.35 * s, 0)) * Basis(Vector3.BACK, s * t * 2.2 + _hop * PI))


func _hardhat() -> void:
	var k := _k()
	k.ball(Vector3(0, 0, 0.62), Vector3(0.86, 0.90, 0.62), c1, 0.08, false, 18)
	k.box(Vector3(0, 0, 1.22), Vector3(0.20, 1.10, 0.12), c1.lightened(0.15), 0.1)
	k.cone(Vector3(0, -0.06, 0.62), 1.06, 1.00, 0.08, c1.darkened(0.08), 0.05, false, Vector3.ZERO, 22)
	k.cone(Vector3(0, -0.90, 0.92), 0.17, 0.19, 0.16, Color("3a4252"), 0.0, false, Vector3(PI * 0.5, 0, 0))
	k.ball(Vector3(0, -1.0, 0.92), Vector3(0.14, 0.05, 0.14), c2, 1.0)
	var m := _node(k)
	_anim.append(func(_t1: float, _dt: float) -> void: m.rotation = Vector3(-0.72 - 0.4 * sin(_hop * PI), 0, 0.12))


func _turbines() -> void:   # две реактивные турбины по бокам
	var flames: Array[MeshInstance3D] = []
	var k := _k()
	for s in [-1.0, 1.0]:
		var o := Vector3(s * 1.36, -0.15, 0.1)
		var rot := Vector3(-PI * 0.5, 0, 0)
		k.cone(o, 0.27, 0.32, 0.95, c1, 0.0, false, rot, 14)
		k.ring(o + Vector3(0, 0.48, 0), 0.30, 0.055, c1.lightened(0.3), 0.1, false, rot, 16)
		k.ring(o + Vector3(0, -0.48, 0), 0.25, 0.05, c2, 0.6, false, rot, 16)
		k.box(Vector3(s * 1.05, -0.15, 0.1), Vector3(0.22, 0.4, 0.09), c1.darkened(0.4))
		var f := _node(_k().cone(Vector3(0, -0.5, 0), 0.02, 0.22, 1.0, c2, 0.75, false, rot, 12).cone(Vector3(0, -0.32, 0), 0.02, 0.12, 0.64, Color("fff2c0"), 0.9, false, rot, 10), true)
		f.position = o + Vector3(0, -0.5, 0)
		flames.append(f)
	_node(k)
	_anim.append(func(t: float, _dt: float) -> void:
		for i in 2:
			flames[i].scale = Vector3(1, 0.65 + 0.18 * sin(t * 31.0 + i) + 0.10 * sin(t * 53.0) + 0.7 * _hop, 1))


# --- Компаньоны (единица — PET_SCALE радиуса шара; лицом к игроку) -------------------

func _robot() -> void:
	var k := _k()
	k.box(Vector3(0, 0, 0.15), Vector3(1.25, 0.95, 0.95), c1, 0.05)
	k.box(Vector3(0, -0.46, 0.22), Vector3(1.0, 0.10, 0.62), Color("0a1626"))
	k.box(Vector3(0, 0, -0.62), Vector3(0.72, 0.6, 0.42), c1.darkened(0.12), 0.0)
	k.ball(Vector3(0, -0.32, -0.6), Vector3.ONE * 0.13, c2, 1.0, true)
	k.cone(Vector3(0.32, 0, 0.82), 0.035, 0.035, 0.42, Color("5a6680"))
	k.ball(Vector3(0.32, 0, 1.08), Vector3.ONE * 0.12, c2, 1.0, true)
	for s in [-1.0, 1.0]:
		k.ball(Vector3(s * 0.72, 0, 0.15), Vector3(0.12, 0.24, 0.24), c2.darkened(0.2), 0.3)
	_node(k).rotation.x = -0.35
	var face := _k()
	for s in [-1.0, 1.0]:
		face.box(Vector3(s * 0.25, 0, 0), Vector3(0.20, 0.05, 0.26), c2, 1.0)
	face.box(Vector3(0, 0, -0.24), Vector3(0.30, 0.05, 0.06), c2, 1.0)
	var hold := Node3D.new()
	hold.rotation.x = -0.35
	_root.add_child(hold)
	var f := _node(face, false, hold)
	f.position = Vector3(0, -0.54, 0.28)
	var jet := _node(_k().cone(Vector3(0, 0, -0.35), 0.03, 0.26, 0.7, c2, 0.7), true)
	jet.position = Vector3(0, 0, -0.85)
	_anim.append(func(t: float, _dt: float) -> void:
		f.scale.z = 0.12 if fmod(t, 3.1) < 0.13 else 1.0
		f.position.x = 0.10 * sin(t * 1.1)
		jet.scale.z = 0.8 + 0.25 * sin(t * 27.0) + _hop)


const PIXELS := ["..#...#..", "...#.#...", "..#####..", ".##o#o##.", "#########", "#.#####.#", "#.#...#.#", "...#.#..."]
const PIXELS2 := ["..#...#..", "#..#.#..#", "#.#####.#", "###o#o###", "#########", "..#####..", "..#...#..", ".#.....#."]


func _pixel() -> void:   # космический пришелец из кубиков, два кадра анимации
	var frames: Array[MeshInstance3D] = []
	for art in [PIXELS, PIXELS2]:
		var k := _k()
		for y in art.size():
			for x in 9:
				var ch: String = art[y][x]
				if ch != ".":
					k.box(Vector3((x - 4) * 0.21, 0, (3.5 - y) * 0.21), Vector3(0.205, 0.22, 0.205), Color.WHITE if ch == "o" else c1, 0.95 if ch == "o" else 0.4)
		var m := _node(k)
		m.rotation.x = -0.6
		frames.append(m)
	_anim.append(func(t: float, _dt: float) -> void:
		var one := fmod(t, 0.7) < 0.35
		frames[0].visible = one
		frames[1].visible = not one)


func _ufo() -> void:
	var k := _k()
	k.ball(Vector3.ZERO, Vector3(1.15, 1.15, 0.24), c1, 0.05, false, 22)
	k.ring(Vector3(0, 0, -0.02), 1.08, 0.07, c1.darkened(0.35), 0.0, false, Vector3.ZERO, 28)
	k.cone(Vector3(0, 0, -0.22), 0.35, 0.6, 0.16, c1.darkened(0.2))
	k.ball(Vector3(0, 0.02, 0.32), Vector3(0.17, 0.17, 0.22), c2, 0.5)   # пилот
	_eyes_small(k, Vector3(0, -0.12, 0.38))
	var body := Node3D.new()
	_root.add_child(body)
	_node(k, false, body)
	_node(_k().ball(Vector3(0, 0, 0.18), Vector3(0.55, 0.55, 0.5), Color("bfeaff"), 0.22, false, 16), true, body)
	var lamps := _k()
	for i in 8:
		var a := TAU * i / 8.0
		lamps.ball(Vector3(cos(a), sin(a), 0.0) * 0.93 + Vector3(0, 0, 0.12), Vector3.ONE * 0.085, c2 if i % 2 else Color("ffe066"), 1.0, false, 6)
	var l := _node(lamps, false, body)
	var beam := _node(_k().cone(Vector3(0, 0, -0.75), 0.75, 0.3, 1.0, c2, 0.26, false, Vector3.ZERO, 16), true, body)
	_anim.append(func(t: float, _dt: float) -> void:
		body.rotation = Vector3(-0.2 + 0.12 * sin(t * 1.9), 0.18 * sin(t * 2.3), 0)
		l.rotation.z = t * 2.0
		beam.visible = _hop > 0.0 or fmod(t, 4.0) < 1.4)


func _eyes_small(k: CosmeticKit, at: Vector3) -> void:
	for s in [-1.0, 1.0]:
		k.ball(at + Vector3(s * 0.075, 0, 0), Vector3(0.045, 0.03, 0.065), Color(0.03, 0.03, 0.07), 0.0, false, 6)


func _jelly() -> void:   # космическая медуза
	var bell := _node(_k().ball(Vector3(0, 0, 0.25), Vector3(0.78, 0.78, 0.62), c1, 0.5, false, 18).ball(Vector3(0, 0, 0.30), Vector3(0.36, 0.36, 0.34), Color.WHITE, 0.7, false, 10), true)
	var eyes := _k()
	for s in [-1.0, 1.0]:
		eyes.ball(Vector3(s * 0.24, -0.62, 0.42), Vector3(0.09, 0.06, 0.13), Color("1b1030"), 0.0, false, 8)
	_node(eyes)
	var legs: Array[MeshInstance3D] = []
	for i in 5:
		var k := _k()
		for j in 5:
			k.ball(Vector3(0.10 * sin(j * 1.4), 0, -0.2 - j * 0.24), Vector3.ONE * (0.10 - 0.013 * j), c1.lerp(c2, j / 4.0), 0.55, false, 6)
		var m := _node(k)
		var a := TAU * i / 5.0
		m.position = Vector3(cos(a), sin(a), 0) * 0.42
		legs.append(m)
	_anim.append(func(t: float, _dt: float) -> void:
		var p := 0.5 + 0.5 * sin(t * 3.4)
		bell.scale = Vector3(1.0 + 0.12 * p, 1.0 + 0.12 * p, 1.0 - 0.14 * p)
		for i in legs.size():
			legs[i].rotation = Vector3(0.28 * sin(t * 3.4 + i), 0.28 * cos(t * 3.0 + i * 1.3), 0))


func _ghost() -> void:
	var k := _k()
	k.ball(Vector3(0, 0, 0.35), Vector3(0.72, 0.62, 0.72), c1, 0.75, false, 18)
	k.cone(Vector3(0, 0, -0.25), 0.80, 0.70, 1.15, c1.lerp(c2, 0.35), 0.62, false, Vector3.ZERO, 18)
	for i in 6:
		var a := TAU * i / 6.0
		k.ball(Vector3(cos(a) * 0.62, sin(a) * 0.55, -0.85), Vector3(0.22, 0.22, 0.28), c2, 0.5, false, 8)
	var b := _node(k, true)
	var f := _k()
	for s in [-1.0, 1.0]:
		f.ball(Vector3(s * 0.26, -0.60, 0.45), Vector3(0.12, 0.08, 0.18), Color("1b1030"), 0.0, false, 8)
		f.ball(Vector3(s * 0.46, -0.58, 0.22), Vector3(0.10, 0.05, 0.06), Color("ff9ac0"), 0.6, false, 6)
	f.ball(Vector3(0, -0.66, 0.14), Vector3(0.10, 0.07, 0.12), Color("1b1030"), 0.0, false, 8)
	var fm := _node(f)
	_anim.append(func(t: float, _dt: float) -> void:
		b.rotation = Vector3(-0.15, 0.12 * sin(t * 2.4), 0)
		fm.rotation = b.rotation
		b.scale = Vector3(1.0 + 0.05 * sin(t * 4.0), 1.0, 1.0 - 0.05 * sin(t * 4.0)))


func _duck() -> void:
	var k := _k()
	k.ball(Vector3(0, 0.1, -0.3), Vector3(0.72, 0.92, 0.56), c1, 0.12, false, 18)
	k.ball(Vector3(0, 1.0, -0.05), Vector3(0.24, 0.30, 0.22), c1, 0.12, false, 10)
	k.ball(Vector3(0, -0.35, 0.48), Vector3.ONE * 0.50, c1, 0.12, false, 16)
	k.ball(Vector3(0, -0.88, 0.40), Vector3(0.27, 0.24, 0.09), c2, 0.25, false, 10)
	for s in [-1.0, 1.0]:
		k.ball(Vector3(s * 0.2, -0.76, 0.66), Vector3.ONE * 0.09, Color(0.03, 0.03, 0.07), 0.0, false, 8)
		k.ball(Vector3(s * 0.23, -0.83, 0.70), Vector3.ONE * 0.03, Color.WHITE, 1.0, false, 6)
	_node(k)
	for s in [-1.0, 1.0]:
		var w := _node(_k().ball(Vector3(s * 0.12, 0.12, 0), Vector3(0.12, 0.46, 0.30), c1.darkened(0.08), 0.1, false, 10))
		w.position = Vector3(s * 0.66, 0.0, -0.2)
		_anim.append(func(t: float, _dt: float) -> void: w.rotation.y = -s * (0.15 + 0.5 * maxf(0.0, sin(t * 2.0)) * absf(sin(t * 11.0)) + _hop))


func _scarab() -> void:
	var k := _k()
	k.ball(Vector3(0, -0.1, 0), Vector3(0.40, 0.66, 0.30), c2.darkened(0.45), 0.05)
	k.ball(Vector3(0, 0.62, 0.02), Vector3(0.36, 0.28, 0.25), c1, 0.15)
	k.ball(Vector3(0, 0.92, 0.0), Vector3(0.22, 0.16, 0.16), c2, 0.3)
	for s in [-1.0, 1.0]:
		for j in 3:
			k.box(Vector3(s * 0.58, 0.45 - j * 0.42, -0.12), Vector3(0.42, 0.06, 0.06), c1.darkened(0.25), 0.0, false, Vector3(0, s * 0.35, s * (0.5 - j * 0.45)))
	k.ball(Vector3(0, 1.25, 0.12), Vector3.ONE * 0.20, Color("ff7a3d"), 0.9)   # солнечный диск
	_node(k)
	_mats[0].set_shader_parameter("metal", 0.7)
	for s in [-1.0, 1.0]:
		var shell := _node(_k().ball(Vector3(s * 0.20, -0.42, 0.12), Vector3(0.26, 0.60, 0.17), c1, 0.18, false, 14).ball(Vector3(s * 0.22, -0.40, 0.25), Vector3(0.09, 0.32, 0.07), c2, 0.5, false, 8))
		shell.position = Vector3(0, 0.35, 0.10)
		var wing := _node(_k().poly([Vector3.ZERO, Vector3(s * 0.75, -0.1, 0), Vector3(s * 0.95, -0.6, 0), Vector3(s * 0.35, -0.75, 0)], c2.lightened(0.4), 0.5), true)
		wing.position = Vector3(s * 0.1, 0.30, 0.16)
		_anim.append(func(t: float, _dt: float) -> void:
			shell.rotation = Vector3(0.12, 0, s * (0.35 + 0.12 * sin(t * 3.0) + 0.4 * _hop))
			wing.rotation.y = -s * 0.75 * absf(sin(t * 24.0)))


func _hummingbird() -> void:
	var k := _k()
	k.ball(Vector3(0, 0, 0), Vector3(0.36, 0.52, 0.36), c1, 0.45)
	k.ball(Vector3(0, 0.42, 0.24), Vector3.ONE * 0.29, c1.lightened(0.2), 0.5)
	k.ball(Vector3(0, 0.24, 0.16), Vector3(0.30, 0.26, 0.28), c2, 0.8)
	k.cone(Vector3(0, 0.92, 0.28), 0.05, 0.012, 0.62, Color("2a2030"), 0.0, false, Vector3(-PI * 0.5, 0, 0), 6)
	for s in [-1.0, 1.0]:
		k.ball(Vector3(s * 0.19, 0.50, 0.33), Vector3.ONE * 0.055, Color(0.03, 0.03, 0.07), 0.0, false, 6)
		k.poly([Vector3(0, -0.35, 0), Vector3(s * 0.12, -0.75, 0.02), Vector3(s * 0.30, -1.10, 0.05), Vector3(s * 0.02, -0.95, 0)], c1.lerp(c2, 0.5), 0.35)
	_node(k).rotation.z = 0.15
	for s in [-1.0, 1.0]:
		var w := _node(_k().poly([Vector3.ZERO, Vector3(s * 0.55, 0.32, 0), Vector3(s * 1.20, 0.22, 0), Vector3(s * 0.85, -0.18, 0), Vector3(s * 0.25, -0.20, 0)], c2.lightened(0.35), 0.85), true)
		w.position = Vector3(s * 0.2, 0.12, 0.22)
		_anim.append(func(t: float, _dt: float) -> void: w.rotation.y = -s * 0.95 * sin(t * 38.0))


func _drone() -> void:
	var k := _k()
	k.box(Vector3.ZERO, Vector3(0.75, 0.62, 0.34), c1, 0.08)
	k.box(Vector3(0, 0, 0.19), Vector3(0.40, 0.40, 0.06), c2)
	k.ball(Vector3(0, -0.34, -0.02), Vector3(0.17, 0.12, 0.17), Color("0a1626"), 0.0)
	k.ball(Vector3(0, -0.44, -0.02), Vector3(0.09, 0.05, 0.09), c1, 1.0, true)
	var rotors: Array[MeshInstance3D] = []
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			k.box(Vector3(sx * 0.55, sy * 0.45, 0.08), Vector3(0.55, 0.09, 0.08), c2, 0.0, false, Vector3(0, 0, sx * sy * 0.7))
			k.cone(Vector3(sx * 0.78, sy * 0.66, 0.16), 0.08, 0.08, 0.18, c2)
	# гаечный ключ в захвате
	k.box(Vector3(0, 0, -0.45), Vector3(0.09, 0.09, 0.45), Color("aeb8c6"))
	k.plate("nut", Vector3(0, -0.02, -0.74), 0.20, Color("aeb8c6"), Color("6b7484"), 0.1, Vector3(PI * 0.5, 0, 0), 0.04)
	var body := Node3D.new()
	_root.add_child(body)
	_node(k, false, body)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var m := _node(_k().cone(Vector3.ZERO, 0.40, 0.40, 0.02, Color("dfe6f2"), 0.22, false, Vector3.ZERO, 14).box(Vector3.ZERO, Vector3(0.74, 0.07, 0.03), Color("dfe6f2"), 0.6), true, body)
			m.position = Vector3(sx * 0.78, sy * 0.66, 0.27)
			rotors.append(m)
	_anim.append(func(t: float, dt: float) -> void:
		body.rotation = Vector3(-0.18 + 0.07 * sin(t * 2.1), 0.10 * sin(t * 1.5) , 0)
		for i in 4:
			rotors[i].rotation.z += dt * (27.0 if i % 2 else -27.0))


func _mini_dragon() -> void:
	var body := Node3D.new()
	_root.add_child(body)
	var k := _k()
	k.ball(Vector3(0, 0, 0), Vector3(0.40, 0.62, 0.38), c1, 0.16)
	k.ball(Vector3(0, 0.05, -0.14), Vector3(0.29, 0.50, 0.28), c2, 0.2)
	k.ball(Vector3(0, 0.62, 0.34), Vector3(0.34, 0.36, 0.30), c1, 0.18)
	k.ball(Vector3(0, 0.95, 0.27), Vector3(0.22, 0.24, 0.17), c1.lightened(0.12), 0.18)
	for s in [-1.0, 1.0]:
		k.cone(Vector3(s * 0.18, 0.42, 0.68), 0.075, 0.01, 0.42, c2, 0.3, false, Vector3(0.55, s * 0.25, 0), 7)
		k.ball(Vector3(s * 0.23, 0.76, 0.48), Vector3.ONE * 0.10, Color.WHITE, 0.6, false, 8)
		k.ball(Vector3(s * 0.26, 0.82, 0.52), Vector3.ONE * 0.05, Color(0.03, 0.03, 0.07), 0.0, false, 6)
		k.ball(Vector3(s * 0.09, 1.16, 0.32), Vector3.ONE * 0.035, Color(0.05, 0.02, 0.04), 0.0, false, 6)
		k.ball(Vector3(s * 0.26, -0.2, -0.34), Vector3(0.12, 0.18, 0.16), c1.darkened(0.1), 0.1, false, 8)
	for i in 5:
		k.cone(Vector3(0, 0.36 - i * 0.24, 0.42 - 0.03 * i), 0.09, 0.01, 0.22, c2, 0.4, false, Vector3.ZERO, 5)
	_node(k, false, body)
	var tail: Array[MeshInstance3D] = []
	var prev: Node3D = body
	for i in 4:
		var q := _k().ball(Vector3(0, -0.16, 0), Vector3(0.22 - 0.045 * i, 0.24, 0.20 - 0.04 * i), c1, 0.16, false, 8)
		if i == 3:
			q.plate("leaf", Vector3(0, -0.48, 0), 0.24, c2, c1, 0.5, Vector3(0, 0, PI))
		var m := _node(q, false, prev)
		m.position = Vector3(0, -0.52 if i == 0 else -0.30, 0)
		tail.append(m)
		prev = m
	var wings: Array[MeshInstance3D] = []
	for s in [-1.0, 1.0]:
		var o := Vector3.ZERO
		var w := _k()
		var tips := [Vector3(s * 0.55, 0.50, 0), Vector3(s * 1.25, 0.30, 0), Vector3(s * 1.10, -0.25, 0), Vector3(s * 0.65, -0.50, 0), Vector3(s * 0.15, -0.42, 0)]
		for i in 4:
			w.poly([o, tips[i], ((tips[i] as Vector3) + tips[i + 1]) * 0.44, tips[i + 1]], c2 if i % 2 else c2.lerp(c1, 0.35), 0.35)
		w.box((tips[0] as Vector3) * 0.5, Vector3(0.08, 0.74, 0.08), c1, 0.1, false, Vector3(0, 0, -s * 0.83))
		var m := _node(w, false, body)
		m.position = Vector3(s * 0.25, 0.15, 0.26)
		wings.append(m)
	var fire := _node(_k().cone(Vector3(0, 0.45, 0), 0.04, 0.22, 0.8, Color("ffb52e"), 0.7, false, Vector3(-PI * 0.5, 0, 0)).cone(Vector3(0, 0.3, 0), 0.03, 0.12, 0.5, Color("fff6c8"), 0.9, false, Vector3(-PI * 0.5, 0, 0)), true, body)
	fire.position = Vector3(0, 1.15, 0.24)
	_anim.append(func(t: float, _dt: float) -> void:
		for i in 2:
			wings[i].rotation.y = (1.0 if i == 0 else -1.0) * (0.25 + 0.75 * sin(t * 8.0))
		for i in tail.size():
			tail[i].rotation = Vector3(0.10, 0, 0.26 * sin(t * 3.4 - i * 0.7))
		body.position.z = 0.08 * sin(t * 8.0 + 1.6)
		fire.visible = _hop > 0.02 and not free_fly
		fire.scale = Vector3.ONE * (0.5 + 0.7 * sin(_hop * PI)))


# --- Детали шаров ------------------------------------------------------------------

func _p_visor() -> void:
	var k := _k()
	k.ring(Vector3.ZERO, 1.10, 0.05, c2, 0.8, false, Vector3(0.25, 0, 0), 30)
	for s in [-1.0, 1.0]:
		k.box(Vector3(s * 1.10, 0, 0.0), Vector3(0.14, 0.34, 0.34), Color("22304a"), 0.0)
		k.box(Vector3(s * 1.18, 0, 0.0), Vector3(0.04, 0.20, 0.20), c2, 1.0, true)
	_node(k)


func _p_kabuto() -> void:   # золотой гребень самурайского шлема
	var k := _k()
	for s in [-1.0, 1.0]:
		k.poly([Vector3(s * 0.10, 0.45, 0.90), Vector3(s * 0.42, 0.80, 1.15), Vector3(s * 0.62, 1.15, 1.45), Vector3(s * 0.26, 0.62, 0.94)], Color("ffd34d"), 0.45)
	k.ball(Vector3(0, 0.42, 0.93), Vector3(0.15, 0.10, 0.15), c1, 0.7)
	_node(k)


func _spinner(k: CosmeticKit, tilt: Vector3, speed: float, holo: bool = false) -> void:
	var m := _node(k, holo)
	_anim.append(func(t: float, _dt: float) -> void: m.basis = Basis.from_euler(tilt) * Basis(Vector3.BACK, t * speed))


func _band(r0: float, r1: float, ca: Color, cb: Color, dens: float, lumps: float = 0.0) -> CosmeticKit:
	var k := _k()
	for i in 40:
		var a := TAU * i / 40.0
		var b := TAU * (i + 1) / 40.0
		var mid := (r0 + r1) * 0.5
		var q := dens * (1.0 - lumps * (0.5 + 0.5 * sin(a * 3.0)))
		k.poly([Vector3(cos(a), sin(a), 0) * r0, Vector3(cos(a), sin(a), 0) * mid, Vector3(cos(b), sin(b), 0) * mid, Vector3(cos(b), sin(b), 0) * r0], ca, q)
		k.poly([Vector3(cos(a), sin(a), 0) * mid, Vector3(cos(a), sin(a), 0) * r1, Vector3(cos(b), sin(b), 0) * r1, Vector3(cos(b), sin(b), 0) * mid], cb, q * 0.45)
	return k


func _p_disc() -> void:   # аккреционный диск
	_spinner(_band(1.18, 2.05, Color("fff0d0"), c2, 0.85, 0.6), Vector3(0.95, 0.25, 0), 2.6, true)


func _p_ringplane() -> void:
	_spinner(_band(1.25, 1.95, c1, c2, 0.75, 0.15), Vector3(1.0, 0.35, 0), 0.6, true)


func _p_moon() -> void:
	_spinner(_k().ball(Vector3(1.62, 0, 0), Vector3.ONE * 0.19, Color("dfe8f4"), 0.2).ball(Vector3(1.57, -0.06, 0.15), Vector3.ONE * 0.06, Color("9aa8bc")), Vector3(0.6, 0.3, 0), 1.6)


func _p_corona() -> void:
	var k := _k()
	for i in 10:
		var a := TAU * i / 10.0
		var d := Vector3(cos(a), sin(a), 0)
		var s := Vector3(-d.y, d.x, 0)
		k.poly([d * 0.95 - s * 0.24, d * 0.95 + s * 0.24, d * (1.55 if i % 2 else 1.36) + s * 0.16], c2, 0.5)
	_spinner(k, Vector3(0.5, 0, 0), 0.5, true)


func _p_fuse() -> void:
	var k := _k()
	k.cone(Vector3(0, 0.30, 0.94), 0.26, 0.22, 0.20, Color("5a6070"), 0.0, false, Vector3(-0.3, 0, 0))
	for i in 5:
		k.ball(Vector3(0.05 * i, 0.36 + 0.05 * i, 1.08 + 0.09 * i - 0.01 * i * i), Vector3.ONE * 0.055, Color("d9b98a"), 0.1, false, 6)
	_node(k)
	var m := _node(_k().plate("star4", Vector3.ZERO, 0.32, c2, Color.WHITE, 1.0).plate("star4", Vector3.ZERO, 0.24, Color("ff7a2b"), Color.WHITE, 1.0, Vector3(0, 0, 0.78)))
	m.position = Vector3(0.22, 0.60, 1.38)
	_anim.append(func(t: float, _dt: float) -> void:
		m.rotation = Vector3(0.6, 0, t * 9.0)
		m.scale = Vector3.ONE * (0.8 + 0.3 * absf(sin(t * 17.0))))


func _p_band() -> void:
	var k := _k().ring(Vector3.ZERO, 0.99, 0.05, c2, 0.3, false, Vector3(PI * 0.5, 0, 0), 30)
	for i in 10:
		var a := TAU * i / 10.0
		k.ball(Vector3(cos(a), 0, sin(a)) * 1.03, Vector3.ONE * 0.055, Color("fffaf0"), 0.6, false, 6)
	_node(k)


func _p_cogs() -> void:
	for q in [[Vector3(1.16, -0.10, 0.10), 0.36, 1.5], [Vector3(-1.12, 0.22, 0.05), 0.28, -2.0]]:
		var m := _node(_k().plate("gear", Vector3.ZERO, q[1], c2, c2.darkened(0.4), 0.2, Vector3.ZERO, 0.05))
		m.position = q[0]
		_anim.append(func(t: float, _dt: float) -> void: m.rotation = Vector3(0.3, 0, t * q[2]))


func _p_cage() -> void:   # стальные рёбра реактора
	var k := _k()
	for i in 3:
		k.ring(Vector3.ZERO, 1.09, 0.045, Color("6b7484"), 0.0, false, Vector3(0, PI * i / 3.0, 0) + Vector3(0, PI * 0.5, 0), 26)
	for s in [-1.0, 1.0]:
		k.cone(Vector3(0, s * 1.05, 0), 0.30, 0.30, 0.16, Color("4a5262"), 0.0, false, Vector3(PI * 0.5, 0, 0))
		k.ring(Vector3(0, s * 1.05, 0), 0.31, 0.04, c2, 0.9, false, Vector3(PI * 0.5, 0, 0), 16)
	var m := _node(k)
	_anim.append(func(t: float, _dt: float) -> void: m.basis = Basis(Vector3.BACK, PI * 0.5 + 0.2) * Basis(Vector3.UP, t * 0.6))


func _p_orbits() -> void:   # три электронные орбиты
	for i in 3:
		var k := _k().ring(Vector3.ZERO, 1.62, 0.018, c2, 0.7, false, Vector3.ZERO, 36)
		k.ball(Vector3(1.62, 0, 0), Vector3.ONE * 0.11, c1, 1.0, true, 8)
		k.ball(Vector3(-1.62, 0, 0), Vector3.ONE * 0.11, c1, 1.0, true, 8)
		_spinner(k, Vector3(1.1, [0.0, 1.05, -1.05][i], 0), [2.8, -3.3, 3.8][i])


func _p_wisps() -> void:
	for i in 3:
		var k := _k()
		for j in 5:
			k.ball(Vector3(1.35 * cos(-j * 0.22), 1.35 * sin(-j * 0.22), 0), Vector3.ONE * (0.12 - 0.02 * j), c2.lerp(c1, 1.0 - j / 5.0), 0.7 - 0.12 * j, false, 8)
		_spinner(k, Vector3(0.5 + 0.7 * i, 0.4 * i, 0), 2.0 + 0.5 * i, true)


func _p_stand() -> void:   # подставка снежного шара-грозы
	var k := _k()
	var low := Vector3(0, -0.80, -0.60)   # низ на экране: камера смотрит сзади и сверху
	k.cone(low * 0.98, 0.60, 0.80, 0.30, Color("5a4680"), 0.12, false, Vector3(2.21, 0, 0), 20)
	k.ring(low * 0.84, 0.66, 0.06, Color("ffd34d"), 0.4, false, Vector3(2.21, 0, 0), 24)
	_node(k)


func _p_halo2() -> void:   # радужные кольца сингулярности
	for i in 2:
		var k := _k()
		for j in 36:
			var a := TAU * j / 36.0
			var b := TAU * (j + 1) / 36.0
			k.poly([Vector3(cos(a), sin(a), 0) * (1.42 + 0.2 * i), Vector3(cos(a), sin(a), 0) * (1.54 + 0.2 * i), Vector3(cos(b), sin(b), 0) * (1.54 + 0.2 * i), Vector3(cos(b), sin(b), 0) * (1.42 + 0.2 * i)],
					Color.from_hsv(j / 36.0, 0.7, 1.0), 0.75)
		_spinner(k, Vector3(0.9 - 1.7 * i, 0.3, 0), 1.8 - 3.8 * i, true)


func _p_corona2() -> void:   # корона затмения: тонкие длинные лучи
	var k := _k()
	for i in 28:
		var a := TAU * i / 28.0
		var d := Vector3(cos(a), sin(a), 0)
		var s := Vector3(-d.y, d.x, 0)
		var l := 1.35 + 0.55 * absf(sin(i * 2.3))
		k.poly([d * 0.98 - s * 0.11, d * 0.98 + s * 0.11, d * l], c2, 0.42)
	_spinner(k, Vector3(0.5, 0, 0), 0.25, true)
	_spinner(_band(1.0, 1.35, c2, c2, 0.5, 0.0), Vector3(0.5, 0, 0), 0.4, true)


func _p_cubeorbit() -> void:   # биты данных вокруг ядра
	for i in 2:
		var k := _k()
		for j in 8:
			var a := TAU * j / 8.0
			k.box(Vector3(cos(a), sin(a), 0) * 1.62, Vector3.ONE * (0.15 if j % 2 else 0.09), c2 if j % 2 else Color.WHITE, 0.9, false, Vector3(a, a, 0))
		_spinner(k, Vector3(0.95 - 1.9 * i, 0.2, 0), 1.7 - 3.4 * i)


func _p_crownpart() -> void:
	var k := _k().ring(Vector3(0, 0, 0.98), 0.50, 0.06, c2, 0.3, false, Vector3.ZERO, 20)
	for i in 6:
		var a := TAU * i / 6.0
		var o := Vector3(cos(a) * 0.5, sin(a) * 0.5, 0.98)
		var s := Vector3(-sin(a), cos(a), 0) * 0.2
		k.poly([o - s, o + s, o * Vector3(1.25, 1.25, 1) + Vector3(0, 0, 0.42)], c2, 0.35)
		k.ball(o * Vector3(1.25, 1.25, 1) + Vector3(0, 0, 0.42), Vector3.ONE * 0.075, Color("ff2f5e"), 0.8, false, 8)
	var m := _node(k)
	_anim.append(func(t: float, _dt: float) -> void: m.rotation = Vector3(-0.15, 0, t * 0.6))


func _p_fieldlines() -> void:   # силовые линии: петли от полюса к полюсу
	for i in 2:
		var k := _k()
		for j in 4:
			var ph := TAU * j / 4.0 + i * 0.4
			var prev := Vector3.ZERO
			for n in 15:
				var th := PI * (0.08 + 0.84 * n / 14.0)
				var r := 0.9 + 0.95 * sin(th) * sin(th)
				var p := Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph)) * r
				if n > 0:
					var w := (p - prev).cross(Vector3(cos(ph), 0, sin(ph))).normalized() * 0.035
					k.poly([prev - w, prev + w, p + w, p - w], Color("ff3d5a").lerp(Color("3db8ff"), n / 14.0), 0.75)
				prev = p
		var m := _node(k, true)
		var s := 1.0 - 2.0 * i
		_anim.append(func(t: float, _dt: float) -> void: m.basis = Basis.from_euler(Vector3(0.5, 0, 0.35 * s)) * Basis(Vector3.UP, t * 1.5 * s))
