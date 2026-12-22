class_name Achievements
extends RefCounted
## Достижения (data/achievements/achievements.json): счётчик stat, цель goal, награда reward монет.
## Проверяются после каждого забега (SaveManager.record_attempt / commit_run); новые — сразу
## начисляются и попадают в SaveManager.new_achievements (их показывает экран итогов).

const PATH := "res://data/achievements/achievements.json"
static var _list: Array = []


static func all() -> Array:
	if _list.is_empty():
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f:
			var d: Variant = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_list = d.get("list", [])
	return _list


## Название и условие на языке игры: ACH_<id>, ACH_<id>_D (у комбо общий текст ACH_combo_D).
static func title(a: Dictionary) -> String:
	return Loc.t("ACH_" + str(a["id"]))


static func desc(a: Dictionary) -> String:
	var key := "ACH_combo_D" if str(a["stat"]) == "best_combo" else "ACH_%s_D" % a["id"]
	return Loc.t(key, {"n": int(a["goal"])})


## Текущее значение счётчика по сохранению.
static func stat(data: Dictionary, key: String) -> int:
	var st: Dictionary = data.get("stats", {})
	match key:
		"crystals":
			return int(data.get("crystals", 0))
		"levels_cleared", "worlds_cleared", "worlds_all_stars":
			var cleared := 0
			var worlds := 0
			var full := 0
			for sid in GameManager.levels:
				var lv: Array = GameManager.levels_of(sid)
				var done := 0
				var stars := 0
				for info in lv:
					var rec: Dictionary = data.get("levels", {}).get(info["id"], {})
					if rec.get("completed", false):
						done += 1
					stars += int(rec.get("stars", 0))
				cleared += done
				if lv.size() > 0 and done == lv.size():
					worlds += 1
				if lv.size() > 0 and stars == lv.size() * 3:
					full += 1
			return cleared if key == "levels_cleared" else (worlds if key == "worlds_cleared" else full)
	return int(st.get(key, 0))


## Открыть заслуженные. Возвращает новые (словари из списка); награды уже начислены в data.
static func check(data: Dictionary) -> Array:
	var got: Dictionary = data.get("achievements", {})
	var fresh: Array = []
	for a in all():
		var id := str(a["id"])
		if got.has(id):
			continue
		if stat(data, str(a["stat"])) >= int(a["goal"]):
			got[id] = true
			data["coins"] = int(data.get("coins", 0)) + int(a.get("reward", 0))
			fresh.append(a)
	data["achievements"] = got
	return fresh
