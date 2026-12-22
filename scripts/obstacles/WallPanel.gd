class_name WallPanel
extends Obstacle
## Участок стены, который по циклу становится опасным. Один и тот же честный ритм
## «выключено → предупреждение → включено», три вида по мирам:
##   electric — перегрузка стены (Классика): панели бьют током;
##   clock    — часовая ловушка (Ар-деко): золотые шипы выходят из стены по такту;
##   press    — гидропресс (Фабрика): плита бьёт из стены.
## Опасна полоса вдоль стены глубиной depth: шар, прилипший к этой стене, уходит на другую сторону.
## Из панелей собираются узоры: подряд (бегущая волна), по очереди слева/справа, «перегрузка».
## JSON: {"type":"panel","side":"L","pos":[0,d],"length":500,"depth":58,"off":1.4,"warn":0.7,"on":1.0,
##        "phase":0,"look":"electric"}   (pos — середина участка; x не важен)

var side := "L"
var length := 500.0
var depth := 58.0
var off_t := 1.4
var warn_t := 0.7
var on_t := 1.0
var look := "electric"

var _state := 0
var _ext := 0.0
var _holder: Node3D
var _floor_mat: ShaderMaterial
var _face_mat: ShaderMaterial
var _lamp_mat: StandardMaterial3D
var _face: MeshInstance3D
var _c_on := Color.WHITE
var _c_warn := Color.WHITE


func _init() -> void:
	reason = "overload"


func _configure(d: Dictionary) -> void:
	side = str(d.get("side", side))
	length = float(d.get("length", length))
	depth = float(d.get("depth", depth))
	off_t = float(d.get("off", off_t))
	warn_t = float(d.get("warn", warn_t))
	on_t = float(d.get("on", on_t))
	look = str(d.get("look", look))
	match look:
		"clock":
			reason = "clock_trap"
			hint_kind = "clock_panel"
		"press":
			reason = "press"
			hint_kind = "press"
		_:
			hint_kind = "panel"


func _ready() -> void:
	position.x = Obstacle.wall_x(side)
	super._ready()


func reach() -> float:
	return length * 0.5 + 40.0


func _rect() -> Rect2:
	var x0 := 40.0 if side == "L" else 680.0 - depth
	return Rect2(x0, global_position.y - length * 0.5, depth, length)


func _tick(_dt: float) -> void:
	var s := Obstacle.cycle_state(t, off_t, warn_t, on_t) if stunned <= 0.0 else 0
	if s != _state:
		_state = s
		if is_near_player(900.0):
			match s:
				1:
					AudioManager.play("laser_warn" if look == "electric" else "ui_tap", -12.0, 1.6 if look == "clock" else 1.0)
				2:
					AudioManager.play({"electric": "zap", "clock": "blade", "press": "crusher"}.get(look, "zap"), -6.0)


func clearance(p: Vector2, r: float) -> float:
	if _state != 2:
		return INF
	return Obstacle.rect_dist(p, _rect()) - r


func danger_at(p: Vector2, dt: float, r: float = 24.0) -> bool:
	if stunned > dt:
		return false
	if Obstacle.cycle_state(t + dt * speed_scale, off_t, warn_t, on_t) != 2:
		return false
	return Obstacle.rect_dist(p, _rect()) - r < 10.0


# --- Вид ----------------------------------------------------------------------------

func _build_view(root: Node3D) -> void:
	var th := theme
	var L := length * Theme3D.U
	var D := depth * Theme3D.U
	var s := Obstacle.inward(side)
	_holder = Node3D.new()
	root.add_child(_holder)
	match look:
		"clock":
			_c_on = Clarity.hot("deco")
			_c_warn = Color("ff8a4a")
		"press":
			_c_on = Clarity.hot("plastic")
			_c_warn = Color("ff8a1d")
		_:
			_c_on = Clarity.hot("neon")   # не голубой: голубым светится стена N
			_c_warn = th.c_hazard
	# Полоса опасной зоны на полу: предупреждение — бегущие полосы, удар — яркая заливка
	_floor_mat = th.new_glow(_c_warn, 1, 0.0)
	_floor_mat.set_shader_parameter("freq", length / 70.0)
	_floor_mat.set_shader_parameter("speed", 2.0)
	var fl := th.mi(th.quad_mesh(Vector2(D, L)), _floor_mat, Vector3(s * D * 0.5, 0, Theme3D.FLOOR_Z + 0.015), root)
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lamp_mat = th.new_neon(_c_warn, 0.3)
	# Кромка зоны на полу: граница видна и без цвета
	th.mi(th.box_mesh(Vector3(0.05, L, 0.04)), _lamp_mat, Vector3(s * D, 0, Theme3D.FLOOR_Z + 0.03), root)
	match look:
		"clock":
			_build_clock(th, L, D, s)
		"press":
			_build_press(th, L, D, s)
		_:
			_build_electric(th, L, D, s, root)


func _build_electric(th: Theme3D, L: float, D: float, s: float, root: Node3D) -> void:
	# Медная шина на полу и излучатели на грани стены
	th.mi(th.box_mesh(Vector3(0.06, L, 0.05)), th.mat_metal(Color(0.75, 0.5, 0.3), 0.3), Vector3(s * 0.04, 0, Theme3D.FLOOR_Z + 0.03), root)
	var n := maxi(2, int(length / 70.0))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = th.cyl_mesh(0.065,0.11,0.19,8)
	for sy in [-1,1]:
		var anchor := Vector3(s*0.06, sy*(L-0.23)*0.5,Theme3D.FLOOR_Z+0.73)
		var cap := th.mi(th.torus_mesh(0.11,0.17,12),_lamp_mat,anchor,root)
		cap.rotation.x = PI*0.5
		var gen := th.mi(th.cyl_mesh(0.14,0.18,0.64,8),th.mat_trim(),anchor-Vector3.BACK*0.33,root)
		gen.rotation.x = PI*0.5
	mm.instance_count = n
	var rot := Basis(Vector3.FORWARD, PI * 0.5 * s)
	for i in n:
		var y := -L * 0.5 + (i + 0.5) * L / n
		mm.set_instance_transform(i, Transform3D(rot, Vector3(s * 0.05, y, Theme3D.FLOOR_Z + Theme3D.WALL_H * 0.55)))
	var em := MultiMeshInstance3D.new()
	em.multimesh = mm
	em.material_override = _lamp_mat
	em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(em)
	# Разряд по грани стены (вертикальная плоскость вдоль стены)
	_face_mat = th.new_glow(_c_on, 4, 0.0)
	_face = th.mi(th.quad_mesh(Vector2(Theme3D.WALL_H + 0.2, L)), _face_mat, Vector3(s * 0.06, 0, Theme3D.FLOOR_Z + Theme3D.WALL_H * 0.5), root)
	_face.rotation.y = PI * 0.5
	_face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Вторая «дуга» — в глубину зоны, по полу
	var arc := th.mi(th.quad_mesh(Vector2(D * 0.7, L)), _face_mat, Vector3(s * D * 0.45, 0, Theme3D.FLOOR_Z + 0.12), root)
	arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_clock(th: Theme3D, L: float, D: float, s: float) -> void:
	# Золотая планка на стене и ряд раскалённых шипов-стрелок (один MultiMesh), выезжают из стены
	th.mi(th.box_mesh(Vector3(0.05, L, Theme3D.WALL_H * 0.7)), th.mat_metal(th.c_trim, 0.25), Vector3(s * 0.03, 0, Theme3D.FLOOR_Z + Theme3D.WALL_H * 0.4), view)
	var n := maxi(2, int(length / 55.0))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = th.cyl_mesh(0.0, 0.08, D * 1.1, 8)
	mm.instance_count = n * 2
	var rot := Basis(Vector3.FORWARD, PI * 0.5 * s)   # острия внутрь трассы
	for i in n:
		var y := -L * 0.5 + (i + 0.5) * L / n
		for k in 2:
			mm.set_instance_transform(i * 2 + k, Transform3D(rot, Vector3(s * D * 0.55, y, Theme3D.FLOOR_Z + 0.2 + k * 0.32)))
	var sp := MultiMeshInstance3D.new()
	sp.multimesh = mm
	sp.material_override = th.mat_neon(Color("ff7a4a"), 0.9)
	_holder.add_child(sp)
	# Шестерёнка-«часы» в середине панели: мигает перед ударом
	var gear := th.mi(th.gear_mesh(0.18,8,0.05), _lamp_mat, Vector3(s * 0.07, 0, Theme3D.FLOOR_Z + Theme3D.WALL_H * 0.75), view)
	gear.rotation.z = PI * 0.5


func _build_press(th: Theme3D, L: float, D: float, s: float) -> void:
	# Стальная плита с жёлто-чёрной кромкой и поршни в стене
	var steel := th.mat_metal(Color(0.42, 0.44, 0.48), 0.45)
	th.mi(th.box_mesh(Vector3(D, L - 0.06, Theme3D.WALL_H * 0.85)), steel, Vector3(s * D * 0.5, 0, Theme3D.FLOOR_Z + Theme3D.WALL_H * 0.45), _holder)
	for j in 3:
		var py := L*(j-1)*0.34
		th.mi(th.box_mesh(Vector3(D*0.26,L*0.17,0.12)),steel,Vector3(s*D*0.82,py,Theme3D.FLOOR_Z+0.72),_holder)
	var stripe := th.new_glow(Color("f7c613"), 1, 0.9)
	stripe.set_shader_parameter("freq", length / 40.0)
	stripe.set_shader_parameter("speed", 0.0)
	var top := th.mi(th.quad_mesh(Vector2(D * 0.9, L - 0.1)), stripe, Vector3(s * D * 0.5, 0, Theme3D.FLOOR_Z + Theme3D.WALL_H * 0.9), _holder)
	top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lip := th.mat_neon(Color("ffd84a"), 0.6)   # светлый торец плиты: серая сталь терялась на сером полу
	th.mi(th.box_mesh(Vector3(0.07, L, 0.12)), lip, Vector3(s * D, 0, Theme3D.FLOOR_Z + Theme3D.WALL_H * 0.86), _holder)
	th.mi(th.box_mesh(Vector3(0.07, L, 0.08)), lip, Vector3(s * D, 0, Theme3D.FLOOR_Z + 0.06), _holder)
	for k in [-1.0, 1.0]:
		var pis := th.mi(th.cyl_mesh(0.06, 0.06, D + 0.3, 10), th.mat_metal(Color(0.8, 0.82, 0.86), 0.2), Vector3(s * -0.1, k * L * 0.28, Theme3D.FLOOR_Z + Theme3D.WALL_H * 0.45), _holder)
		pis.rotation.z = PI * 0.5
	th.mi(th.sphere_mesh(0.08, 10), _lamp_mat, Vector3(s * 0.04, 0, Theme3D.FLOOR_Z + Theme3D.WALL_H + 0.08), view)


func _update_view(delta: float) -> void:
	var blink := fmod(t, 0.2) < 0.1
	var k := fposmod(t, off_t + warn_t + on_t)
	var want := 0.0
	match _state:
		1:
			want = 0.18 if look != "electric" else 0.0
		2:
			want = 1.0
	# Удар — быстро, отход — медленнее
	_ext = move_toward(_ext, want, delta * (14.0 if want > _ext else 4.0))
	var D := depth * Theme3D.U
	var s := Obstacle.inward(side)
	if look != "electric":
		_holder.position.x = -s * D * (1.0 - _ext) * 0.95
		if _state == 1:
			_holder.position.y = randf_range(-0.01, 0.01)
	_lamp_mat.emission_energy_multiplier = 3.5 if _state == 2 else (3.0 if _state == 1 and blink else 1.0)
	_lamp_mat.emission = _c_on if _state == 2 else _c_warn
	_floor_mat.set_shader_parameter("color", _c_on if _state == 2 else _c_warn)
	_floor_mat.set_shader_parameter("strength", 0.9 if _state == 2 else (0.7 if _state == 1 and blink else 0.2))   # зона видна и в паузе
	if _face_mat:
		_face_mat.set_shader_parameter("strength", 1.8 if _state == 2 else (0.5 if _state == 1 and k > off_t + warn_t * 0.6 and blink else 0.0))
