class_name MechGate
extends Obstacle
## Ритм-ворота (Ар-деко). Две створки — левая и правая половины трассы — закрываются ПО ОЧЕРЕДИ
## (никогда обе сразу): пока одна закрыта, другая открыта. Перед закрытием створка поднимается
## на четверть и мигает лампой. Закрытая створка — мягкий удар (−1 HP, отскок).
## Несколько ворот подряд со сдвигом фазы задают ритм переключений.
## JSON: {"type":"mgate","pos":[360,d],"period":2.6,"closed":1.0,"warn":0.5,"phase":0}

const THICK := 30.0

var period := 2.6
var closed_t := 1.0
var warn_t := 0.5

var _doors: Array[Node3D] = []
var _lamps: Array[StandardMaterial3D] = []
var _lift := [0.0, 0.0]
var _was := [false, false]


func _init() -> void:
	reason = "rhythm_gate"
	hint_kind = "mgate"


func _configure(d: Dictionary) -> void:
	period = maxf(1.0, float(d.get("period", period)))
	closed_t = clampf(float(d.get("closed", closed_t)), 0.2, period * 0.5 - 0.1)
	warn_t = clampf(float(d.get("warn", warn_t)), 0.1, period * 0.5 - closed_t)


func reach() -> float:
	return THICK + 40.0


## Состояние створки i (0 — левая, 1 — правая) в момент tt: 0 открыта, 1 предупреждение, 2 закрыта.
func door_state(i: int, tt: float) -> int:
	var off := period - closed_t - warn_t
	return Obstacle.cycle_state(tt + (period * 0.5 if i == 1 else 0.0), off, warn_t, closed_t)


func _rect(i: int) -> Rect2:
	var x0 := 40.0 if i == 0 else 360.0
	return Rect2(x0, global_position.y - THICK * 0.5, 320.0, THICK)


func _tick(_dt: float) -> void:
	for i in 2:
		var c := door_state(i, t) == 2 and stunned <= 0.0
		if c != _was[i]:
			_was[i] = c
			if c and is_near_player(800.0):
				AudioManager.play("crusher", -12.0, 1.4)


func clearance(p: Vector2, r: float) -> float:
	if stunned > 0.0:
		return INF
	var best := INF
	for i in 2:
		if door_state(i, t) == 2:
			best = minf(best, Obstacle.rect_dist(p, _rect(i)) - r)
	return best


func danger_at(p: Vector2, dt: float, r: float = 24.0) -> bool:
	if stunned > dt:
		return false
	var tt := t + dt * speed_scale
	for i in 2:
		if door_state(i, tt) == 2 and Obstacle.rect_dist(p, _rect(i)) - r < 10.0:
			return true
	return false


func hit_origin(p: Vector2) -> Vector2:
	# Отбрасываем к открытой половине
	return Vector2(200.0 if p.x < 360.0 else 520.0, global_position.y)


func _build_view(root: Node3D) -> void:
	var th := theme
	var gold := th.mat_metal(th.c_trim, 0.22)
	var ivory := th.mat_neon(Color("ffe9bd"), 0.25)
	var black := th.mat_metal(Color(0.05, 0.05, 0.06), 0.3)
	var H := Theme3D.WALL_H + 0.1
	th.arch(root,6.4,H+0.5)
	for i in 2:
		var door := Node3D.new()
		door.position = Vector3(-1.6 if i == 0 else 1.6, 0, 0)
		root.add_child(door)
		th.mi(th.box_mesh(Vector3(3.1, THICK * Theme3D.U, H)), black, Vector3(0, 0, Theme3D.FLOOR_Z + H * 0.5), door)
		# Ступенчатый золотой веер на створке
		for k in 3:
			th.mi(th.box_mesh(Vector3(2.6 - k * 0.7, THICK * Theme3D.U + 0.02, 0.05)), gold, Vector3(0, 0, Theme3D.FLOOR_Z + 0.2 + k * 0.22), door)
		for j in 7:
			var bar := th.mi(th.box_mesh(Vector3(0.06,0.035,H*0.88)),ivory,Vector3((j-3)*0.39,-THICK*Theme3D.U*0.5-0.025,Theme3D.FLOOR_Z+H*0.5),door)
			bar.rotation.y = (j-3)*0.22
		_doors.append(door)
		var lamp := th.new_neon(Clarity.hot("deco"), 0.4)
		_lamps.append(lamp)
		# Раскалённая кромка по верху и низу створки: видно, какая половина закрыта
		for z in [0.05, H - 0.03]:
			th.mi(th.box_mesh(Vector3(3.14, THICK * Theme3D.U + 0.08, 0.08)), lamp, Vector3(0, 0, Theme3D.FLOOR_Z + z), door)
		th.mi(th.sphere_mesh(0.08, 10), lamp, Vector3(-1.6 if i == 0 else 1.6, 0, Theme3D.FLOOR_Z + H + 0.62), root)


func _update_view(delta: float) -> void:
	var blink := fmod(t, 0.2) < 0.1
	var H := Theme3D.WALL_H + 0.1
	for i in 2:
		var s := door_state(i, t) if stunned <= 0.0 else 0
		var want := 1.0 if s == 2 else (0.3 if s == 1 else 0.0)
		_lift[i] = move_toward(_lift[i], want, delta * (9.0 if want > _lift[i] else 3.5))
		# Открытая створка уходит под пол
		_doors[i].position.z = -(1.0 - _lift[i]) * (H + 0.05)
		_lamps[i].emission_energy_multiplier = 2.4 if s == 2 else (3.0 if s == 1 and blink else 0.3)
