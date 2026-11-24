class_name SkinPreview
extends SubViewportContainer
## Живое 3D-превью шара в магазине скинов: тот же BallView3D, что в игре (ядро, кольцо,
## частицы, свечение). Шар сам меняет полярность — видно эффект переключения скина.

var viewport := SubViewport.new()
var world := Node3D.new()
var ball: BallView3D
var th3d: Theme3D
var _t := 0.0
var _next_switch := 1.4
## Цвет подсветки под шаром (рисует родительский Control, см. SkinShop).
var glow_color := Color.WHITE


func _init(px: Vector2) -> void:
	custom_minimum_size = px
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Картинка прозрачного вьюпорта уже с умноженной альфой: так свечение ложится на фон без тёмной каймы
	var cm := CanvasItemMaterial.new()
	cm.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	material = cm
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.size = Vector2i(px)
	add_child(viewport)


func _ready() -> void:
	th3d = Theme3D.new(TrackStyles.current())
	# Фон превью прозрачный: свечения должны писать альфу, иначе вокруг шара чёрный квадрат
	th3d.alpha_glow = true
	viewport.add_child(world)
	var env := Environment.new()
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var light := DirectionalLight3D.new()
	world.add_child(light)
	th3d.setup_environment(env, light, true)
	# Прозрачный фон: панель магазина видна под шаром
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.fog_enabled = false
	light.shadow_enabled = false
	var cam := Camera3D.new()
	cam.fov = 32.0
	# Тот же наклон, что у игровой камеры: сверху-сзади
	cam.position = Vector3(0, -0.78, 1.5)
	world.add_child(cam)
	cam.look_at(Vector3.ZERO, Vector3.UP)
	cam.make_current()
	Vfx.preview_root = world
	Vfx.preview_theme = th3d
	ball = BallView3D.new()
	world.add_child(ball)
	ball.setup(th3d, Skins.by_id(SaveManager.current_skin()))


func _exit_tree() -> void:
	if Vfx.preview_root == world:
		Vfx.preview_root = null
		Vfx.preview_theme = null


func show_skin(sk: Dictionary) -> void:
	ball.apply_skin(sk)
	ball.appear()
	_next_switch = 1.6


func _process(delta: float) -> void:
	if ball == null:
		return
	_t += delta
	_next_switch -= delta
	if _next_switch <= 0.0:
		_next_switch = 1.8
		ball.on_switch(Magnetism.opposite(ball.pole))
	# Лёгкое покачивание, чтобы было видно растяжение и частицы
	var sway := Vector2(sin(_t * 1.3) * 140.0, 0.0)
	ball.sync(Vector2(360.0 + sin(_t * 1.3) * 6.0, 0.0), sway, delta)
	glow_color = th3d.pole_color(ball.pole)
