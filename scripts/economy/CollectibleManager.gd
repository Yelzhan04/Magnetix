class_name CollectibleManager
extends Node
## Монеты, энергосферы, редкие кристаллы и бонусы на трассе.
## Предметы — лёгкие записи (не узлы физики): проверка подбора по расстоянию, только рядом с шаром.
## Монеты вращаются шейдером (CPU не тратится). Бонус «Магнит» притягивает монеты.
## Монеты/сферы/кристаллы копятся за забег и сохраняются только после победы.

signal picked(kind: String, value: int, at: Vector2)
signal powerup_picked(kind: String, at: Vector2)
signal orbs_changed(bank: int)

const PICK_R := {"coin": 34.0, "orb": 38.0, "crystal": 42.0, "powerup": 44.0}
const POWERUPS := ["health", "shield", "magnet", "speed", "slowmo", "double", "phase", "pulse"]

var player: MagnetBall
var magnet_radius := 0.0
var coin_mult := 1
var coins := 0
var orbs := 0
var orb_bank := 0
var crystals := 0
var coins_total := 0

var _items: Array[Dictionary] = []
var _cursor := 0
var _t := 0.0


func _ready() -> void:
	add_to_group(&"collectibles")


func clear() -> void:
	for it in _items:
		if it.has("view") and is_instance_valid(it["view"]):
			it["view"].queue_free()
	_items.clear()
	_cursor = 0


## Добавить предмет. kind: coin / orb / crystal / powerup (тогда sub — вид бонуса).
func add_item(kind: String, pos: Vector2, sub: String = "") -> void:
	var it := {"kind": kind, "pos": pos, "sub": sub, "alive": true}
	if kind == "coin":
		coins_total += 1
	if Stage3D.current:
		it["view"] = _make_view(kind, sub, pos)
	_items.append(it)


## Отсортировать по ходу трассы (вызывается после сборки уровня).
func finalize() -> void:
	_items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["pos"].y > b["pos"].y)
	_cursor = 0


func count_alive(kind: String) -> int:
	var n := 0
	for it in _items:
		if it["alive"] and it["kind"] == kind:
			n += 1
	return n


## Живые предметы на отрезке трассы y_top..y_bottom (для автопилота и тестов).
func items_between(y_top: float, y_bottom: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var i := maxi(0, _cursor - 1)
	while i < _items.size():
		var it := _items[i]
		i += 1
		var y: float = it["pos"].y
		if y > y_bottom:
			continue
		if y < y_top:
			break
		if it["alive"]:
			out.append(it)
	return out


## Монеты за механику мира (разбитый ящик, пробитая стена) — сразу в счёт, без предмета на трассе.
func award_coins(n: int, at: Vector2) -> void:
	if n <= 0:
		return
	coins += n * coin_mult
	AudioManager.play("coin", -4.0, 1.15, 0.02)
	picked.emit("coin", n * coin_mult, at)


func consume_orbs(n: int) -> void:
	orb_bank = maxi(0, orb_bank - n)
	orbs_changed.emit(orb_bank)


func _make_view(kind: String, sub: String, pos: Vector2) -> Node3D:
	var th := Stage3D.current.theme
	var root := Node3D.new()
	root.position = Theme3D.to3d(pos, 0.05)
	match kind:
		"coin":
			var m := th.mi(th.cyl_mesh(0.18, 0.18, 0.05, 20), th.mat_coin(), Vector3.ZERO, root)
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		"orb":
			var core := th.mi(th.sphere_mesh(0.13, 16), th.mat_neon(th.c_special.lightened(0.3), 3.0), Vector3.ZERO, root)
			core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var shell := th.mi(th.sphere_mesh(0.22, 20), _orb_shell(th), Vector3.ZERO, root)
			shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var ring := th.mi(th.torus_mesh(0.25, 0.28, 24), th.mat_neon(th.c_special, 2.0), Vector3.ZERO, root)
			ring.name = "Ring"
		"crystal":
			var c := th.mi(th.crystal_mesh(0.17, 0.32), _crystal_mat(th), Vector3(0, 0, 0.1), root)
			c.name = "Gem"
			var g := th.mi(th.quad_mesh(Vector2(1.0, 1.0)), th.new_glow(Color("6ffcff"), 2, 0.6), Vector3(0, 0, -0.2), root)
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		"powerup":
			_powerup_view(th, sub, root)
	Stage3D.current.add_view(root)
	return root


func _orb_shell(th: Theme3D) -> ShaderMaterial:
	if not th._mats.has("orb_shell"):
		th._mats["orb_shell"] = th.new_field(th.c_special, 1.5, 1.4, 0.0)
	return th._mats["orb_shell"]


func _crystal_mat(th: Theme3D) -> StandardMaterial3D:
	if not th._mats.has("crystal"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.55, 1.0, 0.95, 0.85)
		m.metallic = 0.3
		m.roughness = 0.02
		m.emission_enabled = true
		m.emission = Color("4dfff0")
		m.emission_energy_multiplier = 1.6
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		th._mats["crystal"] = m
	return th._mats["crystal"]


## Цвет и иконка бонуса (HUD рисует такие же).
static func powerup_color(th: Theme3D, sub: String) -> Color:
	match sub:
		"health":
			return th.c_green
		"shield":
			return Color("5ad7ff")
		"magnet":
			return th.c_gold
		"speed":
			return Color("ff8a1f")
		"slowmo":
			return Color("6b8cff")
		"double":
			return Color("ffe14d")
		"phase":
			return th.c_special
		"pulse":
			return Color("29ffd1")
	return Color.WHITE


func _powerup_view(th: Theme3D, sub: String, root: Node3D) -> void:
	var c := powerup_color(th, sub)
	# Шестигранный жетон с ободком и парящим значком
	var token := th.mi(th.cyl_mesh(0.3, 0.3, 0.08, 6), th.mat_metal(c.darkened(0.55), 0.25), Vector3.ZERO, root)
	token.rotation.x = PI * 0.5
	var rim := th.mi(th.torus_mesh(0.3, 0.34, 6), th.mat_neon(c, 2.4), Vector3(0, 0, 0.02), root)
	rim.rotation.x = PI * 0.5
	var g := th.mi(th.quad_mesh(Vector2(1.3, 1.3)), th.new_glow(c, 2, 0.7), Vector3(0, 0, -0.18), root)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var icon := Node3D.new()
	icon.name = "Icon"
	icon.position.z = 0.12
	root.add_child(icon)
	var bright := th.mat_neon(c.lightened(0.35), 2.6)
	match sub:
		"health":
			th.mi(th.box_mesh(Vector3(0.3, 0.09, 0.06)), bright, Vector3.ZERO, icon)
			th.mi(th.box_mesh(Vector3(0.09, 0.3, 0.06)), bright, Vector3.ZERO, icon)
		"shield":
			var dome := th.mi(th.sphere_mesh(0.17, 16), th.new_field(c, 1.2, 1.6, 2.0), Vector3.ZERO, icon)
			dome.scale = Vector3(1, 1, 0.6)
			th.mi(th.torus_mesh(0.15, 0.18, 20), bright, Vector3.ZERO, icon).rotation.x = PI * 0.5
		"magnet":
			for sx in [-1.0, 1.0]:
				th.mi(th.box_mesh(Vector3(0.07, 0.22, 0.06)), bright, Vector3(sx * 0.1, 0.02, 0), icon)
				th.mi(th.box_mesh(Vector3(0.07, 0.06, 0.065)), th.mat_neon(Color.WHITE, 2.0), Vector3(sx * 0.1, 0.12, 0), icon)
			th.mi(th.box_mesh(Vector3(0.27, 0.07, 0.06)), bright, Vector3(0, -0.1, 0), icon)
		"speed":
			for k in 2:
				for sx in [-1.0, 1.0]:
					var b := th.mi(th.box_mesh(Vector3(0.05, 0.17, 0.06)), bright, Vector3(sx * 0.055, -0.06 + k * 0.12, 0), icon)
					b.rotation.z = sx * 0.75
		"slowmo":
			th.mi(th.torus_mesh(0.14, 0.17, 20), bright, Vector3.ZERO, icon).rotation.x = PI * 0.5
			th.mi(th.box_mesh(Vector3(0.03, 0.11, 0.05)), bright, Vector3(0, 0.05, 0), icon)
			var h := th.mi(th.box_mesh(Vector3(0.08, 0.03, 0.05)), bright, Vector3(0.04, 0, 0), icon)
			h.rotation.z = -0.3
		"double":
			var l := th.label("x2", 80, c.lightened(0.4), icon, Vector3.ZERO, Color(0, 0, 0, 0.7))
			l.pixel_size = 0.004
		"phase":
			var ghost := th.mi(th.sphere_mesh(0.15, 16), th.new_field(c, 0.8, 1.8, 3.0), Vector3.ZERO, icon)
			ghost.scale = Vector3(1, 1.2, 0.8)
			th.mi(th.sphere_mesh(0.07, 10), bright, Vector3(0.1, 0.1, 0.05), icon)
		"pulse":
			for k in 3:
				th.mi(th.torus_mesh(0.05 + k * 0.06, 0.07 + k * 0.06, 20), bright, Vector3.ZERO, icon).rotation.x = PI * 0.5


func _physics_process(delta: float) -> void:
	_t += delta
	if player == null or not player.alive:
		return
	var pp := player.global_position
	# Предметы далеко позади больше не проверяем
	while _cursor < _items.size() and _items[_cursor]["pos"].y > pp.y + 400.0:
		_cursor += 1
	var i := _cursor
	while i < _items.size():
		var it := _items[i]
		i += 1
		var pos: Vector2 = it["pos"]
		if pos.y < pp.y - 1400.0:
			break
		if not it["alive"]:
			continue
		var d := pos.distance_to(pp)
		if magnet_radius > 0.0 and it["kind"] in ["coin", "orb", "crystal"] and d < magnet_radius:
			# Магнит: предмет летит к шару, ускоряясь
			var sp := lerpf(600.0, 1400.0, 1.0 - d / magnet_radius)
			pos = pos.move_toward(pp, sp * delta)
			it["pos"] = pos
			d = pos.distance_to(pp)
			if it.has("view"):
				it["view"].position = Theme3D.to3d(pos, 0.05)
		if d < PICK_R[it["kind"]] + player.radius * 0.5:
			_pick(it)


func _pick(it: Dictionary) -> void:
	it["alive"] = false
	var pos: Vector2 = it["pos"]
	var th := Stage3D.current.theme if Stage3D.current else null
	if it.has("view") and is_instance_valid(it["view"]):
		var v: Node3D = it["view"]
		var at := v.global_position
		v.queue_free()
		it.erase("view")
		if th:
			match it["kind"]:
				"coin":
					Vfx.burst(at, th.c_gold, 10, 2.0, 0.35, 0.06)
				"orb":
					Vfx.burst(at, th.c_special.lightened(0.3), 18, 2.5, 0.5, 0.08)
					Vfx.shock(at, th.c_special, 0.9, 0.35)
				"crystal":
					Vfx.burst(at, Color("6ffcff"), 30, 3.5, 0.7, 0.09)
					Vfx.shards(at, Color("6ffcff"), 10, 3.0, 0.05, true)
					Vfx.flash(at, Color("6ffcff"), 6.0, 3.0, 0.4)
				"powerup":
					var c := powerup_color(th, it["sub"])
					Vfx.burst(at, c, 24, 3.0, 0.5, 0.09)
					Vfx.shock(at, c, 1.4, 0.4)
	match it["kind"]:
		"coin":
			coins += coin_mult
			AudioManager.play("coin", -6.0, 1.0, 0.02)
			picked.emit("coin", coin_mult, pos)
		"orb":
			orbs += 1
			orb_bank += 1
			AudioManager.play("orb", -4.0)
			orbs_changed.emit(orb_bank)
			picked.emit("orb", 1, pos)
		"crystal":
			crystals += 1
			AudioManager.play("crystal", -2.0)
			if Stage3D.current:
				Stage3D.current.zoom_punch(5.0)
			picked.emit("crystal", 1, pos)
		"powerup":
			AudioManager.play("powerup", -3.0)
			powerup_picked.emit(it["sub"], pos)


func _process(_delta: float) -> void:
	# Лёгкая анимация «парения» только видимых особых предметов (монеты крутит шейдер)
	if Stage3D.current == null or player == null:
		return
	var i := maxi(0, _cursor - 2)
	var py := player.global_position.y
	while i < _items.size():
		var it := _items[i]
		i += 1
		if it["pos"].y < py - 2600.0:
			break
		if not it["alive"] or not it.has("view") or it["kind"] == "coin":
			continue
		var v: Node3D = it["view"]
		v.position.z = 0.05 + 0.06 * sin(_t * 3.0 + it["pos"].y * 0.01)
		match it["kind"]:
			"orb":
				v.get_node("Ring").rotation = Vector3(_t * 2.0, _t * 1.3, 0)
			"crystal":
				v.get_node("Gem").rotation.z = _t * 1.5
			"powerup":
				v.get_node("Icon").rotation.y = sin(_t * 2.0) * 0.5
