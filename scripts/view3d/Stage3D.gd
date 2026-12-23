class_name Stage3D
extends Node3D
## 3D-сцена поверх 2D-геймплея (подход 2.5D): физика, столкновения и управление остаются
## в 2D, а всё видимое строится здесь — окружение, свет, тени, свечение, камера и модели.
## Объекты уровня сами регистрируют свои 3D-виды (add_view). Координаты: Theme3D.to3d().

static var current: Stage3D

## Наклон камеры от вертикали, градусы (0 = строго сверху).
@export var pitch_deg: float = 31.0
@export var distance: float = 11.5
@export var base_fov: float = 51.5
## Насколько камера смотрит вперёд шара, ед. 3D.
@export var lead: float = 2.7
@export var follow_speed: float = 8.0

## Камера уровней откликается на забег: на быстрых уровнях смотрит дальше вперёд, со скоростью
## и комбо чуть расширяет обзор, наклоняется в перелёте между стенами, а на событии уровня
## встаёт отвеснее, чтобы удары были видны раньше. Повороты трассы и управление не меняются.
const LEAD_FAST := 3.4             # обзор вперёд на самых быстрых уровнях, ед. 3D
const SPEED_SLOW := 300.0          # скорости уровней, px/с
const SPEED_FAST := 395.0
const ZOOM_MAX := 3.0              # расширение обзора от скорости и комбо, градусы
const TILT_MAX := 1.5              # наклон в перелёте, градусы
const TILT_SPEED := 900.0          # боковая скорость, при которой наклон полный, px/с
const EVENT_PITCH := 28.0
const GLIDE_T := 0.25              # плавный перенос камеры после портала, с
const GLIDE_JUMP := 1.5            # скачок шара за кадр, который считается порталом, ед. 3D

## Настройка «Меньше движения»: без тряски, наклонов и изменения обзора (уровни и INFINITE RUN).
static var reduce_motion := false


static func set_reduce_motion(on: bool) -> void:
	reduce_motion = on
	SaveManager.set_setting("reduce_motion", on)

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

## Качество графики (настройка "quality"): "auto", "high", "medium", "low".
## MAGNETIXX 2.0: одна таблица ступеней LEVELS (от лучшей к самой лёгкой). Ручной выбор —
## фиксированная ступень, «авто» сам ходит по таблице по замерам кадров.
## Замер (фаза 1, 720x1280, программная отрисовка llvmpipe, уровень classic 3):
##   MSAA 2x ≈ +32% времени кадра, свечение (glow) ≈ +11…35%, карта теней ≈ +9% и ×2 треугольников,
##   разрешение 3D и фон — заметно меньше. Поэтому ступени снимают их именно в таком порядке.
## Что меняется между ступенями — ТОЛЬКО вид: препятствия, предметы, подсказки и физика
## одинаковы на всех ступенях (это проверяют тест и бот на «low»).
##   density — 3D-пикселей на CSS-пиксель (в браузере экран до 2x; 2.0 = полное разрешение);
##   msaa — сглаживание краёв 3D; shadows — настоящая карта теней (иначе мягкое пятно под шаром);
##   glow — свечение; fx — доля частиц эффектов; hq — полный декор мира и фон в полном разрешении;
##   dpr_cap — только браузер: весь холст (и интерфейс) в 1x вместо 2x.
const LEVELS: Array[Dictionary] = [
	{"name": "high", "density": 2.0, "msaa": 4, "shadows": true, "glow": true, "fx": 1.0, "hq": true},
	{"name": "high", "density": 2.0, "msaa": 2, "shadows": true, "glow": true, "fx": 1.0, "hq": true},
	{"name": "medium", "density": 1.5, "msaa": 0, "shadows": false, "glow": true, "fx": 0.75, "hq": true},
	{"name": "medium", "density": 1.25, "msaa": 0, "shadows": false, "glow": true, "fx": 0.7, "hq": true},
	{"name": "low", "density": 1.0, "msaa": 0, "shadows": false, "glow": false, "fx": 0.45, "hq": false},
	{"name": "low", "density": 0.8, "msaa": 0, "shadows": false, "glow": false, "fx": 0.4, "hq": false, "dpr_cap": 1.0},
]
## Совместимость со старым кодом и тестами.
const AUTO_LEVELS := LEVELS
## Ручной выбор → ступень.
const PRESET_LEVEL := {"high": 0, "medium": 2, "low": 4}
## С какой ступени «авто» начинает, пока устройство ещё не измерено:
## ПК — высокое (1: MSAA 2x), телефон и браузер на телефоне — среднее (2).
static func default_auto_level() -> int:
	if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return 2
	if OS.has_feature("web") and DisplayServer.is_touchscreen_available():
		return 2
	return 1

var quality := "high"
var auto_level := 1
var level_cfg: Dictionary = LEVELS[1]
var real_lights := true
var shadows_on := true
## Доля частиц эффектов на текущей ступени (Vfx).
var fx_mult := 1.0
static var _session_level := -1
static var _stepped_down := false
static var _stepped_up := false
var _adaptive := false
var _perf_last_us := 0
var _win := PackedFloat32Array()
var _win_ms := 0.0
var _perf_bad := 0
var _perf_good := 0
var _perf_skip := 1.5
var _flash_k := 0.0
var _flash_tw: Tween

var _follow := Vector3.ZERO
var _fov_kick := 0.0
var _fov_speed := 0.0
var _fov_speed_target := 0.0
var _combo_k := 0.0
var _event_on := false
var _pitch := -1.0
var _tilt := 0.0
var _glide := 0.0
var _glide_from := Vector3.ZERO
var _last_y := INF
var _tint := Color(0, 0, 0, 0)
var _tint_target := Color(0, 0, 0, 0)


func _enter_tree() -> void:
	current = self
	reduce_motion = bool(SaveManager.get_setting("reduce_motion", false))


func _exit_tree() -> void:
	if current == self:
		current = null
	get_viewport().scaling_3d_scale = 1.0
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED


## Применить качество (в начале уровня и когда «авто» меняет ступень).
func _apply_quality() -> void:
	var vp := get_viewport()
	var lv: Dictionary = LEVELS[auto_level]
	level_cfg = lv
	_set_web_dpr_cap(float(lv.get("dpr_cap", 2.0)))
	var dpr := clampf(DisplayServer.screen_get_scale(), 1.0, float(lv.get("dpr_cap", 2.0)))
	var scale := clampf(float(lv["density"]) / dpr, 0.5, 1.0)
	var msaa := int(lv["msaa"])
	if OS.has_feature("web"):
		msaa = mini(msaa, 2)   # WebGL: 4x — лишний расход памяти и пропускной способности
	shadows_on = bool(lv["shadows"])
	fx_mult = float(lv["fx"])
	high_quality = bool(lv["hq"])
	# Настоящие точечные огни (шар, вспышки) — только «высокое» на ПК: в Compatibility каждый
	# такой свет — лишний проход отрисовки для каждого освещённого объекта, включая пол.
	real_lights = auto_level == 0 and quality == "high" and not OS.has_feature("web") and not OS.has_feature("mobile")
	if ball and ball.light:
		ball.light.visible = real_lights
	if quality == "high" and not OS.has_feature("web"):
		light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		light.directional_shadow_max_distance = 26.0
	else:
		# Одна карта теней вместо двух каскадов, покороче — вдвое дешевле
		light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		light.directional_shadow_max_distance = 18.0
	env.glow_enabled = bool(lv["glow"])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scale3d="):
			scale = float(a.trim_prefix("--scale3d="))
		elif a.begins_with("--msaa="):   # QA: сравнение сглаживания
			msaa = int(a.trim_prefix("--msaa="))
		elif a == "--no-glow":   # QA: цена отдельных эффектов
			env.glow_enabled = false
		elif a == "--no-shadows":
			shadows_on = false
		elif a == "--no-fog":
			env.fog_enabled = false
		elif a == "--no-adjust":
			env.adjustment_enabled = false
	light.shadow_enabled = shadows_on
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = scale
	vp.msaa_3d = {2: Viewport.MSAA_2X, 4: Viewport.MSAA_4X}.get(msaa, Viewport.MSAA_DISABLED)
	if floor_mat:
		floor_mat.set_shader_parameter("blob", 0.0 if shadows_on else 0.5)
	if "--autoplay" in OS.get_cmdline_user_args():
		print("AUTOPLAY: QUALITY %s level=%d scale=%.2f msaa=%d shadows=%s glow=%s" % [quality, auto_level, scale, msaa, shadows_on, env.glow_enabled])


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var args := OS.get_cmdline_user_args()
	quality = str(SaveManager.get_setting("quality", SaveManager.default_quality()))
	for a in args:
		if a == "--low":   # QA: замер «экономной» графики
			quality = "low"
		elif a.begins_with("--quality="):
			quality = a.trim_prefix("--quality=")
	if quality not in ["high", "medium", "low", "auto"]:
		quality = "auto"
	if quality == "auto":
		# Старт — с выученной ступени этого устройства (раньше брали на ступень выше —
		# из-за этого слабый телефон лагал первые секунды каждого запуска).
		if _session_level < 0:
			_session_level = clampi(int(SaveManager.get_setting("auto_level", default_auto_level())), 0, LEVELS.size() - 1)
		auto_level = _session_level
		for a in args:
			if a.begins_with("--auto-level="):
				auto_level = clampi(int(a.trim_prefix("--auto-level=")), 0, LEVELS.size() - 1)
	else:
		auto_level = PRESET_LEVEL[quality]
	high_quality = bool(LEVELS[auto_level]["hq"])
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
	(floor_mesh.mesh as PlaneMesh).size.x = 7.36
	(floor_mesh.material_override as ShaderMaterial).set_shader_parameter("half_width", 3.68)
	views.add_child(floor_mesh)
	floor_mat = floor_mesh.material_override as ShaderMaterial
	floor_mat.set_shader_parameter("blob", 0.0 if shadows_on else 0.5)
	# Декор мира вдоль трассы (за стенами): кусками-MultiMesh, каждый кусок отсекается камерой
	_decor_idx = WorldDecor.build(theme, views, y0, y1)
	_floor_y0 = y0
	_floor_y1 = y1
	wake = WakeLights.new()
	views.add_child(wake)
	wake.setup(theme)
	_follow = Vector3(0, -y_start_2d * Theme3D.U + lead, 0)


## Бесконечный забег: дотянуть пол и декор вперёд до y_to_2d и убрать декор позади y_keep_2d
## (координаты трассы 2D). Пол один: его плоскость растягивается, шейдер рисует по мировым
## координатам, поэтому шва нет.
var _decor_idx := 0
var wake: WakeLights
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


## Впереди крупный механизм: у дороги в точке y (м) загораются маяки. Препятствия зовут эту функцию,
## а не WakeLights напрямую: иначе меню вместе с ними загружает всю сцену уровня (+20 МБ в отладке).
func wake_at(y: float) -> void:
	if wake:
		wake.wake(y)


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
	_follow = Vector3(0, ball.position.y + lead_for(p.forward_speed), 0)
	_last_y = INF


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


## Авто-качество (MAGNETIXX 2.0). Кадры собираются в окна по ~1 с; по окну берётся МЕДИАНА
## (одиночный рывок — загрузка звука, сборка мусора — не опускает графику зря).
##  • медиана > 45 мс (< 22 FPS) в одном окне — сразу на две ступени вниз;
##  • медиана > 20.5 мс (< ~49 FPS) два окна подряд — на ступень вниз (> 30 мс — на две);
##  • 25 окон подряд медиана < 13.5 мс и в этой сессии не опускались — одна ступень вверх.
## Раньше: окна по 2 с со средним, и кадры дольше 500 мс не считались вовсе — на очень
## медленном устройстве качество не снижалось никогда (найдено замером web-сборки).
func _watch_perf() -> void:
	if player == null or not player.alive or get_tree().paused:
		_perf_last_us = 0
		return
	_measure_frame()


## Один кадр в окно замера (INFINITE RUN зовёт его из своей сцены).
func _measure_frame() -> void:
	var now := Time.get_ticks_usec()
	if _perf_last_us > 0:
		var ms := (now - _perf_last_us) / 1000.0
		if _perf_skip > 0.0:
			_perf_skip -= ms / 1000.0
		elif ms < 3000.0:   # свёрнутая вкладка не считается
			_win.append(ms)
			_win_ms += ms
			if _win_ms >= 1000.0 or _win.size() >= 120:
				var sorted := _win.duplicate()
				sorted.sort()
				var med: float = sorted[sorted.size() / 2]
				_win.clear()
				_win_ms = 0.0
				_perf_bad = _perf_bad + 1 if med > 20.5 else 0
				_perf_good = _perf_good + 1 if med < 13.5 else 0
				var last := LEVELS.size() - 1
				if med > 45.0 and auto_level < last:
					_set_auto_level(mini(auto_level + 2, last))
					_stepped_down = true
				elif _perf_bad >= 2 and auto_level < last:
					_set_auto_level(mini(auto_level + (2 if med > 30.0 else 1), last))
					_stepped_down = true
				elif _perf_good >= 25 and auto_level > 0 and not _stepped_down and not _stepped_up:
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
	_perf_skip = 0.5
	_win.clear()
	_win_ms = 0.0
	_apply_quality()
	SaveManager.set_setting("auto_level", lv)


## «Удар» зума — для особых бонусов (щит, импульс, кристалл).
func zoom_punch(amount: float = 6.0) -> void:
	if not reduce_motion:
		_fov_kick = maxf(_fov_kick, amount)


## Комбо 0..1 чуть расширяет обзор.
func set_combo(k: float) -> void:
	_combo_k = clampf(k, 0.0, 1.0)


## Появление мира (WorldArrival): дома стоят не дальше y м от шара, дальше ещё не выросли.
func set_rise(y: float) -> void:
	theme.scenery.set_shader_parameter("rise", ball.position.y + y)


## Кадр сцены, пока игра стоит на паузе: камера у шара, огни и механизмы домов живут.
func still_frame(delta: float) -> void:
	_process(delta)


## Идёт событие уровня: камера плавно встаёт отвеснее.
func set_event(on: bool) -> void:
	_event_on = on


## Обзор вперёд для скорости уровня.
func lead_for(speed: float) -> float:
	return lerpf(lead, maxf(lead, LEAD_FAST), clampf(inverse_lerp(SPEED_SLOW, SPEED_FAST, speed), 0.0, 1.0))


## Эффект скорости: расширение обзора.
func set_speed_effect(on: bool) -> void:
	_fov_speed_target = 9.0 if on else 0.0


## Цветовой оттенок пола (события, замедление времени).
func set_tint(c: Color) -> void:
	_tint_target = c


var _scenery_time := 0.0
var _scenery_rate := 1.0
var _flip_age := 9.0
var _flip_pole := -1
var _mood := 0.0


func _process(delta: float) -> void:
	if player == null:
		return
	var p2 := player.interpolated_position()
	if ball:
		ball.speed_k = clampf(inverse_lerp(SPEED_SLOW, SPEED_FAST, player.forward_speed * player.speed_mult), 0.0, 1.0) if player.alive else 0.0
		ball.sync(p2, player.side_velocity(), delta)
		# Часы декора: в зоне времени шестерни идут медленнее, перед перегрузкой цеха вентиляторы разгоняются
		_scenery_rate = move_toward(_scenery_rate, clampf(Obstacle.speed_scale, 0.35, 1.0) * (2.2 if _event_on and not reduce_motion else 1.0), delta * 1.6)
		_scenery_time += delta * _scenery_rate
		_flip_age += delta
		if ball.pole != _flip_pole:
			_flip_pole = ball.pole
			_flip_age = 0.0
		_mood = move_toward(_mood, _combo_k, delta * 1.5)
		for m: ShaderMaterial in [theme.scenery, theme.gates]:
			m.set_shader_parameter("clock", _scenery_time)
			m.set_shader_parameter("field_pos", ball.position)
			m.set_shader_parameter("charge", ball.light.light_color)
			m.set_shader_parameter("flip_age", _flip_age)
			m.set_shader_parameter("combo", _mood)
			m.set_shader_parameter("alive", 0.0 if reduce_motion else 1.0)
		if wake:
			wake.step(delta, ball.position.y)
		if floor_mat:
			floor_mat.set_shader_parameter("ball_pos", ball.position)
			if not real_lights:
				floor_mat.set_shader_parameter("ball_glow", Color(ball.light.light_color, ball.light.light_energy * 0.2))
	if _adaptive:
		_watch_perf()
	var b3 := Theme3D.to3d(p2)
	var want := Vector3(clampf(b3.x / 3.2, -1.0, 1.0) * 0.35, b3.y + lead_for(player.forward_speed), 0.0)
	if b3.y - _last_y > GLIDE_JUMP:   # портал: камера доезжает до шара, а не перескакивает
		_glide = 1.0
		_glide_from = _follow
	_last_y = b3.y
	if _glide > 0.0:
		_glide = maxf(0.0, _glide - delta / GLIDE_T)
		_follow = want.lerp(_glide_from, _glide * _glide * _glide)
	else:
		_follow = _follow.lerp(want, 1.0 - exp(-follow_speed * delta))
		_follow.y = maxf(_follow.y, want.y - 1.2)
	var shake := Vector3.ZERO
	if cam2d:
		shake = Vector3(cam2d.offset.x, -cam2d.offset.y, 0.0) * Theme3D.U
	var side := clampf(player.side_velocity().x / TILT_SPEED, -1.0, 1.0) if player.alive else 0.0
	_tilt = 0.0 if reduce_motion else lerpf(_tilt, side * TILT_MAX, 1.0 - exp(-delta * 7.0))
	var pitch_want := minf(pitch_deg, EVENT_PITCH) if _event_on and not reduce_motion else pitch_deg
	_pitch = pitch_want if _pitch < 0.0 else lerpf(_pitch, pitch_want, 1.0 - exp(-delta * 2.5))
	var pitch := deg_to_rad(_pitch)
	var look := _follow + shake
	camera.position = look + Vector3(0, -distance * sin(pitch), distance * cos(pitch))
	camera.look_at(look, Vector3.UP.rotated(Vector3.BACK, deg_to_rad(-_tilt)))
	_fov_kick = move_toward(_fov_kick, 0.0, delta * 14.0)
	var run := ZOOM_MAX * (0.5 * clampf(inverse_lerp(SPEED_SLOW, SPEED_FAST, player.forward_speed), 0.0, 1.0) + 0.5 * _combo_k)
	_fov_speed = 0.0 if reduce_motion else lerpf(_fov_speed, maxf(_fov_speed_target, run), 1.0 - exp(-delta * (4.0 if _fov_speed_target > 0.0 else 1.5)))
	if reduce_motion:
		_fov_kick = 0.0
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
