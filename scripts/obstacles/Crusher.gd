class_name Crusher
extends Obstacle
## C) Движущийся пресс: тяжёлые блоки выезжают от стен и перекрывают путь.
## Быстро захлопываются (удар, тряска, вибрация), держатся, медленно расходятся.
## Касание блока — минус 1 HP; оказаться между сомкнутыми блоками — раздавлен (мгновенно).
## Энергоимпульс разводит блоки.
## JSON: {"type":"crusher","pos":[360,d],"sides":"both"|"left"|"right","height":110,
##        "period":2.6,"close_gap":0,"open_gap":640}

var sides := "both"
var height := 110.0
var period := 2.6
var close_gap := 0.0
var open_gap := 640.0
const TRACK_L := 40.0
const TRACK_R := 680.0

var k := 0.0             # 0 открыт, 1 сомкнут
var _was_closed := false
var _force_open := 0.0
var _blocks: Array[Node3D] = []
var _lamp_mat: StandardMaterial3D


func _init() -> void:
	reason = "crusher"
	hint_kind = "crusher"


func _configure(d: Dictionary) -> void:
	sides = str(d.get("sides", sides))
	height = float(d.get("height", height))
	period = maxf(0.8, float(d.get("period", period)))
	close_gap = float(d.get("close_gap", close_gap))
	open_gap = float(d.get("open_gap", open_gap))


func reach() -> float:
	return height * 0.5 + 40.0


## Закрытость в момент tt: 35% периода открыт, 12% захлопывается, 18% держит, 35% расходится.
func _closure(tt: float) -> float:
	var f := fposmod(tt / period, 1.0)
	if f < 0.35:
		return 0.0
	if f < 0.47:
		var a := (f - 0.35) / 0.12
		return a * a
	if f < 0.65:
		return 1.0
	return 1.0 - smoothstep(0.65, 1.0, f)


## Внутренние кромки блоков (x левого и правого) при закрытости kk.
func _edges(kk: float) -> Vector2:
	var cx := global_position.x
	var gap := lerpf(open_gap, close_gap, kk)
	var span := TRACK_R - TRACK_L
	match sides:
		"left":
			# Двигается только левый блок; gap — свободное место справа от него
			return Vector2(TRACK_R - minf(gap, span), TRACK_R + 100.0)
		"right":
			return Vector2(TRACK_L - 100.0, TRACK_L + minf(gap, span))
	return Vector2(maxf(TRACK_L, cx - gap * 0.5), minf(TRACK_R, cx + gap * 0.5))


func _rects(kk: float) -> Array[Rect2]:
	var e := _edges(kk)
	var y0 := global_position.y - height * 0.5
	var out: Array[Rect2] = []
	if e.x > TRACK_L + 1.0:
		out.append(Rect2(TRACK_L - 40.0, y0, e.x - TRACK_L + 40.0, height))
	if e.y < TRACK_R - 1.0:
		out.append(Rect2(e.y, y0, TRACK_R + 40.0 - e.y, height))
	return out


func _tick(dt: float) -> void:
	if stunned > 0.0:
		_force_open = 1.0
	else:
		_force_open = move_toward(_force_open, 0.0, dt * 1.5)
	k = _closure(t) * (1.0 - _force_open)
	var closed := k > 0.97
	if closed and not _was_closed and is_near_player(900.0):
		AudioManager.play("crusher", -3.0)
		AudioManager.vibrate(25)
		var cam := get_viewport().get_camera_2d()
		if cam and cam.has_method("shake"):
			cam.shake(0.45)
		_slam_fx()
	_was_closed = closed


func _dist(p: Vector2, kk: float) -> float:
	var best := INF
	for r in _rects(kk):
		best = minf(best, Obstacle.rect_dist(p, r))
	return best


func clearance(p: Vector2, r: float) -> float:
	return _dist(p, k) - r


func _lethal_now(p: Vector2) -> bool:
	# Раздавлен: блоки почти сомкнуты и шару между ними не поместиться
	var e := _edges(k)
	return lethal or (k > 0.9 and e.y - e.x < 52.0 and absf(p.y - global_position.y) < height * 0.5 + 10.0)


func danger_at(p: Vector2, dt: float, r: float = 24.0) -> bool:
	var kk := _closure(t + dt * speed_scale) * (1.0 - (_force_open if stunned <= dt else 0.0))
	return _dist(p, kk) - r < 14.0


func on_pulse(_origin: Vector2) -> void:
	stunned = 2.5


func _slam_fx() -> void:
	if view == null:
		return
	var e := _edges(1.0)
	var mid := Vector2((e.x + e.y) * 0.5, global_position.y)
	Vfx.burst(Theme3D.to3d(mid, 0.1), Color(0.8, 0.75, 0.7), 20, 3.5, 0.5, 0.12, 120.0, Vector3.UP)
	Vfx.burst(Theme3D.to3d(mid, 0.1), Color(0.8, 0.75, 0.7), 20, 3.5, 0.5, 0.12, 120.0, Vector3.DOWN)


func _build_view(root: Node3D) -> void:
	var th := theme
	var H := height * Theme3D.U
	var body := th.mat_metal(Color(0.32, 0.33, 0.38), 0.35) if th.kind != "plastic" else th.mat_body(Magnetism.Pole.NEUTRAL)
	var stripe := th.mat_neon(th.c_hazard, 0.8) if th.kind in ["neon", "space", "deco"] else th.mat_metal(Color("f7c613"), 0.4)
	var dark := th.mat_metal(Color(0.06, 0.06, 0.07), 0.5)
	var edge := th.mat_neon(Clarity.hot(th.kind), 0.7)
	_lamp_mat = th.new_neon(Color(1, 0.15, 0.1), 0.5)
	for side in [-1, 1]:
		var b := Node3D.new()
		root.add_child(b)
		_blocks.append(b)
		# Блок длиной 6.4 ед.: его внутренняя кромка — в начале координат узла
		var L := 6.6
		Clarity.rim(th.mi(th.box_mesh(Vector3(L, H, 0.9)), body, Vector3(-side * L * 0.5, 0, Theme3D.FLOOR_Z + 0.45), b), th.kind)
		# Светлая полоса сверху по всей длине: тёмный пресс терялся на тёмном полу
		th.mi(th.box_mesh(Vector3(L, H * 0.22, 0.03)), edge, Vector3(-side * L * 0.5, 0, Theme3D.FLOOR_Z + 0.915), b)
		# Полосы «осторожно» на торце
		for i in 4:
			var m := stripe if i % 2 == 0 else dark
			th.mi(th.box_mesh(Vector3(0.05, H / 4.0, 0.88)), m, Vector3(side * 0.02, -H * 0.5 + (i + 0.5) * H / 4.0, Theme3D.FLOOR_Z + 0.45), b)
		th.mi(th.sphere_mesh(0.09, 10), _lamp_mat, Vector3(-side * 0.3, 0, Theme3D.FLOOR_Z + 0.95), b)
	_update_view(0.0)


func _update_view(_delta: float) -> void:
	var e := _edges(k)
	var y := 0.0
	_blocks[0].visible = e.x > TRACK_L + 1.0
	_blocks[1].visible = e.y < TRACK_R - 1.0
	_blocks[0].position = Vector3((e.x - global_position.x) * Theme3D.U, y, 0)
	_blocks[1].position = Vector3((e.y - global_position.x) * Theme3D.U, y, 0)
	# Лампа мигает перед ударом
	var f := fposmod(t / period, 1.0)
	var warn := f > 0.2 and f < 0.47
	_lamp_mat.emission_energy_multiplier = (4.0 if fmod(t, 0.2) < 0.1 else 0.5) if warn else 0.6
