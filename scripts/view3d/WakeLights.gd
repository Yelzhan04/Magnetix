class_name WakeLights
extends Node3D
## Механизмы «просыпаются» перед встречей: за LEAD секунд до крана, пресса или часов по обе стороны
## дороги поднимаются два маяка, лампы разгораются, а дома рядом светлеют и раскручивают свои колёса.
## Это только вид: ход самих ловушек, их время и размеры не меняются, движутся они всегда честно.
## Маяки белые — не цвет полюса и не цвет опасности — и стоят за стенами, вне дороги.

const Builder := preload("res://scripts/view3d/DistrictMesh.gd")
## Кого «будим»: крупные механизмы (Obstacle.hint_kind). Стены, мины и зоны — нет.
const KINDS: Array[String] = ["crusher", "crane", "hand", "pendulum", "gear", "blades", "mgate", "ladle",
	"laser", "turret", "scales", "bumper", "sorter", "press"]
const LEAD := 1.9          # за сколько секунд до встречи
const SIDE := 4.3          # от середины дороги, м: за стенами
const POOL := 3            # одновременно видно не больше трёх механизмов
const LAMP := {"neon": "eafcff", "space": "f1eaff", "toon": "ffffff", "deco": "fff3d6", "plastic": "f4fbe8"}

var _nodes: Array[MeshInstance3D] = []
var _age := PackedFloat32Array()      # < 0 — маяк свободен
var _next := 0
var _theme: Theme3D


func setup(th: Theme3D) -> void:
	_theme = th
	var mesh := _beacon(th.kind)
	for i in POOL:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = th.scenery   # тот же шейдер, что у домов: новых материалов нет
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_nodes.append(mi)
		_age.append(-1.0)


## Впереди механизм в точке y (м вдоль дороги).
func wake(y: float) -> void:
	for i in POOL:   # два механизма рядом — один маяк на двоих
		if _age[i] >= 0.0 and absf(_nodes[i].position.y - y) < 4.0:
			return
	_nodes[_next].position.y = y
	_nodes[_next].visible = true
	_age[_next] = 0.0
	_next = (_next + 1) % POOL
	AudioManager.play("mech_wake", -13.0, 1.0, 0.08)


func step(delta: float, ball_y: float) -> void:
	var y := Vector3.ONE * -1000.0
	var lit := Vector3.ZERO
	var up := Vector3.ZERO
	for i in POOL:
		if _age[i] < 0.0:
			continue
		if ball_y - _nodes[i].position.y > 9.0:   # уже за нижним краем экрана
			_age[i] = -1.0
			_nodes[i].visible = false
			continue
		_age[i] += delta
		y[i] = _nodes[i].position.y
		lit[i] = smoothstep(0.2, 0.7, _age[i])
		up[i] = 1.0 if Stage3D.reduce_motion else 1.0 - pow(1.0 - clampf(_age[i] / 0.35, 0.0, 1.0), 3.0)
	_theme.scenery.set_shader_parameter("wake_y", y)
	_theme.scenery.set_shader_parameter("wake_k", lit)
	_theme.scenery.set_shader_parameter("wake_up", up)


## Столбик с лампой, у каждого мира свой силуэт.
static func _beacon(kind: String) -> ArrayMesh:
	var b := Builder.new()
	b.motion = 9
	var glow := str(LAMP.get(kind, "ffffff"))
	for s: float in [-1.0, 1.0]:
		var x := s * SIDE
		b.pivot = Vector2(x, 0.0)
		match kind:
			"neon":
				b.box(Vector3(x, 0, -0.45), Vector3(0.3, 0.3, 1.5), "223252")
				b.box(Vector3(x, 0, 0.5), Vector3(0.2, 0.2, 0.42), glow, 1.0)
				b.box(Vector3(x, 0, 0.75), Vector3(0.36, 0.36, 0.08), "3b5380")
			"space":
				b.box(Vector3(x, 0, -0.45), Vector3(0.16, 0.16, 1.4), "43346e", 0.0, PI / 4)
				b.box(Vector3(x, 0, 0.46), Vector3(0.34, 0.34, 0.34), glow, 1.0, PI / 4)
				b.box(Vector3(x, 0, 0.3), Vector3(0.6, 0.6, 0.05), "6d58a8", 0.0, PI / 4)
			"toon":
				b.box(Vector3(x, 0, -0.45), Vector3(0.4, 0.4, 1.4), "160f2c")
				b.box(Vector3(x, 0, 0.44), Vector3(0.44, 0.44, 0.36), glow, 1.0)
				b.box(Vector3(x, 0, 0.67), Vector3(0.56, 0.56, 0.1), "160f2c")
			"deco":
				for j in 3:
					b.box(Vector3(x, 0, -0.75 + j * 0.42), Vector3(0.56 - j * 0.13, 0.56 - j * 0.13, 0.44), ["6b4520", "a46124", "f8be56"][j])
				b.box(Vector3(x, 0, 0.5), Vector3(0.2, 0.2, 0.36), glow, 1.0)
				b.box(Vector3(x, 0, 0.72), Vector3(0.32, 0.32, 0.07), "f8be56")
			_:
				b.box(Vector3(x, 0, -0.45), Vector3(0.46, 0.46, 1.4), "566375")
				b.box(Vector3(x, 0, 0.4), Vector3(0.3, 0.3, 0.32), glow, 1.0)
				for q in 4:
					b.box(Vector3(x + 0.19 * (1 if q % 2 else -1), 0.19 * (1 if q > 1 else -1), 0.42), Vector3(0.05, 0.05, 0.36), "2a3340")
				b.box(Vector3(x, 0, 0.62), Vector3(0.46, 0.46, 0.08), "2a3340")
	return b.finish()
