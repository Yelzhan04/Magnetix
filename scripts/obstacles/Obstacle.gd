class_name Obstacle
extends Node2D
## База активных препятствий (лазеры, электростены, прессы, лезвия, ловушки, ворота...).
## Геометрия опасности считается аналитически (расстояние до отрезков/прямоугольников),
## без физических тел: это дёшево и позволяет предсказывать опасность (danger_at) —
## на этом работает автопилот-тестировщик и счёт «точных переключений».
## Каждое препятствие настраивается словарём из JSON (configure) и само строит 3D-вид.

## Итоговая скорость времени препятствий = slow_scale · zone_scale · event_scale.
## Её читают все препятствия (t += dt · speed_scale, предсказание danger_at).
static var speed_scale := 1.0
## Бонус Slow Motion.
static var slow_scale := 1.0
## Зона «Контроль времени» (Ар-деко): пока шар внутри, механизмы замедлены, шар — нет.
static var zone_scale := 1.0
## Мировое событие «Искажение времени».
static var event_scale := 1.0


static func refresh_scale() -> void:
	speed_scale = slow_scale * zone_scale * event_scale


static func reset_scale() -> void:
	slow_scale = 1.0
	zone_scale = 1.0
	event_scale = 1.0
	speed_scale = 1.0

@export var reason: String = "obstacle"
## Мгновенное поражение вместо 1 HP.
@export var lethal: bool = false

## Локальное время препятствия (с учётом замедления и оглушения).
var t := 0.0
## > 0 — препятствие «оглушено» энергоимпульсом.
var stunned := 0.0
var theme: Theme3D
var view: Node3D
var near := NearMiss.new()
var cfg: Dictionary = {}
## Тип механики для подсказки мира при первой встрече (WorldConfig.hints). "" — без подсказки.
var hint_kind := ""
var _was_visible := true
var _hinted := false
var _woken := false


func configure(d: Dictionary) -> void:
	cfg = d
	t = float(d.get("phase", 0.0))
	lethal = bool(d.get("lethal", lethal))
	if d.has("reason"):
		reason = str(d["reason"])
	_configure(d)


## Переопределяется: чтение своих параметров.
func _configure(_d: Dictionary) -> void:
	pass


func _ready() -> void:
	add_to_group(&"hazards")
	add_to_group(&"obstacles")
	if Stage3D.current:
		theme = Stage3D.current.theme
		view = Node3D.new()
		view.set_meta("kind", String(get_script().get_global_name()))
		view.position = Theme3D.to3d(global_position)
		Stage3D.current.add_view(view)
		_build_view(view)
		_merge_static()


## Склеивает неподвижные детали вида в один меш на материал (меньше вызовов отрисовки).
## Узлы, на которые ссылаются поля препятствия, не трогаем — их двигает код.
func _merge_static() -> void:
	var keep := {}
	for prop in get_property_list():
		if not (prop["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var v: Variant = get(prop["name"])
		if v is Node:
			keep[v] = true
		elif v is Array:
			for e in v:
				if e is Node:
					keep[e] = true
	Theme3D.merge(view, keep)
	# Вложенные контейнеры (в т.ч. те, что двигает код): склеиваем их неподвижных детей
	for c in view.get_children():
		if c is Node3D and not (c is GeometryInstance3D) and c.get_child_count() > 1:
			Theme3D.merge(c, keep)


func _exit_tree() -> void:
	if view and is_instance_valid(view):
		view.queue_free()


func _physics_process(delta: float) -> void:
	var dt := delta * speed_scale
	if stunned > 0.0:
		stunned = maxf(0.0, stunned - delta)
	t += dt
	_tick(dt)
	var pl := near.player(self)
	if pl == null or not pl.alive:
		return
	if not _hinted and hint_kind != "" and pl.global_position.y - global_position.y < 1000.0 + reach():
		_hinted = true
		WorldManager.notice(hint_kind, self)
	if absf(pl.global_position.y - global_position.y) > reach() + 60.0:
		return
	var c := clearance(pl.global_position, pl.radius)
	if c <= -MagnetBall.HIT_GRACE:
		near.touched()
		if pl.take_hit(reason, _lethal_now(pl.global_position), hit_origin(pl.global_position)):
			_on_hit_player(pl)
	near.track(self, c, pl)


func _process(delta: float) -> void:
	if view == null:
		return
	var vis := Stage3D.current.is_near_view(global_position.y, reach())
	if vis != _was_visible:
		view.visible = vis
		_was_visible = vis
	if vis:
		if not _woken:
			_wake_ahead()
		# Плавность: вид рисуем во «времени кадра» между двумя шагами физики (как и шар),
		# иначе на 90/120 Гц и при неровном FPS механизмы двигаются рывками.
		var real_t := t
		if stunned <= 0.0:
			t -= (1.0 - Engine.get_physics_interpolation_fraction()) * get_physics_process_delta_time() * speed_scale
		_update_view(delta)
		t = real_t


## Скоро встреча с крупным механизмом: у дороги один раз загораются маяки (WakeLights).
func _wake_ahead() -> void:
	if not hint_kind in WakeLights.KINDS:
		_woken = true
		return
	var pl := near.player(self)
	if pl == null:
		return
	var ahead := pl.global_position.y - global_position.y
	if ahead > 0.0 and ahead < pl.forward_speed * pl.speed_mult * WakeLights.LEAD:
		_woken = true
		Stage3D.current.wake_at(Theme3D.to3d(global_position).y)


# --- Переопределяемое -------------------------------------------------------------

## Шаг логики (dt уже с учётом замедления).
func _tick(_dt: float) -> void:
	pass


## Половина протяжённости по Y, px (для отсечения далёких объектов).
func reach() -> float:
	return 300.0


## Расстояние от поверхности шара до опасной зоны (<= 0 — касание, INF — неактивно).
func clearance(_p: Vector2, _r: float) -> float:
	return INF


## Опасна ли точка p через dt секунд (предсказание).
func danger_at(p: Vector2, _dt: float, r: float = 24.0) -> bool:
	return clearance(p, r) < 8.0


func _lethal_now(_p: Vector2) -> bool:
	return lethal


func hit_origin(_p: Vector2) -> Vector2:
	return global_position


func _on_hit_player(_pl: MagnetBall) -> void:
	pass


## Энергоимпульс: по умолчанию препятствие на 2.5 с выключается.
func on_pulse(_origin: Vector2) -> void:
	stunned = 2.5


func _build_view(_root: Node3D) -> void:
	pass


func _update_view(_delta: float) -> void:
	pass


# --- Геометрия ----------------------------------------------------------------------

static func seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return p.distance_to(a)
	var k := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * k)


## Стена коридора: x внутренней грани и направление «внутрь трассы» для стороны "L"/"R".
static func wall_x(side: String) -> float:
	return 40.0 if side == "L" else 680.0


static func inward(side: String) -> float:
	return 1.0 if side == "L" else -1.0


static func rect_dist(p: Vector2, r: Rect2) -> float:
	var dx := maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
	var dy := maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
	return Vector2(dx, dy).length()


## Позиция точки «впереди на экране» для звука/тряски: шар рядом?
func is_near_player(dist: float = 700.0) -> bool:
	var pl := near.player(self)
	return pl != null and absf(pl.global_position.y - global_position.y) < dist


static func vec(v: Variant, def: Vector2 = Vector2.ZERO) -> Vector2:
	if typeof(v) == TYPE_ARRAY and v.size() == 2:
		return Vector2(float(v[0]), float(v[1]))
	return def


## Цикл «выключено → предупреждение → включено». Возвращает 0/1/2 в момент времени tt.
static func cycle_state(tt: float, off_t: float, warn_t: float, on_t: float) -> int:
	var period := off_t + warn_t + on_t
	if period <= 0.0:
		return 2
	var k := fposmod(tt, period)
	if k < off_t:
		return 0
	if k < off_t + warn_t:
		return 1
	return 2
