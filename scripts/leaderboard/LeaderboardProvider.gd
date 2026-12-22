class_name LeaderboardProvider
extends RefCounted
## Таблица результатов платформы (Game Center, Google Play Games). Эта заглушка честно отвечает
## «не подключено», поэтому в игре нет ни общей таблицы, ни мест других игроков.
## Подключение: наследник с тремя методами, затем WeeklyRun.set_provider(...). Шаги — MONETIZATION.md.

## Таблица прочитана: [{"rank": int, "name": String, "value": int, "me": bool}]. Только данные платформы.
signal scores_loaded(board: String, rows: Array)


func is_supported() -> bool:
	return false


## Отправить результат. Платформа сама хранит лучший и сама проверяет вход игрока.
func submit(_board: String, _value: int) -> void:
	pass


func fetch(_board: String) -> void:
	pass
