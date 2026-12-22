class_name TimeZone
extends BallMod
## Зона «Контроль времени» (Ар-деко). Пока шар внутри, все механизмы (маятники, ворота, шестерни,
## лазеры) идут в scale раз медленнее, а шар летит с прежней скоростью — окна для прохода шире.
## На полу — огромный циферблат, стрелки замедляются. pos — начало зоны, length — вперёд.
## JSON: {"type":"timezone","pos":[360,d],"length":900,"scale":0.45}

static var _inside_count := 0


## Сброс между забегами (рестарт уровня).
static func reset_static() -> void:
	_inside_count = 0

var length := 900.0
var scale_k := 0.45
var inside := false

var _face_mat: ShaderMaterial
var _hands: Array[Node3D] = []
var _rim: StandardMaterial3D


func _init() -> void:
	reason = "time"
	hint_kind = "timezone"


func _configure(d: Dictionary) -> void:
	length = float(d.get("length", length))
	scale_k = clampf(float(d.get("scale", scale_k)), 0.2, 1.0)


func reach() -> float:
	return length + 60.0


func contains(p: Vector2) -> bool:
	var d := global_position.y - p.y
	return d >= 0.0 and d <= length


func _set_inside(on: bool) -> void:
	if on == inside:
		return
	inside = on
	_inside_count = maxi(0, _inside_count + (1 if on else -1))
	Obstacle.zone_scale = scale_k if _inside_count > 0 else 1.0
	Obstacle.refresh_scale()
	AudioManager.play("slowmo", -6.0, 1.0 if on else 1.5)


func _exit_tree() -> void:
	_set_inside(false)
	super._exit_tree()


func _physics_process(delta: float) -> void:
	# Своё время зоны не замедляется ею самой
	t += delta
	var pl := near.player(self)
	_set_inside(pl != null and pl.alive and contains(pl.global_position))
	if not _hinted and pl and pl.global_position.y - global_position.y < 1000.0:
		_hinted = true
		WorldManager.notice(hint_kind, self)


func on_pulse(_origin: Vector2) -> void:
	pass


func _build_view(root: Node3D) -> void:
	var th := theme
	var L := length * Theme3D.U
	var c := th.c_trim
	_face_mat = th.new_glow(c, 3, 0.35)
	_face_mat.set_shader_parameter("freq", 2.0)
	_face_mat.set_shader_parameter("speed", 0.3)
	var D := minf(6.2, L)
	var face := th.mi(th.quad_mesh(Vector2(D, D)), _face_mat, Vector3(0, L * 0.5, Theme3D.FLOOR_Z + 0.012), root)
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Деления циферблата (MultiMesh)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = th.box_mesh(Vector3(0.06, 0.3, 0.02))
	mm.instance_count = 12
	for i in 12:
		var a := TAU * i / 12.0
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.BACK, a - PI * 0.5), Vector3(cos(a), sin(a) + L * 0.5 / (D * 0.42), 0) * D * 0.42 + Vector3(0, 0, Theme3D.FLOOR_Z + 0.02)))
	var ticks := MultiMeshInstance3D.new()
	ticks.multimesh = mm
	ticks.material_override = th.mat_metal(c, 0.2)
	root.add_child(ticks)
	for k in 2:
		var hand := Node3D.new()
		hand.position = Vector3(0, L * 0.5, Theme3D.FLOOR_Z + 0.03 + k * 0.01)
		root.add_child(hand)
		var len_k := 0.36 if k == 0 else 0.24
		th.mi(th.box_mesh(Vector3(0.08 - k * 0.02, D * len_k, 0.02)), th.mat_metal(c, 0.2), Vector3(0, D * len_k * 0.5, 0), hand)
		_hands.append(hand)
	_rim = th.new_neon(c, 1.0)
	for y in [0.0, L]:
		th.mi(th.box_mesh(Vector3(6.4, 0.06, 0.03)), _rim, Vector3(0, y, Theme3D.FLOOR_Z + 0.02), root)
	th.sign(Loc.t("SIGN_TIME", {"n": "%.2f" % scale_k}), 70, c.lightened(0.2), root, Vector3(0, 0.35, Theme3D.FLOOR_Z + 0.02), Color(0, 0, 0, 0.6))


func _update_view(_delta: float) -> void:
	var speed := scale_k if inside else 1.0
	_hands[0].rotation.z = -t * 1.2 * speed
	_hands[1].rotation.z = -t * 0.1 * speed
	_face_mat.set_shader_parameter("strength", 0.6 if inside else 0.3)
	_rim.emission_energy_multiplier = 3.0 if inside else 1.0
