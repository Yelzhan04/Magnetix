extends Node
## QA: снимки экрана меню.  `-- --menu=res://scenes/menus/SkinShop.tscn --shots=1.5 --shot-dir=/tmp/x`
## Живёт в корне дерева, переживает смену сцен; после последнего снимка закрывает игру.

var _shots: Array[float] = []
var _dir := ""
var _t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			for v in a.trim_prefix("--shots=").split(","):
				_shots.append(float(v))
		elif a.begins_with("--shot-dir="):
			_dir = a.trim_prefix("--shot-dir=")


func _process(delta: float) -> void:
	_t += delta
	if _shots.is_empty() or _t < _shots[0]:
		return
	var at: float = _shots.pop_front()
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/menu_%05.2f.png" % [_dir, at])
	if _shots.is_empty():
		print("QA: SHOTS DONE")
		GameManager.quit(0)
