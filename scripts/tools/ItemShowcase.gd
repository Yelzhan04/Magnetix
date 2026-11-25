extends Node
## QA: витрина 3D-предметов крупным планом — монета, сфера, кристалл и 8 бонусов в стиле мира.
## `-- --qa-items=/папка/items.png [--style=popart]` (не headless). Снимок 1200×900 и выход.

const SUBS := ["health", "shield", "magnet", "speed", "slowmo", "double", "phase", "pulse"]

var _out := ""
var _vp: SubViewport


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--qa-items="):
			_out = a.trim_prefix("--qa-items=")
		elif a.begins_with("--style="):
			TrackStyles.set_current(a.trim_prefix("--style="))
	_vp = SubViewport.new()
	_vp.size = Vector2i(1200, 900)
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	var stage := Stage3D.new()   # не в дереве: нужен только как владелец темы для _make_view
	stage.theme = Theme3D.new(TrackStyles.current())
	Stage3D.current = stage
	var th := stage.theme
	var env := Environment.new()
	var light := DirectionalLight3D.new()
	th.setup_environment(env, light, true)
	env.background_mode = Environment.BG_COLOR
	env.background_color = TrackStyles.current().sky_bottom.lerp(Color(0.05, 0.06, 0.1), 0.5)
	env.fog_enabled = false
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	light.shadow_enabled = false
	_vp.add_child(light)
	var cam := Camera3D.new()
	cam.fov = 22.0
	cam.position = Vector3(0, -4.4, 7.6)
	if "--qa-top" in OS.get_cmdline_user_args():   # строго сверху — проверить контуры
		cam.position = Vector3(0, -0.01, 8.8)
	_vp.add_child(cam)
	cam.look_at(Vector3(0, 0.1, 0), Vector3(0, 1, 0))
	cam.make_current()
	var cm := CollectibleManager.new()
	var items: Array = [["coin", ""], ["orb", ""], ["crystal", ""], ["coin", "side"]]
	for s in SUBS:
		items.append(["powerup", s])
	for i in items.size():
		var kind: String = items[i][0]
		var v: Node3D = cm._make_view(kind, "" if kind != "powerup" else items[i][1], Vector2.ZERO)
		v.get_parent().remove_child(v)
		_vp.add_child(v)
		var col := i % 4
		var row := i / 4
		v.position = Vector3((col - 1.5) * 1.15, (1 - row) * 1.05, 0.2)
		v.scale = Vector3.ONE * 1.25
		if kind == "coin":
			for mi in v.find_children("*", "MeshInstance3D", true, false):
				var m := (mi as MeshInstance3D).get_surface_override_material(0)
				if m == null:
					m = (mi as MeshInstance3D).material_override
				if m is ShaderMaterial:
					var mm := (m as ShaderMaterial).duplicate() as ShaderMaterial
					mm.set_shader_parameter("face_on", 1.0)
					(mi as MeshInstance3D).material_override = mm
			v.rotation = Vector3(0.25, 0.0, 0.5) if items[i][1] == "" else Vector3(0.2, 0.0, 1.25)
		var icon := v.get_node_or_null("Icon")
		if icon:
			icon.rotation.y = 0.35
		var gem := v.get_node_or_null("Tilt/Gem")
		if gem:
			gem.rotation.z = 0.3
	cm.free()
	await get_tree().create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	img.save_png(_out)
	print("QA: ITEMS saved %s" % _out)
	get_tree().quit()
