class_name CosmeticsTests
extends RefCounted
## Проверки большой косметики: состав каталога, прежние id и цены, пределы эффектов, коллекции,
## подборка и фильтры, профиль, испытание недели. Входят в `-- --test --only=economy`.

## Каталог до расширения: эти id лежат в сохранениях игроков, цены менять нельзя.
const OLD := {"default": 0, "plasma": 150, "fire": 200, "ice": 200, "toxic": 250, "galaxy": 350, "electric": 350, "golden": 500,
	"blackhole": 600, "quantum": 700, "cyber": 800, "rainbow": 900, "diamond": 1000, "pulsar": 1200, "set_neon": 500, "set_quantum": 800,
	"set_comic": 500, "set_golden": 1200, "set_factory": 700, "ex_prism": 0, "ex_nova": 0, "trail_neon": 350, "hit_neon": 200,
	"switch_neon": 300, "win_neon": 600, "trail_quantum": 450, "hit_quantum": 300, "switch_quantum": 600, "win_quantum": 700,
	"trail_comic": 250, "hit_comic": 350, "switch_comic": 350, "win_comic": 450, "trail_golden": 700, "hit_golden": 600,
	"switch_golden": 650, "win_golden": 1100, "trail_factory": 400, "hit_factory": 220, "switch_factory": 320, "win_factory": 600,
	"trail_mint": 150, "hit_sparks": 150, "switch_pulse": 180, "win_confetti": 250, "trail_aurora": 0, "win_fireworks": 0,
	"trail_comet": 0, "frame_neon": 200, "frame_gold": 450, "frame_holo": 800}
const NEW_COUNT := {"ball": 30, "trail": 25, "switch": 20, "hit": 20, "win": 20, "aura": 15, "pet": 10, "frame": 10}
const BASE := {"common": 200, "rare": 450, "epic": 900, "legendary": 2000, "mythic": 4500}
const WEIGHT := {"ball": 1.2, "trail": 1.1, "win": 1.0, "aura": 1.15, "pet": 1.3, "switch": 0.95, "hit": 0.85, "frame": 0.7}

var host: Node


func _init(h: Node) -> void:
	host = h


func all() -> void:
	await host._run("косметика 150: состав, прежние id и цены, цена по формуле", _content)
	await host._run("косметика 150: ни один предмет не перекрашенная копия", _unique)
	await host._run("косметика 150: эффекты и модели в своих пределах", _limits)
	await host._run("косметика 150: всё покупается, надевается и переживает перезапуск", _every)
	await host._run("коллекции: прогресс, награды один раз, главный шар", _collections)
	await host._run("магазин: подборка недели, фильтры, новинки", _shelf)
	await host._run("профиль: опыт и счётчики из сохранения", _profile)
	await host._run("испытание недели: одна трасса, рекорд отдельно, без повторов", _weekly)


func _ok(e: Array[String], ok: bool, what: String) -> void:
	host._check(e, ok, what)


func _fresh(coins: int = 0) -> void:
	SaveManager.data = SaveManager.defaults()
	SaveManager.data["coins"] = coins
	SaveManager.save_game()


func _new_items() -> Array:
	return Catalog.all().filter(func(it: Dictionary) -> bool: return it.has("added") and Catalog.for_coins(it))


func _content(e: Array[String]) -> void:
	for id in OLD:
		_ok(e, int(Catalog.item(id).get("price", -1)) == OLD[id], "%s: пропал или сменил цену" % id)
	var by_cat := {}
	var by_world := {}
	for it in _new_items():
		by_cat[it["cat"]] = int(by_cat.get(it["cat"], 0)) + 1
		by_world[it["world"]] = int(by_world.get(it["world"], 0)) + 1
		_ok(e, not OLD.has(it["id"]), "%s: новый предмет занял прежний id" % it["id"])
		_ok(e, it["world"] in Catalog.WORLDS, "%s: неизвестный мир" % it["id"])
		var want := float(BASE[it["rarity"]]) * float(WEIGHT[it["cat"]])
		_ok(e, absf(int(it["price"]) - want) <= maxf(10.0, want * 0.04), "%s: цена %d не по формуле (%d)" % [it["id"], it["price"], want])
	_ok(e, by_cat == NEW_COUNT, "новых по категориям: %s" % by_cat)
	for w in Catalog.WORLDS:
		_ok(e, int(by_world.get(w, 0)) >= 15, "мир %s: новых %d" % [w, by_world.get(w, 0)])
	# Веб-шаблон без WebP: сжатие Lossy оставило бы карточки пустыми
	var imp := ConfigFile.new()
	_ok(e, imp.load("res://art/shop/thumbs.png.import") == OK and int(imp.get_value("params", "compress/mode", -1)) == 0, "карточки магазина: нужен импорт Lossless")
	# Имя у каждого своё на каждом языке
	var lang := Loc.setting()
	for info in Loc.languages():
		var l := str(info["code"])
		Loc.set_language(l)
		var names := {}
		for it in Catalog.all():
			var n := str(it["cat"]) + Catalog.title(it)
			_ok(e, not names.has(n), "%s: %s и %s называются одинаково «%s»" % [l, it["id"], names.get(n, ""), Catalog.title(it)])
			names[n] = it["id"]
	Loc.set_language(lang)


## Рисунок без цветов, цены и имени: у двух предметов он совпадать не должен.
func _unique(e: Array[String]) -> void:
	var seen := {}
	for it in Catalog.all():
		if not it.has("added"):
			continue
		var sig := [it["cat"]]
		for k in ["look", "shape", "parts", "rib", "len", "spr", "model", "fx"]:
			sig.append(it.get(k))
		for st: Dictionary in it.get("steps", []):
			sig.append([st["p"], st.get("s", ""), st.get("key", st.get("text", "")), st.get("r", 0), st.get("t", 0), st.get("n", 0)])
		var key := str(sig)
		_ok(e, not seen.has(key), "%s повторяет %s" % [it["id"], seen.get(key, "")])
		seen[key] = it["id"]


func _limits(e: Array[String]) -> void:
	for it in Catalog.all():
		var cat := str(it["cat"])
		if it.has("steps"):
			var lim: Array = FxRecipe.LIMITS[cat]
			for st: Dictionary in it["steps"]:
				_ok(e, st["p"] in FxRecipe.KINDS, "%s: неизвестный шаг %s" % [it["id"], st["p"]])
				if st["p"] != "flash":   # вспышка — свет, у неё нет краёв
					_ok(e, float(st.get("r", 1.0)) <= lim[0] + 0.001, "%s: радиус %s" % [it["id"], st.get("r")])
				_ok(e, float(st.get("t", 0.0)) + float(st.get("life", 0.4)) <= lim[1] + 0.35, "%s: длится дольше предела" % it["id"])
				if st.has("s"):
					_ok(e, st["s"] in FxShapes.names(), "%s: нет фигуры %s" % [it["id"], st["s"]])
		if cat in ["aura", "pet"]:
			var rig := CosmeticRig.make(it)
			_ok(e, rig != null, "%s: нет модели" % it["id"])
			if rig == null:
				continue
			host.add_child(rig)
			for i in 6:
				rig.tick(0.1, Color("3d9bff"), Vector3.UP)
			var reach := 0.0
			var tris := 0
			var meshes := 0
			for n in rig.find_children("*", "MeshInstance3D", true, false):
				var mi: MeshInstance3D = n
				if mi.mesh == null:
					continue
				meshes += 1
				for s in mi.mesh.get_surface_count():
					var arr := mi.mesh.surface_get_arrays(s)
					var xf := rig.global_transform.affine_inverse() * mi.global_transform
					for v: Vector3 in arr[Mesh.ARRAY_VERTEX]:
						reach = maxf(reach, (xf * v).length())
					tris += (arr[Mesh.ARRAY_INDEX].size() if arr[Mesh.ARRAY_INDEX] != null else arr[Mesh.ARRAY_VERTEX].size()) / 3
			var top := CosmeticRig.LIMIT if cat == "aura" else CosmeticRig.PET_SPOT.length() + 1.4
			_ok(e, reach <= top * CosmeticRig.R, "%s: выходит на %.2f радиуса" % [it["id"], reach / CosmeticRig.R])
			_ok(e, tris <= 9000 and meshes <= 16, "%s: %d треугольников, %d узлов" % [it["id"], tris, meshes])
			rig.queue_free()


func _every(e: Array[String]) -> void:
	_fresh(0)
	var spent := 0
	for it in Catalog.all():
		if Catalog.for_coins(it) and int(it["price"]) > 0:
			spent += int(it["price"])
	SaveManager.data["coins"] = spent
	for it in Catalog.all():
		if not Catalog.for_coins(it) or int(it["price"]) == 0:
			continue
		var id := str(it["id"])
		var before := SaveManager.coins()
		_ok(e, SaveManager.buy_item(id) and SaveManager.coins() == before - int(it["price"]), "%s: покупка" % id)
		SaveManager.buy_item(id)
		_ok(e, SaveManager.coins() == before - int(it["price"]), "%s: списано дважды" % id)
		_ok(e, SaveManager.equip(it["cat"], id) and Cosmetics.equipped(it["cat"]) == id, "%s: не надевается" % id)
	_ok(e, SaveManager.coins() == 0, "после покупки всего осталось %d" % SaveManager.coins())
	var worn := {}
	for c in Catalog.CATS:
		worn[c] = Cosmetics.equipped(c)
	SaveManager.load_game()
	for c in Catalog.CATS:
		_ok(e, Cosmetics.equipped(c) == worn[c], "%s: выбор потерян" % c)
		if c != "ball":
			_ok(e, SaveManager.equip(c, "") and Cosmetics.equipped(c) == "", "%s: не снимается" % c)
	for it in _new_items():
		_ok(e, Cosmetics.owns(str(it["id"])), "%s: покупка потеряна" % it["id"])


func _collections(e: Array[String]) -> void:
	_fresh(500000)
	var rewards := {}
	for c in Collections.all():
		var id := str(c["id"])
		var list := Collections.items(id)
		_ok(e, list.size() >= 20, "%s: предметов %d" % [id, list.size()])
		var ball := Catalog.item(c["reward"])
		_ok(e, Catalog.source(ball) == "collection" and int(ball["price"]) == 0, "%s: награда продаётся" % id)
		_ok(e, not SaveManager.buy_item(c["reward"]) and not Cosmetics.owns(c["reward"]), "%s: награда куплена" % id)
		rewards[c["reward"]] = true
		var half := ceili(list.size() * 0.5)
		for i in half - 1:
			SaveManager.buy_item(list[i]["id"])
		_ok(e, Collections.state(id, "half") == "none" and Collections.claim_half(id) == 0, "%s: половина раньше времени" % id)
		SaveManager.buy_item(list[half - 1]["id"])
		var before := SaveManager.coins()
		_ok(e, Collections.claim_half(id) == int(c["half"]) and SaveManager.coins() == before + int(c["half"]), "%s: монеты за половину" % id)
		_ok(e, Collections.claim_half(id) == 0 and Collections.claim_full(id) == "", "%s: лишняя награда" % id)
		for it in list:
			SaveManager.buy_item(it["id"])
		_ok(e, Collections.progress(id)["percent"] == 100, "%s: не 100%%" % id)
		_ok(e, Collections.master_state() == ("ready" if rewards.size() == 5 else "none"), "главный шар после %d" % rewards.size())
		_ok(e, Collections.claim_full(id) == c["reward"] and Cosmetics.owns(c["reward"]), "%s: шар не выдан" % id)
		SaveManager.load_game()
		_ok(e, Collections.claim_full(id) == "" and Collections.claim_half(id) == 0, "%s: повтор после перезапуска" % id)
	_ok(e, rewards.size() == 5, "у коллекций общие награды")
	_ok(e, Collections.claim_master() == Catalog.master and Cosmetics.owns(Catalog.master), "главный шар не выдан")
	_ok(e, Collections.claim_master() == "" and not Collections.any_ready(), "главный шар выдан дважды")


func _shelf(e: Array[String]) -> void:
	_fresh(300)
	for w in range(2900, 2960):
		var now := Catalog.featured(w)
		_ok(e, now == Catalog.featured(w) and now.size() == Catalog.CATS.size() + 1, "неделя %d: подборка из %d" % [w, now.size()])
		_ok(e, now.any(func(it: Dictionary) -> bool: return it["rarity"] == "mythic"), "неделя %d: нет мифического" % w)
		_ok(e, now.all(func(it: Dictionary) -> bool: return Catalog.for_coins(it)), "неделя %d: предмет не продаётся" % w)
		_ok(e, now != Catalog.featured(w + 1), "неделя %d: подборка не сменилась" % w)
	var f := ShopFilter.empty()
	_ok(e, ShopFilter.apply(Catalog.all(), f).size() == Catalog.all().size(), "пустой фильтр что-то прячет")
	f["rarity"] = ["mythic"]
	f["world"] = ["scifi"]
	var got := ShopFilter.apply(Catalog.all(), f)
	_ok(e, not got.is_empty() and got.all(func(it: Dictionary) -> bool: return it["rarity"] == "mythic" and it["world"] == "scifi"), "фильтр редкости и мира")
	f = ShopFilter.empty()
	f["own"] = "afford"
	got = ShopFilter.apply(Catalog.all(), f)
	_ok(e, not got.is_empty() and got.all(func(it: Dictionary) -> bool: return int(it["price"]) <= 300), "фильтр «хватает монет»")
	for s in ShopFilter.SORTS:
		f = ShopFilter.empty()
		f["sort"] = s
		got = ShopFilter.apply(Catalog.all(), f)
		if s in ["cheap", "pricey"]:
			for i in got.size() - 1:
				var d := int(got[i + 1]["price"]) - int(got[i]["price"])
				_ok(e, d >= 0 if s == "cheap" else d <= 0, "порядок %s" % s)
	var it := Catalog.item("trail_matrix")
	_ok(e, Catalog.is_new(it), "новинка не отмечена")
	SaveManager.mark_seen("trail_matrix")
	SaveManager.load_game()
	_ok(e, not Catalog.is_new(it), "отметка новинки не снята")
	_ok(e, not Catalog.is_new(Catalog.item("trail_neon")), "прежний предмет помечен новинкой")


func _profile(e: Array[String]) -> void:
	_fresh(0)
	_ok(e, PlayerProfile.level()["level"] == 1, "новичок не первого уровня")
	var x := PlayerProfile.xp()
	SaveManager.data["levels"] = {"classic_01": {"completed": true, "stars": 3}}
	_ok(e, PlayerProfile.xp() == x + 220, "опыт за уровень: %d" % (PlayerProfile.xp() - x))
	_ok(e, PlayerProfile.level()["level"] == 2 and PlayerProfile.world("classic")["stars"] == 3, "второй уровень")
	SaveManager.earn(120, "level")
	SaveManager.data["coins"] = 1000
	SaveManager.buy_item("trail_mint")
	_ok(e, int(SaveManager.data["stats"]["coins_earned"]) == 120, "покупка меняет счётчик собранного")
	# Прежнее сохранение без счётчика: кошелёк и цены купленного
	var old := SaveManager.data.duplicate(true)
	old["stats"].erase("coins_earned")
	SaveManager.data = old
	SaveManager.save_game()
	SaveManager.load_game()
	_ok(e, int(SaveManager.data["stats"]["coins_earned"]) == 1000, "счётчик старого сохранения: %s" % SaveManager.data["stats"]["coins_earned"])


func _weekly(e: Array[String]) -> void:
	_fresh(0)
	TimeGuard.qa_now = 1798000000.0
	var w := WeeklyRun.week()
	_ok(e, WeeklyRun.rules(w) == WeeklyRun.rules(w) and WeeklyRun.rules(w)["seed"] != WeeklyRun.rules(w + 1)["seed"], "зерно недели")
	var a := RunSim.new(WeeklyRun.rules(w)["seed"], WeeklyRun.rules(w)["world"], WeeklyRun.rules(w)["gen"])
	var b := RunSim.new(WeeklyRun.rules(w)["seed"], WeeklyRun.rules(w)["world"], WeeklyRun.rules(w)["gen"])
	_ok(e, str(a.director.items.slice(0, 40)) == str(b.director.items.slice(0, 40)), "трассы недели разные")
	var res := {"meters": 950, "score": 100}
	WeeklyRun.commit(w, res)
	_ok(e, res["weekly_record"] and int(WeeklyRun.state()["best_m"]) == 950 and WeeklyRun.medal(950) == 1, "результат недели")
	_ok(e, SaveManager.coins() == 0 and int(SaveManager.infinite()["best_m"]) == 0, "испытание трогает монеты или общий рекорд")
	WeeklyRun.commit(w, {"meters": 10, "score": 1})
	_ok(e, int(WeeklyRun.state()["best_m"]) == 950 and int(WeeklyRun.state()["runs"]) == 2, "худший забег испортил рекорд")
	SaveManager.load_game()
	_ok(e, int(WeeklyRun.state()["best_m"]) == 950, "рекорд недели потерян")
	TimeGuard.qa_now += 7 * 86400.0
	_ok(e, WeeklyRun.week() == w + 1 and int(WeeklyRun.state()["best_m"]) == 0, "новая неделя не началась")
	_ok(e, WeeklyRun.state()["past"].size() == 1 and int(WeeklyRun.state()["past"][0]["m"]) == 950, "прошлая неделя не в истории")
	WeeklyRun.commit(w, {"meters": 5000})
	_ok(e, int(WeeklyRun.state()["best_m"]) == 0, "забег прошлой недели засчитан в новую")
	_ok(e, not WeeklyRun.provider.is_supported(), "общая таблица без подключения")
	TimeGuard.qa_now = 0.0
