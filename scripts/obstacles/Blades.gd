class_name Blades
extends Obstacle
## D) Вращающиеся лезвия разных размеров и скоростей. Под ними — подсвеченная зона опасности.
## Могут ездить поперёк трассы. Энергоимпульс отбрасывает их в сторону от шара.
## JSON: {"type":"blades","pos":[x,d],"radius":90,"blades":3,"speed":220,"dir":1,
##        "move_amp":0,"move_period":3}

var radius := 90.0
var count := 3
var speed := 220.0
var dir := 1.0
var move_amp := 0.0
var move_period := 3.0
var blade_half := 9.0

var angle := 0.0
var _base := Vector2.ZERO
var _push := 0.0          # смещение от импульса, px
var _push_dir := 0.0
var _spin: Node3D
var _zone_mat: ShaderMaterial
var _sound_t := 0.0


func _init() -> void:
	reason = "blades"
	hint_kind = "blades"


func _configure(d: Dictionary) -> void:
	radius = float(d.get("radius", radius))
	count = clampi(int(d.get("blades", count)), 1, 6)
	speed = float(d.get("speed", speed))
	dir = signf(float(d.get("dir", 1.0)))
	move_amp = float(d.get("move_amp", move_amp))
	move_period = maxf(0.5, float(d.get("move_period", move_period)))


func _ready() -> void:
	_base = position
	super()


func reach() -> float:
	return radius + 40.0


func _offset_x(tt: float) -> float:
	return move_amp * sin(TAU * tt / move_period) if move_amp > 0.0 else 0.0


func _tick(dt: float) -> void:
	angle += deg_to_rad(speed) * dir * dt
	_push = move_toward(_push, 0.0, dt * 120.0)
	position = _base + Vector2(_offset_x(t) + _push * _push_dir, 0.0)
	_sound_t -= dt
	if _sound_t <= 0.0 and is_near_player(500.0):
		_sound_t = 0.6
		AudioManager.play("blade", -14.0, 1.0 + speed / 900.0)


func _dist(p: Vector2, c: Vector2, a: float) -> float:
	var best := p.distance_to(c) - 22.0
	for i in count:
		var aa := a + TAU * i / count
		best = minf(best, Obstacle.seg_dist(p, c, c + Vector2(cos(aa), sin(aa)) * radius) - blade_half)
	return best


func clearance(p: Vector2, r: float) -> float:
	return _dist(p, global_position, angle) - r


func danger_at(p: Vector2, dt: float, r: float = 24.0) -> bool:
	var tt := t + dt * speed_scale
	var c: Vector2 = get_parent().to_global(_base) + Vector2(_offset_x(tt) + _push * _push_dir, 0.0) if get_parent() else global_position
	# Вращение быстрое — для предсказания считаем опасным весь круг
	return p.distance_to(c) - r - radius < 12.0


func on_pulse(origin: Vector2) -> void:
	_push_dir = signf(global_position.x - origin.x) if absf(global_position.x - origin.x) > 1.0 else 1.0
	_push = 200.0


func _build_view(root: Node3D) -> void:
	var th := theme
	var R := radius * Theme3D.U
	_zone_mat = th.new_glow(th.c_hazard if th.kind != "toon" else Color("ff2e4d"), 2, 0.5)
	var zone := th.mi(th.quad_mesh(Vector2(R * 2.4, R * 2.4)), _zone_mat, Vector3(0, 0, Theme3D.FLOOR_Z + 0.01), root)
	zone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ring := th.mi(th.quad_mesh(Vector2(R * 2.2, R * 2.2)), th.new_glow(th.c_hazard, 3, 0.8), Vector3(0, 0, Theme3D.FLOOR_Z + 0.015), root)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	th.mi(th.cyl_mesh(0.05, 0.05, 0.3, 8), th.mat_metal(Color(0.25, 0.25, 0.3)), Vector3(0, 0, Theme3D.FLOOR_Z + 0.15), root).rotation.x = PI * 0.5
	_spin = Node3D.new()
	_spin.position.z = 0.02
	root.add_child(_spin)
	var hub := th.mi(th.cyl_mesh(0.2, 0.2, 0.12, 20), th.mat_metal(Color(0.6, 0.62, 0.7), 0.2), Vector3.ZERO, _spin)
	hub.rotation.x = PI * 0.5
	th.mi(th.sphere_mesh(0.08, 10), th.mat_neon(th.c_hazard, 3.0), Vector3(0, 0, 0.07), _spin)
	var steel := th.mat_metal(Color(0.8, 0.82, 0.88), 0.12)
	var edge := th.mat_neon(th.c_hazard, 2.2) if th.kind in ["neon", "space", "deco"] else th.mat_metal(Color("ff2e4d"), 0.3)
	for i in count:
		var arm := Node3D.new()
		arm.rotation.z = -TAU * i / count
		_spin.add_child(arm)
		# Лезвие: широкое у основания, узкое к концу (две коробки) + светящаяся кромка
		th.mi(th.box_mesh(Vector3(R * 0.6, 0.16, 0.05)), steel, Vector3(R * 0.3, 0, 0), arm)
		th.mi(th.box_mesh(Vector3(R * 0.45, 0.1, 0.04)), steel, Vector3(R * 0.78, 0, 0), arm)
		th.mi(th.box_mesh(Vector3(R * 0.95, 0.025, 0.055)), edge, Vector3(R * 0.52, 0.065, 0), arm)


func _update_view(_delta: float) -> void:
	view.position = Theme3D.to3d(global_position)
	_spin.rotation.z = -angle
	_zone_mat.set_shader_parameter("strength", 0.35 + 0.2 * sin(t * 6.0))
