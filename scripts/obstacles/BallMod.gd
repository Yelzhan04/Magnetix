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


# --- Общее для препятствий с полюсом ------------------------------------------------------

## Полюс противоположен (для зеркальных блоков).
static func flip_name(pole_name: String) -> String:
	return "red" if pole_name == "blue" else "blue"


## Полюс шара сейчас (или -1, если шара нет).
func ball_pole() -> int:
	var pl := near.player(self)
	return pl.pole if pl else -1


## Пара букв N и S на одном месте; видна одна. Возвращает [N, S].
func pole_letters(parent: Node3D, pos: Vector3, size_px: int, stand: bool = false) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for p in [Magnetism.Pole.BLUE, Magnetism.Pole.RED]:
		var m := theme.sign(Magnetism.pole_letter(p), size_px, Color.WHITE, parent, pos, Color(0.05, 0.04, 0.1))
		if stand:
			m.rotation.x = deg_to_rad(58.0)   # лицом к камере
		out.append(m)
	return out


static func show_letter(pair: Array[MeshInstance3D], pole: int) -> void:
	pair[0].visible = pole == Magnetism.Pole.BLUE
	pair[1].visible = pole != Magnetism.Pole.BLUE
