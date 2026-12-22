class_name QuantumPortal
extends BallMod
## Квантовый портал (Sci-Fi). Шар, влетевший в кольцо входа, мгновенно появляется у выхода
## (дальше по трассе, часто в другой полосе) с той же скоростью. Портал — короткий путь:
## пропускает опасный участок, но выход может быть у «чужой» стены — нужно быстро переключиться.
## Вход и выход связаны светящейся пунктирной линией на полу. Портал одноразовый.
## JSON: {"type":"portal","pos":[64,d],"to":[656,d2],"radius":56}

var radius := 56.0
## Точка выхода в координатах трассы (LevelLoader переводит "to" из блока).
var exit_pos := Vector2.ZERO
var used := false
## Портал выбора: знак пути перед кольцом — "coins" (монеты и риск), "calm" (спокойно) или "".
var path_sign := ""

var _ring_mats: Array[StandardMaterial3D] = []
var _disc_mats: Array[ShaderMaterial] = []
var _link_mat: ShaderMaterial
var _rings: Array[Node3D] = []


func _init() -> void:
	reason = "portal"
	hint_kind = "portal"


func _configure(d: Dictionary) -> void:
	radius = float(d.get("radius", radius))
	path_sign = str(d.get("sign", ""))
	exit_pos = Obstacle.vec(d.get("exit_world"), Vector2.ZERO)


func reach() -> float:
	return maxf(radius + 40.0, absf(exit_pos.y - global_position.y) + 80.0) if exit_pos != Vector2.ZERO else radius + 40.0


func _enters(p: Vector2) -> bool:
	return p.distance_to(global_position) < radius


func _tick(_dt: float) -> void:
	if used:
		return
	var pl := near.player(self)
	if pl == null or not pl.alive or not _enters(pl.global_position):
		return
	used = true
	var from := pl.global_position
	pl.teleport(exit_pos + Vector2(0, -4))
	AudioManager.play("phase", -2.0, 1.4)
	AudioManager.play("whoosh", -4.0, 0.6)
	if view:
		Vfx.shock(Theme3D.to3d(from), Color("c98cff"), 1.1, 0.3, 1.25, true)
		Vfx.flash(Theme3D.to3d(from, 0.3), Color("ff9d3d"), 6.0, 3.0, 0.3)
		Vfx.burst(Theme3D.to3d(exit_pos), Color("5ad7ff"), 26, 3.0, 0.5, 0.08)
		Vfx.shock(Theme3D.to3d(exit_pos), Color("5ad7ff"), 1.0, 0.35)
	if Stage3D.current:
		Stage3D.current.zoom_punch(6.0)
	WorldManager.report("portal", exit_pos)


func sim_step(st: Dictionary, _dt: float) -> void:
	if used or st["used"].has(self):
		return
	if _enters(st["pos"]):
		st["used"][self] = true
		st["pos"] = exit_pos + Vector2(0, -4)


func on_pulse(_origin: Vector2) -> void:
	pass


func _build_view(root: Node3D) -> void:
	var th := theme
	var cols := [Color("ff9d3d"), Color("5ad7ff")]
	var spots := [Vector3.ZERO, Theme3D.to3d(exit_pos) - Theme3D.to3d(global_position)]
	var R := radius * Theme3D.U
	for i in 2:
		var holder := Node3D.new()
		holder.position = spots[i] + Vector3(0, 0, 0.02)
		root.add_child(holder)
		var m := th.new_neon(cols[i], 1.65)
		_ring_mats.append(m)
		# Кольцо стоит поперёк трассы — шар пролетает сквозь него
		var ring := th.mi(th.torus_mesh(R * 0.95, R * 1.065, 32), m, Vector3.ZERO, holder)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var rim := th.mi(th.torus_mesh(R * 1.12, R * 1.22, 8), th.mat_trim(), Vector3.ZERO, holder)
		rim.rotation.z = 0.18 if i == 0 else -0.18
		for j in 6:
			var a := TAU*j/6
			var stone := th.mi(th.crystal_mesh(R*0.095,R*0.32),m,Vector3(cos(a),0,sin(a))*R*1.13,holder)
			stone.rotation.y = -a
		var dm := th.new_glow(cols[i], 3, 1.2)
		dm.set_shader_parameter("freq", 3.0)
		dm.set_shader_parameter("speed", 1.5 if i == 0 else -1.5)
		_disc_mats.append(dm)
		var disc := th.mi(th.quad_mesh(Vector2(R * 2.0, R * 2.0)), dm, Vector3.ZERO, holder)
		disc.rotation.x = PI * 0.5
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var pad := th.mi(th.quad_mesh(Vector2(R * 2.6, R * 2.6)), th.new_glow(cols[i], 2, 0.6), Vector3(0, 0, Theme3D.FLOOR_Z + 0.01), holder)
		pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rings.append(holder)
	# Пунктир «вход → выход» по полу
	var a: Vector3 = spots[0]
	var b: Vector3 = spots[1]
	var mid := (a + b) * 0.5
	var ln := Vector2(b.x - a.x, b.y - a.y).length()
	_link_mat = th.new_glow(Color("b9a4ff"), 1, 0.35)
	_link_mat.set_shader_parameter("freq", ln / 0.35)
	_link_mat.set_shader_parameter("speed", -3.0)
	var link := th.mi(th.quad_mesh(Vector2(0.12, ln)), _link_mat, Vector3(mid.x, mid.y, Theme3D.FLOOR_Z + 0.013), root)
	link.rotation.z = -atan2(b.x - a.x, b.y - a.y)
	link.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if path_sign != "":
		_build_path_sign(root, R)
		return
	th.sign(Loc.t("SIGN_PORTAL"), 70, cols[0].lightened(0.3), root, Vector3(0, -R - 0.35, Theme3D.FLOOR_Z + 0.02), Color(0, 0, 0, 0.55))


func _update_view(_delta: float) -> void:
	for i in _rings.size():
		_rings[i].rotation.y = t * (2.0 if i == 0 else -2.0)
		var used_dim := 0.35 if used and i == 0 else 1.0
		_ring_mats[i].emission_energy_multiplier = (2.0 + 1.2 * sin(t * 6.0 + i)) * used_dim
		_disc_mats[i].set_shader_parameter("strength", (1.05 + 0.31*sin(t*4.3+i)) * used_dim)
	_link_mat.set_shader_parameter("strength", 0.08 if used else 0.35)


## Портал выбора: что ждёт за кольцом. Монеты — три золотых диска, спокойный путь — зелёное кольцо.
func _build_path_sign(root: Node3D, R: float) -> void:
	var th := theme
	var at := Vector3(0, -R - 0.5, Theme3D.FLOOR_Z + 0.05)
	if path_sign == "coins":
		for i in 3:
			th.mi(th.cyl_mesh(0.17, 0.17, 0.06, 20), th.mat_metal(th.c_gold, 0.25), at + Vector3((i - 1) * 0.4, 0, 0), root).rotation.x = PI * 0.5
	else:
		th.mi(th.torus_mesh(0.2, 0.28, 24), th.mat_neon(th.c_green, 1.6), at, root).rotation.x = PI * 0.5
