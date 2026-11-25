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
var floor_mat: ShaderMaterial

## Качество графики (настройка "quality"):
##   "high" — тени в 2 каскада, настоящие точечные огни, полное разрешение (ПК);
##   "auto" — ступени AUTO_LEVELS, сами опускаются, если кадры дольше ~21 мс (веб, телефоны);
##   "low"  — без теней и точечных огней.
## Вне "high" свечение шара и вспышки рисует сам пол (floor3d), а вместо теней —
## мягкое пятно под шаром: это бесплатно, а точечный свет в Compatibility — лишний проход
## отрисовки для каждого освещённого объекта, включая весь пол.
## density — сколько 3D-пикселей на CSS-пиксель (в браузере HUD рисуется в полном
## разрешении экрана, до 2x, а 3D — с этой плотностью и растягивается; 2.0 = без растяжения).
## msaa — сглаживание краёв 3D (0, 2 или 4 выборки).
## v10: старт (ступень 1) — 3D в полном разрешении со сглаживанием, чтобы картинка не мылилась;
## слабые телефоны сами опускаются до прежних ступеней. [ДОГАДКА: старт подобран без замеров
## на телефонах — если на среднем телефоне лагает первые секунды, начинать со ступени 2]
const AUTO_LEVELS: Array[Dictionary] = [
	{"density": 2.0, "msaa": 4, "shadows": true, "glow": true},
	{"density": 2.0, "msaa": 2, "shadows": true, "glow": true},
	{"density": 1.5, "msaa": 2, "shadows": true, "glow": true},
	{"density": 1.25, "msaa": 2, "shadows": true, "glow": true},
	{"density": 1.0, "msaa": 0, "shadows": false, "glow": true},
	{"density": 0.8, "msaa": 0, "shadows": false, "glow": false},
	# Последняя ступень (только браузер): интерфейс и картинка в 1x вместо 2x
	{"density": 0.8, "msaa": 0, "shadows": false, "glow": false, "dpr_cap": 1.0},
]
## До какой ступени включительно — полный набор декора и эффектов (high_quality).
const AUTO_HQ_MAX := 3
var quality := "high"
var auto_level := 1
var real_lights := true
var shadows_on := true
static var _session_level := -1
static var _stepped_down := false
static var _stepped_up := false
var _adaptive := false
var _perf_last_us := 0
var _perf_acc := 0.0
var _perf_n := 0
var _perf_bad := 0
var _perf_good := 0
var _perf_skip := 2.0
var _flash_k := 0.0
var _flash_tw: Tween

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
	get_viewport().scaling_3d_scale = 1.0
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED


## Применить качество (в начале уровня и когда «авто» опускает ступень).
func _apply_quality() -> void:
	var vp := get_viewport()
	var cap := 2.0
	if quality == "low":
		cap = 1.0
	elif quality != "high":
		cap = float(AUTO_LEVELS[auto_level].get("dpr_cap", 2.0))
	_set_web_dpr_cap(cap)
	var dpr := clampf(DisplayServer.screen_get_scale(), 1.0, cap)
	var scale := 1.0
	var msaa := 0
	match quality:
		"high":
			shadows_on = true
			msaa = 4
		"low":
			shadows_on = false
			scale = clampf(1.0 / dpr, 0.5, 1.0)
		_:
			var lv: Dictionary = AUTO_LEVELS[auto_level]
			shadows_on = lv["shadows"]
			msaa = int(lv.get("msaa", 0))
			scale = clampf(float(lv["density"]) / dpr, 0.5, 1.0)
			# Одна карта теней вместо двух каскадов, покороче — вдвое дешевле
			light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			light.directional_shadow_max_distance = 18.0
			if not lv["glow"]:
				env.glow_enabled = false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scale3d="):
			scale = float(a.trim_prefix("--scale3d="))
		elif a.begins_with("--msaa="):   # QA: сравнение сглаживания
			msaa = int(a.trim_prefix("--msaa="))
	light.shadow_enabled = shadows_on
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = scale
	vp.msaa_3d = {2: Viewport.MSAA_2X, 4: Viewport.MSAA_4X}.get(msaa, Viewport.MSAA_DISABLED)
	if floor_mat:
		floor_mat.set_shader_parameter("blob", 0.0 if shadows_on else 0.5)
	if "--autoplay" in OS.get_cmdline_user_args():
		print("AUTOPLAY: QUALITY %s level=%d scale=%.2f msaa=%d shadows=%s" % [quality, auto_level, scale, msaa, shadows_on])


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var args := OS.get_cmdline_user_args()
	quality = str(SaveManager.get_setting("quality", "high"))
	if quality not in ["high", "auto", "low"]:
		quality = "auto"
	for a in args:
		if a == "--low":   # QA: замер «экономной» графики
			quality = "low"
		elif a.begins_with("--quality="):
			quality = a.trim_prefix("--quality=")
	if quality == "auto":
		# Новый запуск игры пробует на ступень выше выученной (устройство могло освободиться)
		if _session_level < 0:
			_session_level = clampi(int(SaveManager.get_setting("auto_level", 1)) - 1, 1, AUTO_LEVELS.size() - 1)
		auto_level = _session_level
		for a in args:
			if a.begins_with("--auto-level="):
				auto_level = clampi(int(a.trim_prefix("--auto-level=")), 0, AUTO_LEVELS.size() - 1)
	high_quality = quality == "high" or (quality == "auto" and auto_level <= AUTO_HQ_MAX)
	real_lights = quality == "high"
	theme = Theme3D.new(TrackStyles.current())
	world_env.environment = env
	add_child(world_env)
	add_child(light)
	theme.setup_environment(env, light, high_quality)
	_apply_quality()
	_adaptive = quality == "auto" and DisplayServer.get_name() != "headless" \
			and (not "--autoplay" in args or "--adaptive" in args)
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
	floor_mat = floor_mesh.material_override as ShaderMaterial
	floor_mat.set_shader_parameter("blob", 0.0 if shadows_on else 0.5)
	# Декор мира вдоль трассы (за стенами): кусками-MultiMesh, каждый кусок отсекается камерой
	_decor_idx = WorldDecor.build(theme, views, y0, y1)
	_floor_y0 = y0
	_floor_y1 = y1
	_follow = Vector3(0, -y_start_2d * Theme3D.U + lead, 0)


## Бесконечный забег: дотянуть пол и декор вперёд до y_to_2d и убрать декор позади y_keep_2d
## (координаты трассы 2D). Пол один: его плоскость растягивается, шейдер рисует по мировым
## координатам, поэтому шва нет.
var _decor_idx := 0
var _floor_y0 := 0.0
var _floor_y1 := 0.0


func extend_track(y_keep_2d: float, y_to_2d: float) -> void:
	if floor_mesh == null:
		return
	var y1 := -y_to_2d * Theme3D.U + 30.0
	var y0 := maxf(_floor_y0, -y_keep_2d * Theme3D.U - 14.0)
	if y1 > _floor_y1:
		_decor_idx = WorldDecor.build(theme, views, _floor_y1, y1, _decor_idx)
		_floor_y1 = y1
	_floor_y0 = y0
	(floor_mesh.mesh as PlaneMesh).size.y = _floor_y1 - _floor_y0
	floor_mesh.position.y = (_floor_y0 + _floor_y1) * 0.5
	for c in views.get_children():
		if c.has_meta("y1") and float(c.get_meta("y1")) < y0:
			c.queue_free()


func add_view(v: Node3D) -> void:
	views.add_child(v)


func attach_player(p: MagnetBall, skin: Dictionary) -> void:
	player = p
	ball = BallView3D.new()
	views.add_child(ball)
	ball.setup(theme, skin)
	ball.set_pole(p.pole, true)
	ball.light.visible = real_lights
	ball.position = Theme3D.to3d(p.global_position)
	p.view = ball
	_follow = Vector3(0, ball.position.y + lead, 0)


## Прогрев шейдеров. Шейдер компилируется в момент первой отрисовки материала: без прогрева
## игра «спотыкается», когда впервые появляется препятствие, вспышка или частицы (на телефоне
## и в браузере — до сотен мс). Поэтому в первые кадры уровня перед камерой рисуем по
## крошечной (меньше пикселя) копии каждого материала трассы и эффектов, с точечным светом.
func warmup(frames: int = 3) -> void:
	var root := Node3D.new()
	root.name = "Warmup"
	camera.add_child(root)
	root.position = Vector3(0, -0.25, -1.0)
	var seen := {}
	_warm_walk(views, root, seen)
	var tiny := theme.quad_mesh(Vector2(0.0008, 0.0008))
	for m: Material in Vfx.warm_materials(theme):
		_warm_particles(root, m, tiny, seen)
	var glow := theme.new_glow(Color.WHITE, 3, 0.1)
	_warm_mesh(root, glow, tiny, seen)
	if real_lights:
		var l := OmniLight3D.new()
		l.omni_range = 0.05
		l.light_energy = 0.01
		l.shadow_enabled = false
		root.add_child(l)
	for i in frames:
		await get_tree().process_frame
	if is_instance_valid(root):
		root.queue_free()


func _warm_walk(n: Node, root: Node3D, seen: Dictionary) -> void:
	if n is GeometryInstance3D:
		var gi := n as GeometryInstance3D
		var tiny := theme.quad_mesh(Vector2(0.0008, 0.0008))
		var mats: Array[Material] = []
		if gi.material_override:
			mats.append(gi.material_override)
		elif gi is MeshInstance3D and (gi as MeshInstance3D).mesh:
			var mi := gi as MeshInstance3D
			for si in mi.mesh.get_surface_count():
				var sm := mi.get_active_material(si)
				if sm:
					mats.append(sm)
		for m in mats:
			if gi is CPUParticles3D:
				_warm_particles(root, m, tiny, seen)
			elif gi is MultiMeshInstance3D:
				_warm_multimesh(root, m, (gi as MultiMeshInstance3D).multimesh, seen)
			elif gi is MeshInstance3D:
				_warm_mesh(root, m, tiny, seen, gi.cast_shadow)
	for c in n.get_children():
		_warm_walk(c, root, seen)


func _warm_mesh(root: Node3D, m: Material, mesh: Mesh, seen: Dictionary,
		shadow: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF) -> void:
	var key := "m%d_%d" % [m.get_instance_id(), shadow]
	if seen.has(key):
		return
	seen[key] = true
	var w := MeshInstance3D.new()
	w.mesh = mesh
	w.material_override = m
	w.cast_shadow = shadow
	w.extra_cull_margin = 1.0
	root.add_child(w)


func _warm_particles(root: Node3D, m: Material, mesh: Mesh, seen: Dictionary) -> void:
	var key := "p%d" % m.get_instance_id()
	if seen.has(key):
		return
	seen[key] = true
	var p := CPUParticles3D.new()
	p.amount = 1
	p.lifetime = 0.5
	p.mesh = mesh
	p.material_override = m
	p.local_coords = true
	p.initial_velocity_min = 0.0
	p.initial_velocity_max = 0.0
	p.gravity = Vector3.ZERO
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)
	p.emitting = true


func _warm_multimesh(root: Node3D, m: Material, src: MultiMesh, seen: Dictionary) -> void:
	var key := "mm%d_%s_%s" % [m.get_instance_id(), src.use_colors, src.use_custom_data]
	if seen.has(key):
		return
	seen[key] = true
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = src.use_colors
	mm.use_custom_data = src.use_custom_data
	mm.mesh = theme.quad_mesh(Vector2(0.0008, 0.0008))
	mm.instance_count = 1
	var w := MultiMeshInstance3D.new()
	w.multimesh = mm
	w.material_override = m
	root.add_child(w)


## Вспышка света, нарисованная полом (вместо OmniLight3D вне качества "high").
func floor_flash(pos: Vector3, color: Color, energy: float, light_range: float, life: float) -> void:
	if floor_mat == null:
		return
	floor_mat.set_shader_parameter("flash_pos", pos)
	floor_mat.set_shader_parameter("flash_range", light_range * 0.9)
	if _flash_tw and _flash_tw.is_valid():
		_flash_tw.kill()
	_flash_tw = create_tween()
	_flash_tw.tween_method(func(k: float) -> void:
		floor_mat.set_shader_parameter("flash_glow", Color(color, k)), energy * 0.18, 0.0, life)


## Авто-качество: окна по 2 с; два медленных окна подряд (> 21 мс на кадр, < ~48 FPS) —
## ступень ниже. Если 30 с подряд ровные 60 FPS и в этой сессии не опускались — одна ступень выше.
func _watch_perf() -> void:
	if player == null or not player.alive or get_tree().paused:
		_perf_last_us = 0
		return
	var now := Time.get_ticks_usec()
	if _perf_last_us > 0:
		var ms := (now - _perf_last_us) / 1000.0
		if _perf_skip > 0.0:
			_perf_skip -= ms / 1000.0
		elif ms < 500.0:   # рывки загрузки и свёрнутая вкладка не считаются
			_perf_acc += ms
			_perf_n += 1
			if _perf_acc >= 2000.0:
				var avg := _perf_acc / _perf_n
				_perf_acc = 0.0
				_perf_n = 0
				_perf_bad = _perf_bad + 1 if avg > 21.0 else 0
				_perf_good = _perf_good + 1 if avg < 17.4 else 0
				if _perf_bad >= 2 and auto_level < AUTO_LEVELS.size() - 1:
					# Совсем медленно (< ~33 FPS) — сразу через ступень, чтобы слабый телефон
					# не лагал лишние секунды на верхних ступенях
					var jump := 2 if avg > 30.0 else 1
					_set_auto_level(mini(auto_level + jump, AUTO_LEVELS.size() - 1))
					_stepped_down = true
				elif _perf_good >= 15 and auto_level > 0 and not _stepped_down and not _stepped_up:
					_set_auto_level(auto_level - 1)
					_stepped_up = true
	_perf_last_us = now


## Браузер: потолок плотности пикселей холста (window.devicePixelRatio переопределён в
## html/head_include). Запоминается в localStorage, чтобы следующий запуск сразу открылся так же.
static var _web_cap := 0.0


func _set_web_dpr_cap(cap: float) -> void:
	if not OS.has_feature("web") or is_equal_approx(cap, _web_cap):
		return
	_web_cap = cap
	JavaScriptBridge.eval("window.__mrDprCap=%.2f;try{localStorage.setItem('mr_dpr_cap','%.2f')}catch(e){};window.dispatchEvent(new Event('resize'));" % [cap, cap])


func _set_auto_level(lv: int) -> void:
	auto_level = lv
	_session_level = lv
	_perf_bad = 0
	_perf_good = 0
	_perf_skip = 1.0
	_apply_quality()
	SaveManager.set_setting("auto_level", lv)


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
		if floor_mat:
			floor_mat.set_shader_parameter("ball_pos", ball.position)
			if not real_lights:
				floor_mat.set_shader_parameter("ball_glow", Color(ball.light.light_color, ball.light.light_energy * 0.2))
	if _adaptive:
		_watch_perf()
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
