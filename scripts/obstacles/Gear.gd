class_name Gear
extends Obstacle
## Шестерня (Ар-деко). Огромная золотая шестерня с раскалёнными зубьями вращается в стене и по циклу выдвигается
## в полосу: сначала выглядывает (предупреждение), потом выезжает на depth. Выдвинутая — −1 HP.
## С "static": true стоит выдвинутой всегда (как шипы, но крутится).
## JSON: {"type":"gear","side":"L","pos":[0,d],"radius":120,"depth":112,"off":1.2,"warn":0.6,"on":1.2}

var side := "L"
var radius := 120.0
var depth := 112.0
var off_t := 1.2
var warn_t := 0.6
var on_t := 1.2
var is_static := false

var _wheel: Node3D
var _holder: Node3D
var _lamp: StandardMaterial3D


func _init() -> void:
	reason = "gear"
	hint_kind = "gear"


func _configure(d: Dictionary) -> void:
	side = str(d.get("side", side))
	radius = float(d.get("radius", radius))
	depth = float(d.get("depth", depth))
	off_t = float(d.get("off", off_t))
	warn_t = float(d.get("warn", warn_t))
	on_t = float(d.get("on", on_t))
	is_static = bool(d.get("static", false))


func _ready() -> void:
	position.x = Obstacle.wall_x(side)
	super._ready()


func reach() -> float:
	return radius + 40.0


## Насколько шестерня выдвинута в момент tt, px от грани стены.
func extension(tt: float) -> float:
	if is_static:
		return depth
	var period := off_t + warn_t + on_t
	var k := fposmod(tt, period)
	if k < off_t:
		return depth * maxf(0.0, 1.0 - k / 0.3)          # быстро уходит в стену
	if k < off_t + warn_t:
		return depth * 0.22 * (k - off_t) / warn_t        # выглядывает
	return depth * minf(1.0, 0.22 + (k - off_t - warn_t) / 0.15)   # резко выезжает


func _center(tt: float) -> Vector2:
	var s := Obstacle.inward(side)
	return Vector2(Obstacle.wall_x(side) + s * (extension(tt) - radius), global_position.y)


func clearance(p: Vector2, r: float) -> float:
	if stunned > 0.0 or extension(t) < 20.0:
		return INF
	return p.distance_to(_center(t)) - r - radius


func danger_at(p: Vector2, dt: float, r: float = 24.0) -> bool:
	if stunned > dt:
		return false
	var tt := t + dt * speed_scale
	if extension(tt) < 20.0:
		return false
	return p.distance_to(_center(tt)) - r - radius < 12.0


func hit_origin(_p: Vector2) -> Vector2:
	return _center(t)


func _build_view(root: Node3D) -> void:
	var th := theme
	var R := radius * Theme3D.U
	_holder = Node3D.new()
	root.add_child(_holder)
	_wheel = Node3D.new()
	_holder.add_child(_wheel)
	var gold := th.mat_metal(th.c_trim, 0.22)
	var disc := th.mi(th.cyl_mesh(R * 0.86, R * 0.86, 0.3, 32), gold, Vector3(0, 0, -0.02), _wheel)
	disc.rotation.x = PI * 0.5
	var hub := th.mi(th.cyl_mesh(R * 0.3, R * 0.3, 0.36, 16), th.mat_metal(Color(0.05, 0.05, 0.06), 0.3), Vector3(0, 0, -0.02), _wheel)
	hub.rotation.x = PI * 0.5
	# Зубья — один MultiMesh
	var n := 14
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = th.box_mesh(Vector3(0.16, R * 0.3, 0.28))
	mm.instance_count = n
	for i in n:
		var a := TAU * i / n
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.BACK, a - PI * 0.5), Vector3(cos(a), sin(a), 0) * R * 0.98 + Vector3(0, 0, -0.02)))
	var teeth := MultiMeshInstance3D.new()
	teeth.multimesh = mm
	teeth.material_override = th.mat_neon(Clarity.hot("deco"), 0.8)   # красные зубья: у декора они бронзовые
	_wheel.add_child(teeth)
	var enamel := th.mat_metal(Color("1b2c32"),0.32)
	for j in 6:
		var a := TAU*j/6.0
		var inset := th.mi(th.cyl_mesh(R*0.15,R*0.15,0.038,8),enamel,Vector3(cos(a)*R*0.56,sin(a)*R*0.56,0.13),_wheel)
		inset.rotation.x = PI*0.5
	var band := th.mi(th.torus_mesh(R*0.74,R*0.8,20),th.mat_trim(),Vector3(0,0,0.14),_wheel)
	band.rotation.x = PI*0.5
	_lamp = th.new_neon(Color("d42a46"), 0.5)
	th.mi(th.sphere_mesh(0.08, 10), _lamp, Vector3(0, 0, 0.2), _wheel)


func _update_view(_delta: float) -> void:
	var s := Obstacle.inward(side)
	_holder.position.x = s * (extension(t) - radius) * Theme3D.U
	_wheel.rotation.z = t * 1.6 * s
	var k := fposmod(t, off_t + warn_t + on_t)
	var warn := not is_static and k >= off_t and k < off_t + warn_t
	_lamp.emission_energy_multiplier = 4.0 if (warn and fmod(t, 0.2) < 0.1) else 0.6


## Звук цикла (аудит звука: шестерня выдвигалась беззвучно): щелчок механизма, когда она
## выглядывает (предупреждение), и тяжёлый лязг, когда выезжает. Только рядом с шаром.
var _snd_state := -1


func _tick(_dt: float) -> void:
	if is_static:
		return
	var s := Obstacle.cycle_state(t, off_t, warn_t, on_t) if stunned <= 0.0 else 0
	if s == _snd_state:
		return
	_snd_state = s
	if is_near_player(900.0):
		match s:
			1:
				AudioManager.play("ui_tap", -12.0, 0.7)
			2:
				AudioManager.play("crusher", -9.0, 1.35)
