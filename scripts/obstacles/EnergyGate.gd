class_name EnergyGate
extends Obstacle
## I) Энергетические ворота: перекрывают трассу, пока не собрано нужное число энергосфер.
## Когда шар подлетает и сфер хватает — ворота открываются (створки разъезжаются).
## Не хватило — шар пробивает ворота ценой 1 HP.
## JSON: {"type":"gate","pos":[360,d],"need":3,"width":640}

signal opened

var need := 3
var width := 640.0
var thick := 34.0
var is_open := false
var _open_k := 0.0
var _broken := false
var _doors: Array[Node3D] = []
var _field_mat: ShaderMaterial
var _label: Label3D
var _bank: Node


func _init() -> void:
	reason = "energy_gate"
	hint_kind = "gate"


func _configure(d: Dictionary) -> void:
	need = maxi(0, int(d.get("need", need)))
	width = float(d.get("width", width))


func reach() -> float:
	return 80.0


func _orbs() -> int:
	if _bank == null:
		_bank = get_tree().get_first_node_in_group(&"collectibles")
	return int(_bank.orb_bank) if _bank else 0


func _tick(dt: float) -> void:
	if is_open:
		_open_k = minf(1.0, _open_k + dt * 1.8)
		return
	var pl := near.player(self)
	if pl == null:
		return
	var ahead := pl.global_position.y - global_position.y
	if ahead < 700.0 and ahead > -40.0 and _orbs() >= need:
		open()


func open() -> void:
	if is_open:
		return
	is_open = true
	if _bank and need > 0:
		_bank.consume_orbs(need)
	AudioManager.play("gate_open", -2.0)
	opened.emit()
	if view:
		Vfx.burst(view.global_position + Vector3(0, 0, 0.3), theme.c_special.lightened(0.3), 40, 4.0, 0.7, 0.1)


func clearance(p: Vector2, r: float) -> float:
	if is_open:
		return INF
	var rect := Rect2(global_position.x - width * 0.5, global_position.y - thick * 0.5, width, thick)
	return Obstacle.rect_dist(p, rect) - r


func danger_at(p: Vector2, _dt: float, r: float = 24.0) -> bool:
	if is_open or _orbs() >= need:
		return false
	return clearance(p, r) < 10.0


func _on_hit_player(_pl: MagnetBall) -> void:
	# Пробил закрытые ворота: они разлетаются
	_broken = true
	is_open = true
	_open_k = 1.0
	AudioManager.play("shield_break", 0.0, 0.7)
	if view:
		Vfx.shards(view.global_position + Vector3(0, 0, 0.4), theme.c_special, 30, 5.0, 0.12)


func on_pulse(_origin: Vector2) -> void:
	pass


func _build_view(root: Node3D) -> void:
	var th := theme
	var W := width * Theme3D.U
	var c := th.c_special
	th.arch(root,W,1.64)
	var panel := th.mat_body()
	for side in [-1, 1]:
		var door := Node3D.new()
		root.add_child(door)
		_doors.append(door)
		th.mi(th.box_mesh(Vector3(W * 0.5, 0.26, 1.2)), panel, Vector3(side * W * 0.25, 0, Theme3D.FLOOR_Z + 0.6), door)
		th.mi(th.box_mesh(Vector3(0.05, 0.28, 1.2)), th.mat_neon(c, 2.5), Vector3(side * 0.03, 0, Theme3D.FLOOR_Z + 0.6), door)
		var trim := th.mat_trim()
		for k in 5:
			var px: float = side*W*(0.055+0.097*k)
			var z := Theme3D.FLOOR_Z+0.6
			match th.kind:
				"neon":
					th.mi(th.box_mesh(Vector3(0.1,0.3,0.52+0.12*k)),th.mat_neon(c,1.15),Vector3(px,0,z),door)
				"space":
					th.mi(th.crystal_mesh(0.19,0.46),th.mat_neon(c,0.9),Vector3(px,-0.12,z),door)
				"deco":
					var ray := th.mi(th.box_mesh(Vector3(0.065,0.04,1.02)),trim,Vector3(px,-0.16,z),door)
					ray.rotation.y = side*(k-2)*0.19
				"toon":
					var star := th.mi(th.star_mesh(5,0.25,0.12),th.mat_neon(Color("ff354d"),0.48),Vector3(px,-0.17,z),door)
					star.rotation.x = PI*0.5
				"plastic":
					th.mi(th.box_mesh(Vector3(0.22,0.29,1.0)),trim,Vector3(px,0,z),door).rotation.y = 0.37
	_field_mat = th.new_glow(c, 1, 0.8)
	_field_mat.set_shader_parameter("freq", 4.0)
	var f := th.mi(th.quad_mesh(Vector2(W, 1.4)), _field_mat, Vector3(0, 0, Theme3D.FLOOR_Z + 0.7), root)
	f.rotation.x = PI * 0.5
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_label = th.label("", 110, Color.WHITE, root, Vector3(0, 0, Theme3D.FLOOR_Z + 2.72), Color(c.darkened(0.5), 0.9))
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED


func _update_view(_delta: float) -> void:
	var W := width * Theme3D.U
	var e := _open_k * _open_k * (3.0 - 2.0 * _open_k)
	_doors[0].position.x = -e * W * 0.55
	_doors[1].position.x = e * W * 0.55
	_doors[0].visible = not _broken
	_doors[1].visible = not _broken
	_field_mat.set_shader_parameter("strength", 0.8 * (1.0 - e))
	if is_open:
		_label.text = Loc.t("SIGN_OPEN") if not _broken else ""
		_label.modulate = Color(theme.c_green, 1.0 - e * 0.5)
	else:
		_label.text = Loc.t("SIGN_ORBS", {"a": mini(_orbs(), need), "b": need})
		_label.modulate = Color.WHITE
