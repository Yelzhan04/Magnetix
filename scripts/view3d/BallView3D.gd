class_name BallView3D
extends Node3D
## 3D-вид шара: энергетическое ядро со светящимся центром (шейдер скина), вращающееся кольцо,
## электрические частицы, динамический свет, след. N и S отличаются цветом, наклоном
## и направлением вращения кольца. Здесь же: щит, фазовый сдвиг, мигание неуязвимости,
## эффекты переключения/появления/гибели, усиление свечения от комбо.

const R := 0.24

var theme: Theme3D
var skin: Dictionary = {}
## Надетая косметика {"trail"/"hit"/"switch"/"win": предмет}; пустой предмет — обычный вид.
var loadout: Dictionary = {}
var pole: int = Magnetism.Pole.BLUE

var body := Node3D.new()
var core := MeshInstance3D.new()
var core_mat := ShaderMaterial.new()
var ring := MeshInstance3D.new()
var ring_mat: StandardMaterial3D
var magnet_ring := MeshInstance3D.new()
var light := OmniLight3D.new()
var sparks := CPUParticles3D.new()
var shield := MeshInstance3D.new()
var shield_mat: ShaderMaterial
var trail := MeshInstance3D.new()
var trail_mesh := ImmediateMesh.new()
var trail_mat := StandardMaterial3D.new()
var _trail_mix: StandardMaterial3D   # новые следы: обычное смешивание — цвета фигур не выгорают

var combo_level := 0          # 0..3 — усиливает свечение и частицы
var speed_boost := false
var magnet_on := false
var phase_on := false
var invulnerable := false
var trail_duration := 0.32
var speed_k := 0.0            # 0..1 — насколько шар быстр: длина и яркость следа, ободок

var _col := Color.WHITE
var _t := 0.0
var _pulse := 0.0
var _hurt := 0.0
var _flash := 0.0
var _squash := 0.0
var _squash_dir := Vector3.RIGHT
var _side := Vector2.ZERO
var _ring_tilt := 1.2
var _ring_spin := 0.0
var _trail_pts: Array[Vector3] = []
var _trail_ts: Array[float] = []
var _alive := true
var _appear := 1.0
var _shield_on := false
var _rigs: Array[CosmeticRig] = []   # аура, компаньон и детали шара
var _parts: CosmeticRig
var _ghost := 0.0                    # эффект переключения «призрак»: шар на миг прозрачен
var _ghost_len := 0.3
var _speed := 0.0                    # speed_k, сглаженный
var _surge := 0.0                    # шар разгоняется прямо сейчас: вытягивается вперёд
var _gold := 0.0                     # новый рекорд: золотые кольцо и след, 1 → 0
var _gate_t := -1.0                  # когда прошли прошлые ворота
var halo: MeshInstance3D             # золотое кольцо рекорда; создаётся, когда понадобится
const GOLD_T := 1.5
const SURGE := 0.16


func setup(th: Theme3D, sk: Dictionary) -> void:
	theme = th
	loadout = Cosmetics.loadout()
	add_child(body)
	core.mesh = th.sphere_mesh(R, 36)
	core_mat.shader = Theme3D.CORE_SHADER
	core.material_override = core_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(core)

	# The collar rides the squashed body and never participates in physics.
	var collar := th.mi(th.torus_mesh(R * 0.86, R * 1.045, 32),
		th.mat_metal(Color("d5e6ff"), 0.19), Vector3.ZERO, body)
	collar.rotation = Vector3(0.22, 0, 0.45)
	ring.mesh = th.torus_mesh(R * 1.25, R * 1.39, 36)
	ring_mat = th.new_neon(Color.WHITE, 0.85)
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(ring)

	magnet_ring.mesh = th.torus_mesh(R * 2.6, R * 2.75, 48)
	magnet_ring.material_override = th.new_glow(th.c_gold, 0, 1.2)
	magnet_ring.rotation.x = PI * 0.5
	magnet_ring.visible = false
	add_child(magnet_ring)

	light.omni_range = 2.4
	light.light_energy = 1.6
	light.shadow_enabled = false
	light.position = Vector3(0, 0, 0.35)
	add_child(light)

	shield.mesh = th.sphere_mesh(R * 1.85, 32)
	shield_mat = th.new_field(th.c_n.lerp(Color.WHITE, 0.3), 1.6, 1.2, 3.0)
	shield.material_override = shield_mat
	shield.visible = false
	add_child(shield)

	sparks.local_coords = false
	sparks.amount = 30
	sparks.mesh = th.quad_mesh(Vector2(0.07, 0.07))
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sparks)

	trail.mesh = trail_mesh
	trail.top_level = true
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_mat.vertex_color_use_as_albedo = true
	trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX if th.kind in ["toon", "plastic"] else BaseMaterial3D.BLEND_MODE_ADD
	trail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	trail_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	add_child(trail)
	apply_skin(sk)


func apply_skin(sk: Dictionary) -> void:
	skin = sk
	var look := str(sk.get("look", ""))
	core_mat.shader = BallLooks.shader(look) if look != "" else Theme3D.CORE_SHADER
	core.mesh = BallLooks.mesh(str(sk.get("shape", "sphere")), R) if str(sk.get("shape", "sphere")) != "sphere" else theme.sphere_mesh(R, 36)
	core_mat.set_shader_parameter("pattern", int(sk.get("pattern", 0)))
	core_mat.set_shader_parameter("core_color", sk.get("core_c", Color.WHITE))
	core_mat.set_shader_parameter("glow_color", sk.get("glow_c", theme.c_n))
	core_mat.set_shader_parameter("metal", 0.8 if sk.get("id") in ["golden", "diamond"] else 0.25)
	_setup_particles(str(sk.get("particles", "spark")))
	if _parts:
		_parts.queue_free()
		_parts = null
	if not (sk.get("parts", []) as Array).is_empty():
		_parts = CosmeticRig.parts(sk)
		body.add_child(_parts)
		_parts.set_pole(_col)
	set_pole(pole, true)
	refresh_rigs()


## Надетые аура и компаньон (loadout) — модели рядом с шаром.
func refresh_rigs() -> void:
	for r in _rigs:
		r.queue_free()
	_rigs.clear()
	for cat in ["aura", "pet"]:
		var it: Dictionary = loadout.get(cat, {})
		if not it.is_empty():
			var r := CosmeticRig.make(it)
			add_child(r)
			r.set_pole(_col)
			_rigs.append(r)


func ghost(t: float) -> void:
	_ghost = t
	_ghost_len = t


## Свободная сторона для компаньона: к середине трассы (шар у правой стены — он слева).
func _free_side() -> Vector3:
	return Vector3(1.0 if position.x < Theme3D.to3d(Vector2(360, 0)).x else -1.0, 0, 0)


func _tick_rigs(delta: float) -> void:
	var toward := _free_side()
	for r in _rigs:
		if r.is_pet:   # шар на витрине вращается, компаньон держится на своём месте
			r.rotation.z = -rotation.z
		r.visible = _alive
		r.tick(delta, _col, toward)
	if _parts:
		_parts.tick(delta, _col, Vector3.ZERO)


func _setup_particles(kind: String) -> void:
	var p := sparks
	p.material_override = theme.mat_particle(kind not in ["pixel", "glitch"])
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = R * 0.8
	p.direction = Vector3(0, -1, 0)
	p.spread = 40.0
	p.gravity = Vector3.ZERO
	p.radial_accel_min = 0.0
	p.radial_accel_max = 0.0
	p.lifetime = 0.45
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.2
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	p.hue_variation_min = 0.0
	p.hue_variation_max = 0.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	match kind:
		"ember":
			p.gravity = Vector3(0, -1.8, 1.6)
			p.lifetime = 0.6
			p.spread = 60.0
		"flake":
			p.lifetime = 0.9
			p.initial_velocity_max = 0.5
			p.scale_amount_max = 1.0
		"bubble":
			p.gravity = Vector3(0, -0.6, 0.9)
			p.lifetime = 0.8
			p.scale_amount_max = 2.0
		"star":
			p.lifetime = 1.0
			p.initial_velocity_max = 0.4
			p.spread = 180.0
			p.scale_amount_min = 0.3
			p.hue_variation_min = -0.1
			p.hue_variation_max = 0.1
		"bolt":
			p.lifetime = 0.18
			p.initial_velocity_min = 1.5
			p.initial_velocity_max = 3.2
			p.spread = 180.0
			p.scale_amount_max = 0.8
		"glitter":
			p.lifetime = 0.7
			p.spread = 120.0
			p.scale_amount_min = 0.3
			p.scale_amount_max = 0.9
		"void":
			p.emission_sphere_radius = R * 3.0
			p.radial_accel_min = -6.0
			p.radial_accel_max = -4.0
			p.initial_velocity_max = 0.2
			p.lifetime = 0.5
		"glitch", "pixel":
			p.lifetime = 0.3 if kind == "glitch" else 0.5
			p.spread = 90.0
			p.scale_amount_min = 0.5
			p.scale_amount_max = 1.2


func set_pole(p: int, instant: bool = false) -> void:
	pole = p
	if instant:
		_col = theme.pole_color(p)
		_ring_tilt = 1.2 if p == Magnetism.Pole.BLUE else -1.2


## Обновление каждый кадр: позиция (интерполированная), боковая скорость для растяжения.
func sync(pos2: Vector2, side_vel: Vector2, delta: float) -> void:
	_t += delta
	position = Theme3D.to3d(pos2)
	_side = side_vel
	var want := theme.pole_color(pole)
	_col = _col.lerp(want, 1.0 - exp(-delta * 20.0))
	_pulse = move_toward(_pulse, 0.0, delta * 4.5)
	_hurt = move_toward(_hurt, 0.0, delta * 2.5)
	_flash = move_toward(_flash, 0.0, delta * 5.0)
	_squash = move_toward(_squash, 0.0, delta * 4.5)
	_appear = minf(1.0, _appear + delta * 2.2)
	_gold = move_toward(_gold, 0.0, delta / GOLD_T)
	var was := _speed
	_speed = lerpf(_speed, speed_k, 1.0 - exp(-delta * 3.0))
	_surge = lerpf(_surge, clampf((_speed - was) / maxf(delta, 0.001) * 0.9, 0.0, 1.0), 1.0 - exp(-delta * 9.0))
	_tick_halo()

	# Кольцо: у N наклонено в одну сторону и крутится по часовой, у S — наоборот
	var tilt_want := 1.2 if pole == Magnetism.Pole.BLUE else -1.2
	_ring_tilt = lerpf(_ring_tilt, tilt_want, 1.0 - exp(-delta * 10.0))
	var spin_dir := 1.0 if pole == Magnetism.Pole.BLUE else -1.0
	_ring_spin += delta * spin_dir * (4.0 + combo_level * 1.5 + _pulse * 10.0)
	ring.rotation = Vector3(_ring_tilt, 0.0, _ring_spin)
	var rs := 1.0 + 0.52 * sin(_pulse*PI) + 0.05 * combo_level
	ring.scale = Vector3(rs, rs, rs)
	ring_mat.albedo_color = _col.lightened(0.15 + 0.45 * smoothstep(0.7, 1.0, _speed))   # на верхней скорости ободок раскалён
	ring_mat.emission = _col

	var intensity := 1.0 + 0.12 * combo_level + 0.42 * _pulse
	core_mat.set_shader_parameter("pole_color", _col)
	core_mat.set_shader_parameter("north",pole==Magnetism.Pole.BLUE)
	core_mat.set_shader_parameter("surge",_pulse)
	core_mat.set_shader_parameter("intensity", intensity)
	core_mat.set_shader_parameter("flash", _flash)
	core_mat.set_shader_parameter("hurt", _hurt)
	_ghost = maxf(0.0, _ghost - delta)
	core_mat.set_shader_parameter("alpha_mul", 0.38 + 0.12 * sin(_t * 30.0) if phase_on else 1.0 - 0.6 * sin(PI * _ghost / _ghost_len))
	light.light_color = _col
	light.light_energy = (1.1 + 0.32 * combo_level + 1.6 * _pulse + 1.4 * _flash) * (1.0 if _alive else 0.0)
	sparks.color = _col.lightened(0.2)
	# v8: анимированные скины — радужные частицы, «сердцебиение» пульсара (цвет полюса не трогаем)
	var anim := str(skin.get("anim", ""))
	if anim == "rainbow":
		sparks.color = Color.from_hsv(fmod(_t * 0.25, 1.0), 0.55, 1.0)
	sparks.speed_scale = 1.0 + 0.35 * combo_level + (0.8 if speed_boost else 0.0)

	# Мигание неуязвимости
	body.visible = _alive and (not invulnerable or fmod(_t, 0.14) < 0.08)

	# Растяжение в полёте и сплющивание при ударе
	var b := Basis.IDENTITY
	if _squash > 0.0:
		b = _axis_scale(_squash_dir, 1.0 - _squash * 0.55, 1.0 + _squash * 0.35)
	else:
		var st := clampf(_side.length() / 1500.0, 0.0, 1.0) * 0.22
		if st > 0.01:
			b = _axis_scale(Vector3(_side.x, -_side.y, 0).normalized(), 1.0 + st, 1.0 - st * 0.6)
		elif _surge > 0.02:
			b = _axis_scale(Vector3.UP, 1.0 + SURGE * _surge, 1.0 - SURGE * 0.5 * _surge)
	var ap := _appear_scale()
	if anim == "pulse":
		ap *= 1.0 + 0.08 * pow(maxf(0.0, sin(_t * 3.2)), 12.0)
	body.transform.basis = b.scaled(Vector3(ap, ap, ap))

	if magnet_on:
		magnet_ring.visible = true
		magnet_ring.rotation.z += delta * 2.0
		var ms := 1.0 + 0.06 * sin(_t * 8.0)
		magnet_ring.scale = Vector3(ms, ms, ms)
	else:
		magnet_ring.visible = false
	if _shield_on:
		var ss := 1.0 + 0.04 * sin(_t * 6.0)
		shield.scale = Vector3(ss, ss, ss)
		shield.rotation.z += delta

	_tick_rigs(delta)
	_update_trail(delta)


func _axis_scale(dir: Vector3, along: float, across: float) -> Basis:
	if dir.length_squared() < 0.001:
		return Basis.IDENTITY
	var x := dir.normalized()
	var z := Vector3.BACK
	var y := z.cross(x).normalized()
	var rot := Basis(x, y, z)
	return rot * Basis.from_scale(Vector3(along, across, across)) * rot.inverse()


func _appear_scale() -> float:
	if _appear >= 1.0:
		return 1.0
	var a := _appear
	match str(skin.get("appear", "pop")):
		"implode":
			return a * a
		"beam":
			return smoothstep(0.35, 1.0, a)
	# Упругий «поп»
	if a < 0.3:
		return a / 0.3 * 1.15
	return 1.0 + sin((a - 0.3) / 0.7 * PI * 2.0 + PI * 0.5) * (1.0 - a) * 0.3


func _update_trail(_delta: float) -> void:
	trail_mesh.clear_surfaces()
	if not _alive:
		_trail_pts.clear()
		_trail_ts.clear()
		return
	var style: Dictionary = loadout.get("trail", {})
	var dur := trail_duration * (2.0 if speed_boost else 1.0) * _trail_len() * (CosmeticFx.trail_length(style) if not style.is_empty() else 1.0)
	_trail_pts.append(global_position)
	_trail_ts.append(_t)
	while _trail_ts.size() > 2 and _t - _trail_ts[0] > dur:
		_trail_pts.remove_at(0)
		_trail_ts.remove_at(0)
	var n := _trail_pts.size()
	if n < 3:
		return
	var width := R * (1.3 if not speed_boost else 1.9)
	var alpha := (0.65 if theme.kind not in ["toon", "plastic"] else 0.5) * (1.0 + 0.25 * _speed)
	if not style.is_empty():
		if _trail_mix == null:
			_trail_mix = trail_mat.duplicate()
			_trail_mix.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
			_trail_mix.vertex_color_is_srgb = true
		CosmeticFx.trail(trail_mesh, _trail_mix if style.has("rib") else trail_mat, _trail_pts, _trail_ts, width, _trail_up(), style, alpha + 0.15, _view_basis())
		return
	trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, trail_mat)
	for i in n:
		var p := _trail_pts[i]
		var d := (_trail_pts[mini(i + 1, n - 1)] - _trail_pts[maxi(i - 1, 0)])
		d.z = 0.0
		var side := Vector3(-d.y, d.x, 0.0).normalized() if d.length_squared() > 1e-6 else Vector3.RIGHT
		var k := float(i) / float(n - 1)
		var dye := _col
		match theme.kind:
			"neon": p.x += 0.025*sin(i*5.5+_t*31.0)*(1.0-k)
			"space": p += side*sin(k*12.0+_t*7.0)*(1.0-k)*0.17
			"toon": dye = _col.lerp(Color("fff066"),1.0-k)
			"deco": dye = Color("ffc055").lerp(_col,k*k)
			"plastic": dye = Color("ff7218").lerp(_col,k)
		if _gold > 0.0:
			dye = dye.lerp(theme.c_gold, 0.85 * minf(1.0, _gold * 3.0))
		var c := Color(dye.lightened(0.12), alpha * k * k)
		var w := width * (0.15 + 0.85 * k)
		trail_mesh.surface_set_color(c)
		trail_mesh.surface_add_vertex(p + side * w)
		trail_mesh.surface_set_color(c)
		trail_mesh.surface_add_vertex(p - side * w)
	trail_mesh.surface_end()


## Во сколько раз скорость удлиняет след.
func _trail_len() -> float:
	return 1.0 + 0.6 * _speed


## Ось «вверх» для ширины следа: в обычных режимах трасса лежит в плоскости XY.
func _trail_up() -> Vector3:
	return Vector3.BACK


func _view_basis() -> Basis:
	var cam := get_viewport().get_camera_3d()
	return cam.global_basis.orthonormalized() if cam else Basis.IDENTITY


# --- События -------------------------------------------------------------------

## Надетый эффект удара (если есть) в точке at.
func hit_fx(at: Vector3, dir: Vector3, k: float) -> bool:
	var it: Dictionary = loadout.get("hit", {})
	if it.is_empty():
		return false
	CosmeticFx.hit(at, dir, it, k, self)
	return true


func on_switch(p: int) -> void:
	set_pole(p)
	_pulse = 1.0
	for r in _rigs:
		r.react()
	var c := theme.pole_color(p)
	var at := global_position
	var own: Dictionary = loadout.get("switch", {})
	if not own.is_empty():
		CosmeticFx.switch(at, own, c, self)
		return
	match str(skin.get("switch_fx", "ring")):
		"double":
			Vfx.shock(at, c, 1.3, 0.4)
			var tw := create_tween()   # живёт не дольше шара (не после выхода с уровня)
			tw.tween_interval(0.08)
			tw.tween_callback(func() -> void: Vfx.shock(at, c.lightened(0.4), 0.9, 0.35))
		"nova":
			Vfx.shock(at, c, 1.2, 0.4)
			Vfx.burst(at, c.lightened(0.3), 22, 4.0, 0.35, 0.08)
		"shards":
			Vfx.shock(at, c, 1.1, 0.35)
			Vfx.shards(at, c, 8, 3.0, 0.05, true)
		"implode":
			Vfx.shock(at, c, 1.5, 0.35, 1.6, true)
		_:
			match theme.kind:
				"neon": Vfx.burst(at,c.lightened(0.4),10,3.6,0.22,0.045,65.0,Vector3.UP,Vector3.ZERO,false)
				"space": Vfx.shock(at,c,1.58,0.32,1.5,true)
				"toon": Vfx.shards(at,Color("ffe33a"),5,2.45,0.065)
				"deco": Vfx.burst(at,Color("ffcf68"),9,1.65,0.52,0.055)
				"plastic": Vfx.burst(at,Color("ffac45"),8,2.6,0.32,0.046,80.0,Vector3.UP,Vector3(0,0,-4),false)
			if theme.kind!="space":
				Vfx.shock(at,c,1.05,0.34,1.18)


## Прошли ворота или луч своим полюсом: от шара расходится кольцо этого цвета. Когда ворота идут
## подряд, кольца слабее, чтобы экран не мигал.
func on_gate() -> void:
	var k := 1.0 if _gate_t < 0.0 or _t - _gate_t > 0.6 else 0.45
	_gate_t = _t
	_pulse = maxf(_pulse, 0.7 * k)
	if not Stage3D.reduce_motion:
		_flash = maxf(_flash, 0.5 * k)
	Vfx.shock(global_position, theme.pole_color(pole), (1.0 + 0.7 * k) * scale.x, 0.35, 1.2)


## Новый рекорд прямо в забеге: полторы секунды золотого следа и кольца. Цвет полюса у ядра не меняется.
func on_record() -> void:
	_gold = 1.0
	if halo == null:
		halo = MeshInstance3D.new()
		halo.mesh = theme.torus_mesh(R * 1.66, R * 1.92, 40)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = theme.c_gold
		halo.material_override = m
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(halo)
	Vfx.shock(global_position, theme.c_gold, 1.8 * scale.x, 0.5, 1.6)


func _tick_halo() -> void:
	if halo == null:
		return
	halo.visible = _gold > 0.0 and _alive
	if halo.visible:
		var grow := 0.0 if Stage3D.reduce_motion else 0.25 * ease(1.0 - _gold, 0.4)
		halo.rotation = Vector3(PI * 0.32, 0.0, _t * 2.4)
		halo.scale = Vector3.ONE * (1.0 + grow)
		(halo.material_override as StandardMaterial3D).albedo_color.a = minf(1.0, _gold * 2.5)


func on_land(normal2: Vector2, impact: float) -> void:
	_squash = 0.25 + 0.35 * impact
	_squash_dir = Vector3(normal2.x, -normal2.y, 0.0)
	_flash = 0.3 * impact
	var at := global_position - _squash_dir * R
	if hit_fx(at, _squash_dir, impact):
		return
	Vfx.burst(at, _col.lightened(0.3), 8 + int(12 * impact), 2.6, 0.35, 0.06, 70.0, _squash_dir)


func on_hit() -> void:
	_hurt = 1.0
	_squash = 0.5
	_squash_dir = Vector3.UP
	Vfx.burst(global_position, Color(1, 0.25, 0.2), 26, 4.0, 0.45, 0.09)
	Vfx.flash(global_position, Color(1, 0.2, 0.15), 5.0, 3.0, 0.35)
	hit_fx(global_position, Vector3.UP, 0.8)


func on_heal() -> void:
	_flash = 0.6
	Vfx.burst(global_position, theme.c_green, 24, 2.0, 0.8, 0.08, 180.0, Vector3.UP, Vector3(0, 0, 1.5))
	Vfx.shock(global_position, theme.c_green, 1.2, 0.5)


func set_shield(on: bool) -> void:
	if on == _shield_on:
		return
	_shield_on = on
	shield.visible = on
	if on:
		shield.scale = Vector3(0.2, 0.2, 0.2)
		create_tween().tween_property(shield, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		Vfx.shock(global_position, theme.c_n.lerp(Color.WHITE, 0.3), 1.6, 0.5)


func shield_break() -> void:
	set_shield(false)
	Vfx.shards(global_position, theme.c_n.lerp(Color.WHITE, 0.4), 18, 4.5, 0.06, true)
	Vfx.shock(global_position, Color.WHITE, 1.8, 0.4)
	Vfx.flash(global_position, theme.c_n, 6.0, 3.5, 0.3)


func explode() -> void:
	_alive = false
	body.visible = false
	ring.visible = false
	sparks.emitting = false
	magnet_ring.visible = false
	shield.visible = false
	var at := global_position
	var c := _col
	Vfx.burst(at, c.lightened(0.3), 80, 7.0, 0.9, 0.12)
	Vfx.burst(at, Color.WHITE, 30, 3.0, 0.6, 0.18)
	Vfx.shards(at, c, 24, 6.0, 0.08)
	Vfx.shock(at, c, 3.2, 0.6, 2.2)
	Vfx.shock(at, Color.WHITE, 1.8, 0.35, 2.0)
	Vfx.flash(at, c, 10.0, 6.0, 0.6)


## Вернуть шар после explode() (продолжение забега).
func revive() -> void:
	ring.visible = true
	appear()


func finish_fx() -> void:
	_pulse = 1.0
	_flash = 1.0
	Vfx.shock(global_position, theme.c_gold, 3.0, 0.7, 2.0)
	Vfx.flash(global_position, theme.c_gold, 8.0, 5.0, 0.6)
	var it: Dictionary = loadout.get("win", {})
	if not it.is_empty():
		CosmeticFx.win(global_position, it, self)


## Анимация появления (у каждого скина своя).
func appear() -> void:
	_alive = true
	_appear = 0.0
	sparks.emitting = true
	var at := global_position
	var c := theme.pole_color(pole)
	match str(skin.get("appear", "pop")):
		"mythic":   # мифический шар рождается в столбе света и двух встречных кольцах
			var g: Color = skin.get("glow_c", c)
			FxRecipe.play({"cat": "appear", "c1_c": g, "c2_c": skin.get("core_c", Color.WHITE), "steps": [
				{"p": "beam", "r": 0.35, "h": 4.0, "life": 0.7, "c": 1},
				{"p": "halo", "s": "shard", "n": 10, "r": 1.7, "from": 1.6, "size": 0.22, "life": 0.4, "spin": 160, "c": 1, "c2": 3},
				{"p": "figure", "s": "rays", "r": 1.9, "life": 0.7, "t": 0.32, "spin": 50, "c": 1, "c2": 3, "add": true},
				{"p": "halo", "s": "star4", "n": 12, "r": 1.9, "size": 0.18, "life": 0.6, "t": 0.36, "spin": -50, "c": 3, "c2": 1},
				{"p": "shock", "r": 2.0, "life": 0.5, "t": 0.34, "c": 0, "w": 2.2}]}, at, Vector3.UP, 1.0, c, self)
		"beam":
			FxRecipe._beam(at, c.lightened(0.3), 0.3, 6.0, 0.65)
			Vfx.flash(at, c, 6.0, 3.0, 0.5)
		"implode":
			var p := Vfx.burst(at, c.lightened(0.3), 40, 0.1, 0.45, 0.08)
			if p:
				p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
				p.emission_sphere_radius = 1.4
				p.radial_accel_min = -18.0
				p.radial_accel_max = -14.0
				p.explosiveness = 0.6
		_:
			Vfx.shock(at, c, 1.5, 0.5)
	Vfx.burst(at, c, 16, 2.0, 0.5, 0.07)
