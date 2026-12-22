class_name TimeGuard
extends RefCounted
## «Какой сегодня день» для наград и заданий с защитой от перевода часов.
## Без сервера доверенного времени нет, поэтому правило такое: игра помнит самое позднее время,
## которое видела (data.clock.max_seen), и никогда не считает, что «сегодня» раньше него.
##  * Часы назад — день не меняется, заново получить награду нельзя.
##  * Часы вперёд — без сервера не распознать, но такой «заём» тратит будущие дни: после
##    возврата часов новых наград нет, пока настоящее время не догонит.
##  * Ошибка часов больше года (случайно выставленный год) лечится: отсчёт начинается заново,
##    а награда и задания этого дня считаются уже полученными.

const HEAL_AFTER := 366 * 86400

## Подмена «сейчас» для проверок (секунды Unix, 0 — настоящее время).
static var qa_now := 0.0


static func now() -> int:
	return int(qa_now if qa_now > 0.0 else Time.get_unix_time_from_system())


## Отметить увиденное время и вернуть то, которому верим. Сохраняет только при заметном сдвиге.
static func trusted_now() -> int:
	var t := now()
	var clock: Dictionary = SaveManager.data["clock"]
	var seen := int(clock.get("max_seen", 0))
	if seen - t > HEAL_AFTER:
		seen = t
		clock["max_seen"] = t
		clock["healed_day"] = day_of(t)
		SaveManager.save_game()
	if t > seen:
		var far := t - seen > 3600
		clock["max_seen"] = t
		if far:
			SaveManager.save_game()
		return t
	return seen


## Номер местного дня (дни от 1970-01-01).
static func day_of(unix: int) -> int:
	var bias := int(Time.get_time_zone_from_system().get("bias", 0))
	return floori(float(unix + bias * 60) / 86400.0)


static func today() -> int:
	return day_of(trusted_now())


## Номер недели (с понедельника): 1970-01-05 — понедельник.
static func week_of(day: int) -> int:
	return floori(float(day + 3) / 7.0)


## "ГГГГ-ММ-ДД" для номера дня.
static func date_string(day: int) -> String:
	return Time.get_date_string_from_unix_time(day * 86400)


## Часы устройства сейчас отстают от уже виденного времени заметно (больше 10 минут).
static func rolled_back() -> bool:
	return int((SaveManager.data["clock"] as Dictionary).get("max_seen", 0)) - now() > 600


## Секунд до следующей местной полуночи.
static func seconds_to_midnight() -> int:
	var t := trusted_now()
	var bias := int(Time.get_time_zone_from_system().get("bias", 0))
	return 86400 - posmod(t + bias * 60, 86400)
