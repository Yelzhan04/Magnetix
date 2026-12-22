class_name SkinPreview
extends Control
## Живое 3D-превью шара в магазине скинов: тот же BallView3D, что в игре (ядро, кольцо,
## частицы, след, свечение). Два режима:
##  • «Витрина» — крупный шар над неоновым постаментом летает восьмёркой (виден след),
##    сам меняет полярность и вращается; при выборе скина — быстрый оборот;
##  • «В игре» — кусок настоящей трассы со стенами: шар бежит вперёд и перескакивает
##    от стены к стене, камера как в игре.

enum Mode { SHOWCASE, INGAME }

const BG := Color(0.012, 0.018, 0.045)
## Длина «петли» трассы в режиме «В игре», ед. 3D: кратна клетке пола (0.8 и 3.2),
## поэтому перенос шара назад на неё не виден.
const LOOP := 12.8
const RUN_SPEED := 360.0          # px/с вперёд, как в середине мира
const WALL_L := 80.0
const WALL_R := 640.0
const WALL_W := 40.0

var viewport := SubViewport.new()
var world := Node3D.new()
var ball: BallView3D
var th3d: Theme3D
var cam := Camera3D.new()
var mode: int = Mode.SHOWCASE
## Цвет подсветки рамки (полярность шара), читает SkinShop.
var glow_color := Color.WHITE

var _t := 0.0
var _next_switch := 1.4
var _spin := 0.0
var _spin_v := 0.0
var _showcase := Node3D.new()
var _track := Node3D.new()
var _show_floor: ShaderMaterial
var _track_floor: ShaderMaterial
var _rings: Array[StandardMaterial3D] = []
var _walls: Array[SurfaceView3D] = []
var _wall_flash := [0.0, 0.0]
var _run := Vector2(126.0, 0.0)
var _run_vx := 0.0
var _landed := true
var _cam_follow := Vector3.ZERO
var _win: Dictionary = {}      # эффект победы, который повторяется в превью
var _win_t := 0.0
var _px := Vector2.ZERO
var sway := 1.0             # размах восьмёрки на витрине
var _outer: Array = []


func _init(px: Vector2) -> void:
	_px = px
	custom_minimum_size = px
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport.own_world_3d = true
	viewport.transparent_bg = false
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.size = Vector2i(px)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	# Картинку вьюпорта показывает обычный TextureRect (без SubViewportContainer:
	# облегчённый веб-движок собран без «продвинутых» GUI-классов)
	var view := TextureRect.new()
	view.texture = viewport.get_texture()
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_SCALE
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/rounded_view.gdshader")
	sm.set_shader_parameter("px_size", px)
	sm.set_shader_parameter("radius", 20.0)
	view.material = sm
	add_child(view)


func _ready() -> void:
	th3d = Theme3D.new(TrackStyles.current())
	viewport.add_child(world)
	var env := Environment.new()
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var light := DirectionalLight3D.new()
	world.add_child(light)
	th3d.setup_environment(env, light, true)
	env.background_mode = Environment.BG_COLOR
	env.background_color = BG
	env.fog_enabled = true
	env.fog_light_color = BG
	env.fog_density = 0.06
	light.shadow_enabled = false
	cam.near = 0.1
	cam.far = 40.0
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	world.add_child(cam)
	cam.make_current()
	_outer = [Vfx.preview_root, Vfx.preview_theme]
	Vfx.preview_root = world
	Vfx.preview_theme = th3d
	_build_showcase()
	_build_track()
	world.add_child(_showcase)
	world.add_child(_track)
	ball = BallView3D.new()
	world.add_child(ball)
	ball.setup(th3d, Skins.by_id(SaveManager.current_skin()))
	set_mode(Mode.SHOWCASE)


func _exit_tree() -> void:
	if Vfx.preview_root == world:
		# Превью поверх другого превью (награда коллекции): эффекты возвращаются в прежнее
		var back := not _outer.is_empty() and is_instance_valid(_outer[0])
		Vfx.preview_root = _outer[0] if back else null
		Vfx.preview_theme = _outer[1] if back else null


func _build_showcase() -> void:
	var fl := th3d.make_floor(-6.0, 6.0)
	_show_floor = fl.material_override as ShaderMaterial
	_show_floor.set_shader_parameter("blob", 0.55)
	_show_floor.set_shader_parameter("half_width", 40.0)
	_showcase.add_child(fl)
	# Постамент: два неоновых кольца на полу под шаром
	for r in [[0.6, 0.63, 2.2], [0.76, 0.775, 1.0]]:
		var m := th3d.new_neon(th3d.c_n, r[2])
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var ring := th3d.mi(th3d.torus_mesh(r[0], r[1], 64), m, Vector3(0, 0, Theme3D.FLOOR_Z + 0.01), _showcase)
		ring.rotation.x = PI * 0.5
		ring.scale = Vector3(1.0, 0.25, 1.0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rings.append(m)


func _build_track() -> void:
	var fl := th3d.make_floor(-LOOP, LOOP * 3.0)
	_track_floor = fl.material_override as ShaderMaterial
	_track_floor.set_shader_parameter("blob", 0.55)
	_track_floor.set_shader_parameter("half_width", (360.0 - WALL_L - WALL_W * 0.5) * Theme3D.U)
	_track.add_child(fl)
	var wl := LOOP * 4.0 / Theme3D.U
	for side in 2:
		var pole := Magnetism.Pole.BLUE if side == 0 else Magnetism.Pole.RED
		var w := th3d.make_surface(Vector2(WALL_W, wl), pole)
		w.position = Theme3D.to3d(Vector2(WALL_L if side == 0 else WALL_R, -wl * 0.5 + LOOP / Theme3D.U))
		w.pole = pole
		_track.add_child(w)
		_walls.append(w)


## «Витрина» или «В игре».
func set_mode(m: int) -> void:
	mode = m
	Vfx.preview_close = m == Mode.SHOWCASE   # у витрины камера вдвое ближе, эффекты мельче
	_showcase.visible = m == Mode.SHOWCASE
	_track.visible = m == Mode.INGAME
	ball.rotation = Vector3.ZERO
	if m == Mode.INGAME:
		cam.fov = 46.0
		_run = Vector2(_wall_x(ball.pole), 0.0)
		_run_vx = 0.0
		_cam_follow = Theme3D.to3d(_run) + Vector3(0, 1.3, 0)
	else:
		cam.fov = 34.0
	_reset_trail()
	_next_switch = 1.0


func _wall_x(p: int) -> float:
	var r := BallView3D.R / Theme3D.U + 2.0
	return WALL_L + WALL_W * 0.5 + r if p == Magnetism.Pole.BLUE else WALL_R - WALL_W * 0.5 - r


func _reset_trail() -> void:
	ball._trail_pts.clear()
	ball._trail_ts.clear()


func show_skin(sk: Dictionary) -> void:
	ball.apply_skin(sk)
	ball.appear()
	_next_switch = 1.6


## Примерка: шар и набор эффектов (до покупки). show_win — проигрывать эффект победы.
func show_look(sk: Dictionary, look: Dictionary, show_win: bool) -> void:
	ball.loadout = look
	ball.refresh_rigs()
	ball.trail_duration = 0.55 if not (look.get("trail", {}) as Dictionary).is_empty() else 0.32
	_reset_trail()
	show_skin(sk)
	_win = look.get("win", {}) if show_win else {}
	_win_t = 0.5


## Показать эффект победы ещё раз (касание превью).
func replay() -> void:
	if not _win.is_empty() and _win_t > 0.4:
		_win_t = 0.05


## Быстрый оборот шара (выбор скина, касание превью).
func spin(power: float = 1.0) -> void:
	_spin_v = maxf(_spin_v, 22.0 * power)


## Покупка: шар появляется заново, золотая волна, конфетти, быстрый оборот.
func celebrate() -> void:
	ball.appear()
	spin(1.4)
	var at := ball.global_position
	Vfx.shock(at, th3d.c_gold, 2.2, 0.6, 2.0)
	Vfx.burst(at, th3d.c_gold.lightened(0.3), 40, 4.5, 0.6, 0.08)
	Vfx.flash(at, th3d.c_gold, 6.0, 4.0, 0.6)
	Vfx.confetti(at + Vector3(0, 0, 0.6), 60)


func _process(delta: float) -> void:
	if ball == null:
		return
	_t += delta
	_next_switch -= delta
	if not _win.is_empty():
		_win_t -= delta
		if _win_t <= 0.0:
			_win_t = 3.2
			CosmeticFx.win(ball.global_position + Vector3(0, 0, -0.2), _win, self)
	var switched := false
	if _next_switch <= 0.0:
		_next_switch = 1.8 if mode == Mode.SHOWCASE else 0.75 + 0.45 * (0.5 + 0.5 * sin(_t * 2.3))
		ball.on_switch(Magnetism.opposite(ball.pole))
		switched = true
	if mode == Mode.SHOWCASE:
		_process_showcase(delta)
	else:
		_process_track(delta, switched)
	glow_color = th3d.pole_color(ball.pole)


func _process_showcase(delta: float) -> void:
	# Восьмёрка над постаментом: виден след и частицы скина
	var w := 1.15
	var a := _t * w
	var p3 := Vector3(sin(a) * 0.42, sin(a * 2.0) * 0.14, 0.0) * sway
	var v3 := Vector3(cos(a) * 0.42 * w, cos(a * 2.0) * 0.28 * w, 0.0) * sway
	var p2 := Vector2(360.0 + p3.x / Theme3D.U, -p3.y / Theme3D.U)
	ball.sync(p2, Vector2(v3.x, -v3.y) / Theme3D.U, delta)
	# Шар парит над постаментом
	ball.position.z = 0.12 + 0.04 * sin(_t * 2.2)
	# Ровное вращение + быстрый оборот после выбора
	_spin_v = move_toward(_spin_v, 0.0, delta * 18.0)
	_spin += delta * (1.1 + _spin_v)
	ball.rotation = Vector3(0.0, 0.0, _spin)
	_show_floor.set_shader_parameter("ball_pos", ball.position)
	var c := th3d.pole_color(ball.pole)
	for i in _rings.size():
		_rings[i].albedo_color = c
		_rings[i].emission = c
		_rings[i].emission_energy_multiplier = (2.2 if i == 0 else 1.0) * (0.8 + 0.2 * sin(_t * 4.0 + i))
	var pitch := deg_to_rad(52.0)
	var look := Vector3(0.0, 0.02, -0.05)
	cam.position = look + Vector3(0, -2.55 * sin(pitch), 2.55 * cos(pitch))
	cam.look_at(look, Vector3.UP)


func _process_track(delta: float, switched: bool) -> void:
	delta = minf(delta, 1.0 / 30.0)   # на медленном кадре пружина шара иначе «разлетается»
	if switched:
		_landed = false
	# Шар тянет к стене своего цвета: пружина с затуханием, как короткий перелёт в игре
	var tx := _wall_x(ball.pole)
	var om := 15.0
	_run_vx += (om * om * (tx - _run.x) - 2.0 * om * _run_vx) * delta
	_run.x += _run_vx * delta
	_run.y -= RUN_SPEED * delta
	if not _landed and absf(tx - _run.x) < 6.0:
		_landed = true
		var side := 0 if ball.pole == Magnetism.Pole.BLUE else 1
		_wall_flash[side] = 1.0
		ball.on_land(Vector2(1.0 if side == 0 else -1.0, 0.0), clampf(absf(_run_vx) / 1400.0, 0.2, 1.0))
	# Перенос назад на длину петли: пол и стены повторяются, рывка не видно
	if -_run.y * Theme3D.U > LOOP * 2.0:
		var shift := LOOP / Theme3D.U
		_run.y += shift
		_cam_follow.y -= LOOP
		for i in ball._trail_pts.size():
			ball._trail_pts[i].y -= LOOP
		ball.sparks.restart()
	ball.sync(_run, Vector2(_run_vx, 0.0), delta)
	_track_floor.set_shader_parameter("ball_pos", ball.position)
	for i in _walls.size():
		_wall_flash[i] = move_toward(_wall_flash[i], 0.0, delta * 3.0)
		_walls[i].refresh(1.0 if _walls[i].pole == ball.pole else 0.0, _wall_flash[i], _t)
	var b3 := ball.position
	var want := Vector3(b3.x * 0.3, b3.y + 1.3, 0.0)
	_cam_follow = _cam_follow.lerp(want, 1.0 - exp(-8.0 * delta))
	var pitch := deg_to_rad(36.0)
	cam.position = _cam_follow + Vector3(0, -5.6 * sin(pitch), 5.6 * cos(pitch))
	cam.look_at(_cam_follow, Vector3.UP)
