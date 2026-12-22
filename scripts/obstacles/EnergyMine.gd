class_name EnergyMine
extends Obstacle
## Энергомина (Классика). Лежит в полосе. Когда шар подлетает ближе arm (px по трассе),
## мина взводится: мигает и пищит fuse секунд, потом взрывается кольцом радиуса radius.
## Остался в полосе — минус 1 HP; ушёл на другую сторону — мина просто исчезает.
## Круг радиуса взрыва виден на полу заранее — опасная зона читается до взвода.
## JSON: {"type":"mine","pos":[64,d],"arm":380,"fuse":0.6,"radius":118}

var arm := 380.0
var fuse := 0.6
var radius := 118.0
var blast_t := 0.32

## -1 — ждёт; иначе время с момента взвода.
var _armed_at := -1.0
var _exploded := false
var _ring_mat: ShaderMaterial
var _core_mat: StandardMaterial3D
var _body: Node3D


func _init() -> void:
	reason = "mine"
	hint_kind = "mine"


func _configure(d: Dictionary) -> void:
	arm = float(d.get("arm", arm))
	fuse = float(d.get("fuse", fuse))
	radius = float(d.get("radius", radius))


func reach() -> float:
	return radius + 40.0


func _since() -> float:
	return t - _armed_at


func _tick(_dt: float) -> void:
	if _armed_at < 0.0:
		var pl := near.player(self)
		if pl and pl.alive and pl.global_position.y - global_position.y < arm and pl.global_position.y > global_position.y - radius:
			_armed_at = t
			AudioManager.play("laser_warn", -6.0, 1.5)
		return
	var k := _since()
	if not _exploded and k >= fuse:
		_exploded = true
		if is_near_player(900.0):
			AudioManager.play("explosion", -6.0, 1.2)
		if view:
			var at := view.global_position
			Vfx.burst(at, Color("ffdd55"), 28, 4.0, 0.45, 0.09)
			Vfx.shock(at, Color("ff8a3d"), radius * Theme3D.U * 1.1, 0.35)
			Vfx.flash(at + Vector3(0, 0, 0.6), Color(1, 0.7, 0.3), 6.0, 4.0, 0.3)
			_body.visible = false
	if _exploded and k > fuse + blast_t + 0.1:
		queue_free()


func _blasting(k: float) -> bool:
	return k >= fuse and k < fuse + blast_t


func clearance(p: Vector2, r: float) -> float:
	if _armed_at < 0.0 or not _blasting(_since()):
		return INF
	return p.distance_to(global_position) - r - radius


func danger_at(p: Vector2, dt: float, r: float = 24.0) -> bool:
	var d := p.distance_to(global_position) - r - radius
	if d >= 10.0:
		return false
	if _armed_at < 0.0:
		# Ещё не взведена: шар, пролетающий рядом, её взведёт — считаем полосу опасной
		return true
	var k := _since() + dt * speed_scale
	return k > fuse - 0.1 and k < fuse + blast_t


## Импульс взрывает мину сразу, безопасно для шара? Нет — просто обезвреживает.
func on_pulse(_origin: Vector2) -> void:
	if not _exploded:
		_exploded = true
		_armed_at = t - fuse - blast_t
		if view:
			Vfx.burst(view.global_position, Color("8fe8ff"), 14, 2.0, 0.35, 0.06)
			_body.visible = false


func _build_view(root: Node3D) -> void:
	var th := theme
	var R := radius * Theme3D.U
	_ring_mat = th.new_glow(th.c_hazard, 3, 0.35)
	_ring_mat.set_shader_parameter("freq", 1.5)
	_ring_mat.set_shader_parameter("speed", 0.5)
	var q := th.mi(th.quad_mesh(Vector2(R * 2.0, R * 2.0)), _ring_mat, Vector3(0, 0, Theme3D.FLOOR_Z + 0.012), root)
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body = Node3D.new()
	root.add_child(_body)
	var base := th.mi(th.cyl_mesh(0.2, 0.24, 0.1, 16), th.mat_metal(Color(0.2, 0.22, 0.26), 0.35), Vector3(0, 0, Theme3D.FLOOR_Z + 0.05), _body)
	base.rotation.x = PI * 0.5
	Clarity.rim(base, th.kind)
	_core_mat = th.new_neon(th.c_hazard, 1.0)
	th.mi(th.sphere_mesh(0.11, 12), _core_mat, Vector3(0, 0, Theme3D.FLOOR_Z + 0.14), _body)
	# Шипы-контакты вокруг
	for i in 6:
		var a := TAU * i / 6.0
		var sp := th.mi(th.cyl_mesh(0.0, 0.035, 0.12, 6), th.mat_metal(Color(0.8, 0.82, 0.88), 0.2), Vector3(cos(a) * 0.2, sin(a) * 0.2, Theme3D.FLOOR_Z + 0.1), _body)
		sp.rotation.z = a - PI * 0.5


func _update_view(_delta: float) -> void:
	if _exploded:
		_ring_mat.set_shader_parameter("strength", 0.0)
		return
	if _armed_at < 0.0:
		_core_mat.emission_energy_multiplier = 1.0 + 0.6 * sin(t * 4.0)
		_ring_mat.set_shader_parameter("strength", 0.45)
		return
	# Взведена: мигает всё чаще
	var k := clampf(_since() / fuse, 0.0, 1.0)
	var rate := lerpf(0.18, 0.06, k)
	var on := fmod(_since(), rate * 2.0) < rate
	_core_mat.emission_energy_multiplier = 5.0 if on else 0.8
	_ring_mat.set_shader_parameter("strength", (0.7 + 1.0 * k) * (1.0 if on else 0.4))
	_body.scale = Vector3.ONE * (1.0 + 0.15 * k)
