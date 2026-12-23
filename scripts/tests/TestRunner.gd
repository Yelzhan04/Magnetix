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
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--infinite-soak="):
			var sd := 1
			for b in OS.get_cmdline_user_args():
				if b.begins_with("--seed="):
					sd = int(b.trim_prefix("--seed="))
			await RunTests.soak(self, float(a.trim_prefix("--infinite-soak=")), sd, "--bare" in OS.get_cmdline_user_args())
			return
	if "--only=economy" in OS.get_cmdline_user_args():
		await EconomyTests.new(self).all()
		_finish()
		return
	if "--only=infinite" in OS.get_cmdline_user_args():
		await RunTests.new(self).all()
		_finish()
		return
	if "--only=languages" in OS.get_cmdline_user_args():
		await _run("языки: выбор, язык устройства, сохранение, все ключи", _test_languages)
		await _run("языки: шрифты содержат все символы", _test_glyphs)
		_finish()
		return
	if "--only=screens" in OS.get_cmdline_user_args():
		await _run("камера уровней: шар внизу экрана, обзор вперёд, наклон, портал, «Меньше движения»", _test_camera)
		await _run("звук: предупреждения не обрываются, у опасностей и событий свои звуки", _test_sound_ranks)
		await _run("звук: далёкий голос мира уступает предупреждению, слой событий есть у всех миров", _test_world_sounds)
		await _run("итоги уровня: «Подробнее», «осталось N%» и совет для каждой причины", _test_results)
		_finish()
		return
	await _run("все скрипты компилируются (меню, магазин, UI)", _test_scripts_compile)
	await _run("сохранение и загрузка", _test_save_load)
	await _run("повреждённый файл → резервная копия", _test_save_corrupt)
	await _run("награда за забег начисляется один раз", _test_no_double_reward)
	await _run("скины: покупка и выбор", _test_skins)
	await _run("здоровье: урон, неуязвимость, щит, фаза, лечение", _test_health)
	await _run("комбо: множители x2/x3/x5 и сброс", _test_combo)
	await _run("блоки: формат", _test_blocks)
	await _run("уровни: формат и сборка (v1 и v2)", _test_levels)
	await _run("уровни: покрыты все препятствия, события и бонусы", _test_coverage)
	await _run("миры: у каждого свои механики и своё событие", _test_worlds)
	await _run("механики миров: предсказание опасности и модель бота", _test_mechanics)
	await _run("механики этапа 3: предупреждение, полюс, тексты", _test_new_mechanics)
	await _run("прогресс: открытие уровней", _test_unlock)
	await _run("бесконечный забег: блоки, достройка и уборка, награда", _test_endless)
	await _run("задание дня: одно на день, трасса, награда один раз", _test_daily)
	await _run("пак графики: SVG из кода игры, без своих рисунков — прежний вид", _test_art)
	await _run("Атласы интерфейса и границы спрайтов", _test_atlases)
	await _run("планшет: экран без чёрных полос", _test_tablet_fit)
	await _run("настройки: переключатели звука и перенос старой громкости", _test_sound_switches)
	await _run("камера уровней: шар внизу экрана, обзор вперёд, наклон, портал, «Меньше движения»", _test_camera)
	await _run("звук: предупреждения не обрываются, у опасностей и событий свои звуки", _test_sound_ranks)
	await _run("звук: далёкий голос мира уступает предупреждению, слой событий есть у всех миров", _test_world_sounds)
	await _run("итоги уровня: «Подробнее», «осталось N%» и совет для каждой причины", _test_results)
	await _run("миры: появление нового мира один раз", _test_arrival)
	await _run("уровни 5–12: без повторов блоков, финалы разные", _test_level_variety)
	await _run("3D-модели предметов: у каждой фигуры есть лицевая грань", _test_models)
	await _run("качество графики: ступени, ручной выбор, перенос старых настроек", _test_quality)
	await _run("пул эффектов: узлы переиспользуются, лимит соблюдается", _test_vfx_pool)
	await _run("управление: быстрое второе касание не теряется", _test_tap_buffer)
	await _run("обучение механикам: один раз, сохраняется, «показать снова»", _test_mech_intro)
	await _run("языки: выбор, язык устройства, сохранение, все ключи", _test_languages)
	await _run("языки: шрифты содержат все символы", _test_glyphs)
	await _run("документы: все языки, поля, черновик", _test_legal_docs)
	await _run("согласия: версии, повторный запрос, отдельные переключатели", _test_consents)
	await _run("удаление всех данных игры", _test_wipe)
	await EconomyTests.new(self).all()
	await RunTests.new(self).all()
	_finish()


func _finish() -> void:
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


# --- Скрипты ---------------------------------------------------------------------------

## Каждый .gd в scripts/ загружается без ошибок разбора: ловит ошибки в экранах,
## которые остальные тесты и бот не открывают (меню, магазин, панели).
func _test_scripts_compile(e: Array[String]) -> void:
	var stack: Array[String] = ["res://scripts"]
	var n := 0
	while not stack.is_empty():
		var dir: String = stack.pop_back()
		for sub in DirAccess.get_directories_at(dir):
			stack.append(dir.path_join(sub))
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gd"):
				continue
			n += 1
			var scr := load(dir.path_join(f)) as GDScript
			_check(e, scr != null and scr.can_instantiate(), "не компилируется: " + dir.path_join(f))
	_check(e, n > 40, "найдено слишком мало скриптов: %d" % n)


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
	var b1 := int(res.get("bonus_coins", -1))
	_check(e, int(res.get("bonuses", {}).get("first_clear", 0)) == SaveManager.FIRST_CLEAR_BONUS, "нет бонуса за первое прохождение")
	_check(e, SaveManager.coins() == 40 + b1, "монет %d вместо %d" % [SaveManager.coins(), 40 + b1])
	_check(e, SaveManager.level_stars("test_level") == 2, "звёзды не записаны")
	res["stars"] = 1
	SaveManager.commit_run("run-B", "test_level", res)
	_check(e, SaveManager.level_stars("test_level") == 2, "лучший результат по звёздам перезаписан худшим")
	_check(e, int(res.get("bonus_coins", -1)) == 0, "бонус за худший результат")
	_check(e, SaveManager.coins() == 80 + b1, "второй честный забег не начислен")
	res["stars"] = 3
	res["score"] = 1500
	SaveManager.commit_run("run-C", "test_level", res)
	_check(e, int(res.get("bonuses", {}).get("stars_up", 0)) == SaveManager.STAR_UP_BONUS and res.get("bonuses", {}).has("record"), "нет бонуса за улучшение результата")
	var total := SaveManager.coins()
	_check(e, not SaveManager.commit_run("", "test_level", res), "пустой жетон принят")
	SaveManager.load_game()
	_check(e, SaveManager.coins() == total, "после перезагрузки монет %d вместо %d" % [SaveManager.coins(), total])
	_check(e, SaveManager.data.get("achievements", {}).has("first_win"), "достижение «Первая победа» не открыто")
	_check(e, not SaveManager.commit_run("run-A", "test_level", res), "после перезагрузки жетон забыт — двойное начисление")


func _test_skins(e: Array[String]) -> void:
	_fresh_save()
	var all := Skins.all()
	_check(e, all.size() == 57, "скинов %d вместо 57 (21 прежний, 30 новых, 6 из коллекций)" % all.size())
	# Цены исходных скинов не менялись: купленное не обесценивается
	var old := {"default": 0, "plasma": 150, "fire": 200, "ice": 200, "toxic": 250, "galaxy": 350, "electric": 350,
			"golden": 500, "blackhole": 600, "quantum": 700, "cyber": 800, "rainbow": 900, "diamond": 1000, "pulsar": 1200}
	for id in old:
		_check(e, int(Skins.by_id(id).get("price", -1)) == int(old[id]), "изменилась цена скина %s" % id)
	var ids := {}
	for s in all:
		for k in ["id", "price", "pattern", "core", "glow", "particles", "switch_fx", "appear"]:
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
			if int(str(info["file"]).get_basename().right(2)) > 5:   # уровни 6–12: ни один кусок не повторяется
				var ids := {}
				for b in r["data"]["blocks"]:
					_check(e, not ids.has(b["block"]), "%s: кусок %s повторяется" % [info["file"], b["block"]])
					ids[b["block"]] = true
			for k in r["census"]:
				census[k] = int(census.get(k, 0)) + int(r["census"][k])
			for ev in r["events"]:
				events[str(ev["type"])] = true
			for b in r["data"]["blocks"]:
				var bonus: Variant = b.get("params", {}).get("bonus")
				if bonus != null:
					powerups[str(bonus)] = true
	for k in ["laser", "electric", "crusher", "blades", "trap", "platform", "spike_wall", "crumble", "gate", "tunnel", "spikes",
			"panel", "mine", "turret", "gravity", "portal", "box", "tnt", "bounce", "pgate",
			"pendulum", "mgate", "gear", "timezone", "conveyor", "cargo", "crane", "dwall",
			"plaser", "letter", "scales", "sorter", "drone", "echo", "heat", "bumper", "hand", "ladle"]:
		_check(e, census.has(k), "ни в одном уровне нет препятствия %s" % k)
	for k in EventManager.TYPES:
		_check(e, events.has(k), "ни в одном уровне нет события %s" % k)
	for k in CollectibleManager.POWERUPS:
		_check(e, powerups.has(k), "ни в одном уровне нет бонуса %s" % k)


## Каждый мир: правила загружаются, в его уровнях есть минимум 3 его механики и его мировое событие.
func _test_worlds(e: Array[String]) -> void:
	for sid in GameManager.levels:
		var w := WorldConfig.for_style(sid)
		_check(e, Loc.has("WORLD_" + str(sid)) and w.theme_name != "", "мир %s: нет данных data/worlds/%s.json" % [sid, sid])
		_check(e, EventManager.TYPES.has(w.world_event), "мир %s: неизвестное событие %s" % [sid, w.world_event])
		_check(e, not w.combo_tiers.is_empty(), "мир %s: нет порогов комбо" % sid)
		var census := {}
		var events := {}
		for info in GameManager.levels_of(sid):
			var r: Dictionary = await _build("res://data/levels/" + str(info["file"]))
			for k in r["census"]:
				census[k] = true
			for ev in r["events"]:
				events[EventManager.canonical(str(ev["type"]))] = true
		var own := 0
		for m in w.mechanics:
			if census.has(m) or (m == "clock_panel" or m == "press") and census.has("panel"):
				own += 1
		_check(e, own >= 3, "мир %s: в уровнях только %d своих механик из %s" % [sid, own, w.mechanics])
		_check(e, events.has(w.world_event), "мир %s: в уровнях нет его события %s" % [sid, w.world_event])
	var pop := WorldConfig.for_style("popart")
	_check(e, pop.comic_words and int(pop.combo_tiers[0][1]) == 10, "поп-арт: нет комикс-слов или комбо x10")


## Новые механики этапа 3: свой полюс спасает, предупреждение не короче 0,8 с, название и совет на месте.
func _test_new_mechanics(e: Array[String]) -> void:
	for k in ["plaser", "letter", "scales", "sorter", "drone", "echo", "heat", "bumper", "hand", "ladle"]:
		_check(e, MechanicIntro.KINDS.has(k) and Loc.has("MECH_" + k) and Loc.has("HINT_" + k) and Loc.has("REASON_" + k), "нет текстов или обучения для %s" % k)
	_check(e, PolarLaser.WARN >= 0.5 and HunterDrone.AIM >= 0.8 and EchoMine.FUSE >= 0.4, "предупреждение слишком короткое")
	var pl := PolarLaser.new()
	pl.configure({"pole": "blue", "cycle": 2.0})
	_check(e, pl.pole_at(0.1) != pl.pole_at(2.1) and pl.pole_at(0.1) == pl.pole_at(4.1), "полярный луч не меняет цвет по кругу")
	pl.free()
	var lt := FallingLetter.new()
	lt.configure({"warn": 0.1})
	_check(e, lt.warn_t >= 0.9, "буква падает без предупреждения")
	lt.free()
	var ld := MetalLadle.new()
	ld.configure({"warn": 0.1})
	_check(e, ld.warn_t >= 0.9, "ковш льёт без предупреждения")
	ld.free()
	var sc := Scales.new()
	sc.configure({"left": "blue"})
	_check(e, sc._is_left(Magnetism.Pole.BLUE) != sc._is_left(Magnetism.Pole.RED), "обе чаши весов на одной стороне")
	sc.free()


## Механики: предсказание опасности совпадает с фактом, модель бота видит порталы/зоны/ворота.
func _test_mechanics(e: Array[String]) -> void:
	# Перегрузка стены: опасна только своя полоса и только во включённой фазе
	var wp := WallPanel.new()
	wp.configure({"side": "L", "length": 400, "off": 1.0, "warn": 0.5, "on": 1.0})
	wp.position = Vector2(0, -1000)
	add_child(wp)
	_check(e, not wp.danger_at(Vector2(64, -1000), 0.2), "панель опасна в выключенной фазе")
	_check(e, wp.danger_at(Vector2(64, -1000), 1.7), "панель не опасна во включённой фазе")
	_check(e, not wp.danger_at(Vector2(656, -1000), 1.7), "панель задевает чужую полосу")
	wp.queue_free()
	# Ритм-ворота: никогда не закрыты обе створки
	var mg := MechGate.new()
	mg.configure({"period": 2.6, "closed": 1.0, "warn": 0.5})
	var both := false
	for i in 260:
		if mg.door_state(0, i * 0.01) == 2 and mg.door_state(1, i * 0.01) == 2:
			both = true
	_check(e, not both, "ритм-ворота закрывают обе створки сразу")
	mg.free()
	# Маятник: груз доходит до обеих полос
	var pd := Pendulum.new()
	pd.configure({"length": 420, "amp": 50, "period": 2.6})
	pd.position = Vector2(360, -2000)
	add_child(pd)
	var xs := []
	for i in 26:
		xs.append(pd.bob_pos(i * 0.1).x)
	_check(e, xs.min() < 110.0 and xs.max() > 610.0, "маятник не доходит до полос: %s..%s" % [xs.min(), xs.max()])
	pd.queue_free()
	# Модель бота: портал переносит, ворота чужого цвета — удар, зона невесомости ослабляет магнит
	var pt := QuantumPortal.new()
	pt.configure({"exit_world": [656, -3600]})
	pt.position = Vector2(64, -3000)
	add_child(pt)
	var st := {"pos": Vector2(64, -3000), "side": 0.0, "pole": Magnetism.Pole.BLUE, "invert": false, "magnet": 1.0,
		"force": 0.0, "fwd_mult": 1.0, "hit": false, "used": {}}
	pt.sim_step(st, 0.0)
	_check(e, (st["pos"] as Vector2).distance_to(Vector2(656, -3604)) < 1.0, "модель бота не видит портал")
	pt.queue_free()
	var pg := PolarityGate.new()
	pg.configure({"pole": "red"})
	pg.position = Vector2(360, -4000)
	add_child(pg)
	st["pos"] = Vector2(64, -4000)
	st["pole"] = Magnetism.Pole.BLUE
	pg.sim_step(st, 0.0)
	_check(e, st["hit"], "модель бота: ворота чужого цвета не опасны")
	pg.queue_free()
	var gz := GravityZone.new()
	gz.configure({"mode": "zero", "length": 500, "magnet": 0.3})
	gz.position = Vector2(360, -5000)
	add_child(gz)
	st["pos"] = Vector2(360, -5200)
	st["magnet"] = 1.0
	gz.sim_step(st, 0.0)
	_check(e, is_equal_approx(float(st["magnet"]), 0.3), "модель бота: невесомость не ослабляет магнит")
	gz.queue_free()
	# Комбо поп-арта: пороги мира до x10
	var c := ComboManager.new()
	c.tiers = WorldConfig.for_style("popart").combo_tiers
	for i in 40:
		c.add("coin")
	_check(e, c.mult == 10, "комбо поп-арта x%d вместо x10 на 40" % c.mult)
	c.free()
	# События: старые имена работают, а в узорах ударов нет случайности
	_check(e, EventManager.canonical("energy_storm") == "electric_storm", "старое имя energy_storm не принято")
	var src := FileAccess.get_file_as_string("res://scripts/core/EventManager.gd")
	_check(e, not ("randf" in src or "randi" in src), "в мировых событиях есть случайность")
	await get_tree().process_frame


func _test_unlock(e: Array[String]) -> void:
	_fresh_save()
	_check(e, GameManager.is_unlocked("scifi", 0), "первый уровень закрыт")
	_check(e, not GameManager.is_unlocked("scifi", 1), "второй уровень открыт без прохождения первого")
	# Новая игра: мир 2 закрыт, а пока OPEN_ALL_WORLDS — открыты все миры (только первый уровень)
	for st in TrackStyles.all():
		_check(e, GameManager.is_world_unlocked(st.id) == (GameManager.OPEN_ALL_WORLDS or st.id == "classic"),
				"мир %s: открыт=%s" % [st.id, GameManager.is_world_unlocked(st.id)])
		_check(e, GameManager.is_unlocked(st.id, 0) and not GameManager.is_unlocked(st.id, 1),
				"мир %s: на новой игре должен быть открыт только первый уровень" % st.id)
	_check(e, not RunModes.daily_unlocked(), "задание дня открыто без пройденных уровней")
	SaveManager.commit_run("unlock-1", GameManager.level_info("scifi", 0)["id"], {"stars": 1, "coins": 0})
	_check(e, GameManager.is_unlocked("scifi", 1), "второй уровень не открылся после первого")
	_check(e, RunModes.daily_unlocked(), "задание дня не открылось после первого уровня Sci-Fi")
	for w in ["classic", "scifi", "popart", "artdeco", "brick"]:
		_check(e, GameManager.levels_of(w).size() == 12, "в мире %s не 12 уровней" % w)
	_check(e, GameManager.style_stars("scifi") == Vector2i(1, GameManager.levels_of("scifi").size() * 3), "звёзды трассы посчитаны неверно")



# --- v8: режимы ------------------------------------------------------------------------

func _test_endless(e: Array[String]) -> void:
	for st in TrackStyles.all():
		var pool := RunModes.block_pool(st.id)
		var tiers := {}
		var rests := 0
		for p in pool:
			tiers[int(p["tier"])] = true
			rests += int(bool(p["rest"]))
		_check(e, pool.size() >= 8 and tiers.size() == 3 and rests > 0, "%s: мало блоков для бесконечного забега (%d)" % [st.id, pool.size()])
		# Первые блоки — только простые, каждый 4-й — передышка
		var gen := RunModes.EndlessGen.new(st.id, 42)
		var seq: Array = []
		for i in 16:
			seq.append(gen.next())
		for i in 4:
			var ok := false
			for p in pool:
				if str(p["entry"]["block"]) == str(seq[i]["block"]) and int(p["tier"]) == 0:
					ok = true
			_check(e, ok, "%s: блок %d (%s) слишком сложный для начала" % [st.id, i, seq[i]["block"]])
		_check(e, str(seq[3]["block"]) in RunModes.REST_BLOCKS and str(seq[7]["block"]) in RunModes.REST_BLOCKS,
				"%s: нет передышек каждые 4 блока" % st.id)
		for i in range(1, seq.size()):
			_check(e, seq[i]["block"] != seq[i - 1]["block"], "%s: блок повторился подряд" % st.id)
	_check(e, RunModes.endless_speed(0) < RunModes.endless_speed(20000.0) and RunModes.endless_speed(1e7) == RunModes.ENDLESS_SPEED_MAX,
			"скорость не растёт или не ограничена")
	# Сборка без финиша, достройка и уборка пройденного
	TrackStyles.set_current("classic")
	var lv := LevelLoader.new()
	var cm := CollectibleManager.new()
	add_child(cm)
	lv.collectibles = cm
	add_child(lv)
	var gen2 := RunModes.EndlessGen.new("classic", 7)
	var ok2 := lv.load_data(RunModes.endless_level("classic", gen2, 3))
	_check(e, ok2 and lv.finish == null and lv.length > 3000.0, "уровень бесконечного забега не собрался или с финишем")
	var len0 := lv.length
	var n_before := lv.get_child_count()
	lv.append_blocks([gen2.next(), gen2.next()])
	_check(e, lv.length > len0 and lv.get_child_count() > n_before, "append_blocks не достроил трассу")
	await get_tree().process_frame
	var n_mid := lv.get_child_count()
	var pruned := lv.prune_behind(len0)
	await get_tree().process_frame
	_check(e, pruned > 0 and lv.get_child_count() < n_mid, "prune_behind не убрал пройденные блоки")
	var items0 := cm.item_count()
	cm.prune_behind(-len0 + 200.0)
	_check(e, cm.item_count() < items0, "предметы позади не убраны")
	lv.queue_free()
	cm.queue_free()
	await get_tree().process_frame
	# Награда: монеты сохраняются, рекорд, один раз на жетон
	_fresh_save()
	var res := {"coins": 30, "score": 900, "meters": 250, "max_combo": 10}
	_check(e, SaveManager.commit_endless("tok-e", "classic", res), "commit_endless не принял забег")
	_check(e, not SaveManager.commit_endless("tok-e", "classic", res.duplicate()), "бесконечный забег начислен дважды")
	_check(e, SaveManager.endless_best("classic") == 250 and SaveManager.coins() == 30 + 250 / RunModes.METERS_PER_COIN,
			"рекорд или монеты бесконечного забега неверны: %d / %d" % [SaveManager.endless_best("classic"), SaveManager.coins()])
	var res2 := {"coins": 0, "score": 10, "meters": 300}
	SaveManager.commit_endless("tok-e2", "classic", res2)
	_check(e, bool(res2["record"]) and SaveManager.endless_best("classic") == 300, "новый рекорд не засчитан")


func _test_daily(e: Array[String]) -> void:
	_fresh_save()
	RunModes.qa_date = "2026-11-25"
	var a := RunModes.daily_info()
	SaveManager.data["daily"] = {}
	var b := RunModes.daily_info()
	_check(e, a["style"] == b["style"] and a["goal"] == b["goal"], "задание дня не повторяется в тот же день")
	_check(e, GameManager.is_world_unlocked(str(a["style"])), "задание дня в закрытом мире")
	var lvl := RunModes.daily_level(a)
	_check(e, LevelLoader.validate(lvl).is_empty() and lvl["blocks"].size() >= 8, "трасса дня некорректна")
	var lvl2 := RunModes.daily_level(a)
	_check(e, JSON.stringify(lvl) == JSON.stringify(lvl2), "трасса дня разная при повторе")
	var goals := {}
	for i in 40:
		RunModes.qa_date = "2026-12-%02d" % (i % 28 + 1) if i < 28 else "2027-01-%02d" % (i - 27)
		SaveManager.data["daily"] = {}
		goals[RunModes.daily_info()["goal"]] = true
	_check(e, goals.size() >= 4, "цели дня почти не меняются: %s" % [goals.keys()])
	# Награда один раз, серия дней
	RunModes.qa_date = "2026-11-25"
	SaveManager.data["daily"] = {}
	var info := RunModes.daily_info()
	info["goal"] = "combo"
	info["value"] = 10
	var coins0 := SaveManager.coins()
	var r1 := {"coins": 5, "score": 100, "max_combo": 12}
	SaveManager.commit_daily("tok-d1", r1, RunModes.goal_met(info, r1))
	_check(e, int(r1["daily_reward"]) == RunModes.DAILY_REWARD and SaveManager.coins() >= coins0 + 5 + RunModes.DAILY_REWARD,
			"награда дня не начислена: %s, монет %d → %d" % [r1.get("daily_reward"), coins0, SaveManager.coins()])
	var r2 := {"coins": 5, "score": 100, "max_combo": 12}
	SaveManager.commit_daily("tok-d2", r2, true)
	_check(e, int(r2["daily_reward"]) == 0, "награда дня начислена второй раз")
	_check(e, int(SaveManager.data["daily"]["streak"]) == 1, "серия дней не началась")
	# Завтра серия продолжается
	RunModes.qa_date = ""
	SaveManager.data["daily"]["date"] = RunModes.date_key(-1)
	SaveManager.data["daily"]["last_done"] = RunModes.date_key(-1)
	var t := RunModes.daily_info()
	_check(e, int(t["streak"]) == 1 and RunModes.daily_reward(t) == RunModes.DAILY_REWARD + RunModes.DAILY_STREAK_STEP,
			"серия дней не продолжилась")
	RunModes.qa_date = ""


## v9: SvgPen записывает рисунки кода в корректный SVG; без файлов в art/ игра рисует кодом (ArtPack → null).
func _test_art(e: Array[String]) -> void:
	ArtPack.clear_cache()
	# Figma-макет: у classic и artdeco есть свои рисунки в art/ — проверяем мир без них
	TrackStyles.set_current("scifi")
	for kind in ["icons/icon_heart.svg", "items/coin.svg", "items/powerup_magnet.svg", "ui/button_bg.svg", "logo.svg"]:
		_check(e, ArtPack.texture(kind) == null, "без файла в art/ найден рисунок: " + kind)
	TrackStyles.set_current("classic")
	_check(e, ArtPack.texture("icons/icon_heart.svg") != null, "classic: не найдено сердце из Figma (art/classic/icons)")
	ArtPack.disabled = true   # запись рисунков кода в SVG — без своих картинок
	for id in ["classic", "popart"]:
		TrackStyles.set_current(id)
		var st := TrackStyles.current()
		var pen := SvgPen.new()
		pen.begin("test", Rect2(0, 0, 128, 128))
		UIKit.draw_icon(pen, "heart", Rect2(0, 0, 128, 128), Color("ff3b5c"))
		UIKit.draw_icon(pen, "double", Rect2(0, 0, 128, 128), Color("ffe14d"))
		st.set_frame(pen, Transform2D(0.0, Vector2(64, 64)))
		st.draw_ball(pen, 40.0, st.color_blue, "N", 0.5, Transform2D.IDENTITY)
		st.set_frame(pen, Transform2D.IDENTITY)
		pen.draw_style_box(UIKit.panel_style(), Rect2(0, 0, 120, 60))
		pen.end()
		var svg := pen.to_svg(128, 128)
		_check(e, svg.contains("<polygon") and svg.contains("<text") and svg.contains("<circle"), "%s: в SVG нет фигур или текста" % id)
		var xp := XMLParser.new()
		_check(e, xp.open_buffer(svg.to_utf8_buffer()) == OK, "%s: SVG не открывается" % id)
		var n := 0
		var err := OK
		while true:
			err = xp.read()
			if err != OK:
				break
			n += 1
		_check(e, err == ERR_FILE_EOF and n > 10, "%s: SVG испорчен (узлов %d, ошибка %d)" % [id, n, err])
		_check(e, not svg.contains('fill="none" fill="none"'), "%s: повтор атрибута в SVG" % id)
	ArtPack.disabled = false
	TrackStyles.set_current("classic")


## v10: объёмные фигуры (Models3D) собираются, у каждой есть лицевая грань (+Z) — раньше
## самопересечение сдвинутого контура молча оставляло значок без лицевой стороны.
func _test_models(e: Array[String]) -> void:
	var shapes := {
		"t_cross": Models3D.cross_outline(0.17, 0.058),
		"t_shield": Models3D.shield_outline(0.15),
		"t_magnet": Models3D.horseshoe_outline(0.165, 0.075, 0.05),
		"t_chevron": Models3D.chevron_outline(0.15, 0.075, 0.07),
		"t_tip": Models3D.rounded_rect(0.045, 0.033, 0.01),
		"t_star": Models3D.star_outline(5, 0.082, 0.036),
	}
	for k in shapes:
		var m := Models3D.extrude(k, shapes[k], 0.07, 0.02)
		var arr := m.surface_get_arrays(0)
		var normals: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var front := 0
		for n in normals:
			if n.z > 0.99:
				front += 1
		_check(e, front >= 3, "у фигуры %s нет лицевой грани" % k)
	for m in [Models3D.coin_mesh(), Models3D.gem_mesh(0.21, 0.11, 0.27), Models3D.ring_mesh("t_ring", 0.18, 0.13, 0.07, 0.02)]:
		_check(e, m.get_surface_count() == 1 and m.surface_get_array_len(0) > 60, "3D-модель пустая")


# --- 2.0: качество и пул эффектов ---------------------------------------------------------

func _test_quality(errors: Array[String]) -> void:
	var keys := ["name", "density", "msaa", "shadows", "glow", "fx", "hq"]
	var prev_cost := INF
	for i in Stage3D.LEVELS.size():
		var lv: Dictionary = Stage3D.LEVELS[i]
		for k in keys:
			_check(errors, lv.has(k), "ступень %d без ключа %s" % [i, k])
		# Каждая следующая ступень не тяжелее предыдущей
		var cost := float(lv["density"]) * float(lv["density"]) * (1.0 + int(lv["msaa"]) * 0.15) \
				* (1.3 if lv["shadows"] else 1.0) * (1.25 if lv["glow"] else 1.0) / (2.0 if lv.has("dpr_cap") else 1.0)
		_check(errors, cost <= prev_cost + 0.001, "ступень %d тяжелее предыдущей" % i)
		prev_cost = cost
	for q in ["high", "medium", "low"]:
		var li: int = Stage3D.PRESET_LEVEL[q]
		_check(errors, Stage3D.LEVELS[li]["name"] == q, "ручной режим %s указывает на ступень %d" % [q, li])
	var lo: int = Stage3D.default_auto_level()
	_check(errors, lo >= 0 and lo < Stage3D.LEVELS.size(), "стартовая ступень вне таблицы")
	# Перенос старых настроек (quality_v 3 → 4)
	SaveManager.data = SaveManager.defaults()
	SaveManager.data["settings"]["quality_v"] = 3
	SaveManager.data["settings"]["auto_level"] = 6
	SaveManager.save_game()
	SaveManager.load_game()
	_check(errors, int(SaveManager.data["settings"]["auto_level"]) == 5, "старая ступень 6 → %s, ждали 5" % SaveManager.data["settings"]["auto_level"])
	_check(errors, int(SaveManager.data["settings"]["quality_v"]) == 4, "версия настроек качества не 4")
	_fresh_save()


func _test_vfx_pool(errors: Array[String]) -> void:
	var root := Node3D.new()
	add_child(root)
	Vfx.preview_root = root
	Vfx.preview_theme = Theme3D.new(TrackStyles.current())
	for i in 60:
		Vfx.burst(Vector3.ZERO, Color.WHITE, 10, 2.0, 0.05, 0.06)
		Vfx.shock(Vector3.ZERO, Color.WHITE, 1.0, 0.05)
	var pool := root.get_node_or_null("VfxPool") as VfxPool
	_check(errors, pool != null, "пул не создан")
	if pool:
		_check(errors, pool.active_count() <= 28, "живых эффектов %d > лимита" % pool.active_count())
		_check(errors, pool.created <= 30, "создано узлов %d — пул не переиспользует" % pool.created)
		for i in 10:
			await get_tree().process_frame
		await get_tree().create_timer(0.3).timeout
		_check(errors, pool.active_count() == 0, "эффекты не вернулись в пул: %d" % pool.active_count())
		var before := pool.created
		Vfx.burst(Vector3.ZERO, Color.WHITE, 10, 2.0, 0.05, 0.06)
		_check(errors, pool.created == before, "после возврата снова создан новый узел")
	Vfx.preview_root = null
	Vfx.preview_theme = null
	root.queue_free()


func _test_tap_buffer(errors: Array[String]) -> void:
	var ball := (load("res://scenes/player/Player.tscn") as PackedScene).instantiate() as MagnetBall
	add_child(ball)
	ball.forward_speed = 0.0
	var p0 := ball.pole
	_check(errors, ball.switch_polarity(), "первое касание не сработало")
	ball.switch_polarity()   # через 0 мс — раньше терялось
	_check(errors, ball.switch_count == 1, "второе касание выполнилось сразу, а должно после защиты")
	for i in 12:
		await get_tree().physics_frame
	_check(errors, ball.switch_count == 2, "второе касание потерялось (переключений %d)" % ball.switch_count)
	_check(errors, ball.pole == p0, "полярность после двух касаний не вернулась")
	# Касание, «опоздавшее» больше чем на буфер, не выполняется само через секунду
	ball.switch_polarity()
	ball.switch_polarity()
	for i in 60:
		await get_tree().physics_frame
	_check(errors, ball.switch_count == 4, "буфер касаний: ожидали 4 переключения, а %d" % ball.switch_count)
	ball.queue_free()


func _test_mech_intro(errors: Array[String]) -> void:
	_fresh_save()
	_check(errors, MechanicIntro.wanted("flip"), "новая механика не предлагается к обучению")
	_check(errors, not MechanicIntro.wanted("unknown_kind"), "обучение для неизвестной механики")
	MechanicIntro.mark_seen("flip")
	MechanicIntro.mark_seen("flip")
	SaveManager.load_game()
	_check(errors, MechanicIntro.seen("flip"), "увиденная механика не сохранилась")
	_check(errors, (SaveManager.data["mech_seen"] as Array).count("flip") == 1, "механика записана дважды")
	_check(errors, not MechanicIntro.wanted("flip"), "обучение повторяется после сохранения")
	SaveManager.data["tutorial_done"] = true
	MechanicIntro.reset_all()
	SaveManager.load_game()
	_check(errors, MechanicIntro.wanted("flip"), "«Показать обучение снова» не сбросило механики")
	_check(errors, not SaveManager.data.get("tutorial_done", true), "«Показать обучение снова» не вернуло обучение первой трассы")
	for k in MechanicIntro.KINDS:
		_check(errors, Loc.has("MECH_" + k), "нет названия для " + k)
	Engine.time_scale = 1.0


# --- Языки, документы, согласия -------------------------------------------------------

func _test_languages(e: Array[String]) -> void:
	var codes: Array = Loc.languages().map(func(l: Dictionary) -> String: return l["code"])
	_check(e, codes == ["en", "ru", "es", "kk", "de", "fr", "pt", "tr", "ja", "ko", "zh_CN", "ar"], "список языков: %s" % [codes])
	for pair in [["ru_RU", "ru"], ["kk-KZ", "kk"], ["pt_BR", "pt"], ["zh_Hans_CN", "zh_CN"], ["zh-CN", "zh_CN"], ["zh_TW", "en"],
			["ar_EG", "ar"], ["de_AT", "de"], ["it_IT", "en"], ["uk_UA", "en"], ["C", "en"], ["", "en"]]:
		_check(e, Loc.match_locale(pair[0]) == pair[1], "язык устройства %s → %s, а нужен %s" % [pair[0], Loc.match_locale(pair[0]), pair[1]])
	# все ключи переведены и отличаются от имени ключа, включая составные
	var keys: Array[String] = []
	for k in MechanicIntro.KINDS:
		keys.append("MECH_" + k)
	for k in PowerUpManager.KINDS:
		keys.append_array(["PU_" + k, "PUTIP_" + k])
	for k in EventManager.TYPES:
		keys.append("EVENT_" + k)
	for a in Achievements.all():
		keys.append_array(["ACH_" + str(a["id"]), "ACH_combo_D" if a["stat"] == "best_combo" else "ACH_%s_D" % a["id"]])
	for s in Skins.all():
		keys.append("SKIN_" + str(s["id"]))
	for sid in GameManager.levels:
		keys.append_array(["WORLD_" + str(sid), "WORLD_%s_SUB" % sid])
		for l in GameManager.levels[sid]:
			keys.append("LEVEL_" + str(l["id"]))
	for d in Legal.documents():
		keys.append("LEGAL_DOC_" + str(d["id"]).to_upper())
	for f in Legal.config()["fields"]:
		keys.append("LEGAL_FIELD_" + str(f))
	var was := Loc.setting()
	for code: String in codes:
		Loc.set_language(code)
		_check(e, Loc.lang() == code and TranslationServer.get_locale() == code, "язык %s не включился" % code)
		for k in keys:
			_check(e, Loc.has(k), "%s: нет перевода %s" % [code, k])
		SaveManager.load_game()
		_check(e, Loc.setting() == code and Loc.lang() == code, "язык %s не сохранился" % code)
	_check(e, Loc.is_rtl(), "арабский должен идти справа налево")
	_check(e, Loc.num("a +50 b 3 / 12, 7") == "a \u2066+50\u2069 b \u20663 / 12\u2069, 7", "числа в арабском: " + Loc.num("a +50 b 3 / 12, 7").c_escape())
	Loc.set_language("tr")
	_check(e, Loc.upper("ışik") == "IŞİK", "турецкие прописные: " + Loc.upper("ışik"))
	Loc.set_language("auto")
	_check(e, Loc.lang() == Loc.device_language(), "«Автоматически» не вернуло язык устройства")
	SaveManager.set_setting("language", "xx")
	SaveManager.load_game()
	_check(e, Loc.setting() == "auto" and Loc.has("SET_TITLE"), "неизвестный язык в сохранении ломает тексты")
	Loc.set_language(was)


## Нет «квадратиков»: у шрифта каждого мира (с запасными) есть все символы текстов и документов.
func _test_glyphs(e: Array[String]) -> void:
	var was := Loc.setting()
	for l in Loc.languages():
		var code: String = l["code"]
		Loc.set_language(code)
		var text: String = l["name"]
		for f in ["ui", "gameplay", "content"]:
			var tr := load("res://locale/%s.%s.translation" % [f, code]) as Translation
			text += "".join(tr.get_translated_message_list())
		for d in Legal.documents():
			for p in Legal.paragraphs(d["id"], code):
				text += p["text"]
		var chars := {}
		for c in text:
			chars[c] = true
		for st in TrackStyles.all():
			var fonts: Array[Font] = [st.font(800)]
			fonts.append_array(st.font(800).fallbacks)
			var miss := ""
			for c: String in chars:
				var u := c.unicode_at(0)
				if u <= 32 or u in [0x200B, 0x200C, 0x200D, 0x200E, 0x200F, 0x2060, 0xA0, 0x202F, 0xFEFF]:
					continue
				if not fonts.any(func(f: Font) -> bool: return f.has_char(u)):
					miss += c
			_check(e, miss == "", "%s, мир %s: в шрифте нет символов «%s»" % [code, st.id, miss])
	Loc.set_language(was)


func _test_legal_docs(e: Array[String]) -> void:
	for d in Legal.documents():
		for l in Loc.languages():
			var ps := Legal.paragraphs(d["id"], l["code"])
			_check(e, ps.size() > 5 and ps[0]["kind"] == "h1", "документ %s/%s пуст" % [l["code"], d["id"]])
			for p in ps:
				_check(e, not (p["text"] as String).contains("{{"), "%s/%s: поле не подставлено: %s" % [l["code"], d["id"], p["text"]])
	if Legal.blanks().size() > 0:
		_check(e, not Legal.is_final(), "документы с пустыми полями не могут действовать")
		_check(e, Legal.pending().is_empty(), "черновик не должен требовать согласия")
	_check(e, Engine.get_license_text().length() > 500 and FileAccess.file_exists("res://assets/fonts/NotoSansJP_OFL.txt"), "нет текстов лицензий")


func _test_consents(e: Array[String]) -> void:
	var real := Legal.config().duplicate(true)
	var cfg := Legal.config()
	SaveManager.data["legal"] = {}
	Legal.accept_pending()
	_check(e, (SaveManager.data["legal"] as Dictionary).is_empty() or Legal.is_final(), "для черновика записано согласие")
	# действующие документы (пробные значения, только в этой проверке)
	cfg["status"] = "final"
	cfg["effective_date"] = "2000-01-01"
	for k in cfg["fields"]:
		cfg["fields"][k] = "TEST"
	cfg["optional_consents"] = ["analytics", "ads"]
	_check(e, Legal.pending() == (["terms", "eula"] as Array[String]), "ждут принятия: %s" % [Legal.pending()])
	Legal.accept_pending()
	_check(e, Legal.pending().is_empty() and Legal.acceptance("terms").get("version", "") == "1.0", "принятие не записано")
	_check(e, Legal.acceptance("privacy").is_empty(), "политика — для ознакомления, согласие на неё не пишется")
	_check(e, not Legal.consent("analytics") and not Legal.consent("ads"), "необязательные согласия должны быть выключены")
	Legal.set_consent("analytics", true)
	_check(e, Legal.consent("analytics") and not Legal.consent("ads"), "согласия должны меняться по отдельности")
	SaveManager.load_game()
	_check(e, Legal.pending().is_empty() and Legal.consent("analytics"), "согласия не сохранились")
	Legal.document("terms")["version"] = "1.1"
	_check(e, Legal.pending().is_empty(), "мелкая правка не должна спрашивать заново")
	Legal.document("terms")["version"] = "2.0"
	_check(e, Legal.pending() == (["terms"] as Array[String]), "существенное изменение должно спросить заново")
	Legal.set_consent("analytics", false)
	_check(e, not Legal.consent("analytics"), "согласие нельзя отозвать")
	Legal._cfg = real
	SaveManager.data["legal"] = {}
	SaveManager.data["consents"] = {}


func _test_wipe(e: Array[String]) -> void:
	SaveManager.data["coins"] = 777
	SaveManager.data["levels"] = {"classic_01": {"stars": 3}}
	SaveManager.data["welcome_done"] = true
	Loc.set_language("de")
	SaveManager.save_game()
	SaveManager.save_game()
	SaveManager.wipe()
	for f in [SaveManager.FILE, SaveManager.BAK, SaveManager.TMP]:
		_check(e, not FileAccess.file_exists(SaveManager.DIR + f), "после удаления остался " + f)
	SaveManager.load_game()
	_check(e, int(SaveManager.data["coins"]) == 0 and (SaveManager.data["levels"] as Dictionary).is_empty(), "прогресс не стёрт")
	_check(e, Loc.setting() == "auto" and SaveManager.is_new_player(), "настройки не сброшены")


func _test_atlases(e: Array[String]) -> void:
	var worlds := preload("res://art/flux/worlds.png")
	_check(e, worlds.get_size() == Vector2(1024, 1536), "Изменилась сетка панорам")
	for key in UIKit.ICONS + ["gem", "bonus_health", "star_empty", "heart_empty"]:
		var icon := UIKit.glyph(key)
		_check(e, icon != null, "Нет значка " + key)
		if icon:
			var bounds := Rect2(Vector2.ZERO, icon.atlas.get_size())
			_check(e, bounds.encloses(icon.region) and icon.region.has_area(), "Область " + key)
	for style in TrackStyles.all():
		var width := style.font(900).get_string_size(style.title, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x
		_check(e, width <= 345, "Ширина заголовка " + style.id)


func _test_sound_switches(e: Array[String]) -> void:
	var settings: Dictionary = SaveManager.data["settings"]
	var was := settings.duplicate(true)
	var on := func() -> Array: return [AudioManager.is_on(AudioManager.SOUND_BUSES), AudioManager.is_on(AudioManager.MUSIC_BUSES)]
	# старое сохранение: тихая музыка, звуки игры и кнопок выключены
	settings.erase("sound_switches")
	settings.merge({"master_volume": 0.3, "music_volume": 0.1, "ambient_volume": 0.0, "sfx_volume": 0.0, "ui_volume": 0.0}, true)
	AudioManager._drop_sliders()
	_check(e, on.call() == [false, true], "перенос громкости: %s" % [on.call()])
	_check(e, is_equal_approx(AudioManager.get_volume("Master"), 1.0) and is_equal_approx(AudioManager.get_volume("Music"), 0.8), "громкость не вернулась к обычной")
	# общая громкость была на нуле — тишина остаётся
	settings.erase("sound_switches")
	settings["master_volume"] = 0.0
	AudioManager._drop_sliders()
	_check(e, on.call() == [false, false], "выключенный звук включился сам")
	# окно: нажатие меняет обе шины и сохраняется
	var p := SettingsPanel.new()
	add_child(p)
	var press := func(id: String) -> void: (p.find_child("Volume_" + id, true, false) as Button).pressed.emit()
	press.call("sound_3")
	_check(e, on.call() == [true, false] and is_equal_approx(AudioManager.get_volume("SFX"), 1.0), "«Звуки» не включились")
	var last := 0.0
	for i in range(1, AudioManager.STEPS.size()):
		press.call("music_%d" % i)
		var now := AudioManager.get_volume("Music")
		_check(e, now > last and AudioManager.step_of(AudioManager.MUSIC_BUSES) == i, "ступень музыки %d не выбралась" % i)
		last = now
	_check(e, is_equal_approx(last, AudioManager.VOLUMES["Music"]), "верхняя ступень — не обычная громкость")
	press.call("sound_1")
	press.call("music_0")
	AudioManager._drop_sliders()
	_check(e, on.call() == [true, false] and AudioManager.step_of(AudioManager.SOUND_BUSES) == 1, "выбор не сохранился")
	_check(e, float(SaveManager.get_setting("ui_volume", 0.0)) > 0.0, "громкость кнопок не сохранилась")
	p._set_quality("low")
	_check(e, SaveManager.get_setting("quality", "") == "low", "качество не сохранилось")
	(p.find_child("Close", true, false) as Button).pressed.emit()
	_check(e, p.is_queued_for_deletion(), "крестик не закрыл окно")
	SaveManager.data["settings"] = was
	for bus in AudioManager.VOLUMES:
		AudioManager.set_volume(bus, float(was.get(AudioManager.SETTING_KEYS[bus], AudioManager.VOLUMES[bus])), false)


func _test_camera(e: Array[String]) -> void:
	SaveManager.set_setting("reduce_motion", false)
	var st := Stage3D.new()
	add_child(st)
	var ball := (load("res://scenes/player/Player.tscn") as PackedScene).instantiate() as MagnetBall
	add_child(ball)
	ball.set_physics_process(false)
	ball.teleport(Vector2(360, 0))
	st.player = ball
	var cam2 := GameCamera.new()
	add_child(cam2)
	st.cam2d = cam2
	var h := float(get_viewport().get_visible_rect().size.y)
	for speed: float in [300.0, 350.0, 395.0]:
		for calm: bool in [false, true]:
			for event_on: bool in [false, true]:
				Stage3D.reduce_motion = calm
				st.set_event(event_on)
				st.set_combo(1.0)
				ball.forward_speed = speed
				for x: float in [70.0, 360.0, 650.0]:
					ball.teleport(Vector2(x, 0))
					ball.velocity = Vector2(1400.0, -speed)
					for i in 180:
						st._process(1.0 / 60.0)
					var what := "скорость %d, x %d, событие %s, спокойно %s" % [speed, x, event_on, calm]
					var y := st.screen_pos(ball.global_position).y / h
					_check(e, y > 0.55 and y < 0.86, "%s: шар на %.2f высоты экрана" % [what, y])
					# препятствие видно не позже чем за 1,5 с, и с бонусом скорости тоже
					var far := st.screen_pos(ball.global_position + Vector2(0, -speed * 1.45 * 1.5)).y / h
					_check(e, far > 0.0, "%s: за 1,5 с до встречи препятствие вне экрана (%.2f)" % [what, far])
					var tilt := absf(rad_to_deg(asin(clampf(st.camera.global_basis.x.y, -1.0, 1.0))))
					_check(e, tilt <= (0.01 if calm else Stage3D.TILT_MAX + 0.01), "%s: наклон %.2f°" % [what, tilt])
					_check(e, not calm or is_equal_approx(st.camera.fov, st.base_fov), "%s: обзор меняется при «Меньше движения»" % what)
	# толчки: выключены настройкой, частые слабее первого, всегда в пределах
	Stage3D.reduce_motion = true
	cam2.shake(1.0)
	cam2.push(Vector2.RIGHT)
	st.zoom_punch(6.0)
	_check(e, cam2._shake == 0.0 and cam2._push_v == Vector2.ZERO and st._fov_kick == 0.0, "«Меньше движения» не убрало толчки")
	Stage3D.reduce_motion = false
	cam2.push(Vector2.RIGHT)
	var first := cam2._push_v.x
	cam2.push(Vector2.RIGHT)
	_check(e, first > 0.0 and cam2._push_v.x - first < first * 0.6, "второй удар подряд толкает не слабее первого")
	var peak := 0.0
	for i in 120:
		cam2.push(Vector2.RIGHT, 3.0)
		cam2._physics_process(1.0 / 60.0)
		peak = maxf(peak, absf(cam2.offset.x))
	_check(e, peak <= GameCamera.PUSH_MAX + 0.01, "толчок камеры %.0f px" % peak)
	# портал: камера доезжает за четверть секунды, а не перескакивает
	ball.velocity = Vector2.ZERO
	ball.teleport(Vector2(360, 0))
	for i in 180:
		st._process(1.0 / 60.0)
	var before := st._follow.y
	ball.teleport(Vector2(360, -700))
	st._process(1.0 / 60.0)
	_check(e, st._follow.y - before < 3.0, "после портала камера перескочила на %.1f" % (st._follow.y - before))
	for i in 16:
		st._process(1.0 / 60.0)
	_check(e, absf(st._follow.y - before - 7.0) < 0.05, "камера не догнала шар после портала")
	SaveManager.set_setting("reduce_motion", true)
	var st2 := Stage3D.new()
	add_child(st2)
	_check(e, Stage3D.reduce_motion, "«Меньше движения» не загрузилось из сохранения")
	SaveManager.set_setting("reduce_motion", false)
	Stage3D.reduce_motion = false
	for n: Node in [st2, st, cam2, ball]:
		n.queue_free()
	await get_tree().process_frame


func _test_sound_ranks(e: Array[String]) -> void:
	for n: String in AudioManager.DANGER_SOUNDS + AudioManager.DECOR_SOUNDS + EventManager.SOUNDS.values() + ["ev_end", "mech_tick", "mech_crane"]:
		_check(e, AudioManager.has_sfx(n), "нет звука %s" % n)
	for t in EventManager.TYPES:
		_check(e, EventManager.SOUNDS.has(t), "у события %s нет своего звука" % t)
	# все плееры заняты: предупреждение вытесняет фон, потом действие; действие не трогает предупреждения
	var ranks: Array[int] = AudioManager._ranks.duplicate()
	for p in AudioManager._pool:
		p.stream = AudioManager._sfx["run_wind"]
		p.volume_db = -80.0
		p.play()
	AudioManager._ranks.fill(2)
	_check(e, AudioManager.pick_slot(1) == -1 and AudioManager.pick_slot(0) == -1, "предупреждение можно оборвать")
	_check(e, AudioManager.pick_slot(2) >= 0, "новое предупреждение не прозвучит")
	AudioManager._ranks[5] = 1
	AudioManager._ranks[9] = 0
	_check(e, AudioManager.pick_slot(2) == 9 and AudioManager.pick_slot(1) == 9, "первым должен уступить фон")
	AudioManager._ranks[9] = 2
	_check(e, AudioManager.pick_slot(2) == 5 and AudioManager.pick_slot(0) == -1, "фон оборвал звук действия")
	AudioManager._ranks.assign(ranks)
	for p in AudioManager._pool:
		p.stop()


func _test_world_sounds(e: Array[String]) -> void:
	for id: String in TrackStyles.IDS:
		_check(e, AudioManager.has_sfx("far_" + id) and AudioManager.has_sfx("world_" + id), "у мира %s нет своего голоса" % id)
		var len0 := (load("res://assets/audio/music/music_%s.ogg" % id) as AudioStream).get_length()
		for layer: String in ["drive", "peak"]:
			var path := "res://assets/audio/music/%s_%s.ogg" % [layer, id]
			_check(e, ResourceLoader.exists(path) and absf((load(path) as AudioStream).get_length() - len0) < 0.001, "слой %s мира %s разойдётся с музыкой" % [layer, id])
	AudioManager._far.stop()
	AudioManager._far_t = 0.0
	AudioManager._warned_ms = Time.get_ticks_msec()
	AudioManager.world_life(0.1)
	_check(e, not AudioManager._far.playing, "далёкий звук начался во время предупреждения")
	AudioManager._warned_ms = -100000
	AudioManager.world_life(0.1)
	_check(e, AudioManager._far.playing and AudioManager._far_t > 5.0, "далёкий звук не прозвучал")
	AudioManager._last_played.erase("warn_mine")
	AudioManager.play("warn_mine", -60.0)
	for i in 90:
		AudioManager._process(1.0 / 60.0)
	_check(e, not AudioManager._far.playing, "далёкий звук не уступил предупреждению")


## Появление мира показываем один раз и только тем, кто в нём ещё не играл.
func _test_arrival(e: Array[String]) -> void:
	var data: Dictionary = SaveManager.data.duplicate(true)
	SaveManager.data = SaveManager.defaults()
	_check(e, WorldArrival.wanted("scifi"), "новый мир не показывается")
	WorldArrival.mark("scifi")
	_check(e, not WorldArrival.wanted("scifi") and WorldArrival.wanted("brick"), "появление мира повторяется")
	SaveManager.data["levels"][GameManager.levels_of("brick")[0]["id"]] = {"completed": true}
	SaveManager.data["endless"]["popart"] = {"best_m": 10}
	_check(e, not WorldArrival.wanted("brick") and not WorldArrival.wanted("popart"), "старому сохранению показывают знакомый мир")
	_check(e, WorldArrival.DURATION <= 1.5, "сцена длиннее полутора секунд")
	SaveManager.data = data
	SaveManager.save_game()


## Уровни 5–12: ни один блок не повторяется внутри уровня, а финалы в мире разные.
func _test_level_variety(e: Array[String]) -> void:
	for style: String in TrackStyles.IDS:
		var gates := 0
		for i in GameManager.level_count(style):
			var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/" + str(GameManager.level_info(style, i)["file"])))
			var names: Array = (d["blocks"] as Array).map(func(b: Dictionary) -> String: return str(b["block"]))
			if i >= 4:
				for n: String in names:
					_check(e, names.count(n) == 1, "%s %d: блок %s стоит дважды" % [style, i + 1, n])
				gates += int(names.back() == "orb_gate")
		_check(e, gates <= 4, "%s: %d из 8 уровней кончаются одинаково" % [style, gates])


func _test_results(e: Array[String]) -> void:
	var reasons := {"platform_hit": true, "wall_hit": true}
	for dir: String in ["res://scripts/obstacles/", "res://scripts/level/"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd"):
				for part in FileAccess.get_file_as_string(dir + f).split("reason = \"").slice(1):
					reasons[part.get_slice("\"", 0)] = true
	for skip: String in ["time", "gravity", "portal", ""]:   # эти зоны шар не ранят
		reasons.erase(skip)
	_check(e, reasons.size() > 20, "причины поражения не нашлись")
	for r: String in reasons:
		_check(e, GameHUD.tip_text(r) != "", "нет совета для причины %s" % r)
	var hud := GameHUD.new()
	add_child(hud)
	hud.show_game_over("spikes", {"progress": 0.27}, false)
	var left := hud.find_child("Left", true, false) as Label
	_check(e, left != null and left.text == Loc.t("LOSE_LEFT", {"n": 73}), "«осталось» неверно")
	hud.show_game_over("laser", {"progress": 0.999}, false)
	SaveManager.new_achievements = Achievements.all().slice(0, 7)
	hud.show_victory({"stars": 2, "coins": 5, "perfect": false}, true)
	var box := hud._overlay.find_child("Details", true, false) as Control
	var more := hud._overlay.find_child("More", true, false) as Button
	_check(e, box != null and not box.visible, "подробности видны сразу")
	more.pressed.emit()
	_check(e, box.visible and not more.visible, "«Подробнее» не открылось")
	for i in 4:
		await get_tree().process_frame
	var tall := (box.get_parent().get_parent() as Control).get_combined_minimum_size().y
	_check(e, tall <= hud.root.size.y, "с подробностями окно выше экрана: %d" % tall)
	hud.queue_free()
	await get_tree().process_frame


func _test_tablet_fit(e: Array[String]) -> void:
	var w := get_window()
	var was := w.size
	for c in [[Vector2i(1320, 2868), 720], [Vector2i(750, 1334), 720], [Vector2i(2064, 2752), 960], [Vector2i(1668, 2420), 882], [Vector2i(1600, 900), 720]]:
		w.size = c[0]
		GameManager._fit_screen()
		var width := roundi(w.get_visible_rect().size.x)
		_check(e, absi(width - int(c[1])) <= 1, "%s: ширина экрана игры %d, а нужна %d" % [c[0], width, c[1]])
	w.size = was
	GameManager._fit_screen()
