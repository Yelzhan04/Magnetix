extends Node
## QA: сквозной путь игрока по настоящим экранам и кнопкам (`-- --qa-journey [--qa-loops=N]`).
## Меню → мир → уровень → пауза (в т. ч. двойные и одновременные нажатия) → финиш → «Дальше»
## (двойное нажатие) → «Заново» (тройное) → смерть → экран поражения → «Заново» → домой → меню,
## затем N кругов «уровень разных миров → меню» для поиска утечек.
## Каждая проверка печатает строку `JOURNEY: CHECK ok|FAIL …`, замеры — `JOURNEY: TIME …`, `JOURNEY: MEM …`.

const GAME_SCRIPT := preload("res://scripts/core/Game.gd")
const WORLDS := ["classic", "scifi", "popart", "artdeco", "brick"]

var _fails := 0
var _checks := 0
var _games := 0      # сколько раз создавалась игровая сцена
var _last_game: Node


func _capture(screen: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot-dir="):
			await _wait(1.2 if screen == "victory" else 0.35)
			await RenderingServer.frame_post_draw
			var path := arg.trim_prefix("--shot-dir=").path_join(screen + ".png")
			_check(get_viewport().get_texture().get_image().save_png(path) == OK, screen)
			return


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_on_node_added)
	_run.call_deferred()


func _on_node_added(n: Node) -> void:
	if n.get_script() == GAME_SCRIPT:
		_games += 1
		_last_game = n


var _log: FileAccess


## Строка отчёта: в консоль и (если задан `--qa-log=файл`) в файл — сразу, без буфера.
func _out(line: String) -> void:
	print(line)
	if _log:
		_log.store_line(line)
		_log.flush()


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
	_out("JOURNEY: CHECK %s %s" % ["ok" if ok else "FAIL", what])


func _ms() -> int:
	return Time.get_ticks_msec()


func _frame() -> void:
	await get_tree().process_frame


## Кадр нарисован (в headless рисования нет — просто следующий кадр).
func _drawn() -> void:
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame
	else:
		await RenderingServer.frame_post_draw


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


## Ждать условия (по настоящему времени), не дольше limit секунд.
func _until(cond: Callable, limit: float) -> bool:
	var t0 := _ms()
	while not cond.call():
		if _ms() - t0 > int(limit * 1000.0):
			return false
		await _frame()
	return true


func _scene_is(path: String) -> bool:
	var s := get_tree().current_scene
	return s != null and s.scene_file_path == path


func _game() -> Node:
	var s := get_tree().current_scene
	return s if s and s.get_script() == GAME_SCRIPT else null


func _playing() -> bool:
	var g = _game()
	return g != null and g._running and not Loading.is_active()


func _mem(tag: String) -> void:
	# Даём движку освободить удалённое (queue_free) — два кадра
	await _frame()
	await _frame()
	_out("JOURNEY: MEM %s static_mb=%.1f objects=%d nodes=%d orphans=%d resources=%d tex_mb=%.1f" % [tag,
			Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
			Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
			Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0])


## Карточки ищем по полям: TrackCard (меню миров) и LevelCard (уровни) — внутренние классы без имени.
func _find(root: Node, kind: String) -> Array[Node]:
	var out: Array[Node] = []
	for n in root.find_children("*", "Button", true, false):
		if kind == "TrackCard" and "lock_hint" in n:
			out.append(n)
		elif kind == "LevelCard" and "best" in n and "num" in n:
			out.append(n)
	return out


func _attach_bot() -> void:
	var g = _game()
	if g == null or is_instance_valid(g._bot):
		return
	var bot := preload("res://scripts/core/AutoPilot.gd").new()
	bot.player = g.player
	bot.obstacles = g.obstacles
	bot.events = g.events
	bot.process_mode = Node.PROCESS_MODE_ALWAYS
	g.add_child(bot)
	g._bot = bot


## Нажать карточку уровня idx на экране выбора уровней; вернуть время до начала игры, мс.
func _press_level(idx: int, double: bool) -> int:
	var cards := _find(get_tree().current_scene, "LevelCard")
	if idx >= cards.size():
		_check(false, "на экране уровней нет карточки %d (всего %d)" % [idx + 1, cards.size()])
		return -1
	var games0 := _games
	var t0 := _ms()
	(cards[idx] as BaseButton).pressed.emit()
	if double:
		await _frame()
		(cards[idx] as BaseButton).pressed.emit()
	var ok := await _until(_playing, 30.0)
	var dt := _ms() - t0
	_check(ok, "уровень запустился с экрана уровней")
	await _wait(0.5)
	_check(_games - games0 == 1, "одна игровая сцена после %s нажатия (создано %d)" % ["двойного" if double else "одного", _games - games0])
	return dt


func _run() -> void:
	var loops := 6
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--qa-log="):
			_log = FileAccess.open(a.trim_prefix("--qa-log="), FileAccess.WRITE)
		if a.begins_with("--qa-loops="):
			loops = int(a.trim_prefix("--qa-loops="))
	SaveManager.data = SaveManager.defaults()
	SaveManager.data["tutorial_done"] = true
	SaveManager.save_game()

	if "--qa-only-loops" in OS.get_cmdline_user_args():
		await _until(func() -> bool: return _scene_is(GameManager.MENU_SCENE), 30.0)
		await _loops(loops)
		return
	# 1. Запуск → главное меню
	_out("JOURNEY: START scene=%s" % (get_tree().current_scene.scene_file_path if get_tree().current_scene else "-"))
	var ok := await _until(func() -> bool: return _scene_is(GameManager.MENU_SCENE), 30.0)
	await _drawn()
	_check(ok, "главное меню открылось")
	_out("JOURNEY: TIME boot_to_menu_ms=%d" % _ms())
	await _mem("menu_start")

	# 2. Меню → экран уровней мира
	var cards := _find(get_tree().current_scene, "TrackCard")
	_check(cards.size() == 5, "в меню 5 миров (найдено %d)" % cards.size())
	# Язык: меню перестраивается сразу, выбор языка остаётся открытым; документ открывается и закрывается
	var lang0 := Loc.setting()
	get_tree().current_scene.add_child(SettingsPanel.new())
	(get_tree().current_scene.find_children("*", "SettingsPanel", true, false)[0] as SettingsPanel).open_language()
	Loc.set_language("ja")
	await _wait(1.0)
	var langs := get_tree().current_scene.find_children("*", "LanguagePanel", true, false)
	_check(langs.size() == 1, "после смены языка в меню открыт выбор языка (панелей %d)" % langs.size())
	Loc.set_language("ar")
	await _wait(1.0)
	_check(get_tree().current_scene.find_children("*", "SettingsPanel", true, false).size() == 1, "вторая смена языка подряд: одно окно настроек")
	var doc := LegalCenter.open(get_tree().current_scene, "credits")
	await _frame()
	for b in doc.find_children("License*", "Button", true, false):
		(b as Button).pressed.emit()
	await _frame()
	_check(doc.find_children("*", "Label", true, false).size() > 60, "тексты лицензий раскрываются")
	doc.close()
	Loc.set_language(lang0)
	await _wait(1.0)
	for p in get_tree().current_scene.find_children("*", "SettingsPanel", true, false):
		p.queue_free()
	cards = _find(get_tree().current_scene, "TrackCard")
	_check(cards.size() == 5, "после смены языка в меню 5 миров")
	var t0 := _ms()
	(cards[0] as BaseButton).pressed.emit()
	await _frame()
	(cards[0] as BaseButton).pressed.emit()   # двойное нажатие
	ok = await _until(func() -> bool: return _scene_is(GameManager.LEVELS_SCENE), 10.0)
	await _drawn()
	_check(ok, "экран уровней открылся")
	_out("JOURNEY: TIME menu_to_levels_ms=%d" % (_ms() - t0))
	await _wait(1.2)   # карточки проявляются

	# 3. Уровень 1 (двойное нажатие на карточки 1 и 2 — должен открыться только один уровень)
	var dt := await _press_level(0, true)
	_out("JOURNEY: TIME level_load_ms=%d level=%s" % [dt, GameManager.current_level_id])
	_check(GameManager.current_level_id == "classic_01", "открыт первый уровень (%s)" % GameManager.current_level_id)
	_attach_bot()
	await _wait(2.0)
	var g = _game()

	# 4. Пауза: шар стоит, время не идёт; двойная пауза и двойное «продолжить» не ломают состояние
	g.hud.pause_requested.emit()
	g.player.switch_polarity()          # касание в тот же кадр, что и пауза
	g.hud.pause_requested.emit()
	await _frame()
	_check(get_tree().paused, "игра на паузе")
	var p0: Vector2 = g.player.global_position
	var t_game: float = g._time
	await _wait(0.6)
	_check(g.player.global_position == p0 and is_equal_approx(g._time, t_game), "на паузе шар и время стоят")
	await _capture("pause")
	# Язык на паузе: игра та же, окно паузы и выбор языка перестроены
	var had_lang := Loc.setting()
	g.hud._overlay.add_child(SettingsPanel.new())
	Loc.set_language("ko")
	await _wait(0.5)
	_check(get_tree().paused and _game() == g and g.hud.is_overlay_open(), "смена языка на паузе не прерывает игру")
	_check(g.hud._overlay.find_children("*", "LanguagePanel", true, false).size() == 1, "на паузе остался открыт выбор языка")
	Loc.set_language(had_lang)
	await _wait(0.5)
	g.hud.resume_requested.emit()
	g.hud.resume_requested.emit()
	await _frame()
	_check(not get_tree().paused, "после «Продолжить» игра идёт")
	for i in 8:   # быстрые пауза/продолжить
		g.hud.pause_requested.emit()
		await _frame()
		g.hud.resume_requested.emit()
		await _frame()
	_check(not get_tree().paused and g._running, "после 8 быстрых пауз игра идёт")
	_check(Engine.time_scale > 0.2, "скорость времени не застряла (%.2f)" % Engine.time_scale)
	# Потеря фокуса окна/вкладки — автоматическая пауза
	g._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frame()
	_check(get_tree().paused or g._autoplay, "потеря фокуса ставит паузу")
	if get_tree().paused:
		g.hud.resume_requested.emit()
		await _frame()

	# 5. Финиш уровня
	ok = await _until(func() -> bool: return g._ended, 120.0)
	_check(ok and g.player.health.hp > 0, "бот прошёл уровень 1")
	await _wait(1.8)
	_check(bool(SaveManager.level_record("classic_01").get("completed", false)), "прогресс уровня 1 сохранён")
	_check(GameManager.is_unlocked("classic", 1), "уровень 2 открылся")
	_check(g.hud._overlay != null and is_instance_valid(g.hud._overlay), "экран победы показан")
	await _capture("victory")

	# 6. «Дальше» двойным нажатием → уровень 2
	var games0 := _games
	var gid: int = g.get_instance_id()
	t0 = _ms()
	g.hud.next_requested.emit()
	g.hud.next_requested.emit()
	ok = await _until(func() -> bool: return _playing() and _game().get_instance_id() != gid, 30.0)
	_out("JOURNEY: TIME next_level_ms=%d level=%s" % [_ms() - t0, GameManager.current_level_id])
	await _wait(0.6)
	_check(ok and GameManager.current_level_id == "classic_02", "«Дальше» открыл уровень 2 (%s)" % GameManager.current_level_id)
	_check(_games - games0 == 1, "«Дальше» дважды → одна сцена (создано %d)" % (_games - games0))
	_attach_bot()
	await _wait(2.0)

	# 7. Пауза → «Заново» тройным нажатием
	g = _game()
	g.hud.pause_requested.emit()
	await _frame()
	games0 = _games
	gid = g.get_instance_id()
	t0 = _ms()
	g.hud.restart_requested.emit()
	g.hud.restart_requested.emit()
	g.hud.restart_requested.emit()
	ok = await _until(func() -> bool: return _playing() and _game().get_instance_id() != gid, 30.0)
	_out("JOURNEY: TIME restart_ms=%d" % (_ms() - t0))
	await _wait(0.6)
	_check(ok and _games - games0 == 1, "«Заново» трижды → одна перезагрузка (создано %d)" % (_games - games0))
	_check(not get_tree().paused, "после перезапуска игра не на паузе")
	_check(Engine.time_scale == 1.0, "после перезапуска скорость времени 1 (%.2f)" % Engine.time_scale)

	# 8. Смерть: касание в момент смерти, пауза на экране смерти, «Заново»
	g = _game()
	await _wait(1.0)
	g.player.switch_polarity()
	g.player.die("QA")
	g.player.switch_polarity()
	g.hud.pause_requested.emit()   # пауза во время анимации смерти не должна ничего ломать
	await _wait(2.0)
	_check(not get_tree().paused, "пауза во время смерти не включается")
	_check(g.hud._overlay != null and is_instance_valid(g.hud._overlay), "экран поражения показан")
	await _capture("defeat")
	_check(is_equal_approx(Engine.time_scale, 1.0), "после смерти скорость времени 1 (%.2f)" % Engine.time_scale)
	games0 = _games
	gid = g.get_instance_id()
	t0 = _ms()
	g.hud.restart_requested.emit()
	g.hud.home_requested.emit()     # «Заново» и «Домой» одновременно — выполнится одно
	ok = await _until(func() -> bool: return (_playing() and _game().get_instance_id() != gid) or _scene_is(GameManager.LEVELS_SCENE), 30.0)
	await _wait(1.0)
	_check(ok and _games - games0 <= 1, "«Заново»+«Домой» одновременно → один переход")
	_out("JOURNEY: TIME after_death_ms=%d" % (_ms() - t0))

	# 9. Домой → экран уровней → главное меню
	g = _game()
	if g:
		g.hud.pause_requested.emit()
		await _frame()
		g.hud.home_requested.emit()
		g.hud.home_requested.emit()
	ok = await _until(func() -> bool: return _scene_is(GameManager.LEVELS_SCENE), 15.0)
	_check(ok, "«Домой» ведёт на экран уровней")
	await _wait(0.8)
	_check(not get_tree().paused and Engine.time_scale == 1.0, "на экране уровней нет паузы и замедления")
	(get_tree().current_scene as Node).call("_back")
	ok = await _until(func() -> bool: return _scene_is(GameManager.MENU_SCENE), 15.0)
	_check(ok, "назад → главное меню")
	await _wait(0.5)
	await _mem("menu_after_journey")
	await _infinite()
	await _loops(loops)


## INFINITE RUN с главного меню: экран запуска → забег → пауза → гибель → рестарт → меню.
func _infinite() -> void:
	var unlocked := JSON.stringify(SaveManager.data["levels"])
	var card := get_tree().current_scene.find_child("RunCard", true, false) as Button
	_check(card != null, "в главном меню есть кнопка INFINITE RUN")
	if card == null:
		return
	var t0 := _ms()
	card.pressed.emit()
	card.pressed.emit()
	var ok := await _until(func() -> bool: return get_tree().current_scene is RunGame and not Loading.is_active(), 30.0)
	_check(ok, "INFINITE RUN открылся")
	_out("JOURNEY: TIME infinite_open_ms=%d" % (_ms() - t0))
	if not ok:
		return
	var g := get_tree().current_scene as RunGame
	await _wait(1.5)
	_check(g.mode == RunGame.Mode.MENU and int(SaveManager.infinite()["runs"]) == 0, "показан экран запуска, забег не начат")
	var coins := SaveManager.coins()
	g.start()
	g.bot = RunBot.new(g.sim)
	await _wait(5.0)
	_check(g.sim.alive and g.sim.distance() > 20.0, "забег идёт (%d м)" % int(g.sim.distance()))
	g.pause()
	g.pause()
	var at := g.sim.distance()
	await _wait(0.5)
	_check(get_tree().paused and g.sim.distance() == at, "пауза останавливает забег")
	var lang := Loc.setting()
	Loc.set_language("ar")
	await _wait(0.5)
	_check(get_tree().paused and g.hud.is_open(), "смена языка на паузе не прерывает забег")
	Loc.set_language(lang)
	g.resume()
	g.resume()
	await _wait(2.5)
	_check(not get_tree().paused and g.sim.distance() > at, "после паузы забег продолжается")
	g.sim._die("crash", {})
	ok = await _until(func() -> bool: return g.mode == RunGame.Mode.OVER, 6.0)
	_check(ok and int(SaveManager.infinite()["runs"]) == 1, "после гибели забег засчитан один раз")
	_check(SaveManager.coins() == coins + g.sim.coins, "монеты забега в кошельке")
	_check(is_equal_approx(Engine.time_scale, 1.0), "после гибели скорость времени 1")
	g.start()
	await _wait(0.5)
	_check(g.sim.alive and g.mode == RunGame.Mode.PLAY and not g.hud.is_open(), "мгновенный рестарт")
	g.pause()
	g.leave()
	g.leave()
	ok = await _until(func() -> bool: return _scene_is(GameManager.MENU_SCENE), 15.0)
	_check(ok and not get_tree().paused, "выход из забега → главное меню")
	_check(unlocked == JSON.stringify(SaveManager.data["levels"]), "прогресс уровней не изменился")
	await _wait(0.5)
	await _mem("menu_after_infinite")


func _loops(loops: int) -> void:
	var t0 := 0
	var ok := false
	# 10. Длинная сессия: уровни разных миров подряд, каждый раз — в меню.
	# `--qa-same` — один и тот же уровень (рост памяти здесь = утечка, а не кэш нового мира).
	var same := "--qa-same" in OS.get_cmdline_user_args()
	for i in loops:
		var w: String = "classic" if same else WORLDS[i % WORLDS.size()]
		t0 = _ms()
		GameManager.play_level(w, 0 if same else (i * 5) % 12)
		ok = await _until(_playing, 30.0)
		_out("JOURNEY: TIME loop_level_ms=%d world=%s level=%s" % [_ms() - t0, w, GameManager.current_level_id])
		_check(ok, "круг %d: уровень %s запустился" % [i + 1, GameManager.current_level_id])
		_attach_bot()
		await _wait(4.0)
		GameManager.go_to_menu()
		await _until(func() -> bool: return _scene_is(GameManager.MENU_SCENE), 15.0)
		await _wait(0.5)
		await _mem("menu_loop_%d" % (i + 1))
	if "--qa-clear" in OS.get_cmdline_user_args():   # диагностика: что держит память между мирами
		ArtPack._cache.clear()
		ArtPack._sb_cache.clear()
		await _mem("cleared_artpack")
		Theme3D._sign_cache.clear()
		await _mem("cleared_signs")
		Models3D._cache.clear()
		VfxPool._mats.clear()
		CollectibleManager._flat_mats.clear()
		await _mem("cleared_models")
		for st in TrackStyles.all():
			var f := load(st.font_path) as FontFile
			if f:
				f.clear_cache()
		(load("res://assets/fonts/RussoOne-Regular.ttf") as FontFile).clear_cache()
		await _wait(0.5)
		await _mem("cleared_fonts")
	_out("JOURNEY: DONE checks=%d fails=%d" % [_checks, _fails])
	GameManager.quit(0 if _fails == 0 else 1)
