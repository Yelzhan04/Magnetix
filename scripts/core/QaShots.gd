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
		elif a.begins_with("--qa-open="):   # QA: language, legal или документ (privacy, terms…)
			_open_panel.call_deferred(a.get_slice("=", 1))
		elif a == "--qa-settings":   # QA: открыть панель настроек поверх меню
			get_tree().create_timer(0.8).timeout.connect(func() -> void:
				get_tree().current_scene.add_child(SettingsPanel.new()))
		elif a.begins_with("--qa-drag="):
			var v := a.trim_prefix("--qa-drag=").split(",")
			_drag = Vector2(float(v[0]), float(v[1]))
			_drag_step = 0


## QA: `--qa-drag=900,300` — на 1-й секунде провести мышью по списку снизу вверх (прокрутка).
var _drag := Vector2.ZERO
var _drag_step := -1


func _drag_tick() -> void:
	if _drag_step < 0 or _t < 1.0:
		return
	var n := 12
	var p := Vector2(360, lerpf(_drag.x, _drag.y, float(mini(_drag_step, n)) / n))
	var ev: InputEvent
	if _drag_step == 0:
		var b := InputEventMouseButton.new()
		b.button_index = MOUSE_BUTTON_LEFT
		b.pressed = true
		b.position = p
		ev = b
	elif _drag_step <= n:
		var m := InputEventMouseMotion.new()
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		m.position = p
		m.relative = Vector2(0, (_drag.y - _drag.x) / n)
		ev = m
	else:
		var r := InputEventMouseButton.new()
		r.button_index = MOUSE_BUTTON_LEFT
		r.pressed = false
		r.position = p
		ev = r
		_drag_step = -2
	# Drag coordinates are authored at the logical 720 px width.
	Input.parse_input_event(ev.xformed_by(get_viewport().get_final_transform()))
	_drag_step += 1
	if _drag_step == -1:
		var sc := get_tree().root.find_children("*", "ScrollContainer", true, false)
		await get_tree().create_timer(0.6).timeout
		print("QA: DRAG scroll=%s scene=%s" % [sc.map(func(x: Node) -> int: return (x as ScrollContainer).scroll_vertical),
				get_tree().current_scene.scene_file_path if get_tree().current_scene else "?"])


func _process(delta: float) -> void:
	_t += delta
	_drag_tick()
	if _shots.is_empty() or _t < _shots[0]:
		return
	var at: float = _shots.pop_front()
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/menu_%05.2f.png" % [_dir, at])
	if _shots.is_empty():
		print("QA: SHOTS DONE")
		GameManager.quit(0)


func _open_panel(what: String) -> void:
	var scene := get_tree().current_scene
	while scene == null or not scene.is_node_ready() or scene.name == "Main":
		await get_tree().process_frame
		scene = get_tree().current_scene
	match what:
		"language": scene.add_child(LanguagePanel.new())
		"legal": scene.add_child(LegalCenter.new())
		"welcome": scene.add_child(WelcomePanel.new())
		_: LegalCenter.open(scene, what)
