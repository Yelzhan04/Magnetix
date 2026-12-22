class_name FallingCargo
extends Obstacle
## Падающий груз (Фабрика). Когда шар подлетает на trigger px, на полу появляется и растёт тень
## (предупреждение warn секунд, не меньше 1 с), потом сверху падает контейнер. Попал под удар —
## −1 HP. Упавший контейнер остаётся в полосе препятствием (касание — −1 HP, контейнер ломается).
## JSON: {"type":"cargo","pos":[64,d],"trigger":640,"warn":1.1,"size":110}

const FALL := 0.25

var trigger := 640.0
var warn_t := 1.1
var size := 110.0

var _start := -1.0
## Сброшен событием «Перегрузка фабрики» — падает сразу, без ожидания шара.
var _auto := false
var _landed := false
var _broken := false
var _shadow_mat: StandardMaterial3D
var _crate: Node3D
var _cable: MeshInstance3D


func _init() -> void:
	reason = "cargo"
	hint_kind = "cargo"


func _configure(d: Dictionary) -> void:
	trigger = float(d.get("trigger", trigger))
	warn_t = maxf(1.0, float(d.get("warn", warn_t)))
	size = float(d.get("size", size))
	_auto = bool(d.get("auto", false))


func reach() -> float:
	return size * 0.5 + 40.0


func _rect() -> Rect2:
	return Rect2(global_position - Vector2(size, size) * 0.5, Vector2(size, size))


func _land_at() -> float:
	return _start + warn_t + FALL


func _tick(_dt: float) -> void:
	if _broken:
		return
	if _start < 0.0:
		if _auto:
			_start = t
			if is_near_player(900.0):
				AudioManager.play("alarm", -14.0, 1.6)
			return
		var pl := near.player(self)
		if pl and pl.alive and pl.global_position.y - global_position.y < trigger and pl.global_position.y > global_position.y:
			_start = t
			AudioManager.play("alarm", -12.0, 1.4)
		return
	if not _landed and t >= _land_at():
		_landed = true
		if is_near_player(900.0):
			AudioManager.play("crusher", -4.0, 0.8)
		if view:
			Vfx.burst(view.global_position + Vector3(0, 0, Theme3D.FLOOR_Z + 0.05), Color(0.75, 0.72, 0.65), 22, 3.0, 0.5, 0.1)
			Vfx.shock(view.global_position, Color(1, 0.85, 0.4), size * Theme3D.U, 0.3)
		if Stage3D.current and is_near_player(500.0):
			Stage3D.current.zoom_punch(3.0)


func clearance(p: Vector2, r: float) -> float:
	if _broken or not _landed:
		return INF
	return Obstacle.rect_dist(p, _rect()) - r


func danger_at(p: Vector2, dt: float, r: float = 24.0) -> bool:
	if _broken:
		return false
	if Obstacle.rect_dist(p, _rect()) - r >= 10.0:
		return false
	if _start < 0.0 or _landed:
		return true
	return t + dt * speed_scale >= _land_at() - 0.05


func _on_hit_player(_pl: MagnetBall) -> void:
	_break()


func _break() -> void:
	if _broken:
		return
	_broken = true
	AudioManager.play("crumble", -4.0, 0.8)
	if view:
		Vfx.shards(view.global_position + Vector3(0, 0, 0.1), Color("c9772b"), 14, 3.0, 0.09, false)
		_crate.visible = false
		_shadow_mat.albedo_color.a = 0.0


## Импульс разбивает лежащий контейнер, падающий — разрушает в воздухе.
func on_pulse(_origin: Vector2) -> void:
	if _landed or _start >= 0.0:
		_break()


func _build_view(root: Node3D) -> void:
	var th := theme
	var S := size * Theme3D.U
	_shadow_mat = StandardMaterial3D.new()
	_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_mat.albedo_color = Color(0, 0, 0, 0.0)
	var sh := th.mi(th.quad_mesh(Vector2(S * 1.1, S * 1.1)), _shadow_mat, Vector3(0, 0, Theme3D.FLOOR_Z + 0.014), root)
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var warn := th.mi(th.quad_mesh(Vector2(S * 1.25, S * 1.25)), th.new_glow(Clarity.hot("plastic"), 7, 0.0), Vector3(0, 0, Theme3D.FLOOR_Z + 0.016), root)
	warn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	warn.name = "Warn"
	_crate = Node3D.new()
	root.add_child(_crate)
	var steel := th.mat_metal(Color("c9772b"), 0.55)
	Clarity.rim(th.mi(th.box_mesh(Vector3(S, S, S * 0.8)), steel, Vector3(0, 0, S * 0.4), _crate), th.kind)
	for k in [-1.0, 0.0, 1.0]:
		th.mi(th.box_mesh(Vector3(S * 1.02, 0.04, S * 0.82)), th.mat_metal(Color("8a4b20"), 0.5), Vector3(0, k * S * 0.35, S * 0.4), _crate)
	var stripe := th.new_glow(Color("f7c613"), 1, 0.8)
	stripe.set_shader_parameter("freq", 5.0)
	stripe.set_shader_parameter("speed", 0.0)
	th.mi(th.quad_mesh(Vector2(S * 0.9, S * 0.3)), stripe, Vector3(0, 0, S * 0.81), _crate)
	_cable = th.mi(th.box_mesh(Vector3(0.03, 0.03, 8.0)), th.mat_metal(Color(0.3, 0.3, 0.32), 0.4), Vector3(0, 0, S * 0.8 + 4.0), _crate)
	_crate.position.z = 7.0
	_crate.visible = false


func _update_view(_delta: float) -> void:
	if _broken:
		return
	var w := view.get_node("Warn") as MeshInstance3D
	if _start < 0.0:
		return
	var k := t - _start
	if not _landed:
		var a := clampf(k / warn_t, 0.0, 1.0)
		_shadow_mat.albedo_color = Color(0, 0, 0, 0.15 + 0.45 * a)
		(w.material_override as ShaderMaterial).set_shader_parameter("strength", (0.7 + 0.8 * a) * (1.0 if fmod(k, 0.2) < 0.1 else 0.55))
		w.scale = Vector3.ONE * lerpf(2.1, 1.0, a)   # рамка сжимается к месту удара
		_crate.visible = k > warn_t - 0.6
		var fall := clampf((k - (warn_t - 0.6)) / (0.6 + FALL), 0.0, 1.0)
		# Груз опускается с высоты: медленно на тросе, последние FALL с — свободное падение
		var z := lerpf(7.0, 2.2, clampf(fall * 1.6, 0.0, 1.0))
		if k > warn_t:
			z = lerpf(2.2, Theme3D.FLOOR_Z, clampf((k - warn_t) / FALL, 0.0, 1.0))
			_cable.visible = false
		_crate.position.z = z
	else:
		_crate.position.z = Theme3D.FLOOR_Z
		_shadow_mat.albedo_color = Color(0, 0, 0, 0.35)
		(w.material_override as ShaderMaterial).set_shader_parameter("strength", 0.0)
