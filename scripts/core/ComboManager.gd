class_name ComboManager
extends Node
## Комбо и очки. Цепочку продолжают: монеты подряд, энергосферы, кристаллы, точные переключения
## (уход от опасности в последний момент), Near Miss и механики мира (ящики, ворота, цепные взрывы).
## Множитель по умолчанию: x2 с 5, x3 с 12, x5 с 25; у мира могут быть свои пороги (поп-арт до x10).
## Цепочка рвётся от урона или если окно (2.5 с) прошло без событий. Perfect Run — финиш без потери HP.

signal combo_changed(count: int, mult: int)
signal score_changed(score: int)
signal popup(text: String, color: Color, at: Vector2)
## Множитель вырос (для комикс-слов и эффектов мира).
signal tier_up(mult: int, at: Vector2)

const WINDOW := 2.5
const POINTS := {"coin": 10, "orb": 25, "crystal": 150, "near_miss": 60, "precise": 30, "powerup": 40,
	"smash": 40, "chain": 30, "gate_pass": 50, "bounce": 15, "portal": 25, "wall_break": 60,
	# v8: цепочка монет целиком — за каждую монету цепочки
	"coin_chain": 15}
const THRESHOLDS := [[25, 5], [12, 3], [5, 2]]

## Пороги текущего мира [[счёт, множитель], ...] по убыванию счёта.
var tiers: Array = THRESHOLDS
## Окно цепочки, с (событие «Комбо-лихорадка» его удлиняет).
var window := WINDOW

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
	_timer = window
	var old := mult
	mult = 1
	for th in tiers:
		if count >= th[0]:
			mult = th[1]
			break
	var pts: int = int(POINTS.get(kind, 10)) * value * mult
	score += pts
	score_changed.emit(score)
	combo_changed.emit(count, mult)
	if mult > old:
		AudioManager.play("combo", -2.0, minf(2.0, 1.0 + 0.1 * mult))
		popup.emit(Loc.t("HUD_COMBO_X", {"n": mult}), Color("ffe14d"), at)
		tier_up.emit(mult, at)
	match kind:
		"near_miss":
			near_misses += 1
			AudioManager.play("near_miss", -4.0)
			popup.emit(Loc.t("POP_NEAR", {"n": pts}), Color("29ffd1"), at)
		"precise":
			precise_switches += 1
			popup.emit(Loc.t("POP_PRECISE", {"n": pts}), Color("8cf5ff"), at)
		"crystal":
			popup.emit(Loc.t("POP_CRYSTAL", {"n": pts}), Color("6ffcff"), at)


func add_score(pts: int) -> void:
	score += pts
	score_changed.emit(score)


func break_combo() -> void:
	if count == 0:
		return
	if count >= 5:
		AudioManager.play("combo_break", -8.0)
	count = 0
	mult = 1
	combo_changed.emit(0, 1)


func _physics_process(delta: float) -> void:
	if count > 0:
		_timer -= delta
		if _timer <= 0.0:
			break_combo()


## Уровень эффекта шара: 0 нет комбо, 1 — x2, 2 — x3, 3 — x5 и выше.
func level() -> int:
	if mult >= 5:
		return 3
	if mult >= 3:
		return 2
	if mult >= 2:
		return 1
	return 0


## Доля оставшегося окна цепочки 0..1 (для полоски HUD).
func window_left() -> float:
	return clampf(_timer / window, 0.0, 1.0) if count > 0 else 0.0
