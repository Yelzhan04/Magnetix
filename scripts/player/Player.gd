class_name MagnetBall
extends CharacterBody2D
## Магнитный шар — главный объект игры.
## Сам летит вперёд (forward_dir). Игрок одним касанием переключает полярность N/S.
## Магнетизм считается вручную векторами, движение через move_and_slide().
##
## Модель движения:
##  * притяжение — только к ОДНОЙ ближайшей совместимой поверхности в радиусе
##    (игрок всегда понимает, куда летит шар; к цели текут искры поля);
##  * перелёт плавный: шар разгоняется, а у стены мягко тормозит («прибытие»),
##    поэтому нет рывков и жёстких ударов;
##  * отталкивание — от несовместимых поверхностей на близкой дистанции;
##  * магнит действует только поперёк движения: скорость вперёд постоянна;
##  * без подходящей поверхности шар летит по инерции.
## Все значения с пометкой [ДОГАДКА] — стартовые, их надо крутить на плейтесте.

signal polarity_changed(pole: int)
signal died(reason: String)
signal reached_finish
## Шар прилип к поверхности; impact 0..1 — насколько сильно.
signal landed(impact: float)
## Шар получил урон (HP уменьшилось, но шар жив).
signal damaged(hp: int, reason: String)

@export_group("Движение")
## Направление «вперёд». Для вертикальной трассы — вверх.
@export var forward_dir: Vector2 = Vector2.UP
## Скорость вперёд, px/с. [ДОГАДКА]
@export var forward_speed: float = 320.0
## Как быстро восстанавливается скорость вперёд. [ДОГАДКА]
@export var forward_accel: float = 1400.0
## Предел боковой скорости, px/с. [ДОГАДКА]
@export var max_side_speed: float = 1500.0
## Торможение в полёте без магнита, px/с². 0 = чистая инерция. [ДОГАДКА]
@export var air_drag: float = 60.0

@export_group("Магнетизм")
## Боковое ускорение к цели, px/с². Чем больше — тем резче отрыв. [ДОГАДКА]
@export var attract_accel: float = 8500.0
## Торможение перед стеной, px/с². Меньше — раньше и мягче тормозит. [ДОГАДКА]
@export var arrive_decel: float = 7000.0
## Скорость касания стены, px/с: немного «щелчка» при прилипании. [ДОГАДКА]
@export var touch_speed: float = 260.0
## Радиус действия притяжения, px. Должен перекрывать ширину коридора. [ДОГАДКА]
@export var attract_range: float = 720.0
## Ускорение отталкивания у поверхности противоположного цвета. [ДОГАДКА]
@export var repel_strength: float = 5200.0
@export var repel_range: float = 150.0
## Мгновенный толчок от поверхности, к которой шар прилип, в момент смены полярности. [ДОГАДКА]
@export var switch_kick: float = 420.0
## Защита от случайного двойного переключения, с. [ДОГАДКА]
@export var switch_cooldown: float = 0.08
## Поверхности, оставшиеся позади дальше этого расстояния, не притягивают.
@export var behind_cutoff: float = 30.0
## Поверхности впереди дальше этого расстояния ещё не притягивают.
@export var ahead_cutoff: float = 24.0

## Длина следа за шаром, с.
@export var trail_duration: float = 0.3

@export_group("Столкновения")
@export var radius: float = 24.0
## Удар «в лоб» (нормаль почти против движения) = проигрыш. [ДОГАДКА]
@export_range(-1.0, 0.0) var crash_dot: float = -0.85
## Границы коридора (для вертикальной трассы): центр и половина ширины между стенами, px.
@export var track_center_x: float = 360.0
@export var track_half_width: float = 320.0

## 2.0: «прощающий» хитбокс для опасностей — урон, только если опасность зашла в шар глубже
## этого (px). Визуально шар касается шипа/лазера — а засчитывается лишь явное попадание.
const HIT_GRACE := 4.0
## 2.0: касание во время защиты от двойного нажатия не теряется, а выполняется сразу после
## неё (если прошло не больше этого времени, с).
const TAP_BUFFER := 0.15
## 2.0: удар «в лоб» засчитывается, только если шар попал в торец стены, а не задел угол:
## боковое смещение точки удара от центра шара меньше этой доли радиуса.
const CRASH_FACE := 0.35

var pole: int = Magnetism.Pole.BLUE
var alive := true
var switch_count := 0

var _cooldown := 0.0
var _queued_tap := -1.0
var _pulse := 0.0
var _ring := 1.0
var _dead := false
var _target: MagneticSurface
var _target_point := Vector2.ZERO
var _in_contact := false
var _squash := 0.0          # >0 — сплющивание после удара
var _squash_dir := Vector2.RIGHT
var _color := Color.WHITE
var _time := 0.0
var _trail: Line2D
var _trail_points := PackedVector2Array()
var _trail_times := PackedFloat32Array()
var _fx: Node2D
var _sparks: CPUParticles2D
var _prev_pos := Vector2.ZERO
var _curr_pos := Vector2.ZERO

## 3D-вид шара (если сцена в режиме 2.5D). Тогда 2D-отрисовка шара отключена.
var view: BallView3D
## Здоровье, щит, фазовый сдвиг, неуязвимость.
var health: HealthSystem
## Множитель скорости вперёд (бонус «Ускорение»).
var speed_mult := 1.0
## Внутри «гравитационного тоннеля» притяжение работает наоборот.
var field_invert := false
## Внешние силы за текущий шаг физики (магнитные ловушки, событие «Сдвиг гравитации»), px/с².
var _ext_accel := Vector2.ZERO
## Модификаторы зон на текущий шаг физики (зоны гравитации, конвейеры). Зоны выставляют их
## каждый шаг, пока шар внутри; шар применяет и сбрасывает. Препятствия обновляются раньше шара
## (узел Level идёт в сцене перед Player), поэтому задержки нет.
var mod_invert := false
var mod_magnet := 1.0
var mod_fwd := 1.0
## Что действовало на прошлом шаге — для HUD («НЕВЕСОМОСТЬ», «КОНВЕЙЕР»...).
var zone_invert := false
var zone_magnet := 1.0
var zone_fwd := 1.0
var zone_force := 0.0
## Последняя смена полярности была принудительной (турель, батут) — не нажатие игрока.
var last_switch_forced := false
var _use_2d_visuals := true


func _ready() -> void:
	motion_mode = MOTION_MODE_FLOATING
	collision_layer = Magnetism.LAYER_PLAYER
	collision_mask = Magnetism.LAYER_WORLD
	var shape := CircleShape2D.new()
	shape.radius = radius
	$CollisionShape2D.shape = shape
	add_to_group(&"player")

	health = HealthSystem.new()
	health.name = "Health"
	add_child(health)
	health.depleted.connect(func(reason: String) -> void: die(reason))

	# В режиме 2.5D шар рисует BallView3D — 2D-след, искры и отрисовку не создаём
	_use_2d_visuals = Stage3D.current == null
	if not _use_2d_visuals:
		visible = false
		return

	_trail = Line2D.new()
	_trail.top_level = true
	_trail.z_index = -1
	_trail.material = TrackStyles.current().fx_material()
	_trail.width = radius * 1.5
	_trail.joint_mode = Line2D.LINE_JOINT_ROUND
	_trail.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_trail.end_cap_mode = Line2D.LINE_CAP_ROUND
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.set_color(1, Color(1, 1, 1, TrackStyles.current().trail_alpha))
	_trail.gradient = g
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.05))
	curve.add_point(Vector2(1, 1))
	_trail.width_curve = curve
	_trail.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_trail)

	# Постоянные искры за шаром
	_sparks = CPUParticles2D.new()
	_sparks.material = TrackStyles.current().fx_material()
	_sparks.amount = 24
	_sparks.lifetime = 0.45
	_sparks.local_coords = false
	_sparks.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_sparks.emission_sphere_radius = radius * 0.6
	_sparks.direction = -forward_dir
	_sparks.spread = 25.0
	_sparks.gravity = Vector2.ZERO
	_sparks.initial_velocity_min = 40.0
	_sparks.initial_velocity_max = 120.0
	_sparks.scale_amount_min = 1.5
	_sparks.scale_amount_max = 3.5
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0.9))
	ramp.set_color(1, Color(1, 1, 1, 0))
	_sparks.color_ramp = ramp
	_sparks.z_index = -1
	add_child(_sparks)

	_fx = Magnetism.make_fx_layer(self, _draw_fx, -1)
	_apply_color(true)


## Сбросить интерполяцию после телепорта (старт уровня).
func teleport(pos: Vector2) -> void:
	global_position = pos
	_prev_pos = pos
	_curr_pos = pos
	reset_physics_interpolation()
	_trail_points.clear()
	_trail_times.clear()
	if view:
		view.position = Theme3D.to3d(pos)


func set_pole(p: int) -> void:
	pole = p
	_apply_color(true)
	if view:
		view.set_pole(p, true)


## v8: касание в любом месте экрана — через _input, до интерфейса: значки и надписи HUD
## не «съедают» нажатие. Не переключаем только по кнопкам HUD (пауза) и при открытом окне.
func _input(event: InputEvent) -> void:
	if not alive:
		return
	var tap := false
	if event is InputEventScreenTouch:
		var hud := get_tree().get_first_node_in_group(&"hud")
		tap = event.pressed and not (hud and hud.blocks_point(event.position))
	elif event is InputEventMouseButton:
		# Мышь, «нарисованная» из касания, пропускаем — касание уже обработано.
		var hud2 := get_tree().get_first_node_in_group(&"hud")
		tap = event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
				and event.device != InputEvent.DEVICE_ID_EMULATION and not (hud2 and hud2.blocks_point(event.position))
	elif event is InputEventKey:
		tap = event.pressed and not event.echo and event.keycode == KEY_SPACE
	if tap:
		get_viewport().set_input_as_handled()
		switch_polarity()


## Переключить полярность. Возвращает false, если сработала защита от двойного нажатия.
func switch_polarity() -> bool:
	if not alive:
		return false
	if _cooldown > 0.0:
		_queued_tap = TAP_BUFFER   # не теряем касание: выполним, как только кончится защита
		return false
	_queued_tap = -1.0
	_cooldown = switch_cooldown
	var old := pole
	pole = Magnetism.opposite(pole)

	# Толчок от поверхности старого цвета, к которой шар прилип.
	var push := Vector2.ZERO
	for s in _surfaces():
		if s.pole != old:
			continue
		var to := s.closest_point(global_position) - global_position
		if to.length() < radius + 12.0:
			push -= to.normalized()
	if push != Vector2.ZERO:
		velocity += push.normalized() * switch_kick

	switch_count += 1
	last_switch_forced = false
	_pulse = 1.0
	_ring = 0.0
	_in_contact = false
	_apply_color(false)
	AudioManager.play(AudioManager.switch_sound(pole == Magnetism.Pole.BLUE), -2.0)
	# Отталкивание от прилипшей стены / притяжение к стене нового цвета
	AudioManager.play("repel" if push != Vector2.ZERO else "attract", -9.0 if push != Vector2.ZERO else -12.0)
	AudioManager.play("whoosh", -10.0, 1.0, 0.1)
	AudioManager.vibrate(12)
	if view:
		view.on_switch(pole)
	polarity_changed.emit(pole)
	return true


func _physics_process(delta: float) -> void:
	if not alive:
		return
	_cooldown = maxf(0.0, _cooldown - delta)
	if _queued_tap >= 0.0:
		_queued_tap -= delta
		if _cooldown <= 0.0:
			switch_polarity()

	var fwd := velocity.dot(forward_dir)
	var side := velocity - forward_dir * fwd
	fwd = move_toward(fwd, forward_speed * speed_mult * mod_fwd, forward_accel * delta)
	side = _steer_side(side, delta)
	# Внешние силы действуют только поперёк трассы — скорость вперёд остаётся честной
	side += (_ext_accel - forward_dir * _ext_accel.dot(forward_dir)) * delta
	zone_force = (_ext_accel - forward_dir * _ext_accel.dot(forward_dir)).x
	zone_invert = mod_invert
	zone_magnet = mod_magnet
	zone_fwd = mod_fwd
	_ext_accel = Vector2.ZERO
	mod_invert = false
	mod_magnet = 1.0
	mod_fwd = 1.0
	velocity = forward_dir * fwd + side.limit_length(max_side_speed)

	var side_speed_before := side.length()
	move_and_slide()

	var touching := false
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var n := col.get_normal()
		var cs := col.get_collider() as MagneticSurface
		var lat_off := col.get_position() - global_position
		lat_off -= forward_dir * lat_off.dot(forward_dir)
		if n.dot(forward_dir) < crash_dot and lat_off.length() > radius * CRASH_FACE:
			# Задел угол торца, а не попал в него: соскальзываем вбок мимо угла, без урона
			# и без отката назад (иначе магнит тянет обратно на тот же угол — «пинбол»)
			_slip_past_corner(col.get_position())
			AudioManager.play("land", -8.0, 1.2)
			break
		if n.dot(forward_dir) < crash_dot:
			# Удар «в лоб». О неподвижную стену — проигрыш (его останавливают щит и фаза),
			# о движущуюся платформу — минус 1 HP. Если шар выжил — отскок вбок от торца.
			var soft := cs != null and cs.moving
			take_hit("Удар о платформу" if soft else "Удар о стену", not soft, col.get_position())
			if not alive:
				return
			_bounce_off_edge(col.get_position())
			break
		touching = true
		if cs:
			cs.on_ball_contact()
		# Гасим скорость «в стену» (в режиме FLOATING Godot иначе переносит её вдоль стены).
		if velocity.dot(n) < 0.0:
			velocity = velocity.slide(n)
			# 2.0: скольжение по углу не разворачивает шар назад (быстрый боковой перелёт,
			# задевший нижний угол островка, раньше отбрасывал шар назад, как в пинболе)
			var f := velocity.dot(forward_dir)
			if f < forward_speed * 0.5:
				velocity += forward_dir * (forward_speed * 0.5 - f)
		if not _in_contact and side_speed_before > 120.0:
			_on_land(col, side_speed_before)
			_in_contact = true
	_in_contact = touching
	_keep_on_track()
	_prev_pos = _curr_pos
	_curr_pos = global_position


## Отскок после удара в торец: вбок от точки удара и чуть назад, чтобы не упираться снова.
func _bounce_off_edge(at: Vector2) -> void:
	var away := global_position - at
	away -= forward_dir * away.dot(forward_dir)
	if away.length() < 4.0:
		var to_mid := Vector2(track_center_x - global_position.x, 0.0)
		away = to_mid if to_mid.length() > 1.0 else Vector2.RIGHT
	velocity = away.normalized() * 560.0 - forward_dir * 80.0
	global_position += away.normalized() * 6.0 - forward_dir * 4.0


## Задетый угол: толкнуть шар вбок (от точки касания), скорость вперёд сохраняется.
func _slip_past_corner(at: Vector2) -> void:
	var away := global_position - at
	away -= forward_dir * away.dot(forward_dir)
	if away.length() < 1.0:
		away = Vector2(track_center_x - global_position.x, 0.0)
	var dir := away.normalized()
	velocity = forward_dir * maxf(velocity.dot(forward_dir), forward_speed * 0.6) + dir * 650.0
	global_position += dir * 6.0


## Шар никогда не покидает коридор трассы (например, когда раскрошилась стена).
func _keep_on_track() -> void:
	if absf(forward_dir.y) < 0.9:
		return
	var lo := track_center_x - track_half_width + radius
	var hi := track_center_x + track_half_width - radius
	if global_position.x < lo:
		global_position.x = lo
		velocity.x = maxf(0.0, velocity.x)
	elif global_position.x > hi:
		global_position.x = hi
		velocity.x = minf(0.0, velocity.x)


## Добавить внешнее ускорение на текущий шаг физики (px/с²).
func add_force(accel: Vector2) -> void:
	_ext_accel += accel


## Смена полярности извне (магнитная турель, батут). Не считается нажатием игрока.
func force_flip(sound: bool = true) -> void:
	if not alive:
		return
	pole = Magnetism.opposite(pole)
	last_switch_forced = true
	_pulse = 1.0
	_ring = 0.0
	_in_contact = false
	_apply_color(false)
	if sound:
		AudioManager.play(AudioManager.switch_sound(pole == Magnetism.Pole.BLUE), -3.0, 0.8)
	AudioManager.vibrate(20)
	if view:
		view.on_switch(pole)
	polarity_changed.emit(pole)


## Мгновенный толчок поперёк трассы (батут, взрывная волна), px/с.
func kick(v: Vector2) -> void:
	if not alive:
		return
	velocity += v - forward_dir * v.dot(forward_dir)
	_in_contact = false


## Боковая (поперечная) составляющая скорости.
func side_velocity() -> Vector2:
	return velocity - forward_dir * velocity.dot(forward_dir)


## Попадание опасного объекта. lethal — мгновенное поражение (шипованная стена, раздавливание).
## Возвращает true, если удар засчитан (урон, поглощение щитом или фазой).
func take_hit(reason: String, lethal: bool = false, from: Vector2 = Vector2.INF) -> bool:
	if not alive or health == null:
		return false
	var res := health.hit(reason, lethal)
	if res == HealthSystem.IGNORED:
		return false
	if res == HealthSystem.ABSORBED:
		return true
	if res == HealthSystem.DAMAGED:
		# Отбрасываем шар от источника поперёк трассы, чтобы не сидел в ловушке
		var away := Vector2.ZERO
		if from != Vector2.INF:
			away = global_position - from
			away -= forward_dir * away.dot(forward_dir)
		if away.length() < 1.0:
			away = Vector2(1 if global_position.x < 360.0 else -1, 0)
		velocity += away.normalized() * 520.0
		_squash = 0.5
		AudioManager.play("damage", -2.0)
		AudioManager.vibrate(40)
		if view:
			view.on_hit()
		damaged.emit(health.hp, reason)
	return true


## Позиция шара между двумя шагами физики — то, что реально видно на экране.
func interpolated_position() -> Vector2:
	return _prev_pos.lerp(_curr_pos, Engine.get_physics_interpolation_fraction())


## Боковая скорость: разгон к цели и мягкое торможение у неё + отталкивание.
func _steer_side(side: Vector2, delta: float) -> Vector2:
	var pos := global_position
	var lateral := func(v: Vector2) -> Vector2: return v - forward_dir * v.dot(forward_dir)
	var best: MagneticSurface = null
	var best_d := INF
	var best_cp := Vector2.ZERO
	var repel := Vector2.ZERO
	# В гравитационном тоннеле поле перевёрнуто: тянет противоположный цвет
	var attract_pole := pole if not (field_invert or mod_invert) else Magnetism.opposite(pole)
	# Невесомость: магнит слабеет — шар «плывёт» к стене медленнее
	var mk := mod_magnet

	for s in _surfaces():
		if not s.is_magnetic():
			continue
		var cp := s.closest_point(pos)
		var to := cp - pos
		var d := to.length()
		if d < 0.001:
			continue
		if s.pole == attract_pole:
			# Тянут только поверхности сбоку от шара: не позади и не впереди.
			# Иначе у стыка цветов шар «прилипал» к следующему куску своей же стены.
			var along := to.dot(forward_dir)
			if d < attract_range and d < best_d and along > -behind_cutoff and along < ahead_cutoff:
				best = s
				best_d = d
				best_cp = cp
		elif d < repel_range:
			repel -= (to / d) * repel_strength * s.strength * (1.0 - d / repel_range)

	if best != _target:
		if _target:
			_target.set_energized(false)
		if best:
			best.set_energized(true)
		_target = best

	if best:
		_target_point = best_cp
		var to_lat: Vector2 = lateral.call(best_cp - pos)
		var gap := maxf(0.0, to_lat.length() - radius)
		var dir := to_lat.normalized()
		# Желаемая скорость «прибытия»: v = sqrt(2·a·s) — у стены плавно падает до touch_speed.
		var want := minf(max_side_speed, sqrt(2.0 * arrive_decel * gap) + touch_speed) * best.strength * mk
		var accel := (attract_accel if side.dot(dir) < want else arrive_decel) * mk
		side = side.move_toward(dir * want, accel * delta)
	else:
		side = side.move_toward(Vector2.ZERO, air_drag * delta)

	side += lateral.call(repel) * delta * mk
	return side.limit_length(max_side_speed)


func _on_land(col: KinematicCollision2D, speed: float) -> void:
	var impact := clampf(speed / max_side_speed, 0.0, 1.0)
	_squash = 0.25 + 0.35 * impact
	_squash_dir = col.get_normal()
	var surf := col.get_collider() as MagneticSurface
	if surf:
		surf.flash()
	if view:
		view.on_land(col.get_normal(), impact)
	else:
		_burst(col.get_position(), col.get_normal(), 10 + int(14 * impact), 0.35, 120.0, 380.0, 60.0)
	AudioManager.play("land", lerpf(-12.0, -3.0, impact), lerpf(1.15, 0.9, impact))
	AudioManager.vibrate(8)
	landed.emit(impact)


func _surfaces() -> Array[MagneticSurface]:
	var out: Array[MagneticSurface] = []
	for n in get_tree().get_nodes_in_group(Magnetism.GROUP):
		if n is MagneticSurface:
			out.append(n)
	return out


func die(reason: String) -> void:
	if not alive:
		return
	alive = false
	_dead = true
	velocity = Vector2.ZERO
	if _target:
		_target.set_energized(false)
	$CollisionShape2D.set_deferred("disabled", true)
	if health and health.hp > 0:
		health.hp = 0
		health.hp_changed.emit(0, health.max_hp)
	if view:
		view.explode()
	else:
		_trail.clear_points()
		_trail_points.clear()
		_trail_times.clear()
		_sparks.emitting = false
		_burst(global_position, Vector2.UP, 70, 0.9, 180.0, 720.0, 180.0, 4.0, 9.0)
		_burst(global_position, Vector2.UP, 30, 0.6, 60.0, 260.0, 180.0, 6.0, 14.0, Color.WHITE)
		queue_redraw()
		_fx.queue_redraw()
	AudioManager.play("explosion", 0.0)
	AudioManager.vibrate(60)
	died.emit(reason)


func reach_finish() -> void:
	if not alive:
		return
	alive = false
	_pulse = 1.0
	_ring = 0.0
	if _target:
		_target.set_energized(false)
	if view:
		view.finish_fx()
	else:
		_burst(global_position, Vector2.UP, 50, 1.0, 100.0, 500.0, 180.0, 3.0, 7.0, Color(1, 0.95, 0.6))
	AudioManager.play("finish", -1.0)
	reached_finish.emit()


func _process(delta: float) -> void:
	_time += delta
	if not _use_2d_visuals:
		if view:
			view.invulnerable = health.is_invulnerable() and alive
		return
	_pulse = move_toward(_pulse, 0.0, delta * 4.0)
	_ring = minf(_ring + delta * 2.6, 1.0)
	_squash = move_toward(_squash, 0.0, delta * 3.5)
	# Плавный переход цвета при смене полярности (физика переключается мгновенно)
	var want := Magnetism.pole_color(pole)
	_color = _color.lerp(want, 1.0 - exp(-delta * 22.0))
	_trail.modulate = _color
	_sparks.color = _color

	# След рисуем по интерполированной позиции — плавно даже на 120 Гц экранах
	if alive:
		# След ограничен по времени (0.3 с), а не по кадрам — одинаковый при любом FPS
		_trail_points.append(interpolated_position())
		_trail_times.append(_time)
		while _trail_times.size() > 2 and _time - _trail_times[0] > trail_duration:
			_trail_points.remove_at(0)
			_trail_times.remove_at(0)
		_trail.points = _trail_points
	queue_redraw()
	_fx.queue_redraw()


func _apply_color(instant: bool) -> void:
	if not _use_2d_visuals:
		return
	if instant:
		_color = Magnetism.pole_color(pole)
	queue_redraw()


func _burst(at: Vector2, normal: Vector2, amount: int, life: float, v_min: float, v_max: float,
		spread: float, s_min: float = 2.0, s_max: float = 5.0, col: Color = Color(0, 0, 0, 0)) -> void:
	var p := CPUParticles2D.new()
	p.material = TrackStyles.current().fx_material()
	p.one_shot = true
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 1.0
	p.direction = normal
	p.spread = spread
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = v_min
	p.initial_velocity_max = v_max
	p.damping_min = v_max * 0.6
	p.damping_max = v_max * 0.9
	p.scale_amount_min = s_min
	p.scale_amount_max = s_max
	p.color = _color.lightened(0.25) if col.a == 0.0 else col
	var ramp := Gradient.new()
	ramp.set_color(0, Color.WHITE)
	ramp.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = ramp
	get_parent().add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(life + 0.5).timeout.connect(p.queue_free)


func _body_transform() -> Transform2D:
	# Растяжение по направлению полёта и сплющивание после удара
	var t := Transform2D.IDENTITY
	var side := velocity - forward_dir * velocity.dot(forward_dir)
	var stretch := clampf(side.length() / max_side_speed, 0.0, 1.0) * 0.22
	if _squash > 0.0:
		var a := _squash_dir.angle()
		t = Transform2D(a, Vector2(1.0 - _squash * 0.6, 1.0 + _squash * 0.4), 0.0, Vector2.ZERO)
	elif stretch > 0.01 and alive:
		var a2 := side.angle()
		t = Transform2D(a2, Vector2(1.0 + stretch, 1.0 - stretch * 0.6), 0.0, Vector2.ZERO)
	return t


func _draw() -> void:
	if _dead:
		return
	var st := TrackStyles.current()
	st.set_frame(self, Transform2D.IDENTITY)
	st.draw_ball(self, radius * (1.0 + 0.22 * _pulse), _color, Magnetism.pole_letter(pole), _time, _body_transform())


func _draw_fx() -> void:
	if _dead:
		return
	var st := TrackStyles.current()
	st.set_frame(_fx, Transform2D.IDENTITY)
	var c := _color
	st.draw_ball_fx(_fx, radius * (1.0 + 0.22 * _pulse), c, _time)
	# Ударная волна при переключении
	if _ring < 1.0:
		st.draw_switch_ring(_fx, radius, c, 1.0 - pow(1.0 - _ring, 3.0), 1.0 - _ring)
	# Искры поля, текущие к притягивающей поверхности
	if _target and alive and not _in_contact:
		var lp := to_local(_target_point)
		var dist := lp.length()
		if dist > radius + 12.0:
			var dir := lp / dist
			var count := int(dist / 46.0)
			for i in count:
				var t := fmod(i / float(count) + _time * 1.6, 1.0)
				st.draw_field_mote(_fx, dir * lerpf(radius, dist, t), c, sin(t * PI) * 0.6)
