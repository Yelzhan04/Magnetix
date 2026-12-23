class_name WeeklyRun
extends RefCounted
## Испытание недели в INFINITE RUN: у всех игроков одна и та же трасса. Номер недели задаёт
## зерно генератора и начальный мир, поэтому сервер для этого не нужен. Попыток сколько угодно.
## Пока нет платформенной таблицы, игра хранит только ваши результаты на этом устройстве.
## Медали — отметки за дистанцию, монет и преимуществ они не дают.
## data.weekly_run: {week, best_m, best_score, runs, past: [{week, m}]}.

const BOARD := "weekly_infinite"
## Бронза, серебро, золото: метры, с которых в забеге начинается новая ступень скорости.
const MEDALS := [900, 1900, 3200]
const MEDAL_COLORS := [Color("d08a4e"), Color("cfdcf0"), Color("ffd34d")]
const PAST := 8
## С этой недели (понедельник 28.12.2026) трассу строит вторая версия генератора. Неделя, которая уже
## шла, доигрывается на прежней трассе: рекорды внутри неё остаются сравнимыми.
const GEN2_WEEK := 2974
## Третья версия (особые участки) — с понедельника 04.01.2027.
const GEN3_WEEK := 2975

static var provider := LeaderboardProvider.new()


static func set_provider(p: LeaderboardProvider) -> void:
	provider = p


static func week() -> int:
	return TimeGuard.week_of(TimeGuard.today())


## Условия недели: одинаковы на всех устройствах.
static func rules(w: int) -> Dictionary:
	return {"seed": hash("magnetix-weekly-%d" % w), "world": posmod(w, RunStage.KINDS.size()), "gen": 1 if w < GEN2_WEEK else (2 if w < GEN3_WEEK else 3)}


## Результаты текущей недели; прошлая уходит в историю.
static func state() -> Dictionary:
	var d: Dictionary = SaveManager.data["weekly_run"]
	var w := week()
	if int(d["week"]) != w:
		if int(d["runs"]) > 0:
			d["past"].append({"week": int(d["week"]), "m": int(d["best_m"])})
			while d["past"].size() > PAST:
				d["past"].pop_front()
		d["week"] = w
		d["best_m"] = 0
		d["best_score"] = 0
		d["runs"] = 0
	return d


## Засчитать забег, начатый на неделе w (забег через полночь воскресенья идёт в прошлую — мимо).
## Вызывается только после SaveManager.commit_infinite, который не пропустит забег дважды.
static func commit(w: int, res: Dictionary) -> void:
	var d := state()
	if w != int(d["week"]):
		return
	var m := int(res.get("meters", 0))
	res["weekly_record"] = m > int(d["best_m"])
	d["best_m"] = maxi(int(d["best_m"]), m)
	d["best_score"] = maxi(int(d["best_score"]), int(res.get("score", 0)))
	d["runs"] = int(d["runs"]) + 1
	SaveManager.save_game()
	if provider.is_supported() and res["weekly_record"]:
		provider.submit(BOARD, m)


## Сколько медалей взято этой неделей: 0..3.
static func medal(m: int) -> int:
	return MEDALS.filter(func(x: int) -> bool: return m >= x).size()


static func days_left() -> int:
	return 7 - posmod(TimeGuard.today() + 3, 7)
