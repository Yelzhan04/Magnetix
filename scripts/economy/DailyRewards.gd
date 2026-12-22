class_name DailyRewards
extends RefCounted
## Календарь ежедневных подарков: семь дней по кругу, серия не должна прерываться.
## data.calendar: last_day — номер дня последнего получения, streak — дней подряд,
## weeks — сколько недель закрыто целиком.

const REWARDS := [30, 40, 50, 60, 70, 80, 200]
## Награда за первую закрытую неделю; за следующие — монеты сверху.
const WEEK_ITEM := "trail_aurora"
const WEEK_EXTRA := 150
## Вернуть серию после одного пропущенного дня.
const RESTORE_PRICE := 150


static func _cal() -> Dictionary:
	return SaveManager.data["calendar"]


## {claimable, missed, restorable, streak, slot (0..6 — какой день сейчас), claimed (сколько
## дней текущей недели уже получено)}
static func state() -> Dictionary:
	var day := TimeGuard.today()
	var c := _cal()
	var last := int(c.get("last_day", -1))
	var streak := int(c.get("streak", 0))
	var healed := int((SaveManager.data["clock"] as Dictionary).get("healed_day", -1))
	if last > day + 1:   # часы вылечены от ошибки на год и больше
		last = day
		c["last_day"] = day
	var claimable := day > last and day != healed
	var missed := streak > 0 and last >= 0 and day - last > 1
	var restorable := missed and day - last == 2 and claimable
	var eff := 0 if missed else streak
	var slot := posmod(eff, 7) if claimable else posmod(eff - 1, 7)
	return {"claimable": claimable, "missed": missed, "restorable": restorable, "streak": eff,
			"slot": slot, "claimed": slot if claimable else slot + 1, "lost_streak": streak if missed else 0}


## Получить подарок дня: {coins, item, slot}; пустой словарь — сегодня уже получен.
static func claim() -> Dictionary:
	var s := state()
	if not s["claimable"]:
		return {}
	var c := _cal()
	var streak := int(s["streak"])
	var slot := posmod(streak, 7)
	var coins: int = REWARDS[slot]
	var item := ""
	streak += 1
	if slot == 6:
		c["weeks"] = int(c.get("weeks", 0)) + 1
		if not Cosmetics.owns(WEEK_ITEM):
			item = WEEK_ITEM
		else:
			coins += WEEK_EXTRA
	c["streak"] = streak
	c["last_day"] = TimeGuard.today()
	if item != "":
		SaveManager.grant_item(item)
	SaveManager.earn(coins, "daily_gift")
	return {"coins": coins, "item": item, "slot": slot}


## Вернуть прерванную вчера серию за монеты.
static func restore() -> bool:
	var s := state()
	if not s["restorable"] or SaveManager.coins() < RESTORE_PRICE:
		return false
	_cal()["last_day"] = TimeGuard.today() - 1
	SaveManager.spend(RESTORE_PRICE, "streak_restore")
	return true
