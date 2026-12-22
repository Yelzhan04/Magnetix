class_name CollectibleManager
extends Node
## Монеты, энергосферы, редкие кристаллы и бонусы на трассе.
## Предметы — лёгкие записи (не узлы физики): проверка подбора по расстоянию, только рядом с шаром.
## Монеты вращаются шейдером (CPU не тратится). Бонус «Магнит» притягивает монеты.
## Монеты/сферы/кристаллы копятся за забег и сохраняются только после победы.

signal picked(kind: String, value: int, at: Vector2)
signal powerup_picked(kind: String, at: Vector2)
signal orbs_changed(bank: int)
## v8: цепочка монет собрана целиком (ни одной не пропущено). bonus — монеты сверху.
signal chain_done(count: int, bonus: int, at: Vector2)
## Цепочка оборвалась (монета осталась позади) — для подсказок и статистики.
signal chain_broken(got: int, count: int)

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
## Монеты рисуются кусками-MultiMesh: один вызов отрисовки на ~24 монеты (вместо одного на монету).
var _coin_chunks: Array[MultiMeshInstance3D] = []
var _chunked := false
const CHUNK_MAX := 24
const CHUNK_SPAN := 900.0


func _ready() -> void:
	add_to_group(&"collectibles")


func clear() -> void:
	for it in _items:
		if it.has("view") and is_instance_valid(it["view"]):
			it["view"].queue_free()
	_items.clear()
	chains.clear()
	chains_done = 0
	_cursor = 0
	_free_chunks()
	_chunked = false


## Цепочки монет: id → {"n": сколько, "got": собрано, "broken": пропущена ли}.
var chains: Array[Dictionary] = []
var chains_done := 0


## Новая цепочка из n монет (фигура «coins» в уровне). Возвращает её номер.
func new_chain(n: int) -> int:
	chains.append({"n": n, "got": 0, "broken": false})
	return chains.size() - 1


## Бонус за цепочку: половина её монет сверху, не меньше 2. [ДОГАДКА]
static func chain_bonus(n: int) -> int:
	return maxi(2, n / 2)


## Добавить предмет. kind: coin / orb / crystal / powerup (тогда sub — вид бонуса).
## chain ≥ 0 — монета из цепочки (см. new_chain).
func add_item(kind: String, pos: Vector2, sub: String = "", chain: int = -1) -> void:
	var it := {"kind": kind, "pos": pos, "sub": sub, "alive": true}
	if chain >= 0:
		it["chain"] = chain
	if kind == "coin":
		coins_total += 1
	# Монеты до finalize() собираются в MultiMesh-куски; поздние — отдельным видом
	if Stage3D.current and (kind != "coin" or _chunked):
		it["view"] = _make_view(kind, sub, pos)
	_items.append(it)


## Бесконечный забег: забыть предметы позади y_behind (2D, позади шара — больше y).
## После этого нужен finalize() — он пересоберёт куски монет.
func prune_behind(y_behind: float) -> void:
	var keep: Array[Dictionary] = []
	for it in _items:
		if it["pos"].y > y_behind:
			_miss(it)
			if it.has("view") and is_instance_valid(it["view"]):
				it["view"].queue_free()
		else:
			keep.append(it)
	_items = keep


## Отсортировать по ходу трассы (вызывается после сборки уровня).
func finalize() -> void:
	_items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["pos"].y > b["pos"].y)
	_cursor = 0
	_build_coin_chunks()


func _free_chunks() -> void:
	for c in _coin_chunks:
		if is_instance_valid(c):
			c.queue_free()
	_coin_chunks.clear()


func _build_coin_chunks() -> void:
	_free_chunks()
	if Stage3D.current == null:
		return
	_chunked = true
	var group: Array[Dictionary] = []
	for it in _items:
		if it["kind"] != "coin" or not it["alive"]:
			continue
		if it.has("view"):   # добавлена после первого finalize() — переносим в кусок
			if is_instance_valid(it["view"]):
				it["view"].queue_free()
			it.erase("view")
		if not group.is_empty() and (group.size() >= CHUNK_MAX or group[0]["pos"].y - it["pos"].y > CHUNK_SPAN):
			_make_chunk(group)
			group = []
		group.append(it)
	if not group.is_empty():
		_make_chunk(group)


func _make_chunk(group: Array[Dictionary]) -> void:
	var th := Stage3D.current.theme
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = Models3D.coin_mesh(th.kind)
	mm.instance_count = group.size()
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = th.mat_coin()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var art := ArtPack.texture("items/coin.svg")   # v9: своя монета из art/ — спрайты лицом к камере
	if art:
		var spr := ArtPack.sprite3d(art, 0.46)
		mm.mesh = spr.mesh
		mmi.material_override = spr.material_override
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spr.free()
	mmi.set_meta("kind", "Coin")
	for i in group.size():
		var it := group[i]
		it["chunk"] = mmi
		it["ci"] = i
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Theme3D.to3d(it["pos"], 0.05)))
	_coin_chunks.append(mmi)
	Stage3D.current.add_view(mmi)


func _set_chunk_pos(it: Dictionary, pos: Vector2, hidden: bool = false) -> void:
	var mmi: MultiMeshInstance3D = it["chunk"]
	if not is_instance_valid(mmi):
		return
	var b := Basis.from_scale(Vector3.ZERO) if hidden else Basis.IDENTITY
	mmi.multimesh.set_instance_transform(int(it["ci"]), Transform3D(b, Theme3D.to3d(pos, 0.05)))


## Сколько предметов в списке (QA: бесконечный забег должен их убирать).
func item_count() -> int:
	return _items.size()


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
	root.set_meta("kind", kind.capitalize())
	# v9: свой рисунок предмета из art/…/items/<kind>.svg (пак графики) — плоский спрайт лицом к камере
	var art := ArtPack.texture("items/%s.svg" % (("powerup_" + sub) if kind == "powerup" else kind))
	if art:
		var sp := ArtPack.sprite3d(art, {"coin": 0.46, "orb": 0.62, "crystal": 0.62}.get(kind, 0.95))
		sp.name = "Art"
		root.add_child(sp)
		Stage3D.current.add_view(root)
		return root
	match kind:
		"coin":
			var m := th.mi(Models3D.coin_mesh(th.kind), th.mat_coin(), Vector3.ZERO, root)
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		"orb":
			var shape: Mesh = th.sphere_mesh(0.13, 16)
			match th.kind:
				"space": shape = th.crystal_mesh(0.15,0.37)
				"deco": shape = th.gear_mesh(0.16,8,0.07)
				"toon": shape = th.star_mesh(5,0.20,0.11)
				"plastic": shape = th.box_mesh(Vector3.ONE*0.21)
			var core := th.mi(shape, th.mat_neon(th.c_special.lightened(0.22), 1.65), Vector3.ZERO, root)
			core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var shell := th.mi(th.sphere_mesh(0.22, 20), _orb_shell(th), Vector3.ZERO, root)
			shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var ring := th.mi(th.torus_mesh(0.245, 0.275, 24), th.mat_neon(th.c_special, 1.45), Vector3.ZERO, root)
			ring.name = "Ring"
		"crystal":
			var tilt := Node3D.new()   # наклон к камере — видны грани коронки, а не одна площадка
			tilt.name = "Tilt"
			tilt.rotation.x = -0.55
			tilt.position = Vector3(0, 0, 0.12)
			root.add_child(tilt)
			var c := th.mi(Models3D.gem_mesh(0.215, 0.09, 0.31), _crystal_mat(th), Vector3.ZERO, tilt)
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
		m.albedo_color = Color(0.5, 0.95, 1.0, 0.9)
		m.metallic = 0.7
		m.roughness = 0.06
		m.emission_enabled = true
		m.emission = Color("4dfff0")
		m.emission_energy_multiplier = 0.55   # v10: грани видны, а не одно сплошное свечение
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
	# Корпус бонуса в стиле мира (спека §8): неон, парящие сферы, комикс, золотая механика, заводской модуль.
	# Подвижная часть корпуса — узел "Spin" (крутится или пульсирует, см. _process).
	match th.kind:
		"space":
			_pu_space(th, c, root)
		"toon":
			_pu_toon(th, c, root)
		"deco":
			_pu_deco(th, c, root)
		"plastic":
			_pu_factory(th, c, root)
		_:
			_pu_neon(th, c, root)
	var icon := Node3D.new()
	icon.name = "Icon"
	icon.position.z = 0.12
	root.add_child(icon)
	# v10: объёмные значки с фаской (Models3D) вместо собранных из коробок; глянец с лёгким свечением
	var toon := th.kind == "toon"   # поп-арт: белые значки с тонким чёрным контуром на цветном диске
	var bright := th.mat_gloss(Color(1, 0.98, 0.94) if toon else c.lightened(0.18), 0.38, toon)
	var white := th.mat_gloss(c.lightened(0.2) if toon else Color(0.96, 0.97, 1.0), 0.35, toon)
	match sub:
		"health":
			th.mi(Models3D.extrude("pu_cross", Models3D.cross_outline(0.17, 0.058), 0.07, 0.022), bright, Vector3(0, 0, -0.03), icon)
		"shield":
			th.mi(Models3D.extrude("pu_shield", Models3D.shield_outline(0.15), 0.06, 0.022), white, Vector3(0, 0.02, -0.03), icon)
			th.mi(Models3D.extrude("pu_shield_in", Models3D.shield_outline(0.095), 0.04, 0.014), bright, Vector3(0, 0.02, 0.02), icon)
		"magnet":
			th.mi(Models3D.extrude("pu_magnet", Models3D.horseshoe_outline(0.165, 0.075, 0.05), 0.07, 0.02), bright, Vector3(0, -0.03, -0.03), icon)
			var tip := Models3D.extrude("pu_magnet_tip", Models3D.rounded_rect(0.045, 0.033, 0.01), 0.07, 0.018)
			for sx in [-1.0, 1.0]:
				th.mi(tip, white, Vector3(sx * 0.12, 0.055, -0.03), icon)
		"speed":
			var chev := Models3D.extrude("pu_chevron", Models3D.chevron_outline(0.15, 0.075, 0.07), 0.07, 0.02)
			th.mi(chev, bright, Vector3(0, 0.07, -0.03), icon)
			th.mi(chev, bright, Vector3(0, -0.07, -0.03), icon)
		"slowmo":
			th.mi(Models3D.ring_mesh("pu_clock", 0.18, 0.13, 0.07, 0.02), bright, Vector3(0, 0, -0.03), icon)
			th.mi(Models3D.extrude("pu_hand_m", Models3D.rounded_rect(0.018, 0.06, 0.014), 0.05, 0.012), white, Vector3(0, 0.045, -0.02), icon)
			var h := th.mi(Models3D.extrude("pu_hand_h", Models3D.rounded_rect(0.018, 0.045, 0.014), 0.05, 0.012), white, Vector3(0.03, -0.012, -0.02), icon)
			h.rotation.z = -1.25
			th.mi(Models3D.extrude("pu_hub", Models3D.rounded_rect(0.026, 0.026, 0.024, 3), 0.06, 0.014), bright, Vector3(0, 0, -0.02), icon)
		"double":
			var tm := TextMesh.new()
			tm.text = "x2"
			tm.font = Theme3D._letter_font()
			tm.font_size = 72
			tm.pixel_size = 0.0042
			tm.depth = 0.06
			tm.curve_step = 0.6
			th.mi(tm, th.mat_gloss(Color(1, 0.98, 0.94) if toon else c.lightened(0.3), 0.55, true), Vector3(0, 0.0, 0.0), icon)
		"phase":
			var ghost := th.mi(th.sphere_mesh(0.15, 16), th.new_field(c, 0.8, 1.8, 3.0), Vector3.ZERO, icon)
			ghost.scale = Vector3(1, 1.2, 0.8)
			th.mi(th.sphere_mesh(0.07, 12), bright, Vector3(0.1, 0.1, 0.05), icon)
		"pulse":
			for k in 3:
				th.mi(Models3D.ring_mesh("pu_pulse_%d" % k, 0.075 + k * 0.06, 0.05 + k * 0.06, 0.05, 0.012, 24 + k * 6),
						th.mat_gloss(Color(1, 0.98, 0.94) if toon else c.lightened(0.3), 0.55 - k * 0.12, toon), Vector3(0, 0, -0.03 + k * 0.012), icon)


## Узел подвижной части корпуса: anim "spin" (вращение по Z) или "pulse" (пульсация).
func _pu_spin(root: Node3D, anim: String, speed: float) -> Node3D:
	var n := Node3D.new()
	n.name = "Spin"
	n.set_meta("anim", anim)
	n.set_meta("speed", speed)
	root.add_child(n)
	return n


## Классика: шестигранный жетон с неоновым ободком и наклонённым неоновым кольцом-орбитой.
func _pu_neon(th: Theme3D, c: Color, root: Node3D) -> void:
	var token := th.mi(th.cyl_mesh(0.3, 0.3, 0.08, 6), th.mat_metal(c.darkened(0.55), 0.25), Vector3.ZERO, root)
	token.rotation.x = PI * 0.5
	var rim := th.mi(th.torus_mesh(0.3, 0.34, 6), th.mat_neon(c, 2.4), Vector3(0, 0, 0.02), root)
	rim.rotation.x = PI * 0.5
	var g := th.mi(th.quad_mesh(Vector2(1.3, 1.3)), th.new_glow(c, 2, 0.7), Vector3(0, 0, -0.18), root)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var spin := _pu_spin(root, "spin", 2.2)
	var orbit := th.mi(th.torus_mesh(0.44, 0.46, 32), th.mat_neon(c.lightened(0.2), 2.0), Vector3.ZERO, spin)
	orbit.rotation.x = 1.2


## Sci-Fi: значок в прозрачном энергетическом пузыре, вокруг летают три сферы.
func _pu_space(th: Theme3D, c: Color, root: Node3D) -> void:
	var bubble := th.mi(th.sphere_mesh(0.3, 20), th.new_field(c, 1.6, 1.4, 0.0), Vector3(0, 0, 0.08), root)
	bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var g := th.mi(th.quad_mesh(Vector2(1.4, 1.4)), th.new_glow(c, 2, 0.8), Vector3(0, 0, -0.18), root)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var spin := _pu_spin(root, "spin", 1.6)
	spin.rotation.x = 0.5
	var orb := th.mat_neon(c.lightened(0.45), 3.0)
	for k in 3:
		var a := TAU * k / 3.0
		th.mi(th.sphere_mesh(0.055, 10), orb, Vector3(cos(a) * 0.42, sin(a) * 0.42, 0.08), spin)
	Theme3D.merge(spin)


## Поп-арт: комикс-«бабах» с чёрным контуром, цветной круг в центре; пульсирует.
func _pu_toon(th: Theme3D, c: Color, root: Node3D) -> void:
	var spin := _pu_spin(root, "pulse", 6.0)
	th.mi(th.star_mesh(12, 0.5, 0.33), _flat_mat(Color(0.06, 0.04, 0.1)), Vector3(0, 0, -0.01), spin)
	th.mi(th.star_mesh(12, 0.44, 0.29), _flat_mat(Color("fff27a")), Vector3(0, 0, 0.0), spin)
	var disc := th.mi(th.cyl_mesh(0.22, 0.22, 0.04, 24), _flat_mat(c), Vector3(0, 0, 0.03), root)
	disc.rotation.x = PI * 0.5
	var ring := th.mi(th.torus_mesh(0.21, 0.25, 24), _flat_mat(Color(0.06, 0.04, 0.1)), Vector3(0, 0, 0.04), root)
	ring.rotation.x = PI * 0.5


## Ар-деко: золотая шестерёнка вокруг чёрного эмалевого диска, медленно вращается.
func _pu_deco(th: Theme3D, c: Color, root: Node3D) -> void:
	var spin := _pu_spin(root, "spin", 0.9)
	var gold := th._std("pu_gold", func(m: StandardMaterial3D) -> void:
		m.albedo_color = th.c_gold
		m.metallic = 0.75
		m.roughness = 0.3
		m.emission_enabled = true
		m.emission = th.c_gold
		m.emission_energy_multiplier = 0.35)
	th.mi(th.gear_mesh(0.3, 12, 0.07), gold, Vector3.ZERO, spin)
	var disc := th.mi(th.cyl_mesh(0.23, 0.23, 0.08, 24), th.mat_metal(Color(0.04, 0.035, 0.03), 0.15), Vector3(0, 0, 0.02), root)
	disc.rotation.x = PI * 0.5
	var rim := th.mi(th.torus_mesh(0.2, 0.225, 24), th.mat_neon(c, 1.6), Vector3(0, 0, 0.065), root)
	rim.rotation.x = PI * 0.5
	var g := th.mi(th.quad_mesh(Vector2(1.2, 1.2)), th.new_glow(th.c_gold, 2, 0.45), Vector3(0, 0, -0.18), root)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Завод: металлический модуль с жёлтой рамкой и болтами по углам, сигнальная лампа сверху.
func _pu_factory(th: Theme3D, c: Color, root: Node3D) -> void:
	th.mi(th.box_mesh(Vector3(0.56, 0.56, 0.12)), th.mat_metal(Color(0.24, 0.26, 0.3), 0.45), Vector3(0, 0, -0.02), root)
	var frame := Node3D.new()
	root.add_child(frame)
	var yellow := th.mat_metal(Color("f7c613"), 0.5)
	for sy in [-1.0, 1.0]:
		th.mi(th.box_mesh(Vector3(0.58, 0.06, 0.05)), yellow, Vector3(0, sy * 0.26, 0.05), frame)
		th.mi(th.box_mesh(Vector3(0.06, 0.46, 0.05)), yellow, Vector3(sy * 0.26, 0, 0.05), frame)
	Theme3D.merge(frame)
	var bolts := Node3D.new()
	root.add_child(bolts)
	var steel := th.mat_metal(Color(0.7, 0.72, 0.76), 0.3)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var b := th.mi(th.cyl_mesh(0.035, 0.035, 0.04, 6), steel, Vector3(sx * 0.26, sy * 0.26, 0.09), bolts)
			b.rotation.x = PI * 0.5
	Theme3D.merge(bolts)
	var lamp := th.mi(th.box_mesh(Vector3(0.2, 0.05, 0.05)), th.mat_neon(c, 2.2), Vector3(0, 0.33, 0.04), root)
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static var _flat_mats := {}


func _flat_mat(c: Color) -> StandardMaterial3D:
	var key := c.to_html()
	if not _flat_mats.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = c
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_flat_mats[key] = m
	return _flat_mats[key]


func _physics_process(delta: float) -> void:
	_t += delta
	if player == null or not player.alive:
		return
	var pp := player.global_position
	# Предметы далеко позади больше не проверяем
	while _cursor < _items.size() and _items[_cursor]["pos"].y > pp.y + 400.0:
		_miss(_items[_cursor])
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
			elif it.has("chunk"):
				_set_chunk_pos(it, pos)
		if d < PICK_R[it["kind"]] + player.radius * 0.5:
			_pick(it)


## Предмет остался позади живым: монета из цепочки рвёт цепочку.
func _miss(it: Dictionary) -> void:
	if not it["alive"] or not it.has("chain"):
		return
	var ch: Dictionary = chains[int(it["chain"])]
	if not ch["broken"]:
		ch["broken"] = true
		if int(ch["got"]) > 0:
			chain_broken.emit(int(ch["got"]), int(ch["n"]))


func _pick(it: Dictionary) -> void:
	it["alive"] = false
	var pos: Vector2 = it["pos"]
	var th := Stage3D.current.theme if Stage3D.current else null
	var has_view: bool = it.has("view") and is_instance_valid(it["view"])
	if has_view or it.has("chunk"):
		var at := Theme3D.to3d(pos, 0.05)
		if has_view:
			var v: Node3D = it["view"]
			at = v.global_position
			v.queue_free()
			it.erase("view")
		else:
			_set_chunk_pos(it, pos, true)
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
			# Звон монеты чуть выше с каждой монетой цепочки — слышно, что она «копится»
			var pitch := 1.0
			if it.has("chain"):
				var ch: Dictionary = chains[int(it["chain"])]
				ch["got"] = int(ch["got"]) + 1
				if not ch["broken"]:
					pitch = 1.0 + 0.04 * minf(12.0, float(ch["got"]))
			AudioManager.play("coin", -6.0, pitch, 0.02)
			picked.emit("coin", coin_mult, pos)
			if it.has("chain"):
				var c2: Dictionary = chains[int(it["chain"])]
				if not c2["broken"] and int(c2["got"]) >= int(c2["n"]):
					var bonus := chain_bonus(int(c2["n"])) * coin_mult
					coins += bonus
					chains_done += 1
					AudioManager.play("star", -6.0, 1.3)
					chain_done.emit(int(c2["n"]), bonus, pos)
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
		var art := v.get_node_or_null("Art")
		if art:   # v9: свой рисунок из art/ — лёгкая пульсация
			var k := 1.0 + 0.05 * sin(_t * 4.0 + it["pos"].y * 0.01)
			art.scale = Vector3(k, k, 1.0)
			continue
		match it["kind"]:
			"orb":
				v.get_node("Ring").rotation = Vector3(_t * 2.0, _t * 1.3, 0)
			"crystal":
				v.get_node("Tilt/Gem").rotation.z = _t * 1.5
			"powerup":
				v.get_node("Icon").rotation.y = sin(_t * 2.0) * 0.5
				var spin := v.get_node_or_null("Spin")
				if spin:
					if spin.get_meta("anim") == "pulse":
						var k := 1.0 + 0.08 * sin(_t * float(spin.get_meta("speed")))
						spin.scale = Vector3(k, k, 1.0)
					else:
						spin.rotation.z = _t * float(spin.get_meta("speed"))
