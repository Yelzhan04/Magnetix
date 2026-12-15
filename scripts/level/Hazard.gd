@tool
class_name Hazard
extends Area2D
## Базовая ловушка-область: пока шар касается её, он получает урон
## (HealthSystem сам даёт 1.2 с неуязвимости, поэтому урон не «тикает» каждый кадр).
## lethal = true — мгновенное поражение. Также считает «Near Miss» — опасный пролёт рядом.

@export var reason: String = "Ловушка"
@export var lethal: bool = false

var near := NearMiss.new()


func _ready() -> void:
	collision_layer = Magnetism.LAYER_HAZARD
	collision_mask = Magnetism.LAYER_PLAYER
	if not Engine.is_editor_hint():
		add_to_group(&"hazards")


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var hit := false
	if has_overlapping_bodies():
		for b in get_overlapping_bodies():
			if b is MagnetBall and b.alive:
				# 2.0: прощающий хитбокс — только явное попадание (если у ловушки есть точная форма)
				var c := clearance(b.global_position, b.radius)
				if c != INF and c > -MagnetBall.HIT_GRACE:
					continue
				hit = b.take_hit(reason, lethal, global_position) or hit
				near.touched()
	var pl := near.player(self)
	if pl and pl.alive:
		near.track(self, clearance(pl.global_position, pl.radius), pl)


## Расстояние от поверхности шара до опасной зоны (<= 0 — касание). Переопределяется.
func clearance(_p: Vector2, _r: float) -> float:
	return INF


## Опасна ли точка p через dt секунд (для автопилота/подсказок). Статичные ловушки — всегда.
func danger_at(p: Vector2, _dt: float, r: float = 24.0) -> bool:
	return clearance(p, r) < 6.0
