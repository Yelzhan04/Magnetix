class_name Vfx
extends RefCounted
## Одноразовые 3D-эффекты: всплески частиц, ударные волны, вспышки света, осколки.
## Всё создаётся в слое эффектов Stage3D и удаляется само.

## Слой и тема для эффектов вне игровой сцены (превью скина в магазине).
static var preview_root: Node3D
static var preview_theme: Theme3D


static func _root() -> Node3D:
	if Stage3D.current:
		return Stage3D.current.fx
	return preview_root if preview_root and is_instance_valid(preview_root) else null


static func _theme() -> Theme3D:
	return Stage3D.current.theme if Stage3D.current else preview_theme


static func _quality() -> float:
	return 1.0 if Stage3D.current == null or Stage3D.current.high_quality else 0.55


static func _free_later(n: Node, t: float) -> void:
	n.get_tree().create_timer(t, false).timeout.connect(n.queue_free)


## Всплеск частиц. dir/spread — направление и разброс (градусы).
static func burst(pos: Vector3, color: Color, amount: int = 24, speed: float = 3.0, life: float = 0.6,
		size: float = 0.08, spread: float = 180.0, dir: Vector3 = Vector3.UP, gravity: Vector3 = Vector3.ZERO,
		soft: bool = true, mesh: Mesh = null) -> CPUParticles3D:
	var root := _root()
	if root == null:
		return null
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = maxi(2, int(amount * _quality()))
	p.lifetime = life
	p.local_coords = false
	p.direction = dir
	p.spread = spread
	p.gravity = gravity
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.damping_min = speed * 0.4
	p.damping_max = speed * 0.9
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	p.color = color
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 1))
	ramp.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = ramp
	if mesh:
		p.mesh = mesh
	else:
		p.mesh = _theme().quad_mesh(Vector2(size, size))
		p.material_override = _theme().mat_particle(soft)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)
	p.global_position = pos
	p.emitting = true
	_free_later(p, life + 0.3)
	return p


## Материалы эффектов для прогрева шейдеров (Stage3D.warmup): те же настройки, что у
## частиц, осколков и конфетти, — чтобы первый взрыв или победа не вызывали рывок.
static func warm_materials(th: Theme3D) -> Array[Material]:
	var out: Array[Material] = [th.mat_particle(true), th.mat_particle(false)]
	var sh := StandardMaterial3D.new()
	sh.vertex_color_use_as_albedo = true
	sh.emission_enabled = true
	sh.metallic = 0.5
	sh.roughness = 0.3
	out.append(sh)
	var cf := StandardMaterial3D.new()
	cf.emission_enabled = true
	cf.cull_mode = BaseMaterial3D.CULL_DISABLED
	out.append(cf)
	return out


## Плоская ударная волна на полу/в плоскости трассы.
static func shock(pos: Vector3, color: Color, radius: float = 1.4, life: float = 0.45, strength: float = 1.6,
		reverse: bool = false) -> void:
	var root := _root()
	if root == null:
		return
	if Stage3D.current == null:
		# В превью скина камера близко: волна в игровом размере вылезает за кадр и обрезается
		radius *= 0.34
	var m := MeshInstance3D.new()
	m.mesh = _theme().quad_mesh(Vector2(2, 2))
	var mat := _theme().new_glow(color, 3, strength)
	mat.set_shader_parameter("freq", 3.0)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(m)
	m.global_position = pos
	var s0 := 0.1 if not reverse else radius
	var s1 := radius if not reverse else 0.05
	m.scale = Vector3(s0, s0, 1)
	var tw := m.create_tween().set_parallel()
	tw.tween_property(m, "scale", Vector3(s1, s1, 1), life).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("strength", v), strength, 0.0, life)
	tw.chain().tween_callback(m.queue_free)


## Короткая вспышка света.
static func flash(pos: Vector3, color: Color, energy: float = 4.0, light_range: float = 3.0, life: float = 0.3) -> void:
	var root := _root()
	if root == null:
		return
	if Stage3D.current and not Stage3D.current.real_lights:
		Stage3D.current.floor_flash(pos, color, energy, light_range, life)
		return
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	l.shadow_enabled = false
	root.add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, life)
	tw.tween_callback(l.queue_free)


## Осколки (кубики/кристаллы) с гравитацией «к полу».
static func shards(pos: Vector3, color: Color, amount: int = 14, speed: float = 4.0, size: float = 0.07,
		crystal: bool = false) -> void:
	var th := _theme()
	if th == null:
		return
	var mesh: Mesh = th.crystal_mesh(size, size * 1.8) if crystal else th.box_mesh(Vector3(size, size, size))
	var p := burst(pos, color, amount, speed, 0.9, size, 180.0, Vector3.UP, Vector3(0, 0, -9.0), false, mesh)
	if p:
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.vertex_color_use_as_albedo = true
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 1.2
		m.metallic = 0.5
		m.roughness = 0.3
		p.material_override = m
		p.angular_velocity_min = -400.0
		p.angular_velocity_max = 400.0
		p.particle_flag_rotate_y = true


## Конфетти для победы.
static func confetti(pos: Vector3, amount: int = 90) -> void:
	var th := _theme()
	if th == null:
		return
	var cols := [th.c_gold, th.c_n, th.c_s, th.c_green, th.c_special, Color.WHITE]
	for i in cols.size():
		var p := burst(pos + Vector3(randf_range(-1.5, 1.5), 0, 0), cols[i], amount / cols.size(), 7.0, 2.2, 0.1,
				50.0, Vector3(0, 0.3, 1).normalized(), Vector3(0, 0, -5.0), false, th.box_mesh(Vector3(0.09, 0.05, 0.01)))
		if p:
			var m := StandardMaterial3D.new()
			m.albedo_color = cols[i]
			m.emission_enabled = true
			m.emission = cols[i]
			m.emission_energy_multiplier = 0.8
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			p.material_override = m
			p.angular_velocity_min = -720.0
			p.angular_velocity_max = 720.0
			p.particle_flag_rotate_y = true
			p.lifetime = 2.2
