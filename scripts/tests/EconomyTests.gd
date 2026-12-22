class_name EconomyTests
extends RefCounted
## Проверки экономики: каталог, покупки, комплекты, совместимость старых сохранений,
## награды, задания, реклама, покупки за деньги, аналитика. `-- --test --only=economy`.

var host: Node


func _init(h: Node) -> void:
	host = h


func all() -> void:
	await host._run("магазин: каталог, редкости, названия и описания", _catalog)
	await host._run("магазин: покупка, надевание, отказ без монет", _buy)
	await host._run("магазин: комплекты — цена только недостающего", _sets)
	await host._run("сохранения: старое переносится без потерь", _migration)
	await host._run("косметика: эффекты строятся в сцене, правила не меняются", _effects)
	await host._run("подарки по дням: семь дней, серия, награда недели", _calendar)
	await host._run("подарки по дням: перевод часов не даёт лишних наград", _clock)
	await host._run("задания: набор на день и неделю, прогресс, награда один раз", _quests)
	await host._run("задания: замена за монеты, смена дня, сундук недели", _quest_week)
	await host._run("реклама: без сети кнопок нет; награда только после подтверждения", _ads)
	await host._run("реклама: продолжение забега не меняет рекорд", _continue)
	await host._run("покупки: без магазина ничего нет; выдача один раз, ошибки, восстановление", _iap)
	await host._run("аналитика: без согласия пусто; только разрешённые параметры", _analytics)
	await CosmeticsTests.new(host).all()


func _ok(e: Array[String], ok: bool, what: String) -> void:
	host._check(e, ok, what)


func _fresh(coins: int = 0) -> void:
	SaveManager.data = SaveManager.defaults()
	SaveManager.data["coins"] = coins
	SaveManager.save_game()


func _catalog(e: Array[String]) -> void:
	var ids := {}
	for it in Catalog.all():
		var id := str(it["id"])
		_ok(e, not ids.has(id), "повтор id %s" % id)
		ids[id] = true
		_ok(e, it["cat"] in Catalog.CATS, "%s: неизвестная категория" % id)
		_ok(e, str(it.get("rarity", "")) in Catalog.RARITIES, "%s: нет редкости" % id)
		_ok(e, not Catalog.title(it).begins_with("ITEM_") and not Catalog.title(it).begins_with("SKIN_"), "%s: нет названия" % id)
		_ok(e, not preload("res://scripts/ui/SkinShop.gd").describe(it).begins_with("ITEM_"), "%s: нет описания" % id)
		if not Catalog.for_coins(it):
			_ok(e, int(it["price"]) == 0, "%s: наградный предмет с ценой" % id)
	_ok(e, Catalog.sets().size() == 5, "комплектов %d вместо 5" % Catalog.sets().size())
	var worlds := {}
	for s in Catalog.sets():
		worlds[s["world"]] = true
		_ok(e, GameManager.levels.has(s["world"]), "комплект %s: нет мира %s" % [s["id"], s["world"]])
		var cats := {}
		for i in s["items"]:
			_ok(e, not Catalog.item(i).is_empty(), "комплект %s: нет предмета %s" % [s["id"], i])
			cats[Catalog.item(i).get("cat", "")] = true
		_ok(e, cats.size() == 5, "комплект %s: не все категории" % s["id"])
	_ok(e, worlds.size() == 5, "комплекты не на пять миров")


func _buy(e: Array[String]) -> void:
	_fresh(100)
	_ok(e, not SaveManager.buy_item("trail_neon"), "куплено без монет")
	_ok(e, SaveManager.coins() == 100, "монеты изменились при отказе")
	_ok(e, not SaveManager.equip("trail", "trail_neon"), "надет некупленный предмет")
	SaveManager.data["coins"] = 500
	_ok(e, SaveManager.buy_item("trail_neon") and SaveManager.coins() == 150, "покупка следа")
	_ok(e, SaveManager.buy_item("trail_neon") and SaveManager.coins() == 150, "повторная покупка списала монеты")
	_ok(e, SaveManager.equip("trail", "trail_neon") and Cosmetics.equipped("trail") == "trail_neon", "след не надевается")
	_ok(e, not SaveManager.equip("hit", "trail_neon"), "след надет как удар")
	_ok(e, SaveManager.equip("trail", "") and Cosmetics.equipped("trail") == "", "след не снимается")
	SaveManager.data["coins"] = 100000
	for id in ["trail_aurora", "win_fireworks", "trail_comet"]:
		_ok(e, not SaveManager.buy_item(id), "%s продан за монеты" % id)
	for id in ["ex_prism", "ex_nova"]:
		_ok(e, not SaveManager.buy_skin(id, 0) and not SaveManager.owns_skin(id), "%s выдан бесплатно" % id)
	SaveManager.load_game()
	_ok(e, Cosmetics.owns("trail_neon"), "покупка потеряна после перезагрузки")


func _sets(e: Array[String]) -> void:
	_fresh(10000)
	var full := Catalog.set_price("neon")
	var sum := 0
	for i in Catalog.set_by_id("neon")["items"]:
		sum += int(Catalog.item(i)["price"])
	_ok(e, full < sum and full == int(round(sum * 0.8 / 10.0)) * 10, "скидка комплекта: %d из %d" % [full, sum])
	SaveManager.buy_item("trail_neon")
	var rest := Catalog.set_price("neon")
	_ok(e, rest < full, "купленный предмет входит в цену комплекта")
	var before := SaveManager.coins()
	_ok(e, SaveManager.buy_set("neon") and SaveManager.coins() == before - rest, "комплект не купился")
	_ok(e, Catalog.set_owned_count("neon") == 5, "в комплекте не всё выдано")
	_ok(e, not SaveManager.buy_set("neon") and SaveManager.coins() == before - rest, "комплект куплен дважды")
	SaveManager.equip_set("neon")
	_ok(e, Cosmetics.equipped("ball") == "set_neon" and Cosmetics.equipped("win") == "win_neon", "комплект не надевается")
	SaveManager.data["coins"] = 0
	_ok(e, not SaveManager.buy_set("golden") and Catalog.set_owned_count("golden") == 0, "комплект без монет")


func _migration(e: Array[String]) -> void:
	# Сохранение прежней версии: новых полей нет
	var old := SaveManager.defaults()
	for k in ["cosmetics", "clock", "calendar", "quests", "ads", "iap"]:
		old.erase(k)
	old["coins"] = 4321
	old["skins_owned"] = ["default", "fire", "pulsar"]
	old["skin"] = "pulsar"
	old["levels"] = {"classic_01": {"completed": true, "stars": 3, "best_score": 900}}
	old["achievements"] = {"first_win": true}
	old["infinite"] = {"best_m": 1234, "best_score": 5, "coins": 7, "runs": 2, "max_speed": 20.0, "total_m": 2000, "last": []}
	old["settings"]["music_volume"] = 0.3
	SaveManager.data = old
	SaveManager.save_game()
	SaveManager.load_game()
	_ok(e, SaveManager.coins() == 4321, "монеты изменились")
	_ok(e, SaveManager.owns_skin("pulsar") and SaveManager.current_skin() == "pulsar", "скин потерян")
	_ok(e, SaveManager.level_stars("classic_01") == 3, "прогресс потерян")
	_ok(e, SaveManager.data["achievements"].has("first_win"), "достижения потеряны")
	_ok(e, int(SaveManager.infinite()["best_m"]) == 1234, "рекорд потерян")
	_ok(e, is_equal_approx(float(SaveManager.get_setting("music_volume")), 0.3), "настройки потеряны")
	_ok(e, Cosmetics.equipped("trail") == "" and SaveManager.data["cosmetics"]["owned"].is_empty(), "новые поля не по умолчанию")
	_ok(e, SaveManager.buy_item("trail_mint"), "после переноса не покупается")


func _effects(e: Array[String]) -> void:
	var root := Node3D.new()
	host.add_child(root)
	var th := Theme3D.new(TrackStyles.current())
	Vfx.preview_root = root
	Vfx.preview_theme = th
	var ball := BallView3D.new()
	root.add_child(ball)
	ball.setup(th, Skins.by_id("default"))
	for it in Catalog.all():
		var cat := str(it["cat"])
		if cat in ["ball", "frame"]:
			continue
		ball.loadout = {cat: it}
		for i in 8:
			ball.sync(Vector2(360 + i * 12, -i * 30), Vector2.ZERO, 0.05)
		match cat:
			"trail":
				_ok(e, ball.trail_mesh.get_surface_count() == 1, "%s: след не построен" % it["id"])
			"hit":
				ball.on_land(Vector2(1, 0), 0.7)
				ball.on_hit()
			"switch":
				ball.on_switch(Magnetism.Pole.RED)
			"win":
				ball.finish_fx()
	await host.get_tree().create_timer(1.3).timeout
	Vfx.preview_root = null
	Vfx.preview_theme = null
	root.queue_free()


const DAY := 86400
const T0 := 1798000000.0   # произвольный день для проверок


func _calendar(e: Array[String]) -> void:
	_fresh(0)
	for i in 7:
		TimeGuard.qa_now = T0 + i * DAY
		var got := DailyRewards.claim()
		_ok(e, int(got.get("slot", -1)) == i, "день %d: получено %s" % [i + 1, got])
		_ok(e, DailyRewards.claim().is_empty(), "день %d: получено дважды" % (i + 1))
	_ok(e, SaveManager.coins() == 530, "за неделю %d монет вместо 530" % SaveManager.coins())
	_ok(e, Cosmetics.owns(DailyRewards.WEEK_ITEM), "нет предмета за неделю")
	for i in range(7, 14):
		TimeGuard.qa_now = T0 + i * DAY
		DailyRewards.claim()
	_ok(e, SaveManager.coins() == 530 * 2 + DailyRewards.WEEK_EXTRA, "вторая неделя: %d" % SaveManager.coins())
	# Пропуск одного дня: серию можно вернуть за монеты
	TimeGuard.qa_now = T0 + 15 * DAY
	var s := DailyRewards.state()
	_ok(e, s["missed"] and s["restorable"] and int(s["slot"]) == 0, "пропуск не замечен: %s" % s)
	var before := SaveManager.coins()
	_ok(e, DailyRewards.restore() and SaveManager.coins() == before - DailyRewards.RESTORE_PRICE, "серия не восстановилась")
	_ok(e, int(DailyRewards.state()["streak"]) == 14 and not DailyRewards.restore(), "после восстановления серия не та")
	DailyRewards.claim()
	# Пропуск двух дней — только заново
	TimeGuard.qa_now = T0 + 19 * DAY
	s = DailyRewards.state()
	_ok(e, s["missed"] and not s["restorable"], "два пропущенных дня восстановимы")
	_ok(e, int(DailyRewards.claim()["slot"]) == 0 and int(DailyRewards.state()["streak"]) == 1, "серия не началась заново")
	TimeGuard.qa_now = 0.0


func _clock(e: Array[String]) -> void:
	_fresh(0)
	TimeGuard.qa_now = T0
	DailyRewards.claim()
	var date := RunModes.date_key()
	TimeGuard.qa_now = T0 - 3 * DAY
	_ok(e, DailyRewards.claim().is_empty(), "награда после перевода часов назад")
	_ok(e, TimeGuard.rolled_back(), "перевод назад не замечен")
	_ok(e, RunModes.date_key() == date, "задание дня открыло прошлый день")
	TimeGuard.qa_now = T0 + DAY
	_ok(e, not DailyRewards.claim().is_empty(), "настоящий следующий день без награды")
	# Заём вперёд тратит будущие дни
	TimeGuard.qa_now = T0 + 10 * DAY
	_ok(e, not DailyRewards.claim().is_empty(), "день после пропуска")
	var total := SaveManager.coins()
	for i in range(2, 11):
		TimeGuard.qa_now = T0 + i * DAY
		DailyRewards.claim()
	_ok(e, SaveManager.coins() == total, "после возврата часов выдали лишнее")
	# Часы, случайно ушедшие на два года вперёд, не блокируют навсегда
	TimeGuard.qa_now = T0 + 800 * DAY
	DailyRewards.claim()
	total = SaveManager.coins()
	TimeGuard.qa_now = T0 + 11 * DAY
	_ok(e, DailyRewards.claim().is_empty() and SaveManager.coins() == total, "лечение часов дало награду в тот же день")
	TimeGuard.qa_now = T0 + 12 * DAY
	_ok(e, not DailyRewards.claim().is_empty(), "после ошибки на годы награды не вернулись")
	TimeGuard.qa_now = 0.0


func _quests(e: Array[String]) -> void:
	_fresh(0)
	TimeGuard.qa_now = T0
	var q := Quests.state()
	_ok(e, q["daily"].size() == 3 and q["weekly"].size() == 3, "набор заданий: %d и %d" % [q["daily"].size(), q["weekly"].size()])
	_ok(e, Quests.state()["daily"] == q["daily"], "задания меняются в течение дня")
	for period in ["daily", "weekly"]:
		for x in q[period]:
			var i := Quests.info(x["id"])
			_ok(e, not Quests.text(x["id"]).begins_with("QUEST_"), "нет текста %s" % x["id"])
			_ok(e, str(i.get("need", "")) == "", "новичку выдано закрытое задание %s" % x["id"])
	_ok(e, Quests.claim("daily", 0) == 0, "награда за невыполненное")
	# Всё выполняется итогами забегов разных режимов
	for n in 20:
		SaveManager.commit_run("q%d" % n, "test_level", {"coins": 60, "stars": 3, "perfect": true, "near_misses": 4, "max_combo": 70, "score": 10})
		SaveManager.commit_infinite("i%d" % n, {"meters": 1600, "coins": 40, "gates": 6, "score": 1})
	q = Quests.state()
	for period in ["daily", "weekly"]:
		for i in q[period].size():
			_ok(e, Quests.done(q[period][i]), "не выполняется %s" % q[period][i]["id"])
	var before := SaveManager.coins()
	var got := Quests.claim("daily", 0)
	_ok(e, got > 0 and SaveManager.coins() == before + got, "награда не начислена")
	_ok(e, Quests.claim("daily", 0) == 0 and SaveManager.coins() == before + got, "награда дважды")
	SaveManager.load_game()
	_ok(e, Quests.claim("daily", 0) == 0, "после перезагрузки награда повторилась")
	# Каждое задание пула достижимо хотя бы одним событием
	var metrics := ["levels", "perfect", "coins", "infinite_m", "infinite_best", "gates", "endless_m", "near", "combo", "daily_done"]
	for period in ["daily", "weekly"]:
		for x in Quests._pool(period):
			_ok(e, x["metric"] in metrics and int(x["goal"]) > 0 and int(x["reward"]) > 0, "пул: %s" % x["id"])
	TimeGuard.qa_now = 0.0


func _quest_week(e: Array[String]) -> void:
	_fresh(1000)
	TimeGuard.qa_now = T0
	var first: String = Quests.state()["daily"][0]["id"]
	_ok(e, Quests.reroll(0) and SaveManager.coins() == 960, "замена не прошла")
	_ok(e, Quests.state()["daily"][0]["id"] != first, "задание не сменилось")
	_ok(e, Quests.reroll(0) and SaveManager.coins() == 880, "вторая замена")
	_ok(e, not Quests.reroll(0), "третья замена за день")
	# Выполненное, но не забранное, не пропадает при смене дня
	var q := Quests.state()
	q["daily"][1]["progress"] = Quests.info(q["daily"][1]["id"])["goal"]
	var owed := Quests.reward(q["daily"][1]["id"])
	TimeGuard.qa_now = T0 + DAY
	Quests.state()
	_ok(e, SaveManager.coins() == 880 + owed, "невзятая награда пропала: %d" % SaveManager.coins())
	_ok(e, Quests.reroll_price() == Quests.REROLL_PRICES[0], "цена замены не обновилась")
	# Сундук недели
	_ok(e, not Quests.chest_ready() and Quests.open_chest().is_empty(), "сундук открыт без заданий")
	q = Quests.state()
	for i in 3:
		q["weekly"][i]["progress"] = Quests.info(q["weekly"][i]["id"])["goal"]
		Quests.claim("weekly", i)
	_ok(e, str(Quests.open_chest().get("item", "")) == "ex_nova" and SaveManager.owns_skin("ex_nova"), "сундук без предмета")
	_ok(e, Quests.open_chest().is_empty(), "сундук дважды")
	TimeGuard.qa_now = 0.0


## Подставные сеть и магазин — только для проверок, в игре не используются.
class MockAds extends AdProvider:
	var online := true
	var last_token := 0
	func is_supported() -> bool:
		return true
	func is_online() -> bool:
		return online
	func show_ad(_placement: String, token: int) -> void:
		last_token = token


class MockStore extends StoreProvider:
	var bought: Array = []
	var finished: Array = []
	var valid := true
	func is_supported() -> bool:
		return true
	func fetch(ids: Array) -> void:
		products_loaded.emit(ids.map(func(i: String) -> Dictionary: return {"id": i, "price_text": "TEST"}))
	func purchase(id: String) -> void:
		bought.append(id)
	func finish(tx: String) -> void:
		finished.append(tx)
	func verify(_id: String, tx: String) -> bool:
		return valid and tx != ""


class MemorySink extends AnalyticsSink:
	var events: Array = []
	func send(event: Dictionary) -> void:
		events.append(event)


func _ads(e: Array[String]) -> void:
	_fresh(0)
	var got := [0]
	var grant := func() -> void: got[0] += 1
	Ads.set_provider(AdProvider.new())
	_ok(e, not Ads.can_offer("shop_gift") and Ads.offer_button("shop_gift", "x", grant) == null, "без сети есть кнопка")
	Ads.load_ad("shop_gift")
	_ok(e, Ads.state("shop_gift") == Ads.State.UNAVAILABLE and not Ads.show_ad("shop_gift", grant), "показ без сети")
	var net := MockAds.new()
	Ads.set_provider(net)
	net.online = false
	Ads.load_ad("shop_gift")
	_ok(e, Ads.state("shop_gift") == Ads.State.OFFLINE, "нет состояния «нет сети»")
	net.online = true
	Ads.load_ad("shop_gift")
	_ok(e, Ads.state("shop_gift") == Ads.State.LOADING and not Ads.show_ad("shop_gift", grant), "показ во время загрузки")
	net.load_failed.emit("shop_gift", "no fill")
	_ok(e, Ads.state("shop_gift") == Ads.State.ERROR, "нет состояния ошибки")
	Ads.load_ad("shop_gift")
	net.loaded.emit("shop_gift")
	_ok(e, Ads.state("shop_gift") == Ads.State.READY and Ads.show_ad("shop_gift", grant), "готовый ролик не показывается")
	_ok(e, Ads.state("shop_gift") == Ads.State.SHOWING and got[0] == 0, "награда до подтверждения")
	net.closed.emit("shop_gift", net.last_token)
	_ok(e, Ads.state("shop_gift") == Ads.State.DISMISSED and got[0] == 0, "награда за закрытый ролик")
	Ads.load_ad("shop_gift")
	net.loaded.emit("shop_gift")
	Ads.show_ad("shop_gift", grant)
	net.reward_confirmed.emit("shop_gift", net.last_token - 1)
	_ok(e, got[0] == 0, "принято подтверждение чужого показа")
	net.reward_confirmed.emit("shop_gift", net.last_token)
	net.reward_confirmed.emit("shop_gift", net.last_token)
	net.closed.emit("shop_gift", net.last_token)
	_ok(e, got[0] == 1 and Ads.state("shop_gift") == Ads.State.REWARDED, "награда не один раз: %d" % got[0])
	Ads.load_ad("shop_gift")
	net.loaded.emit("shop_gift")
	Ads.show_ad("shop_gift", grant)
	net.show_failed.emit("shop_gift", net.last_token, "broken")
	net.closed.emit("shop_gift", net.last_token)
	_ok(e, got[0] == 1 and Ads.state("shop_gift") == Ads.State.ERROR, "награда за сорванный показ")
	for i in 5:
		Ads.load_ad("shop_gift")
		net.loaded.emit("shop_gift")
		if Ads.show_ad("shop_gift", grant):
			net.reward_confirmed.emit("shop_gift", net.last_token)
			net.closed.emit("shop_gift", net.last_token)
	_ok(e, got[0] == 3 and not Ads.can_offer("shop_gift"), "дневной лимит: %d" % got[0])
	Ads.load_ad("double_coins")
	net.loaded.emit("double_coins")
	Ads.show_ad("double_coins", grant, "run1|double")
	net.reward_confirmed.emit("double_coins", net.last_token)
	net.closed.emit("double_coins", net.last_token)
	_ok(e, not Ads.can_offer("double_coins", "run1|double"), "один забег награждается дважды")
	Ads.set_provider(AdProvider.new())


func _continue(e: Array[String]) -> void:
	_fresh(0)
	SaveManager.commit_infinite("t1", {"meters": 700, "coins": 30, "score": 100})
	var rec: Dictionary = SaveManager.infinite().duplicate(true)
	_ok(e, SaveManager.commit_continue("t1|c", 25), "продолжение не засчитано")
	_ok(e, not SaveManager.commit_continue("t1|c", 25) and SaveManager.coins() == 55, "монеты продолжения дважды: %d" % SaveManager.coins())
	_ok(e, int(SaveManager.infinite()["best_m"]) == int(rec["best_m"]) and int(SaveManager.infinite()["best_score"]) == int(rec["best_score"]) \
			and int(SaveManager.infinite()["total_m"]) == int(rec["total_m"]), "продолжение изменило рекорды")
	var sim := RunSim.new(5)
	for i in 120:
		sim.step(1.0 / 60.0)
	sim._die("crash", {})
	var at := sim.s
	sim.step(1.0 / 60.0)
	_ok(e, not sim.alive and sim.s == at, "после поражения забег идёт")
	sim.revive()
	for i in 60:
		sim.step(1.0 / 60.0)
	_ok(e, sim.alive and sim.s > at and sim.invulnerable(), "после продолжения нет защиты или движения")


func _iap(e: Array[String]) -> void:
	_fresh(0)
	Store.set_provider(StoreProvider.new())
	var coins500 := "com.dezn.magnetix.coins_500"
	var starter := "com.dezn.magnetix.starter_pack"
	var comet := "com.dezn.magnetix.trail_comet"
	_ok(e, not Store.supported() and not Store.buy(coins500) and Store.state(coins500) == Store.State.UNAVAILABLE, "покупка без магазина")
	_ok(e, not Store.restore(), "восстановление без магазина")
	for p in Store.products():
		for i in p["grants"].get("items", []):
			_ok(e, not Catalog.item(str(i)).is_empty(), "%s: нет предмета %s" % [p["id"], i])
		_ok(e, str(p["id"]).begins_with("com.dezn.magnetix.") and p["type"] in ["consumable", "non_consumable"], "товар %s" % p["id"])
	var shop := MockStore.new()
	Store.set_provider(shop)
	var no_ads := "com.dezn.magnetix.remove_ads"
	_ok(e, not Store.products().has(Store.product(no_ads)) and not Store.buy(no_ads), "продаётся «Без рекламы», хотя выключать нечего")
	_ok(e, Store.buy(coins500) and Store.state(coins500) == Store.State.PURCHASING, "покупка не началась")
	_ok(e, SaveManager.coins() == 0, "монеты до ответа магазина")
	_ok(e, not Store.buy(coins500), "двойное нажатие")
	shop.purchase_updated.emit(coins500, "cancelled", "", "")
	_ok(e, SaveManager.coins() == 0 and Store.state(coins500) == Store.State.AVAILABLE, "отмена")
	Store.buy(coins500)
	shop.purchase_updated.emit(coins500, "failed", "", "network")
	_ok(e, Store.state(coins500) == Store.State.ERROR and Store.last_error[coins500] == "network", "ошибка сети")
	Store.buy(coins500)
	shop.valid = false
	shop.purchase_updated.emit(coins500, "purchased", "tx-bad", "")
	_ok(e, SaveManager.coins() == 0 and Store.last_error[coins500] == "verification", "непроверенная покупка выдана")
	shop.valid = true
	Store.buy(coins500)
	shop.purchase_updated.emit(coins500, "deferred", "", "")
	_ok(e, Store.state(coins500) == Store.State.DEFERRED and SaveManager.coins() == 0, "ожидание одобрения")
	shop.purchase_updated.emit(coins500, "purchased", "tx-1", "")
	shop.purchase_updated.emit(coins500, "purchased", "tx-1", "")
	_ok(e, SaveManager.coins() == 500, "одна транзакция начислена не один раз: %d" % SaveManager.coins())
	SaveManager.load_game()
	shop.purchase_updated.emit(coins500, "purchased", "tx-1", "")
	_ok(e, SaveManager.coins() == 500, "после перезапуска начислено повторно")
	Store.buy(starter)
	shop.purchase_updated.emit(starter, "purchased", "tx-2", "")
	_ok(e, SaveManager.coins() == 2000 and SaveManager.owns_skin("set_neon") and Store.state(starter) == Store.State.OWNED, "стартовый набор")
	_ok(e, not Store.buy(starter), "постоянный товар куплен дважды")
	# Восстановление на чистом устройстве: предметы возвращаются, монеты-расходники — нет
	_fresh(0)
	_ok(e, Store.restore(), "восстановление не началось")
	shop.restore_finished.emit([{"id": starter, "transaction_id": "tx-2"}, {"id": comet, "transaction_id": "tx-3"},
			{"id": coins500, "transaction_id": "tx-1"}], "")
	_ok(e, SaveManager.owns_skin("set_neon") and Cosmetics.owns("trail_comet"), "предметы не восстановлены")
	_ok(e, SaveManager.coins() == 0, "восстановление начислило монеты: %d" % SaveManager.coins())
	Store.restore()
	shop.restore_finished.emit([{"id": starter, "transaction_id": "tx-2"}], "")
	_ok(e, SaveManager.coins() == 0, "повторное восстановление начислило монеты")
	Store.set_provider(StoreProvider.new())


func _analytics(e: Array[String]) -> void:
	_fresh(0)
	var want := ["app_open", "session_start", "session_end", "level_start", "level_complete", "level_fail", "run_start",
			"run_end", "coin_earn", "coin_spend", "skin_purchase", "reward_offer", "reward_completed", "purchase_start", "purchase_success"]
	for name in want:
		_ok(e, Analytics.EVENTS.has(name), "нет события " + name)
	var sink := MemorySink.new()
	Analytics.sink = sink
	_ok(e, not Analytics.consent() and not Analytics.track("app_open"), "событие без согласия")
	Legal.set_consent("analytics", true)
	Legal.config()["optional_consents"] = []
	_ok(e, not Analytics.track("app_open"), "согласие учтено, хотя вид не объявлен в legal.json")
	Legal.config()["optional_consents"] = ["analytics"]
	var ver := str(Legal.document("privacy")["version"])
	Legal.document("privacy")["version"] = "99.0"
	_ok(e, not Analytics.consent(), "после смены политики действует старое согласие")
	Legal.document("privacy")["version"] = ver
	_ok(e, Analytics.track("coin_earn", {"source": "level", "amount": 5, "balance": 5, "email": "a@b.c"}), "событие не ушло")
	_ok(e, sink.events.size() == 1 and not sink.events[0]["params"].has("email"), "лишний параметр не вырезан")
	_ok(e, not Analytics.track("made_up"), "принято неизвестное событие")
	SaveManager.data["coins"] = 1000
	sink.events.clear()
	SaveManager.buy_item("trail_mint")
	var names := sink.events.map(func(x: Dictionary) -> String: return x["event"])
	_ok(e, "skin_purchase" in names and "coin_spend" in names, "покупка без событий: %s" % str(names))
	sink.events.clear()
	Legal.set_consent("analytics", false)
	Analytics.track("app_open")
	_ok(e, sink.events.is_empty(), "после отзыва согласия события идут")
	Analytics.sink = null
