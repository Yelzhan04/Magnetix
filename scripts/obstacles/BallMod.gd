class_name BallMod
extends Obstacle
## База «модификаторов» движения шара: зоны гравитации и времени, порталы, батуты, конвейеры,
## ворота полярности. Обычно сами не ранят (clearance = INF), а меняют физику шара.
## Чтобы бот-тестировщик (AutoPilot) это предсказывал, каждый модификатор «проигрывает» своё
## влияние в упрощённой модели движения: sim_step(st, dt).
##
## Состояние модели st (Dictionary):
##   pos: Vector2, side: float (боковая скорость), pole: int — можно менять;
##   invert: bool, magnet: float, force: float (px/с² поперёк), fwd_mult: float — эффект на этот шаг;
##   hit: bool — модель «получила урон»; used: Dictionary — разовые эффекты (порталы, батуты).


func _ready() -> void:
	super._ready()
	add_to_group(&"ball_mods")


## Влияние на модель бота через dt секунд от текущего момента.
func sim_step(_st: Dictionary, _dt: float) -> void:
	pass


## Шар (или точка модели) внутри полосы вдоль стены: side "L"/"R", глубина от стены, px.
static func in_wall_lane(p: Vector2, side: String, depth: float) -> bool:
	return p.x < 40.0 + depth if side == "L" else p.x > 680.0 - depth


## Между d0 и d1 «вперёд» от точки pos объекта (y растёт назад, вперёд — минус).
func in_span(p: Vector2, from_d: float, to_d: float) -> bool:
	var d := global_position.y - p.y
	return d >= from_d and d <= to_d
