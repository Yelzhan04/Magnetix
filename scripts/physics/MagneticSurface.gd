@tool
class_name MagneticSurface
extends StaticBody2D
## Магнитная (или нейтральная) поверхность-прямоугольник.
## Синяя притягивает шар в состоянии N, красная — в состоянии S,
## противоположный цвет вблизи отталкивает. Нейтральная — просто стена.
##
## Отрисовка (важно для производительности на телефонах):
##  * основа — статичный узор стиля, рисуется ОДИН раз и порезана на куски ≤ CHUNK px,
##    чтобы Godot не рисовал куски за пределами экрана;
##  * overlay — лёгкий динамический слой (подсветка, когда стена тянет шар, вспышка);
##  * fx — аддитивное свечение (только для неоновых стилей).

const CHUNK := 640.0

@export var pole: Magnetism.Pole = Magnetism.Pole.BLUE:
	set(v):
		pole = v
		_refresh()

@export var size: Vector2 = Vector2(40, 400):
	set(v):
		size = v
		_refresh()

## Множитель силы этой поверхности (1 = стандарт).
@export var strength: float = 1.0
## > 0 — блок рассыпается через столько секунд после касания шара (препятствие H).
@export var crumble_after: float = 0.0
## Через сколько секунд рассыпавшийся блок возвращается (0 — не возвращается).
@export var respawn_after: float = 0.0

signal crumbled

## Стена-перевёртыш (v8): раз в flip_period секунд меняет цвет; за FLIP_WARN до смены
## мигает и щёлкает. 0 — обычная стена. flip_offset сдвигает такт (волна по участкам).
@export var flip_period: float = 0.0
@export var flip_offset: float = 0.0
const FLIP_WARN := 0.9
## Подсказка мира при первой встрече («flip», «island»), пусто — без подсказки.
var hint_kind := ""
var _flip_clock := 0.0
var _hinted := false
var _player: Node2D
var _marks: Array[Node3D] = []

## 3D-вид (режим 2.5D). Двигающиеся поверхности обновляют его каждый кадр.
var view: SurfaceView3D
var moving := false
var _crumble_t := -1.0
var _gone := false
var _swap_t := -1.0

var _shape: CollisionShape2D
var _base_root: Node2D
var _overlay: Node2D
var _fx: Node2D
var _energy := 0.0      # 0..1, плавно растёт, когда эта поверхность тянет шар
var _energy_target := 0.0
var _flash := 0.0       # вспышка при прилипании
var _time := 0.0
var _overlay_dirty := true
var _onscreen: VisibleOnScreenNotifier2D


func _ready() -> void:
	collision_layer = Magnetism.LAYER_WORLD
	collision_mask = 0
	add_to_group(Magnetism.GROUP)
	_shape = CollisionShape2D.new()
	_shape.shape = RectangleShape2D.new()
	add_child(_shape, false, Node.INTERNAL_MODE_FRONT)
	if not Engine.is_editor_hint() and Stage3D.current:
		# 2.5D: рисует только 3D-вид, 2D-слои не создаём (экономия на телефонах)
		(_shape.shape as RectangleShape2D).size = size
		view = Stage3D.current.theme.make_surface(size, pole)
		Stage3D.current.add_view(view)
		if crumble_after > 0.0:
			_add_cracks()
		if flip_period > 0.0:
			_add_flip_marks()
		sync_view()
		return
	_base_root = Node2D.new()
	add_child(_base_root, false, Node.INTERNAL_MODE_FRONT)
	_overlay = Node2D.new()
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay, false, Node.INTERNAL_MODE_FRONT)
	_fx = Magnetism.make_fx_layer(self, _draw_fx, 1)
	# Анимированные слои стены за экраном не обновляем и не рисуем
	_onscreen = VisibleOnScreenNotifier2D.new()
	add_child(_onscreen, false, Node.INTERNAL_MODE_FRONT)
	_time = randf() * 10.0
	_refresh()


func _refresh() -> void:
	if _shape:
		(_shape.shape as RectangleShape2D).size = size
	if _onscreen:
		_onscreen.rect = Rect2(-size * 0.5, size).grow(60.0)
	if _base_root:
		_rebuild_chunks()
	if _overlay:
		_overlay.queue_redraw()
	if _fx:
		_fx.queue_redraw()


func _rebuild_chunks() -> void:
	for c in _base_root.get_children():
		c.queue_free()
	var ls := _long_size()
	var n := maxi(1, ceili(ls.y / CHUNK))
	var len := ls.y / n
	var rot := _frame_rot()
	for i in n:
		var chunk := Node2D.new()
		chunk.rotation = rot
		chunk.position = Vector2(0, -ls.y * 0.5 + len * (i + 0.5)).rotated(rot)
		var cs := Vector2(ls.x, len)
		chunk.draw.connect(func() -> void:
			var st := TrackStyles.current()
			st.set_frame(chunk, Transform2D.IDENTITY)
			st.draw_surface(chunk, cs, 0.0, pole, 0.0, 0.0, 0.0))
		_base_root.add_child(chunk)


func is_magnetic() -> bool:
	return pole != Magnetism.Pole.NEUTRAL and not _gone


## Есть ли поверхность физически (раскрошившаяся — нет, пока не восстановится).
func is_solid() -> bool:
	return not _gone


## Перенести 3D-вид в текущее положение поверхности.
func sync_view() -> void:
	if view:
		view.position = Theme3D.to3d(global_position)
		view.rotation = Vector3(0, 0, -global_rotation)


## Событие «Магнитный хаос»: стена мигает и через delay секунд меняет полярность.
func begin_swap(delay: float) -> void:
	if not is_magnetic() or _swap_t > 0.0:
		return
	_swap_t = delay


func _do_swap() -> void:
	_swap_t = -1.0
	var was_target := _energy_target > 0.0
	pole = Magnetism.opposite(pole) as Magnetism.Pole
	if view:
		var old := view
		view = Stage3D.current.theme.make_surface(size, pole)
		Stage3D.current.add_view(view)
		sync_view()
		old.queue_free()
		if flip_period > 0.0:
			_add_flip_marks()
		var c := Stage3D.current.theme.pole_color(pole)
		Vfx.burst(view.global_position + Vector3(0, 0, 0.4), c, 14, 2.5, 0.4, 0.08)
	if was_target:
		set_energized(false)


## Шар коснулся поверхности (прилип).
func on_ball_contact() -> void:
	if crumble_after > 0.0 and _crumble_t < 0.0 and not _gone:
		_crumble_t = crumble_after
		AudioManager.play("crumble", -10.0, 1.4)


func _add_cracks() -> void:
	# Трещины на крышке блока — понятно, что он рассыплется
	var th := Stage3D.current.theme
	var L := maxf(size.x, size.y) * Theme3D.U
	var n := maxi(2, int(L / 0.5))
	var mat := th.mat_neon(Color(1, 0.75, 0.3), 1.2)
	for i in n:
		var y := -L * 0.5 + (i + 0.5) * L / n
		var c := th.mi(th.box_mesh(Vector3(0.3, 0.025, 0.01)), mat, Vector3(0, y, Theme3D.FLOOR_Z + Theme3D.WALL_H + 0.02), view.inner)
		c.rotation.z = 0.6 if i % 2 == 0 else -0.5


## Поверхность убрали с трассы (бесконечный забег убирает пройденное) — убираем и 3D-вид.
func _exit_tree() -> void:
	if view and is_instance_valid(view):
		view.queue_free()


## Перевёртыш: ромбы двух цветов на крышке стены — видно, что цвет будет меняться.
func _add_flip_marks() -> void:
	var th := Stage3D.current.theme
	var L := maxf(size.x, size.y) * Theme3D.U
	var n := maxi(2, int(L / 0.7))
	var cols := [th.pole_color(Magnetism.Pole.BLUE), th.pole_color(Magnetism.Pole.RED)]
	for i in n:
		var y := -L * 0.5 + (i + 0.5) * L / n
		var m := th.mi(th.box_mesh(Vector3(0.13, 0.13, 0.03)), th.mat_neon(cols[i % 2], 1.6),
				Vector3(0, y, Theme3D.FLOOR_Z + Theme3D.WALL_H + 0.03), view.inner)
		m.rotation.z = PI * 0.25


## Сколько секунд до смены цвета (для бота и подсказок); INF — не меняется.
func time_to_flip() -> float:
	if _swap_t > 0.0:
		return _swap_t
	if flip_period <= 0.0:
		return INF
	return flip_period - fmod(_flip_clock + flip_offset, flip_period)


func _crumble() -> void:
	_gone = true
	_shape.set_deferred("disabled", true)
	set_energized(false)
	crumbled.emit()
	AudioManager.play("crumble", -3.0)
	if view:
		view.visible = false
		var c := Stage3D.current.theme.pole_color(pole)
		var at := view.global_position + Vector3(0, 0, 0.2)
		var L := maxf(size.x, size.y) * Theme3D.U
		for k in 3:
			Vfx.shards(at + Vector3(0, (k - 1) * L * 0.3, 0), c, 10, 3.0, 0.11)
	if respawn_after > 0.0:
		get_tree().create_timer(respawn_after, false).timeout.connect(_respawn)


func _respawn() -> void:
	_gone = false
	_crumble_t = -1.0
	_shape.set_deferred("disabled", false)
	if view:
		view.visible = true
		view.scale = Vector3(0.1, 0.1, 0.1)
		view.create_tween().tween_property(view, "scale", Vector3.ONE, 0.3)


## Шар сообщает, что сейчас притягивается к этой поверхности.
func set_energized(on: bool) -> void:
	_energy_target = 1.0 if on else 0.0


## Вспышка при касании шара.
func flash() -> void:
	_flash = 1.0


## Ближайшая к точке (в глобальных координатах) точка поверхности. Учитывает поворот.
func closest_point(global_point: Vector2) -> Vector2:
	var lp := to_local(global_point)
	var h := size * 0.5
	return to_global(Vector2(clampf(lp.x, -h.x, h.x), clampf(lp.y, -h.y, h.y)))


func _physics_process(delta: float) -> void:
	if flip_period > 0.0 and not _gone:
		var warn_at := flip_period - FLIP_WARN
		var before := fmod(_flip_clock + flip_offset, flip_period)
		_flip_clock += delta * Obstacle.speed_scale
		var after := fmod(_flip_clock + flip_offset, flip_period)
		if (before < warn_at and after >= warn_at) or (after < before and before < warn_at):
			begin_swap(FLIP_WARN)
			if Stage3D.current and Stage3D.current.is_near_view(global_position.y, 200.0):
				AudioManager.play("laser_warn", -14.0, 1.5)
	if hint_kind != "" and not _hinted:
		if _player == null:
			_player = get_tree().get_first_node_in_group(&"player") as Node2D
		if _player and _player.global_position.y - (global_position.y + size.y * 0.5) < 900.0:
			_hinted = true
			WorldManager.notice(hint_kind, self)
	if _swap_t > 0.0:
		_swap_t -= delta
		if _swap_t <= 0.0:
			_do_swap()
	if _crumble_t > 0.0:
		_crumble_t -= delta
		if _crumble_t <= 0.0:
			_crumble()


func _process(delta: float) -> void:
	_time += delta
	if view:
		_process_3d(delta)
		return
	if not is_magnetic():
		return
	var active := _energy > 0.0 or _flash > 0.0 or _energy_target > 0.0
	_energy = move_toward(_energy, _energy_target, delta * 4.0)
	_flash = move_toward(_flash, 0.0, delta * 3.0)
	var visible_now := Engine.is_editor_hint() or _onscreen.is_on_screen()
	_overlay.visible = visible_now
	_fx.visible = visible_now
	if not visible_now:
		_overlay_dirty = true
		return
	# Лёгкие слои обновляем, только когда стена «живая»; остальные стоят без перерисовки
	if active or _overlay_dirty:
		_overlay.queue_redraw()
		_overlay_dirty = active
	if _fx and TrackStyles.current().additive_fx:
		_fx.queue_redraw()


func _process_3d(delta: float) -> void:
	if moving:
		sync_view()
	_energy = move_toward(_energy, _energy_target, delta * 4.0)
	_flash = move_toward(_flash, 0.0, delta * 3.0)
	if _swap_t > 0.0:
		view.visible = fmod(_swap_t, 0.14) > 0.05
		_flash = 0.6
	elif not _gone and _crumble_t <= 0.0 and not view.visible:
		view.visible = true
	if _crumble_t > 0.0:
		# Мигает перед тем, как рассыпаться
		view.visible = fmod(_crumble_t, 0.16) > 0.06 or _crumble_t > crumble_after * 0.7
		view.inner.position = Vector3(randf_range(-0.02, 0.02), 0, 0)
	if _energy > 0.0 or _flash > 0.0 or _energy_target > 0.0:
		view.refresh(_energy, _flash, _time)


func _frame_rot() -> float:
	return 0.0 if size.y >= size.x else PI * 0.5


func _long_size() -> Vector2:
	return size if size.y >= size.x else Vector2(size.y, size.x)


func _draw_overlay() -> void:
	if _energy <= 0.0 and _flash <= 0.0:
		return
	var st := TrackStyles.current()
	st.set_frame(_overlay, Transform2D(_frame_rot(), Vector2.ZERO))
	st.draw_surface_overlay(_overlay, _long_size(), pole, _energy, _flash, _time)
	st.set_frame(_overlay, Transform2D.IDENTITY)


func _draw_fx() -> void:
	var st := TrackStyles.current()
	st.set_frame(_fx, Transform2D(_frame_rot(), Vector2.ZERO))
	st.draw_surface_fx(_fx, _long_size(), pole, _energy, _flash, _time)
	st.set_frame(_fx, Transform2D.IDENTITY)
