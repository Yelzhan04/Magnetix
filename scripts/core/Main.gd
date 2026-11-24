extends Node
## Точка входа: открывает экран выбора трассы.
## Для QA:  `-- --autoplay --style=popart [--level-index=1]` — сразу уровень трассы;
##          `-- --autoplay --level=res://data/levels/level_001.json` — конкретный файл.
##          `-- --test` — автотесты (scenes/tests/TestRunner.tscn).


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--menu="):
			get_tree().root.add_child.call_deferred(preload("res://scripts/core/QaShots.gd").new())
			get_tree().change_scene_to_file.call_deferred(a.trim_prefix("--menu="))
			return
	if "--test" in args:
		get_tree().change_scene_to_file.call_deferred("res://scenes/tests/TestRunner.tscn")
		return
	if "--autoplay" in args:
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
		if path != "":
			GameManager.select_style(style)
			GameManager.play_path(path)
			get_tree().change_scene_to_file.call_deferred(GameManager.GAME_SCENE)
		else:
			GameManager.play_level.call_deferred(style, idx)
		return
	get_tree().change_scene_to_file.call_deferred(GameManager.MENU_SCENE)
