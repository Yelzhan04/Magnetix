class_name DestructibleWall
extends Obstacle
## Разрушаемая стена (Фабрика). Кирпичная перегородка поперёк одной полосы.
## Удар шаром — стена разлетается, но стоит 1 HP. Бесплатно: с ускорением, щитом/фазой не тратятся
## (ускорение пробивает с бонусом «CRASH!»), энергоимпульс рушит стену издалека.
## Можно и облететь — уйти на другую сторону. За пробитие — очки и монеты.
## JSON: {"type":"dwall","pos":[200,d],"width":300,"coins":4}

const THICK := 44.0

var width := 300.0
var coins := 4
var broken := false
var _bricks: MultiMeshInstance3D
var _label: Label3D


func _init() -> void:
	reason = "brick_wall"
	hint_kind = "dwall"


func _configure(d: Dictionary) -> void:
	width = float(d.get("width", width))
	coins = int(d.get("coins", coins))


func reach() -> float:
	return THICK + 40.0


func _rect() -> Rect2:
	return Rect2(global_position - Vector2(width, THICK) * 0.5, Vector2(width, THICK))


func _tick(_dt: float) -> void:
	if broken:
		return
	var pl := near.player(self)
	if pl == null or not pl.alive:
		return
	# Таран на ускорении — бесплатно
	if pl.speed_mult > 1.2 and Obstacle.rect_dist(pl.global_position, _rect()) < pl.radius + 6.0:
		_shatter(true)


func clearance(p: Vector2, r: float) -> float:
	if broken:
		return INF
	return Obstacle.rect_dist(p, _rect()) - r


func danger_at(p: Vector2, _dt: float, r: float = 24.0) -> bool:
	return not broken and Obstacle.rect_dist(p, _rect()) - r < 10.0


func _on_hit_player(_pl: MagnetBall) -> void:
	_shatter(false)


func _shatter(reward: bool) -> void:
	if broken:
		return
	broken = true
	AudioManager.play("crumble", -2.0, 0.9)
	AudioManager.play("explosion", -12.0, 1.4)
	if view:
		var at := view.global_position + Vector3(0, 0, 0.2)
		Vfx.shards(at, Color("b5482f"), 18, 4.0, 0.1, false)
		Vfx.burst(at, Color(0.8, 0.75, 0.7), 16, 2.5, 0.45, 0.1)
		_bricks.visible = false
		_label.visible = false
	if reward:
		var cm := get_tree().get_first_node_in_group(&"collectibles") as CollectibleManager
		if cm:
			cm.award_coins(coins, global_position)
		WorldManager.report("wall_break", global_position)


func on_pulse(_origin: Vector2) -> void:
	_shatter(true)


func _build_view(root: Node3D) -> void:
	var th := theme
	var W := width * Theme3D.U
	var T := THICK * Theme3D.U
	var H := Theme3D.WALL_H * 0.9
	var bw := 0.5
	var bh := 0.18
	var cols := maxi(1, int(W / bw))
	var rows := maxi(1, int(H / bh))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = th.box_mesh(Vector3(W / cols - 0.03, T, bh - 0.025))
	mm.instance_count = cols * rows
	var i := 0
	for r in rows:
		for c in cols:
			var x := -W * 0.5 + (c + 0.5 + (0.25 if r % 2 == 1 else 0.0)) * W / cols
			x = minf(x, W * 0.5 - W / cols * 0.5)
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(x, 0, Theme3D.FLOOR_Z + (r + 0.5) * bh)))
			mm.set_instance_color(i, Color("b5482f").lerp(Color("8c3523"), float((c * 7 + r * 3) % 5) / 5.0))
			i += 1
	_bricks = MultiMeshInstance3D.new()
	_bricks.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.85
	_bricks.material_override = mat
	root.add_child(_bricks)
	_label = th.label(Loc.t("SIGN_SMASH"), 64, Color("f7c613"), root, Vector3(0, -T - 0.3, Theme3D.FLOOR_Z + 0.02), Color(0, 0, 0, 0.6))
