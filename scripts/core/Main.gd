extends Node
## Точка входа: открывает экран выбора трассы.
## Для QA:  `-- --autoplay --style=popart [--level-index=1]` — сразу уровень трассы;
##          `-- --autoplay --level=res://data/levels/level_001.json` — конкретный файл.
##          `-- --autoplay --endless --style=popart [--seed=5] [--endless-goal=400]` — бесконечный забег;
##          `-- --autoplay --daily [--daily-date=2026-11-25]` — задание дня;
##          `-- --test` — автотесты (scenes/tests/TestRunner.tscn);
##          `-- --qa-save --export-art=/папка` — пак графики SVG для Figma (не headless);
##          `-- --qa-items=/папка/items.png [--style=X]` — витрина 3D-предметов (не headless).


func _ready() -> void:
	BootTrace.mark("main")
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--qa-items="):   # витрина 3D-предметов крупным планом (scripts/tools/ItemShowcase.gd)
			get_tree().root.add_child.call_deferred(load("res://scripts/tools/ItemShowcase.gd").new())
			return
		if a.begins_with("--shop-bake=") or a.begins_with("--shop-sheet="):   # карточки магазина и листы эффектов
			get_tree().root.add_child.call_deferred(load("res://scripts/tools/ShopBake.gd").new())
			return
		if a.begins_with("--export-art="):   # пак графики SVG для Figma (scripts/tools/ArtExport.gd)
			get_tree().root.add_child.call_deferred(load("res://scripts/tools/ArtExport.gd").new())
			return
		if a.begins_with("--menu="):
			for b in args:   # `--style=…` — меню нужного мира
				if b.begins_with("--style="):
					GameManager.select_style(b.trim_prefix("--style="))
			get_tree().root.add_child.call_deferred(preload("res://scripts/core/QaShots.gd").new())
			get_tree().change_scene_to_file.call_deferred(a.trim_prefix("--menu="))
			return
	if "--qa-loader" in args:   # QA: снимок экрана загрузки уровня (`--style=…`)
		for a in args:
			if a.begins_with("--style="):
				GameManager.select_style(a.trim_prefix("--style="))
		GameManager._select(GameManager.style_id, 1)
		get_tree().root.add_child.call_deferred(preload("res://scripts/core/QaShots.gd").new())
		GameManager._cover(false)
		Loading.set_progress(0.62, Loc.t("LOAD_LIGHTS"))
		return
	if "--qa-journey" in args:   # QA: сквозной путь игрока по экранам (scripts/tools/QaJourney.gd)
		get_tree().root.add_child.call_deferred(load("res://scripts/tools/QaJourney.gd").new())
	if "--test" in args:
		get_tree().change_scene_to_file.call_deferred("res://scenes/tests/TestRunner.tscn")
		return
	if "--economy-sim" in str(args):   # QA: симуляция экономики (scripts/tools/EconomySim.gd)
		get_tree().root.add_child.call_deferred(load("res://scripts/tools/EconomySim.gd").new())
		return
	if "--infinite" in args:   # QA: INFINITE RUN (`--infinite-bot --seed=N --goal=м`, см. RunGame)
		if "--shots" in str(args):
			get_tree().root.add_child.call_deferred(preload("res://scripts/core/QaShots.gd").new())
		GameManager.play_infinite.call_deferred()
		return
	if "--autoplay" in args:
		if "--no-bot" in args:   # без бота снимки делает QaShots (бот их делает сам)
			get_tree().root.add_child.call_deferred(preload("res://scripts/core/QaShots.gd").new())
		var style := GameManager.style_id
		var idx := 0
		var path := ""
		for a in args:
			if a.begins_with("--style="):
				style = a.trim_prefix("--style=")
			elif a.begins_with("--level-index="):
				idx = int(a.trim_prefix("--level-index="))
			elif a.begins_with("--level="):
				path = a.trim_prefix("--level=")
		if "--endless" in args:
			GameManager.play_endless.call_deferred(style)
			return
		if "--daily" in args:
			for a in args:
				if a.begins_with("--daily-date="):   # QA: задание другого дня
					SaveManager.data["daily"] = {}
					RunModes.qa_date = a.trim_prefix("--daily-date=")
			GameManager.play_daily.call_deferred()
			return
		if path != "":
			GameManager.select_style(style)
			GameManager.play_path(path)
			get_tree().change_scene_to_file.call_deferred(GameManager.GAME_SCENE)
		else:
			GameManager.play_level.call_deferred(style, idx)
		return
	get_tree().change_scene_to_file.call_deferred(GameManager.MENU_SCENE)
