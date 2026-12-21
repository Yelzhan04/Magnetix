class_name ExplosiveBox
extends Obstacle
## Поп-арт: ящики.
##  * Обычный ящик ("box") — разбивается шаром: монеты, очки, +1 к комбо, «POW!». Не ранит.
##  * TNT ("tnt") — взрывной. Взводится, когда шар близко (или от соседнего взрыва): фитиль
##    fuse секунд, потом взрыв радиуса radius (−1 HP, если шар рядом). Взрыв поджигает соседние
##    TNT в радиусе chain — цепная реакция бежит по полосе быстрее шара: из полосы надо уйти.
##    Каждый взрыв цепочки, пока шар цел, даёт +1 к комбо («BOOM!»). Ящики в радиусе — разлетаются.
## JSON: {"type":"box","pos":[64,d],"coins":3}
##       {"type":"tnt","pos":[64,d],"trigger":420,"fuse":0.45,"radius":118,"chain":200,"link_delay":0.14}

const SIZE := 64.0

var tnt := false
var coins := 3
var trigger := 420.0
var fuse := 0.45
var radius := 118.0
var chain := 200.0
var link_delay := 0.14
var blast_t := 0.3

## Время взрыва в своём времени t; INF — не взведён.
var _boom_at := INF
var _exploded := false
var _broken := false
var _body: Node3D
var _fuse_mat: StandardMaterial3D
var _ring_mat: ShaderMaterial


func _init() -> void:
	reason = "Взрыв TNT"


func _configure(d: Dictionary) -> void:
	tnt = bool(d.get("tnt", tnt))
	coins = int(d.get("coins", coins))
	trigger = float(d.get("trigger", trigger))
	fuse = float(d.get("fuse", fuse))
	radius = float(d.get("radius", radius))
	chain = float(d.get("chain", chain))
	link_delay = float(d.get("link_delay", link_delay))
	hint_kind = "tnt" if tnt else "box"


func _ready() -> void:
	super._ready()
	if tnt:
		add_to_group(&"tnt")


func reach() -> float:
	return (radius if tnt else SIZE) + 40.0


## Поджечь (цепная реакция или шар рядом). delay — через сколько секунд взрыв.
func ignite(delay: float) -> void:
	if _exploded or _broken:
		return
	_boom_at = minf(_boom_at, t + delay)


func _tick(_dt: float) -> void:
	if _broken:
		return
	var pl := near.player(self)
	if not tnt:
		# Обычный ящик: разбивается при касании
		if pl and pl.alive and pl.global_position.distance_to(global_position) < SIZE * 0.5 + pl.radius:
			_smash(true)
		return
	if _boom_at == INF and pl and pl.alive:
		var ahead := pl.global_position.y - global_position.y
		if ahead < trigger and ahead > -radius:
			ignite(fuse)
			AudioManager.play("laser_warn", -8.0, 1.8)
	if not _exploded and t >= _boom_at:
		_explode()
	if _exploded and t > _boom_at + blast_t + 0.1:
		queue_free()


func _explode() -> void:
	_exploded = true
	var pl := near.player(self)
	var safe := pl != null and pl.alive and pl.global_position.distance_to(global_position) > radius + pl.radius + 4.0
	if is_near_player(1000.0):
		AudioManager.play("explosion", -8.0, randf_range(0.9, 1.15))
	if view:
		var at := view.global_position
		Vfx.burst(at, Color("ffdf3a"), 22, 4.5, 0.4, 0.1)
		Vfx.burst(at, Color("ff2e4d"), 12, 3.0, 0.35, 0.12)
		Vfx.shock(at, Color.WHITE, radius * Theme3D.U * 1.15, 0.3)
		_body.visible = false
	# Цепная реакция и ящики рядом
	for o in get_tree().get_nodes_in_group(&"obstacles"):
		if o == self or not (o is ExplosiveBox):
			continue
		var b := o as ExplosiveBox
		var d := b.global_position.distance_to(global_position)
		if b.tnt and d < chain:
			b.ignite(link_delay)
		elif not b.tnt and d < radius:
			b._smash(false)
	if safe:
		WorldManager.report("chain", global_position)


## Разбить ящик. by_ball — шаром (награда) или взрывом (без награды).
func _smash(by_ball: bool) -> void:
	if _broken:
		return
	_broken = true
	AudioManager.play("crumble", -6.0, 1.3)
	if view:
		var at := view.global_position
		Vfx.shards(at + Vector3(0, 0, 0.1), Color("ffd23f"), 12, 3.5, 0.08, false)
		Vfx.burst(at, Color.WHITE, 10, 2.5, 0.3, 0.06)
		_body.visible = false
	if by_ball:
		var cm := get_tree().get_first_node_in_group(&"collectibles") as CollectibleManager
		if cm:
			cm.award_coins(coins, global_position)
		WorldManager.report("smash", global_position)
	queue_free.call_deferred()


func clearance(p: Vector2, r: float) -> float:
	if not tnt or not _exploded or t > _boom_at + blast_t:
		return INF
	return p.distance_to(global_position) - r - radius


func danger_at(p: Vector2, dt: float, r: float = 24.0) -> bool:
	if not tnt or _broken:
		return false
	if p.distance_to(global_position) - r - radius >= 10.0:
		return false
	if _boom_at == INF:
		return true      # ещё не подожжён — шар рядом его подожжёт
	var tt := t + dt * speed_scale
	return tt > _boom_at - 0.08 and tt < _boom_at + blast_t


## Импульс: TNT гаснет (фитиль выдернут), ящики разлетаются без награды.
func on_pulse(_origin: Vector2) -> void:
	if tnt and not _exploded:
		_broken = true
		if view:
			Vfx.burst(view.global_position, Color("8fe8ff"), 12, 2.0, 0.3, 0.06)
			_body.visible = false
		queue_free.call_deferred()
	elif not tnt:
		_smash(false)


func _build_view(root: Node3D) -> void:
	var th := theme
	var S := SIZE * Theme3D.U
	_body = Node3D.new()
	root.add_child(_body)
	var ink := Color(0.1, 0.06, 0.16)
	if tnt:
		var red := th.mat_metal(Color("ff2e4d"), 0.5)
		th.mi(th.box_mesh(Vector3(S, S, S)), red, Vector3(0, 0, Theme3D.FLOOR_Z + S * 0.5), _body)
		th.mi(th.box_mesh(Vector3(S * 1.04, S * 0.2, S * 1.04)), th.mat_metal(Color("ffe14d"), 0.5), Vector3(0, 0, Theme3D.FLOOR_Z + S * 0.5), _body)
		var l := th.sign("TNT", 70, Color.WHITE, _body, Vector3(0, 0, Theme3D.FLOOR_Z + S + 0.032), Color("fff693"))
		l.rotation.z = 0.0
		_fuse_mat = th.new_neon(Color("ffdf3a"), 1.0)
		th.mi(th.sphere_mesh(0.06, 8), _fuse_mat, Vector3(S * 0.3, S * 0.3, Theme3D.FLOOR_Z + S + 0.08), _body)
		_ring_mat = th.new_glow(Color("ff2e4d"), 3, 0.25)
		_ring_mat.set_shader_parameter("freq", 2.0)
		var R := radius * Theme3D.U
		var q := th.mi(th.quad_mesh(Vector2(R * 2.0, R * 2.0)), _ring_mat, Vector3(0, 0, Theme3D.FLOOR_Z + 0.012), root)
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		var wood := th.mat_gloss(Color("ff7727"),0.23,true)
		th.mi(th.box_mesh(Vector3(S, S, S)), wood, Vector3(0, 0, Theme3D.FLOOR_Z + S * 0.5), _body)
		for k in [-1.0, 1.0]:
			th.mi(th.box_mesh(Vector3(S * 1.03, S * 0.14, S * 1.03)), th.mat_metal(Color("291036"), 0.6), Vector3(0, k * S * 0.32, Theme3D.FLOOR_Z + S * 0.5), _body)
		var stamp := th.mi(th.star_mesh(8,S*0.37,S*0.23),th.mat_neon(Color("ffed7b"),0.36),Vector3(0,0,Theme3D.FLOOR_Z+S+0.023),_body)
		stamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var l2 := th.sign("$", 80, Color("241132"), _body, Vector3(0, 0, Theme3D.FLOOR_Z + S + 0.032), Color("fff693"))
		l2.rotation.z = 0.0


func _update_view(_delta: float) -> void:
	if not tnt or _exploded:
		if _ring_mat:
			_ring_mat.set_shader_parameter("strength", 0.0)
		return
	if _boom_at == INF:
		_fuse_mat.emission_energy_multiplier = 1.0 + 0.5 * sin(t * 6.0)
		_ring_mat.set_shader_parameter("strength", 0.22)
		return
	var on := fmod(t, 0.1) < 0.05
	_fuse_mat.emission_energy_multiplier = 6.0 if on else 1.0
	_ring_mat.set_shader_parameter("strength", 1.2 if on else 0.6)
	var k := clampf(1.0 - (_boom_at - t) / maxf(0.05, fuse), 0.0, 1.0)
	_body.scale = Vector3.ONE * (1.0 + 0.18 * k)
	_body.position = Vector3(randf_range(-0.015, 0.015), randf_range(-0.015, 0.015), 0) * k
