class_name SpikeWall
extends Obstacle
## G) Шипованная стена: касание — мгновенное поражение (щит и фаза спасают).
## Может стоять или двигаться (синусоида по X или Y). Острия смотрят в сторону «facing».
## JSON: {"type":"spike_wall","pos":[x,d],"size":[60,400],"facing":"right","axis":"","amp":0,"period":3}

var size := Vector2(60, 400)
var facing := "right"
var axis := ""
var amp := 0.0
var period := 3.0
var _base := Vector2.ZERO
var _snd_side := 0


func _init() -> void:
	reason = "spike_wall"
	hint_kind = "spike_wall"
	lethal = true


func _configure(d: Dictionary) -> void:
	size = Obstacle.vec(d.get("size"), size)
	facing = str(d.get("facing", facing))
	axis = str(d.get("axis", axis))
	amp = float(d.get("amp", amp))
	period = maxf(0.5, float(d.get("period", period)))
	lethal = bool(d.get("lethal", true))


func _ready() -> void:
	_base = position
	super()


func reach() -> float:
	return size.y * 0.5 + absf(amp if axis == "y" else 0.0) + 40.0


func _offset(tt: float) -> Vector2:
	if amp <= 0.0 or axis == "":
		return Vector2.ZERO
	var s := sin(TAU * tt / period) * amp
	return Vector2(s, 0) if axis == "x" else Vector2(0, s)


func _tick(_dt: float) -> void:
	position = _base + _offset(t)
	if amp <= 0.0 or axis == "":
		return
	var side := 1 if cos(TAU * t / period) >= 0.0 else -1
	if side != _snd_side:   # стена дошла до края и пошла обратно
		if _snd_side != 0 and is_near_player(800.0):
			AudioManager.play("mech_clank", -13.0)
		_snd_side = side


func _rect_at(c: Vector2) -> Rect2:
	return Rect2(c - size * 0.5, size)


func clearance(p: Vector2, r: float) -> float:
	return Obstacle.rect_dist(p, _rect_at(global_position)) - r


func danger_at(p: Vector2, dt: float, r: float = 24.0) -> bool:
	var c: Vector2 = get_parent().to_global(_base + _offset(t + dt * speed_scale)) if get_parent() else global_position
	return Obstacle.rect_dist(p, _rect_at(c)) - r < 16.0


func on_pulse(_origin: Vector2) -> void:
	pass  # тяжёлую стену импульс не сдвигает


func _build_view(root: Node3D) -> void:
	var th := theme
	var S := size * Theme3D.U
	var dir := {"right": Vector2.RIGHT, "left": Vector2.LEFT, "up": Vector2.UP, "down": Vector2.DOWN}.get(facing, Vector2.RIGHT) as Vector2
	var d3 := Vector3(dir.x, -dir.y, 0)
	var horizontal_spikes := absf(dir.x) > 0.5
	var body_s := Vector3(S.x * 0.45, S.y, 0.9) if horizontal_spikes else Vector3(S.x, S.y * 0.45, 0.9)
	var body_off := -d3 * (S.x * 0.275 if horizontal_spikes else S.y * 0.275)
	th.mi(th.box_mesh(body_s), th.mat_metal(Color(0.14, 0.14, 0.17), 0.4), body_off + Vector3(0, 0, Theme3D.FLOOR_Z + 0.45), root)
	# Красная полоса-предупреждение
	th.mi(th.box_mesh(Vector3(body_s.x + 0.02, body_s.y + 0.02, 0.06)), th.mat_neon(Clarity.hot(th.kind), 1.4), body_off + Vector3(0, 0, Theme3D.FLOOR_Z + 0.92), root)
	var along := S.y if horizontal_spikes else S.x
	var n := maxi(2, int(along / 0.26))
	var spike_len := (S.x if horizontal_spikes else S.y) * 0.55
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = th.cyl_mesh(0.0, 0.1, spike_len, 8)
	mm.instance_count = n * 2
	var basis := Basis(Vector3.BACK, atan2(-d3.x, d3.y))
	for r in 2:
		for i in n:
			var a := -along * 0.5 + (i + 0.5) * along / n
			var p := Vector3(0, a, 0) if horizontal_spikes else Vector3(a, 0, 0)
			p += d3 * spike_len * 0.5 + body_off + d3 * (S.x * 0.225 if horizontal_spikes else S.y * 0.225)
			p.z = Theme3D.FLOOR_Z + 0.22 + r * 0.42
			mm.set_instance_transform(r * n + i, Transform3D(basis, p))
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = th.mat_metal(Color(0.85, 0.86, 0.9), 0.15) if th.kind != "toon" else th.mat_metal(Color(0.1, 0.06, 0.15), 0.4)
	root.add_child(inst)
	Clarity.rim(inst, th.kind)
	var g := th.mi(th.quad_mesh(Vector2(S.x * 1.3, S.y * 1.1)), th.new_glow(Clarity.hot(th.kind), 2, 0.35), Vector3(0, 0, Theme3D.FLOOR_Z + 0.02), root)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _update_view(_delta: float) -> void:
	if amp > 0.0:
		view.position = Theme3D.to3d(global_position)
