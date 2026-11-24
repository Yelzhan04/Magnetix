class_name ObstacleManager
extends Node
## Реестр опасностей уровня: предсказание опасности (автопилот, «точные переключения»),
## энергоимпульс, замедление времени, Near Miss.

signal near_miss(source: Node, at: Vector2)

var player: MagnetBall


func _ready() -> void:
	add_to_group(&"obstacle_manager")
	Obstacle.reset_scale()
	TimeZone.reset_static()


func _exit_tree() -> void:
	Obstacle.reset_scale()


func set_slowmo(on: bool, scale: float = 0.4) -> void:
	Obstacle.slow_scale = scale if on else 1.0
	Obstacle.refresh_scale()


## Есть ли опасность в точке p через dt секунд.
func danger_at(p: Vector2, dt: float, r: float = 24.0) -> bool:
	for h in get_tree().get_nodes_in_group(&"hazards"):
		var n := h as Node2D
		if absf(n.global_position.y - p.y) > _reach(h) + 120.0:
			continue
		if h.danger_at(p, dt, r):
			return true
	return false


func _reach(h: Node) -> float:
	return h.reach() if h.has_method("reach") else 400.0


## Опасность на текущей «полосе» шара в ближайшие horizon секунд.
func lane_danger(pos: Vector2, fwd: Vector2, speed: float, horizon: float = 0.6, r: float = 24.0) -> bool:
	var steps := 8
	for i in range(1, steps + 1):
		var tt := horizon * i / steps
		if danger_at(pos + fwd * speed * tt, tt, r):
			return true
	return false


## Энергоимпульс: «расталкивает» движущиеся препятствия в радиусе.
func pulse(origin: Vector2, radius: float) -> int:
	var n := 0
	for o in get_tree().get_nodes_in_group(&"obstacles"):
		if (o as Node2D).global_position.distance_to(origin) < radius + _reach(o) * 0.5:
			o.on_pulse(origin)
			n += 1
	return n


func report_near_miss(source: Node) -> void:
	if player and player.alive:
		near_miss.emit(source, player.global_position)


## Для отладки/тестов: сколько препятствий каждого вида на уровне.
func census() -> Dictionary:
	var out := {}
	for h in get_tree().get_nodes_in_group(&"hazards"):
		var k: String = h.get_script().get_global_name() if h.get_script() else h.get_class()
		out[k] = int(out.get(k, 0)) + 1
	return out
