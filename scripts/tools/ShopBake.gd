extends Node
## Магазин косметики: снимки моделей и проверка эффектов глазами (не headless).
##  `-- --qa-save --shop-bake=res://art/shop/thumbs.png` — атлас карточек: шары, ауры, компаньоны;
##     рядом пишется thumbs.json (id → номер ячейки). Запускать после изменения моделей.
##  `-- --qa-save --shop-sheet=/папка [--cat=trail] [--style=popart]` — листы кадров: каждый эффект
##     в шести моментах времени (строка — предмет).

const CELL := 192
const COLS := 10

var _vp: SubViewport
var _world: Node3D
var _th: Theme3D
var _cam: Camera3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--style="):
			TrackStyles.set_current(a.trim_prefix("--style="))
	for a in args:
		if a.begins_with("--shop-bake="):
			await _bake(a.trim_prefix("--shop-bake="))
		elif a.begins_with("--shop-sheet="):
			await _sheets(a.trim_prefix("--shop-sheet="))
	get_tree().quit()


func _scene(px: Vector2i, transparent: bool) -> void:
	if _vp:
		_vp.queue_free()
	_vp = SubViewport.new()
	_vp.size = px
	_vp.own_world_3d = true
	_vp.transparent_bg = transparent
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_world = Node3D.new()
	_vp.add_child(_world)
	_th = Theme3D.new(TrackStyles.current())
	var env := Environment.new()
	var light := DirectionalLight3D.new()
	_th.setup_environment(env, light, true)
	env.background_mode = Environment.BG_COLOR if not transparent else Environment.BG_CLEAR_COLOR
	env.background_color = SkinPreview.BG if TrackStyles.current().id == "classic" else TrackStyles.current().sky_bottom
	env.fog_enabled = false
	env.glow_enabled = not transparent
	light.shadow_enabled = false
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	_world.add_child(light)
	_cam = Camera3D.new()
	_world.add_child(_cam)
	_cam.make_current()
	Vfx.preview_root = _world
	Vfx.preview_theme = _th


func _aim(target: Vector3, dist: float, pitch: float, fov: float) -> void:
	_cam.fov = fov
	var p := deg_to_rad(pitch)
	_cam.position = target + Vector3(0, -dist * sin(p), dist * cos(p))
	_cam.look_at(target, Vector3.UP)


func _new_ball(skin: String, look: Dictionary) -> BallView3D:
	var b := BallView3D.new()
	_world.add_child(b)
	b.setup(_th, Skins.by_id(skin))
	b.loadout = look
	b.refresh_rigs()
	return b


func _bake(path: String) -> void:
	_scene(Vector2i(CELL, CELL), true)
	var list: Array = Catalog.all().filter(func(it: Dictionary) -> bool: return it["cat"] in ["aura", "pet"] or it.has("look"))
	var atlas := Image.create(CELL * COLS, CELL * ceili(list.size() / float(COLS)), false, Image.FORMAT_RGBA8)
	var map := {}
	for i in list.size():
		var it: Dictionary = list[i]
		var cat := str(it["cat"])
		var b := _new_ball(str(it["id"]) if cat == "ball" else "default", {cat: it} if cat != "ball" else {})
		b.sparks.emitting = false
		b.ring.visible = cat != "ball"   # на карточке шара кольцо полярности закрывает рисунок
		b.trail_duration = 0.0
		var pos := Vector2(200, 0)
		var target := Theme3D.to3d(pos)
		if cat == "pet":
			b.body.scale = Vector3.ZERO
			target += CosmeticRig.PET_SPOT * CosmeticRig.R
			_aim(target, 1.45, 50.0, 24.0)
		else:
			_aim(target + Vector3(0, 0, 0.10 if cat == "aura" else 0.02), 3.0 if cat == "aura" else 2.2, 50.0, 24.0)
		for f in 8:
			b.sync(pos, Vector2.ZERO, 0.07)
			if cat == "pet":
				b.body.visible = false
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		atlas.blit_rect(_vp.get_texture().get_image(), Rect2i(0, 0, CELL, CELL), Vector2i(i % COLS, i / COLS) * CELL)
		map[it["id"]] = i
		b.queue_free()
		await get_tree().process_frame
	var real := ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(real.get_base_dir())
	atlas.save_png(real)
	var f := FileAccess.open("res://data/shop/thumbs.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"cell": CELL, "cols": COLS, "index": map}) + "\n")
	print("SHOP_BAKE: %d карточек → %s" % [list.size(), real])


class FrameCell extends Control:
	var it: Dictionary
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("16203a"))
		FrameFx.paint(self, Rect2(Vector2.ZERO, size), it)


func _frames(dir: String) -> void:
	var list := Catalog.of_cat("frame")
	var vp := SubViewport.new()
	vp.size = Vector2i(5 * 210, 270 * ceili(list.size() / 5.0))
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	for i in list.size():
		var c := FrameCell.new()
		c.it = list[i]
		c.position = Vector2(i % 5 * 210 + 5, i / 5 * 270 + 5)
		c.size = Vector2(200, 255)
		vp.add_child(c)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(dir.path_join("frame.png"))
	vp.queue_free()


func _sheets(dir: String) -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cat="):
			only = a.trim_prefix("--cat=")
	DirAccess.make_dir_recursive_absolute(dir)
	if only in ["", "frame"]:
		await _frames(dir)
	Vfx.preview_close = false
	var px := Vector2i(200, 150)
	for cat in ["trail", "hit", "switch", "win"]:
		if only != "" and only != cat:
			continue
		var list: Array = Catalog.of_cat(cat).filter(func(it: Dictionary) -> bool: return it.has("added"))
		var img := Image.create(px.x * 6, px.y * list.size(), false, Image.FORMAT_RGBA8)
		for i in list.size():
			_scene(px, false)
			var it: Dictionary = list[i]
			var b := _new_ball("default", {cat: it})
			b.trail_duration = 0.4
			var y := 0.0
			var t := 0.0
			var shot := 0
			var step: float = {"trail": 0.12, "hit": 0.09, "switch": 0.09, "win": 0.36}[cat]
			var next := (0.55 if cat == "trail" else 0.04)
			var fired := false
			while shot < 6:
				var dt := get_process_delta_time()
				t += dt
				y -= dt * (360.0 if cat == "trail" else 0.0)
				var pos := Vector2(360 + (70.0 * sin(t * 5.0) if cat == "trail" else 0.0), y)
				b.sync(pos, Vector2.ZERO, dt)
				_aim(b.position + Vector3(0, -0.5 if cat == "trail" else (0.4 if cat == "win" else 0.0), 0), 5.6, 36.0, 46.0 if cat == "win" else 34.0)
				if not fired:
					fired = true
					t = 0.0
					match cat:
						"hit": b.on_land(Vector2(1, 0), 1.0)
						"switch": b.on_switch(Magnetism.Pole.RED)
						"win": b.finish_fx()
				await get_tree().process_frame
				if t >= next:
					await RenderingServer.frame_post_draw
					var s := _vp.get_texture().get_image()
					s.convert(Image.FORMAT_RGBA8)
					img.blit_rect(s, Rect2i(Vector2i.ZERO, px), Vector2i(shot * px.x, i * px.y))
					shot += 1
					next += step
			Vfx.preview_root = null
		img.save_png(dir.path_join(cat + ".png"))
		print("SHOP_SHEET: ", cat, " ", list.map(func(it: Dictionary) -> String: return it["id"]))
