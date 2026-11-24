extends Node2D
## Автотесты без окна:  godot --headless --path . -- --test
## Проверяют: сохранения (контрольная сумма, резервная копия, повреждённый файл), отсутствие
## двойного начисления наград, здоровье/щит/фазу, комбо, каталог скинов и покупку, формат
## и сборку всех уровней и блоков, покрытие уровней препятствиями, событиями и бонусами.
## Печатает TEST: PASS/FAIL и итог, код выхода 0 — всё прошло.

var _pass := 0
var _fail := 0


func _ready() -> void:
	SaveManager.use_files("test_save")
	await _run("сохранение и загрузка", _test_save_load)
	await _run("повреждённый файл → резервная копия", _test_save_corrupt)
	await _run("награда за забег начисляется один раз", _test_no_double_reward)
	await _run("скины: покупка и выбор", _test_skins)
	await _run("здоровье: урон, неуязвимость, щит, фаза, лечение", _test_health)
	await _run("комбо: множители x2/x3/x5 и сброс", _test_combo)
	await _run("блоки: формат", _test_blocks)
	await _run("уровни: формат и сборка (v1 и v2)", _test_levels)
	await _run("уровни: покрыты все препятствия, события и бонусы", _test_coverage)
	await _run("прогресс: открытие уровней", _test_unlock)
	for f in ["test_save.json", "test_save.bak", "test_save.tmp"]:
		DirAccess.remove_absolute("user://" + f)
	print("TESTS: %d passed, %d failed" % [_pass, _fail])
	GameManager.quit(0 if _fail == 0 else 1)


func _run(title: String, fn: Callable) -> void:
	var errors: Array[String] = []
	await fn.call(errors)
	if errors.is_empty():
		_pass += 1
		print("TEST: PASS ", title)
	else:
		_fail += 1
		print("TEST: FAIL ", title)
		for e in errors:
			print("      - ", e)


func _check(errors: Array[String], ok: bool, what: String) -> void:
	if not ok:
		errors.append(what)


func _fresh_save() -> void:
	SaveManager.data = SaveManager.defaults()
	SaveManager.save_game()


# --- Сохранения ------------------------------------------------------------------------

func _test_save_load(e: Array[String]) -> void:
	_fresh_save()
	SaveManager.data["coins"] = 1234
	SaveManager.data["skins_owned"].append("fire")
	SaveManager.set_setting("music_volume", 0.35)
	SaveManager.save_game()
	SaveManager.data = {}
	SaveManager.load_game()
	_check(e, SaveManager.loaded_from == "main", "загружено не из основного файла: %s" % SaveManager.loaded_from)
	_check(e, SaveManager.coins() == 1234, "монеты %d вместо 1234" % SaveManager.coins())
	_check(e, typeof(SaveManager.data["coins"]) == TYPE_INT, "монеты не целое число после загрузки")
	_check(e, SaveManager.owns_skin("fire"), "купленный скин потерян")
	_check(e, is_equal_approx(float(SaveManager.get_setting("music_volume", 0.0)), 0.35), "громкость музыки не сохранилась")


func _test_save_corrupt(e: Array[String]) -> void:
	_fresh_save()
	SaveManager.data["coins"] = 50
	SaveManager.save_game()          # основной: 50
	SaveManager.data["coins"] = 70
	SaveManager.save_game()          # основной: 70, резерв: 50
	# Подделка: меняем число монет в файле без пересчёта контрольной суммы
	var path := "user://test_save.json"
	var text := FileAccess.get_file_as_string(path)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text.replace("70", "99999"))
	f.close()
	SaveManager.load_game()
	_check(e, SaveManager.loaded_from == "backup", "подделанный файл не отвергнут (загружено из %s)" % SaveManager.loaded_from)
	_check(e, SaveManager.coins() == 50, "из резервной копии %d монет вместо 50" % SaveManager.coins())
	# Оба файла испорчены → новая игра, без падения
	for p in [path, "user://test_save.bak"]:
		var g := FileAccess.open(p, FileAccess.WRITE)
		g.store_string("{ broken")
		g.close()
	SaveManager.load_game()
	_check(e, SaveManager.loaded_from == "new", "при двух испорченных файлах не начата новая игра")
	_check(e, SaveManager.coins() == 0, "новая игра с ненулевыми монетами")


func _test_no_double_reward(e: Array[String]) -> void:
	_fresh_save()
	var res := {"coins": 40, "orbs": 3, "crystals": 1, "score": 900, "stars": 2, "time": 31.5, "max_combo": 12}
	var first := SaveManager.commit_run("run-A", "test_level", res)
	var second := SaveManager.commit_run("run-A", "test_level", res)
	_check(e, first and not second, "повторное начисление по тому же жетону не отклонено")
	_check(e, SaveManager.coins() == 40, "монет %d вместо 40" % SaveManager.coins())
	_check(e, SaveManager.level_stars("test_level") == 2, "звёзды не записаны")
	res["stars"] = 1
	SaveManager.commit_run("run-B", "test_level", res)
	_check(e, SaveManager.level_stars("test_level") == 2, "лучший результат по звёздам перезаписан худшим")
	_check(e, SaveManager.coins() == 80, "второй честный забег не начислен")
	_check(e, not SaveManager.commit_run("", "test_level", res), "пустой жетон принят")
	SaveManager.load_game()
	_check(e, SaveManager.coins() == 80, "после перезагрузки монет %d вместо 80" % SaveManager.coins())
	_check(e, not SaveManager.commit_run("run-A", "test_level", res), "после перезагрузки жетон забыт — двойное начисление")


func _test_skins(e: Array[String]) -> void:
	_fresh_save()
	var all := Skins.all()
	_check(e, all.size() == 12, "скинов %d вместо 12" % all.size())
	var ids := {}
	for s in all:
		for k in ["id", "name", "price", "pattern", "core", "glow", "particles", "switch_fx", "appear"]:
			_check(e, s.has(k), "у скина %s нет поля %s" % [s.get("id", "?"), k])
		_check(e, not ids.has(s["id"]), "повтор id скина %s" % s["id"])
		ids[s["id"]] = true
	_check(e, SaveManager.current_skin() == "default", "по умолчанию не стандартный скин")
	_check(e, not SaveManager.buy_skin("fire", 200), "куплен скин без денег")
	_check(e, not SaveManager.select_skin("fire"), "выбран некупленный скин")
	SaveManager.data["coins"] = 250
	_check(e, SaveManager.buy_skin("fire", 200), "не удалось купить скин при достаточных монетах")
	_check(e, SaveManager.coins() == 50, "после покупки %d монет вместо 50" % SaveManager.coins())
	_check(e, SaveManager.select_skin("fire") and SaveManager.current_skin() == "fire", "купленный скин не выбирается")
	_check(e, SaveManager.buy_skin("fire", 200) and SaveManager.coins() == 50, "повторная покупка списала монеты")


# --- Здоровье и комбо ---------------------------------------------------------------------

func _test_health(e: Array[String]) -> void:
	var h := HealthSystem.new()
	add_child(h)
	var depleted := [false]
	h.depleted.connect(func(_r: String) -> void: depleted[0] = true)
	_check(e, h.hp == 3, "стартовое HP %d" % h.hp)
	_check(e, h.hit("тест") == HealthSystem.DAMAGED and h.hp == 2, "удар не снял 1 HP")
	_check(e, h.hit("тест") == HealthSystem.IGNORED and h.hp == 2, "нет неуязвимости после удара")
	h._physics_process(1.25)
	_check(e, h.hit("тест") == HealthSystem.DAMAGED and h.hp == 1, "после неуязвимости удар не прошёл")
	h._physics_process(1.25)
	_check(e, h.heal(1) and h.hp == 2, "лечение не сработало")
	h.heal(1)
	_check(e, not h.heal(1) and h.hp == 3, "HP выше максимума")
	h.give_shield()
	_check(e, h.hit("тест", true) == HealthSystem.ABSORBED and h.hp == 3 and not h.shield, "щит не поглотил смертельный удар")
	h._physics_process(1.0)
	h.set_phase(true, 6.0)
	_check(e, h.hit("тест") == HealthSystem.ABSORBED and not h.phase, "фазовый сдвиг не пропустил опасность")
	h._physics_process(1.0)
	_check(e, h.hp_lost == 2, "потеряно HP %d вместо 2" % h.hp_lost)
	_check(e, h.hit("тест", true) == HealthSystem.DEAD and h.hp == 0 and depleted[0], "смертельный удар не завершил забег")
	h.queue_free()


func _test_combo(e: Array[String]) -> void:
	var c := ComboManager.new()
	add_child(c)
	for i in 5:
		c.add("coin")
	_check(e, c.mult == 2, "x2 не с 5-го предмета (mult=%d)" % c.mult)
	for i in 7:
		c.add("coin")
	_check(e, c.mult == 3, "x3 не с 12-го (mult=%d)" % c.mult)
	for i in 13:
		c.add("coin")
	_check(e, c.mult == 5 and c.level() == 3, "x5 не с 25-го (mult=%d)" % c.mult)
	var score := c.score
	c.add("crystal")
	_check(e, c.score - score == 150 * 5, "кристалл в комбо x5 дал %d очков" % (c.score - score))
	c.break_combo()
	_check(e, c.count == 0 and c.mult == 1 and c.max_combo == 26, "сброс комбо неверный")
	c.add("coin")
	c._physics_process(ComboManager.WINDOW + 0.1)
	_check(e, c.count == 0, "комбо не рвётся после паузы")
	c.queue_free()


# --- Уровни -------------------------------------------------------------------------------

func _test_blocks(e: Array[String]) -> void:
	var dir := DirAccess.open(LevelLoader.BLOCK_DIR)
	var n := 0
	for f in dir.get_files():
		if not f.ends_with(".json"):
			continue
		n += 1
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(LevelLoader.BLOCK_DIR + f))
		if typeof(d) != TYPE_DICTIONARY:
			e.append("%s: не JSON-объект" % f)
			continue
		_check(e, float(d.get("length", 0)) > 0.0, "%s: нет length" % f)
		for o in d.get("objects", []):
			_check(e, str(o.get("type", "")) in LevelLoader.OBJECT_TYPES, "%s: неизвестный объект %s" % [f, o.get("type")])
			_check(e, o.get("type") == "coins" or LevelLoader.is_vec(o.get("pos")), "%s: у %s нет pos" % [f, o.get("type")])
		for w in d.get("walls", []):
			_check(e, str(w.get("side", "")) in ["L", "R"], "%s: стена без стороны" % f)
			_check(e, float(w.get("to", 0)) > float(w.get("from", 0)), "%s: стена нулевой длины" % f)
	_check(e, n >= 15, "блоков всего %d" % n)


func _build(path: String) -> Dictionary:
	var lv := LevelLoader.new()
	var cm := CollectibleManager.new()
	add_child(cm)
	lv.collectibles = cm
	add_child(lv)
	var ok := lv.load_level(path)
	var out := {"ok": ok, "census": lv.census.duplicate(), "events": lv.events.duplicate(), "length": lv.length,
		"finish": lv.finish != null, "coins": cm.coins_total, "data": lv.data}
	lv.queue_free()
	cm.queue_free()
	await get_tree().process_frame
	return out


func _test_levels(e: Array[String]) -> void:
	var v1: Dictionary = await _build("res://data/levels/level_001.json")
	_check(e, v1["ok"] and v1["finish"], "уровень формата 1 (level_001) не собирается")
	var total := 0
	for sid in GameManager.levels:
		_check(e, GameManager.level_count(sid) >= 2, "у трассы %s меньше 2 уровней" % sid)
		for info in GameManager.levels_of(sid):
			total += 1
			var path: String = "res://data/levels/" + str(info["file"])
			var r: Dictionary = await _build(path)
			if not r["ok"]:
				e.append("%s не собирается" % path)
				continue
			_check(e, r["finish"], "%s: нет финиша" % path)
			_check(e, float(r["length"]) > 6000.0, "%s: слишком короткий (%d px)" % [path, r["length"]])
			_check(e, int(r["coins"]) >= 40, "%s: мало монет (%d)" % [path, r["coins"]])
			_check(e, str(r["data"].get("style", sid)) == sid, "%s: стиль в файле не совпадает с трассой" % path)
	_check(e, GameManager.levels.size() == 5, "трасс %d вместо 5" % GameManager.levels.size())
	_check(e, total >= 10, "уровней всего %d" % total)
	# Ошибочный уровень не должен собираться
	var bad := LevelLoader.validate({"version": 2, "level_id": "x", "player": {"start": [0, 0]}, "blocks": [{"block": "нет_такого"}]})
	_check(e, not bad.is_empty(), "ссылка на несуществующий блок не найдена валидатором")


func _test_coverage(e: Array[String]) -> void:
	var census := {}
	var events := {}
	var powerups := {}
	for sid in GameManager.levels:
		for info in GameManager.levels_of(sid):
			var path: String = "res://data/levels/" + str(info["file"])
			var r: Dictionary = await _build(path)
			for k in r["census"]:
				census[k] = int(census.get(k, 0)) + int(r["census"][k])
			for ev in r["events"]:
				events[str(ev["type"])] = true
			for b in r["data"]["blocks"]:
				var bonus: Variant = b.get("params", {}).get("bonus")
				if bonus != null:
					powerups[str(bonus)] = true
	for k in ["laser", "electric", "crusher", "blades", "trap", "platform", "spike_wall", "crumble", "gate", "tunnel", "spikes"]:
		_check(e, census.has(k), "ни в одном уровне нет препятствия %s" % k)
	for k in EventManager.TITLES:
		_check(e, events.has(k), "ни в одном уровне нет события %s" % k)
	for k in CollectibleManager.POWERUPS:
		_check(e, powerups.has(k), "ни в одном уровне нет бонуса %s" % k)


func _test_unlock(e: Array[String]) -> void:
	_fresh_save()
	_check(e, GameManager.is_unlocked("scifi", 0), "первый уровень закрыт")
	_check(e, not GameManager.is_unlocked("scifi", 1), "второй уровень открыт без прохождения первого")
	SaveManager.commit_run("unlock-1", GameManager.level_info("scifi", 0)["id"], {"stars": 1, "coins": 0})
	_check(e, GameManager.is_unlocked("scifi", 1), "второй уровень не открылся после первого")
	_check(e, GameManager.style_stars("scifi") == Vector2i(1, 6), "звёзды трассы посчитаны неверно")
