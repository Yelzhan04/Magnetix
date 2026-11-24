class_name Stage3D
extends Node3D
## 3D-сцена поверх 2D-геймплея (подход 2.5D): физика, столкновения и управление остаются
## в 2D, а всё видимое строится здесь — окружение, свет, тени, свечение, камера и модели.
## Объекты уровня сами регистрируют свои 3D-виды (add_view). Координаты: Theme3D.to3d().

static var current: Stage3D

## Наклон камеры от вертикали, градусы (0 = строго сверху).
@export var pitch_deg: float = 27.0
@export var distance: float = 11.5
@export var base_fov: float = 47.0
## Насколько камера смотрит вперёд шара, ед. 3D.
@export var lead: float = 2.7
@export var follow_speed: float = 8.0

var theme: Theme3D
var env := Environment.new()
var world_env := WorldEnvironment.new()
var light := DirectionalLight3D.new()
var camera := Camera3D.new()
var views := Node3D.new()
var fx := Node3D.new()
var player: MagnetBall
var ball: BallView3D
var cam2d: GameCamera
var high_quality := true
var floor_mesh: MeshInstance3D

var _follow := Vector3.ZERO
var _fov_kick := 0.0
var _fov_speed := 0.0
var _fov_speed_target := 0.0
var _tint := Color(0, 0, 0, 0)
var _tint_target := Color(0, 0, 0, 0)


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	high_quality = SaveManager.get_setting("quality", "high") == "high"
	if "--low" in OS.get_cmdline_user_args():   # QA: замер «экономной» графики (как в вебе)
		high_quality = false
	theme = Theme3D.new(TrackStyles.current())
	world_env.environment = env
	add_child(world_env)
	add_child(light)
	theme.setup_environment(env, light, high_quality)
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.fov = base_fov
	camera.near = 0.3
	camera.far = 70.0
	add_child(camera)
	camera.make_current()
	add_child(views)
	add_child(fx)


## Пол и декор вдоль всей трассы (вызывается после загрузки уровня).
func build_track(y_start_2d: float, y_finish_2d: float) -> void:
	var y0 := -y_start_2d * Theme3D.U - 14.0
	var y1 := -y_finish_2d * Theme3D.U + 30.0
	floor_mesh = theme.make_floor(y0, y1)
	if theme.kind in ["toon", "plastic", "deco"]:
		(floor_mesh.mesh as PlaneMesh).size.x = 40.0
		(floor_mesh.material_override as ShaderMaterial).set_shader_parameter("half_width", 20.0)
	else:
		(floor_mesh.material_override as ShaderMaterial).set_shader_parameter("half_width", 4.5)
	views.add_child(floor_mesh)
	# Декор мира вдоль трассы (за стенами): кусками-MultiMesh, каждый кусок отсекается камерой
	WorldDecor.build(theme, views, y0, y1)
	_follow = Vector3(0, -y_start_2d * Theme3D.U + lead, 0)


func add_view(v: Node3D) -> void:
	views.add_child(v)


func attach_player(p: MagnetBall, skin: Dictionary) -> void:
	player = p
	ball = BallView3D.new()
	views.add_child(ball)
	ball.setup(theme, skin)
	ball.set_pole(p.pole, true)
	ball.position = Theme3D.to3d(p.global_position)
	p.view = ball
	_follow = Vector3(0, ball.position.y + lead, 0)


## «Удар» зума — для особых бонусов (щит, импульс, кристалл).
func zoom_punch(amount: float = 6.0) -> void:
	_fov_kick = maxf(_fov_kick, amount)


## Эффект скорости: расширение обзора.
func set_speed_effect(on: bool) -> void:
	_fov_speed_target = 9.0 if on else 0.0


## Цветовой оттенок пола (события, замедление времени).
func set_tint(c: Color) -> void:
	_tint_target = c


func _process(delta: float) -> void:
	if player == null:
		return
	var p2 := player.interpolated_position()
	if ball:
		ball.sync(p2, player.side_velocity(), delta)
	var b3 := Theme3D.to3d(p2)
	var want := Vector3(clampf(b3.x / 3.2, -1.0, 1.0) * 0.35, b3.y + lead, 0.0)
	_follow = _follow.lerp(want, 1.0 - exp(-follow_speed * delta))
	_follow.y = maxf(_follow.y, want.y - 1.2)
	var shake := Vector3.ZERO
	if cam2d:
		shake = Vector3(cam2d.offset.x, -cam2d.offset.y, 0.0) * Theme3D.U
	var pitch := deg_to_rad(pitch_deg)
	var look := _follow + shake
	camera.position = look + Vector3(0, -distance * sin(pitch), distance * cos(pitch))
	camera.look_at(look, Vector3.UP)
	_fov_kick = move_toward(_fov_kick, 0.0, delta * 14.0)
	_fov_speed = lerpf(_fov_speed, _fov_speed_target, 1.0 - exp(-delta * 4.0))
	camera.fov = base_fov - _fov_kick + _fov_speed
	if floor_mesh and _tint != _tint_target:
		_tint = _tint.lerp(_tint_target, 1.0 - exp(-delta * 5.0))
		if absf(_tint.a - _tint_target.a) < 0.005:
			_tint = _tint_target
		(floor_mesh.material_override as ShaderMaterial).set_shader_parameter("tint", _tint)


## Точка мира → координаты экрана (для HUD: монеты летят к счётчику, всплывающий текст).
func screen_pos(p2: Vector2, z: float = 0.0) -> Vector2:
	return camera.unproject_position(Theme3D.to3d(p2, z))


## Видна ли точка трассы на экране (с запасом). Нужно, чтобы не обновлять далёкие объекты.
func is_near_view(y2: float, margin_px: float = 400.0) -> bool:
	if player == null:
		return true
	var dy := player.global_position.y - y2   # >0 — объект впереди шара
	return dy > -900.0 - margin_px and dy < 2600.0 + margin_px
