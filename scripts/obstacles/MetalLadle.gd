class_name MetalLadle
extends Obstacle
## Ковш металла (Chaos Factory). Над полосой висит ковш: он дрожит, с него капает и на полу мигает
## рамка (warn с). Потом металл заливает полосу и остывает HOT с. Остывшая плита безопасна.
## JSON: {"type":"ladle","pos":[96,d],"length":420,"trigger":820,"warn":1.0}

const POUR := 0.22
const HOT := 1.5
const WIDTH := 150.0

var length := 420.0
var trigger := 820.0
var warn_t := 1.0

var _start := -1.0
var _poured := false
var _ladle: Node3D
var _stream: MeshInstance3D
var _pool: MeshInstance3D
var _pool_mat: StandardMaterial3D
var _warn: MeshInstance3D
var _warn_mat: ShaderMaterial


func _init() -> void:
	reason = "ladle"
	hint_kind = "ladle"


func _configure(d: Dictionary) -> void:
	length = float(d.get("length", length))
	trigger = maxf(700.0, float(d.get("trigger", trigger)))
	warn_t = maxf(0.9, float(d.get("warn", warn_t)))


func reach() -> float:
	return length * 0.5 + 60.0


func _hot(tt: float) -> bool:
	var k := tt - _start - warn_t
	return _start >= 0.0 and k >= POUR * 0.5 and k < POUR + HOT


func _d(p: Vector2, r: float) -> float:
	return Obstacle.rect_dist(p, Rect2(global_position.x - WIDTH * 0.5, global_position.y - length * 0.5, WIDTH, length)) - r


func clearance(p: Vector2, r: float) -> float:
	return _d(p, r) if _hot(t) and stunned <= 0.0 else INF


func danger_at(p: Vector2, dt: float, r: float = 24.0) -> bool:
	if stunned > dt or _d(p, r) >= 10.0:
		return false
	return _hot(t + dt * speed_scale) or _hot(t + dt * speed_scale + 0.06)


func _tick(_dt: float) -> void:
	if _start < 0.0:
		var pl := near.player(self)
		if pl and pl.alive:
			var ahead := pl.global_position.y - global_position.y
			if ahead < trigger and ahead > 0.0:
				_start = t
				AudioManager.play("warn_cargo", -7.0, 0.8)
		return
	if not _poured and t - _start >= warn_t:
		_poured = true
		AudioManager.play("crusher", -6.0, 0.7)
		if view:
			Vfx.burst(view.global_position + Vector3(0, 0, Theme3D.FLOOR_Z + 0.1), Color("ffb03a"), 20, 3.2, 0.45, 0.09)


func on_pulse(_origin: Vector2) -> void:
	stunned = 2.5


func _build_view(root: Node3D) -> void:
	var th := theme
	var S := Vector2(WIDTH, length) * Theme3D.U
	_warn_mat = th.new_glow(Clarity.hot("plastic"), 7, 0.0)
	_warn = th.mi(th.quad_mesh(S), _warn_mat, Vector3(0, 0, Theme3D.FLOOR_Z + 0.016), root)
	_warn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pool_mat = th.new_neon(Color("ff8a1f"), 1.1)
	_pool = th.mi(th.box_mesh(Vector3(S.x, S.y, 0.05)), _pool_mat, Vector3(0, 0, Theme3D.FLOOR_Z + 0.03), root)
	_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pool.visible = false
	_ladle = Node3D.new()
	_ladle.position = Vector3(0, S.y * 0.5, 2.0)
	root.add_child(_ladle)
	var steel := th.mat_metal(Color(0.6, 0.63, 0.7), 0.4)
	th.mi(th.cyl_mesh(0.52, 0.4, 0.62, 18), steel, Vector3(0, 0, 0), _ladle).rotation.x = PI * 0.5
	th.mi(th.cyl_mesh(0.4, 0.4, 0.04, 18), th.mat_neon(Color("ff8a1f"), 0.7), Vector3(0, 0, 0.32), _ladle).rotation.x = PI * 0.5
	for sx in [-1.0, 1.0]:
		th.mi(th.box_mesh(Vector3(0.06, 0.06, 5.0)), steel, Vector3(sx * 0.55, 0, 2.5), _ladle)
	_stream = th.mi(th.box_mesh(Vector3(0.3, 0.14, 2.0)), _pool_mat, Vector3(0, S.y * 0.5 - 0.3, 1.0 + Theme3D.FLOOR_Z), root)
	_stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stream.visible = false


func _update_view(_delta: float) -> void:
	if _start < 0.0:
		return
	var k := t - _start
	if k < warn_t:
		var a := k / warn_t
		_warn_mat.set_shader_parameter("strength", (0.7 + 0.8 * a) * (1.0 if fmod(k, 0.2) < 0.1 else 0.5))
		_ladle.rotation.y = 0.07 * a * sin(k * 45.0)
		# Капли: тонкая прерывистая струйка
		_stream.visible = k > 0.25 and fmod(k, 0.22) < 0.1
		_stream.scale.x = 0.25
		return
	k -= warn_t
	_warn_mat.set_shader_parameter("strength", 0.0)
	_ladle.rotation.x = -0.9 * clampf(k / 0.15, 0.0, 1.0) * clampf((POUR + 0.9 - k) / 0.4, 0.0, 1.0)
	_stream.visible = k < POUR + 0.25
	_stream.scale.x = 1.0
	_pool.visible = true
	_pool.scale.y = clampf(k / POUR, 0.05, 1.0)
	_pool.position.y = length * Theme3D.U * 0.5 * (1.0 - _pool.scale.y)
	# Остывает: оранжевый → серый. Пока светится — опасно
	var c := clampf((k - POUR) / HOT, 0.0, 1.0)
	var cool := smoothstep(0.75, 1.0, c)
	_pool_mat.albedo_color = Color("ff8a1f").lerp(Color(0.3, 0.3, 0.34), cool)
	_pool_mat.emission_energy_multiplier = lerpf(1.1, 0.0, cool)
