class_name RunDebris
extends MultiMeshInstance3D
## INFINITE RUN: обломки. Один набор на всю сцену: новые вытесняют самые старые, узлы не создаются.
## Летят вперёд вместе с шаром и быстро тают, чтобы не закрывать следующее препятствие.

const MAX := 84
const LIFE := 0.9

var limit := MAX
var _p := PackedVector3Array()
var _v := PackedVector3Array()
var _axis := PackedVector3Array()
var _spin := PackedFloat32Array()
var _age := PackedFloat32Array()
var _size := PackedFloat32Array()
var _at := 0
var _alive := 0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = "Debris"
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = RunProps.mesh("neon", "shard")
	multimesh.instance_count = MAX
	material_override = RunProps.material()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
	for a in [_p, _v, _axis]:
		a.resize(MAX)
	for a in [_spin, _age, _size]:
		a.resize(MAX)
	clear()


func clear() -> void:
	_age.fill(9.0)
	for i in MAX:
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, 0, -900)))
	visible = false
	_alive = 0


## box — откуда разлетаются (вбок, вперёд, вверх) в осях дороги frame; push — общая скорость.
func burst(kind: String, frame: Transform3D, box: Vector3, push: float, colors: Array, count: int, force: float, size: float) -> void:
	multimesh.mesh = RunProps.mesh(kind, "shard")
	visible = true
	for j in mini(count, limit):
		var i := _at
		_at = (_at + 1) % limit
		var q := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf())
		_p[i] = frame.origin + frame.basis * (q * box)
		_v[i] = frame.basis * (Vector3(q.x * force + _rng.randf_range(-1, 1), push + _rng.randf_range(0.0, force), (0.35 + q.z) * force * 0.8))
		_axis[i] = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), 0.3).normalized()
		_spin[i] = _rng.randf_range(5.0, 14.0)
		_age[i] = _rng.randf() * -0.05
		_size[i] = size * _rng.randf_range(0.55, 1.25)
		multimesh.set_instance_color(i, Color(colors[j % colors.size()]))
	_alive = limit


func update(delta: float) -> void:
	if _alive == 0:
		return
	_alive = 0
	for i in MAX:
		if _age[i] > LIFE:
			continue
		_age[i] += delta
		_v[i].z -= 17.0 * delta
		_p[i] += _v[i] * delta
		var k := maxf(0.0001, _size[i] * (1.0 - smoothstep(0.45, 1.0, _age[i] / LIFE)))
		multimesh.set_instance_transform(i, Transform3D(Basis(_axis[i], _age[i] * _spin[i]).scaled(Vector3.ONE * k), _p[i]))
		if _age[i] <= LIFE:
			_alive += 1
	visible = _alive > 0


func shift(by: Vector3) -> void:
	for i in MAX:
		_p[i] -= by
