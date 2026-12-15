class_name WorldManager
extends Node
## Текущий мир забега: правила из WorldConfig и общие сигналы механик.
## Механики живут в своих препятствиях (scripts/obstacles), здесь — только то, что делает мир
## «характерным»: подсказки при первой встрече с механикой, комикс-слова поп-арта, пороги комбо.
## Препятствия сообщают о событиях через статические notice()/report() — без ссылок на Game.

## Механика сработала в пользу игрока: разбил ящик, цепная реакция, прошёл ворота, портал...
signal mechanic(kind: String, at: Vector2)
## Подсказка при первой встрече с механикой.
signal hint(text: String, color: Color)
## 2.0: впервые за забег впереди объект вида kind (node — сам объект, для подсветки).
signal first_seen(kind: String, text: String, color: Color, node: Node2D)

## Очки за механики (ComboManager.POINTS дополняются этим).
const POINTS := {"smash": 40, "chain": 30, "gate_pass": 50, "bounce": 15, "portal": 25, "wall_break": 60}
## Комикс-слова поп-арта.
const TIER_WORDS := {2: "COMBO!", 3: "WOW!", 5: "AMAZING!", 7: "BOOM!", 10: "PERFECT COMBO!"}
const MECHANIC_WORDS := {"smash": "POW!", "chain": "BOOM!", "gate_pass": "PERFECT!", "bounce": "BOING!",
	"wall_break": "CRASH!", "portal": "ZAP!"}

static var current: WorldManager

var config: WorldConfig
var _hinted := {}


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func setup(style_id: String) -> void:
	config = WorldConfig.for_style(style_id)


## Препятствие видно впереди: показать подсказку мира, если она есть и ещё не показана.
static func notice(kind: String, node: Node2D = null) -> void:
	var w := current
	if w == null or w.config == null or w._hinted.has(kind):
		return
	w._hinted[kind] = true
	var text := str(w.config.hints.get(kind, ""))
	if text != "":
		w.hint.emit(text, w.config.accent)
		w.first_seen.emit(kind, text, w.config.accent, node)


## Механика сработала (для очков, комбо и комикс-слов).
static func report(kind: String, at: Vector2) -> void:
	if current:
		current.mechanic.emit(kind, at)


func comic_words() -> bool:
	return config != null and config.comic_words


func word_for_tier(mult: int) -> String:
	return str(TIER_WORDS.get(mult, ""))


func word_for(kind: String) -> String:
	return str(MECHANIC_WORDS.get(kind, ""))
