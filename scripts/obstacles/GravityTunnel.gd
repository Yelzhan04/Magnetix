class_name GravityTunnel
extends Node2D
## J) Гравитационный тоннель: внутри поле перевёрнуто — шар тянет к стене
## ПРОТИВОПОЛОЖНОГО цвета. Вход и выход хорошо видны (фиолетовые арки), HUD подсказывает.
## JSON: {"type":"tunnel","pos":[360,d_start],"length":900}

signal entered
signal exited

var length := 900.0
var inside := false
var _arches: Array[MeshInstance3D] = []
var _mats: Array[StandardMaterial3D] = []
var _t := 0.0
var _player: MagnetBall
var _hinted := false
var _swirl: CPUParticles3D
var _view: Node3D


func configure(d: Dictionary) -> void:
	length = float(d.get("length", length))


func _exit_tree() -> void:
	if _view and is_instance_valid(_view):
		_view.queue_free()


func _ready() -> void:
	add_to_group(&"tunnels")
	if Stage3D.current == null:
		return
	var th := Stage3D.current.theme
	var c := th.c_special
	var root := Node3D.new()
	root.position = Theme3D.to3d(global_position)
	Stage3D.current.add_view(root)
	_view = root
	var n := maxi(3, int(length / 150.0))
	for i in n + 1:
		var y := i * length / n * Theme3D.U
		var m := th.new_neon(c, 1.5)
		var arch := th.mi(th.torus_mesh(3.45, 3.62, 48), m, Vector3(0, y, Theme3D.FLOOR_Z), root)
		arch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_arches.append(arch)
		_mats.append(m)
	var sign := th.sign(Loc.t("SIGN_FIELD_INVERSION"), 90, c.lightened(0.4), root, Vector3(0, -0.3, Theme3D.FLOOR_Z + 0.02), Color(0, 0, 0, 0.6))
	sign.rotation.z = 0.0
	var floor_glow := th.mi(th.quad_mesh(Vector2(6.4, length * Theme3D.U)), th.new_glow(c, 1, 0.25), Vector3(0, length * Theme3D.U * 0.5, Theme3D.FLOOR_Z + 0.01), root)
	floor_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(floor_glow.material_override as ShaderMaterial).set_shader_parameter("freq", length / 120.0)
	_swirl = CPUParticles3D.new()
	_swirl.amount = 50
	_swirl.lifetime = 1.6
	_swirl.mesh = th.quad_mesh(Vector2(0.07, 0.07))
	_swirl.material_override = th.mat_particle()
	_swirl.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_swirl.emission_box_extents = Vector3(3.0, length * Theme3D.U * 0.5, 0.5)
	_swirl.position = Vector3(0, length * Theme3D.U * 0.5, 0.3)
	_swirl.gravity = Vector3.ZERO
	_swirl.orbit_velocity_min = 0.0
	_swirl.initial_velocity_min = 0.2
	_swirl.initial_velocity_max = 0.6
	_swirl.spread = 180.0
	_swirl.color = c.lightened(0.4)
	root.add_child(_swirl)


## Внутри ли точка (по продольной оси) — тоннель идёт вперёд (вверх) от pos.
func contains(p: Vector2) -> bool:
	var d := global_position.y - p.y
	return d >= 0.0 and d <= length


func _physics_process(_delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group(&"player") as MagnetBall
		if _player == null:
			return
	if not _hinted and _player.global_position.y - (global_position.y + length) < 1000.0:
		_hinted = true
		WorldManager.notice("tunnel", self)
	var now := _player.alive and contains(_player.global_position)
	if now == inside:
		return
	inside = now
	# Несколько тоннелей не мешают друг другу: поле включено, пока шар в любом из них
	var any := false
	for tn in get_tree().get_nodes_in_group(&"tunnels"):
		if tn.inside:
			any = true
	_player.field_invert = any
	AudioManager.play("phase", -4.0, 0.8 if now else 1.2)
	if now:
		entered.emit()
	else:
		exited.emit()


func _process(delta: float) -> void:
	_t += delta
	for i in _mats.size():
		_mats[i].emission_energy_multiplier = 1.0 + 2.5 * maxf(0.0, sin(_t * 5.0 - i * 0.8)) + (1.0 if inside else 0.0)
