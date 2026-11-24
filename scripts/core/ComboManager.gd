class_name ComboManager
extends Node
## Комбо и очки. Цепочку продолжают: монеты подряд, энергосферы, кристаллы, точные переключения
## (уход от опасности в последний момент) и Near Miss. Множитель: x2 с 5, x3 с 12, x5 с 25.
## Цепочка рвётся от урона или если 2.5 с ничего не происходит. Perfect Run — финиш без потери HP.

signal combo_changed(count: int, mult: int)
signal score_changed(score: int)
signal popup(text: String, color: Color, at: Vector2)

const WINDOW := 2.5
const POINTS := {"coin": 10, "orb": 25, "crystal": 150, "near_miss": 60, "precise": 30, "powerup": 40}
const THRESHOLDS := [[25, 5], [12, 3], [5, 2]]

var count := 0
var mult := 1
var max_combo := 0
var score := 0
var near_misses := 0
var precise_switches := 0
var _timer := 0.0


func add(kind: String, at: Vector2 = Vector2.INF, value: int = 1) -> void:
	count += 1
	max_combo = maxi(max_combo, count)
	_timer = WINDOW
	var old := mult
	mult = 1
	for th in THRESHOLDS:
		if count >= th[0]:
			mult = th[1]
			break
	var pts: int = int(POINTS.get(kind, 10)) * value * mult
	score += pts
	score_changed.emit(score)
	combo_changed.emit(count, mult)
	if mult > old:
		AudioManager.play("combo", -2.0, 1.0 + 0.12 * mult)
		popup.emit("КОМБО x%d" % mult, Color("ffe14d"), at)
	match kind:
		"near_miss":
			near_misses += 1
			AudioManager.play("near_miss", -4.0)
			popup.emit("NEAR MISS +%d" % pts, Color("29ffd1"), at)
		"precise":
			precise_switches += 1
			popup.emit("ТОЧНО! +%d" % pts, Color("8cf5ff"), at)
		"crystal":
			popup.emit("КРИСТАЛЛ +%d" % pts, Color("6ffcff"), at)


func add_score(pts: int) -> void:
	score += pts
	score_changed.emit(score)


func break_combo() -> void:
	if count == 0:
		return
	count = 0
	mult = 1
	combo_changed.emit(0, 1)


func _physics_process(delta: float) -> void:
	if count > 0:
		_timer -= delta
		if _timer <= 0.0:
			break_combo()


## Уровень эффекта шара: 0 нет комбо, 1 — x2, 2 — x3, 3 — x5.
func level() -> int:
	match mult:
		2:
			return 1
		3:
			return 2
		5:
			return 3
	return 0
