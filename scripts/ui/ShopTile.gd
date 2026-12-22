class_name ShopTile
extends Button
## Карточка магазина: предмет, комплект или коллекция мира. Рисунок — снимок модели из атласа
## art/shop/thumbs.png (шары, ауры, компаньоны) или фигуры эффекта (FxShapes), рамка цвета
## редкости, название, цена или статус. Мифические карточки с переливом и лучами.
## Перерисовывается только то, что видно в прокрутке (live), — остальные карточки стоят.

const GOLD := Color("ffd34d")
const ART := 150.0        # сторона рисунка

var skin: Dictionary          # предмет каталога, комплект ({"cat": "sets"}) или коллекция ({"cat": "collections"})
var selected := false:
	set(v):
		selected = v
		queue_redraw()
var live := true
var st: TrackStyle
var _t := randf() * 6.0
var _skip := 0.0

static var _atlas: Texture2D
static var _map := {}


func _init(s: TrackStyle, it: Dictionary) -> void:
	st = s
	skin = it
	flat = true
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(200, 262)
	for sname in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(sname, StyleBoxEmpty.new())


func _process(delta: float) -> void:
	_t += delta
	_skip += delta
	if live and _skip >= 0.032 and is_visible_in_tree():   # карточкам хватает 30 кадров
		_skip = 0.0
		queue_redraw()


func _draw() -> void:
	_paint(self)


## Рисунок на любом холсте: на экране (self) или в SVG (SvgPen, пак графики).
func _paint(ci) -> void:
	var cat := str(skin["cat"])
	if cat == "collections":
		_paint_collection(ci)
		return
	var is_set := cat == "sets"
	var r := Rect2(Vector2.ZERO, size)
	var rar := str(skin.get("rarity", "epic"))
	var mythic := rar == "mythic"
	var rc: Color = Catalog.RARITY_COLOR[rar]
	if mythic:
		rc = Color.from_hsv(fposmod(0.93 + 0.12 * sin(_t * 1.3), 1.0), 0.72, 1.0)
	var glow: Color = skin.get("glow_c", skin.get("c1_c", rc))
	var sb := UIKit.panel_style(rc if selected else Color(rc, 0.9 if mythic else 0.5), 24)
	sb.bg_color = st.ui_bg.lerp(glow, 0.16) if selected else st.ui_bg.lerp(rc, 0.05)
	sb.set_border_width_all(4 if selected or mythic else 2)
	if selected or mythic:
		sb.shadow_color = Color(rc, 0.5 if selected else 0.28 + 0.1 * sin(_t * 2.6))
		sb.shadow_size = 12
	ci.draw_style_box(sb, r)
	var id := str(skin["id"])
	var c := Vector2(size.x * 0.5, 18.0 + ART * 0.5)
	if mythic:
		_rays(ci, c, rc)
	var owned: bool
	var worn: bool
	var price: int
	if is_set:
		var total: int = (skin["items"] as Array).size()
		owned = Catalog.set_owned_count(id) == total
		worn = (skin["items"] as Array).all(func(i: String) -> bool: return Cosmetics.equipped(str(Catalog.item(i)["cat"])) == i)
		price = Catalog.set_price(id)
	else:
		owned = Cosmetics.owns(id)
		worn = Cosmetics.equipped(cat) == id
		price = int(skin.get("price", 0))
	var for_coins := is_set or Catalog.for_coins(skin)
	art(ci, skin, c, 1.0, _t)
	var can_buy := not owned and for_coins and SaveManager.coins() >= price
	if worn:
		UIKit.draw_icon(ci, "check", Rect2(Loc.mx(size.x, size.x - 46, 36), 10, 36, 36), Color("2fe08a"))
	elif not is_set and Catalog.is_new(skin):
		_badge(ci, Loc.t("SHOP_TAG_NEW"), size.x - 74.0, Color("ff3d6a"))
	if can_buy:
		_badge(ci, Loc.t("SHOP_TAG_BUY"), 10.0, Color(0.12, 0.75, 0.42, 0.78 + 0.22 * sin(_t * 4.0)))
	var f := st.font(800)
	var y := size.y - 74.0
	_line(ci, f, Catalog.set_title(id) if is_set else Catalog.title(skin), y, 22, st.ui_text)
	var sub := Loc.num("%d / %d" % [Catalog.set_owned_count(id), (skin["items"] as Array).size()]) if is_set else Loc.t("RARITY_" + rar)
	_line(ci, f, sub, y + 25, 17, rc.lightened(0.2))
	if owned:
		_line(ci, f, Loc.t("SHOP_OWNED"), y + 56, 21, Color(st.ui_text, 0.55))
	elif for_coins:
		var text := Loc.num(str(price))
		var ps := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24)
		var x0 := (size.x - ps.x - 32) * 0.5
		ci.draw_string(f, Vector2(x0, y + 57), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, GOLD if can_buy else Color(GOLD, 0.6))
		UIKit.draw_icon(ci, "coin", Rect2(x0 + ps.x + 6, y + 36, 26, 26), Color("ffc535") if can_buy else Color("ffc535", 0.6))
	else:
		UIKit.draw_icon(ci, "crown", Rect2(size.x * 0.5 - 15, y + 32, 30, 30), rc)


## Коллекция мира: награда, название, полоса и процент.
func _paint_collection(ci) -> void:
	var id := str(skin["id"])
	var master := id == "master"
	var reward := Catalog.item(Catalog.master if master else str(skin["reward"]))
	var rc: Color = reward["glow_c"]
	var p := {"have": Collections.completed(), "total": Collections.all().size()} if master else Collections.progress(id)
	var k := float(p["have"]) / maxf(1.0, p["total"])
	var ready := Collections.master_state() == "ready" if master else (Collections.state(id, "half") == "ready" or Collections.state(id, "full") == "ready")
	var sb := UIKit.panel_style(GOLD if ready else Color(rc, 0.6), 24)
	sb.bg_color = st.ui_bg.lerp(rc, 0.10)
	sb.set_border_width_all(4 if ready else 2)
	sb.shadow_color = Color(GOLD if ready else rc, 0.25 + (0.2 * sin(_t * 4.0) if ready else 0.0))
	sb.shadow_size = 12
	ci.draw_style_box(sb, Rect2(Vector2.ZERO, size))
	var at := Vector2(Loc.mx(size.x, 14, 140) + 70.0, size.y * 0.5)
	_rays(ci, at, rc, 0.8)
	art(ci, reward, at, 0.9, _t)
	if not Cosmetics.owns(str(reward["id"])):
		UIKit.draw_icon(ci, "lock", Rect2(at + Vector2(30, 26), Vector2(34, 34)), Color(1, 1, 1, 0.9))
	var x := 170.0
	var w := size.x - x - 24.0
	var f := st.font(900)
	Loc.card(ci, size.x, f, Vector2(x, 44), Loc.t("COL_MASTER") if master else Collections.title(id), w, 28, st.ui_text)
	Loc.card(ci, size.x, st.font(700), Vector2(x, 72), Loc.t("COL_REWARD", {"name": Catalog.title(reward)}), w, 19, rc.lightened(0.35))
	var bar := Rect2(Loc.mx(size.x, x, w), 90, w, 20)
	_pill(ci, bar, Color(1, 1, 1, 0.13))
	if k > 0.0:
		var bw := maxf(20.0, w * k)
		_pill(ci, Rect2(Loc.mx(size.x, x, bw), 90, bw, 20), Color("2fe08a") if k >= 1.0 else rc)
	var note := Loc.t("COL_CLAIM") if ready else (Loc.t("COL_DONE") if k >= 1.0 else Loc.num("%d / %d  ·  %d%%" % [p["have"], p["total"], floori(k * 100.0)]))
	Loc.card(ci, size.x, st.font(800), Vector2(x, 138), note, w, 21, GOLD if ready else Color(st.ui_text, 0.85))


static func _pill(ci, r: Rect2, c: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(int(r.size.y * 0.5))
	sb.anti_aliasing = true
	ci.draw_style_box(sb, r)


func _rays(ci, c: Vector2, col: Color, k: float = 1.0) -> void:
	for i in 9:
		var a := _t * 0.35 + i * TAU / 9.0
		ci.draw_colored_polygon(PackedVector2Array([c, c + Vector2.from_angle(a) * 86.0 * k, c + Vector2.from_angle(a + 0.3) * 86.0 * k]), Color(col, 0.13))


func _badge(ci, text: String, x: float, col: Color) -> void:
	var bx := Loc.mx(size.x, x, 64)
	st.box(ci, Rect2(bx, 10, 64, 28), col, 14)
	var f := Magnetism.font(800)
	var fs := Loc.fit(f, text, 17, 56.0, 9)
	ci.draw_string(f, Vector2(bx + 32.0 - Loc.text_width(f, text, fs) * 0.5, 30), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


func _line(ci, f: Font, text: String, y: float, fs: int, col: Color) -> void:
	var n := Loc.fit(f, text, int(fs * st.font_size_scale), size.x - 18.0, 11)
	ci.draw_string(f, Vector2((size.x - Loc.text_width(f, text, n)) * 0.5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, n, col)


# --- Рисунки предметов ----------------------------------------------------------

## Рисунок предмета с центром c, k — масштаб (1 = квадрат ART), alpha — для недостающих.
static func art(ci, it: Dictionary, c: Vector2, k: float, t: float, alpha: float = 1.0) -> void:
	var cat := str(it["cat"])
	if cat == "sets":
		_set_art(ci, it, c, t)
		return
	var glow: Color = it.get("glow_c", it.get("c1_c", Color.WHITE))
	if k >= 0.6:
		var g := ART * 0.92 * k
		ci.draw_texture_rect(Magnetism.glow_texture(), Rect2(c - Vector2(g, g) * 0.5, Vector2(g, g)), false, Color(glow, 0.38 * alpha))
	var region := thumb(str(it["id"]))
	if region.size.x > 0.0:
		var s := ART * k * (1.0 if cat != "pet" else 1.12)
		var bob := 3.0 * k * sin(t * 2.0)
		ci.draw_texture_rect_region(_atlas, Rect2(c - Vector2(s, s) * 0.5 + Vector2(0, bob), Vector2(s, s)), region, Color(1, 1, 1, alpha))
	elif cat == "ball":
		_ball_art(ci, it, c, k * 1.12, t, alpha)
	elif cat == "frame":
		var s := Vector2(86, 108) * k
		ci.draw_rect(Rect2(c - s * 0.5, s), Color(0.06, 0.09, 0.18, 0.9 * alpha))
		ci.draw_texture_rect(Magnetism.glow_texture(), Rect2(c - s * 0.4, s * 0.8), false, Color(glow, 0.5 * alpha))
		FrameFx.paint(ci, Rect2(c - s * 0.5, s), it)
	elif it.has("rib"):
		_trail_art(ci, it, c, k, t, alpha)
	elif it.has("steps"):
		_steps_art(ci, it, c, k, t, alpha)
	else:
		_old_fx_art(ci, it, c, k * 1.15, t, alpha)


## Ячейка атласа с моделью; пустая — у предмета нет снимка.
static func thumb(id: String) -> Rect2:
	if _map.is_empty():
		var p: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/shop/thumbs.json"))
		_map = p if typeof(p) == TYPE_DICTIONARY else {"index": {}}
		_atlas = load("res://art/shop/thumbs.png")
	if _atlas == null or not _map["index"].has(id):
		return Rect2()
	var i := int(_map["index"][id])
	var cell := float(_map["cell"])
	var cols := int(_map["cols"])
	return Rect2(Vector2(i % cols, i / cols) * cell, Vector2(cell, cell))


## След: лента своего рисунка и фигуры, которые летят вдоль неё.
static func _trail_art(ci, it: Dictionary, c: Vector2, k: float, t: float, al: float) -> void:
	var c1: Color = it["c1_c"]
	var c2: Color = it["c2_c"]
	var rib := str(it["rib"])
	var curve := func(u: float, off: float) -> Vector2:   # u: 0 хвост .. 1 голова
		return c + Vector2(lerpf(-66.0, 50.0, u), sin(u * 5.0 - t * 2.4) * 17.0 * (1.0 - u * 0.4) + off) * k
	var lines: Array = {"rainbow": [-14, -7, 0, 7, 14], "staff": [-16, -8, 0, 8, 16], "rails": [-9, 9], "split": [-9, 0, 9], "steps": [0], "none": [],
			"thin2": [-7, 7], "beads": [], "chainline": [0], "smoke": [0], "mist": [0], "dust": [-6, 6]}.get(rib, [0])
	var wide: float = {"thin": 4.0, "thin2": 3.0, "staff": 2.0, "rails": 4.0, "rainbow": 7.0, "split": 5.0, "dust": 6.0, "chainline": 5.0}.get(rib, 17.0)
	for li in lines.size():
		var col := c1 if li % 2 == 0 else c2
		if rib == "rainbow":
			col = Color.from_hsv(li / 5.0, 0.8, 1.0)
		elif rib == "split":
			col = [c2, Color.WHITE, c1][li]
		var prev := Vector2.ZERO
		for i in 15:
			var u := i / 14.0
			var spread: float = lines[li] * (lerpf(1.8, 0.2, u) if rib == "split" else 1.0)
			if rib in ["storm", "scribble", "rift"]:
				spread += (1.0 if i % 2 == 0 else -1.0) * (9.0 if rib != "scribble" else 13.0)
			var p: Vector2 = curve.call(u, spread)
			if rib == "steps":
				p = (p / (13.0 * k)).round() * 13.0 * k
			if i > 0 and not (rib == "chainline" and i % 2 == 0):
				ci.draw_line(prev, p, Color(col, al * ((0.25 + 0.75 * u) if rib not in ["mist", "smoke"] else 0.12 + 0.35 * u)), wide * k * (0.35 + 0.65 * u if wide > 8.0 else 1.0) * (0.45 if rib in ["storm", "rift", "scribble"] else 1.0), true)
			if rib == "rails" and li == 0 and i % 2 == 0:
				ci.draw_line(p, curve.call(u, 9.0), Color(c2, al), 4.0 * k, true)
			prev = p
	if rib == "beads":
		for i in 9:
			var u := (i + fposmod(t * 0.8, 1.0)) / 9.0
			ci.draw_circle(curve.call(u, 0.0), (4.0 + 6.0 * u) * k, Color(c1 if i % 2 else c2, al), true, -1.0, true)
	if rib == "dragon":
		FxShapes.draw(ci, "dragon", curve.call(1.0, 0.0), 34.0 * k, -PI * 0.5, c1, c2, al)
	var spr: Dictionary = it.get("spr", {})
	if not spr.is_empty():
		var shapes: Array = spr["s"]
		var n := 6
		for i in n:
			var u := fposmod((i - t * 0.9) / float(n), 1.0)
			var off := 15.0 * sin(i * 2.4)
			var turn: float = (t * 1.6 + i) if float(spr["spin"]) != 0.0 else 0.25 * sin(t * 3.0 + i)
			var fade := clampf(minf(u, 1.0 - u) * 5.0, 0.0, 1.0)
			var col := Color.from_hsv(fposmod(u + t * 0.2, 1.0), 0.45, 1.0) if spr.get("hue", false) else c1
			FxShapes.draw(ci, str(shapes[i % shapes.size()]), curve.call(u, off), (10.0 + 24.0 * float(spr["size"])) * k * 0.62, turn, col, c2, al * fade,
					absf(cos(t * 6.0 + i)) * 0.8 + 0.2 if spr["move"] == "flap" else 1.0)
	ci.draw_circle(curve.call(1.04, 0.0), 10.0 * k, Color(1, 1, 1, al), true, -1.0, true)


## Удар, переключение, победа: главная фигура рецепта и её осколки вокруг.
static func _steps_art(ci, it: Dictionary, c: Vector2, k: float, t: float, al: float) -> void:
	var c1: Color = it["c1_c"]
	var c2: Color = it["c2_c"]
	var cols := [Color.WHITE, c1, c2, Color.WHITE]
	var fig := {}
	var word := {}
	var small := ""
	var bolts := false
	var rings := 0
	for s: Dictionary in it["steps"]:
		match str(s["p"]):
			"figure":
				if fig.is_empty() or (float(s["r"]) > float(fig["r"]) and s["s"] not in ["rays", "bar"]):
					fig = s
			"word": word = s
			"halo", "spray", "rain":
				if small == "":
					small = str(s["s"])
			"bolts": bolts = true
			"shock", "burst": rings += 1
			"dragon": fig = {"s": "dragon", "r": 1.6, "c": 1, "c2": 2, "spin": 0}
			"beam":
				var bx := float(s.get("x", 0.0)) * 26.0
				ci.draw_rect(Rect2(c + Vector2(bx - 5, -58) * k, Vector2(10, 100) * k), Color(cols[int(s.get("c", 1))], 0.5 * al))
	var beat := 0.5 + 0.5 * sin(t * 3.0)
	if rings > 0 and fig.is_empty():
		ci.draw_arc(c, (26.0 + 18.0 * beat) * k, 0, TAU, 36, Color(c1, al * (1.0 - 0.6 * beat)), 5.0 * k, true)
	if small != "":
		var n := 8
		for i in n:
			var a := i * TAU / n + t * 0.5
			var rr := (44.0 if not fig.is_empty() or word.size() > 0 else 24.0 + 20.0 * float(i % 2)) + 10.0 * beat
			FxShapes.draw(ci, small, c + Vector2.from_angle(a) * rr * k, (13.0 if not fig.is_empty() else 16.0) * k, a + t * 0.6, c1 if i % 2 == 0 else c2, c2 if i % 2 == 0 else Color.WHITE, al)
	if bolts:
		for i in 6:
			FxShapes.draw(ci, "bolt", c + Vector2.from_angle(i * TAU / 6.0 + 0.3) * 34.0 * k, 22.0 * k, i * TAU / 6.0 + 0.3 + PI * 0.5, cols[1 + i % 2], Color.WHITE, al * (0.55 + 0.45 * sin(t * 9.0 + i * 2.0)))
	if not fig.is_empty():
		var spin := deg_to_rad(float(fig.get("spin", 0.0)))
		var turn := t * clampf(spin, -1.2, 1.2) if absf(spin) > 1.0 else 0.12 * sin(t * 2.0) - deg_to_rad(float(fig.get("turn", 0.0)))
		FxShapes.draw(ci, str(fig["s"]), c, 40.0 * k * (0.94 + 0.06 * beat), turn, cols[int(fig.get("c", 1))], cols[int(fig.get("c2", 2))], al)
	if not word.is_empty():
		var text := str(word.get("text", Loc.t(str(word.get("key", "WIN_TITLE")))))
		var f := Magnetism.font(900)
		var fs := Loc.fit(f, text, int(38 * k), 128.0 * k, 8)
		var p := c + Vector2(-Loc.text_width(f, text, fs) * 0.5, fs * 0.36)
		ci.draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(12 * k), Color(0.06, 0.03, 0.12, al))
		ci.draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(cols[int(word.get("c", 1))], al))


## Исходные шары: рисунок без снимка (или свой SVG из art/).
static func _ball_art(ci, it: Dictionary, c: Vector2, k: float, t: float, al: float) -> void:
	var glow: Color = it["glow_c"]
	var core: Color = it["core_c"]
	var anim := str(it.get("anim", ""))
	var beat := k
	if anim == "rainbow":
		glow = Color.from_hsv(fmod(t * 0.2, 1.0), 0.75, 1.0)
	elif anim == "pulse":
		beat = k * (1.0 + 0.12 * pow(maxf(0.0, sin(t * 3.2)), 12.0))
	var svg := ArtPack.texture("skins/skin_%s.svg" % it["id"])   # v9: свой рисунок скина из art/
	if svg:
		ArtPack.draw_fit(ci, svg, Rect2(c - Vector2(56, 56) * beat, Vector2(112, 112) * beat))
		return
	ci.draw_circle(c, 34 * beat, Color(glow.darkened(0.35), al), true, -1.0, true)
	ci.draw_circle(c, 28 * beat, Color(glow, al), true, -1.0, true)
	ci.draw_circle(c, 17 * beat, Color(core, al), true, -1.0, true)
	for i in 3:   # частицы скина кружат вокруг шара
		var a := t * (1.6 + i * 0.4) + i * TAU / 3.0
		ci.draw_circle(c + Vector2(cos(a), sin(a) * 0.6) * (46.0 + 4.0 * sin(t * 2.0 + i)) * k, 3.0 * k, Color(glow.lightened(0.4), 0.85 * al), true, -1.0, true)
	ci.draw_circle(c + Vector2(-9, -10) * k, 6 * k, Color(1, 1, 1, 0.75 * al), true, -1.0, true)
	ci.draw_arc(c, 42 * k, t * 2.0, t * 2.0 + PI * 1.3, 24, Color(glow.lightened(0.3), 0.9 * al), 4.0 * k, true)


## Эффекты первых комплектов: след — линия, удар — лучи, переключение — дуги, победа — искры.
static func _old_fx_art(ci, it: Dictionary, c: Vector2, k: float, t: float, al: float) -> void:
	var c1 := Color(it["c1_c"], al)
	var c2 := Color(it["c2_c"], al)
	var fx := str(it.get("fx", ""))
	var seed_v := absi(hash(str(it["id"])))
	match str(it["cat"]):
		"trail":
			var strands := 3 if fx == "aurora" else (1 if fx in ["ribbon", "comet", "zigzag"] else 2)
			for s in strands:
				var prev := Vector2.ZERO
				for i in 17:
					var u := i / 16.0
					var y := sin(u * 5.0 + s * (PI if fx == "helix" else 0.7) - t * 3.0) * 14.0 * (1.0 - u * 0.5)
					if fx == "zigzag":
						y = (pingpong(u * 6.0 - t * 2.0, 1.0) * 2.0 - 1.0) * 14.0
					elif fx in ["dashes", "chain"]:
						y = (s - 0.5) * 16.0
					var p := c + Vector2(lerpf(-46.0, 34.0, u), y) * k
					if i > 0 and not (fx in ["dashes", "chain"] and i % 2 == 0):
						var w := (2.0 + 9.0 * u) * (1.6 if fx in ["comet", "royal"] and s == 0 else 0.75)
						ci.draw_line(prev, p, Color(c1 if s == 0 else c2, (0.3 + 0.7 * u) * al), w * k, true)
					prev = p
			ci.draw_circle(c + Vector2(36, 0) * k, 9 * k, Color(1, 1, 1, al), true, -1.0, true)
		"hit":
			var u := fmod(t * 0.8, 1.0)
			for i in 10:
				var dir := Vector2.from_angle(i * TAU / 10.0 + seed_v % 7) * k
				ci.draw_line(c + dir * (10 + 26 * u), c + dir * (20 + 30 * u), Color(c1 if i % 2 == 0 else c2, (1.0 - u * 0.7) * al), 5.0 * k, true)
			ci.draw_circle(c, 11 * k, c2, true, -1.0, true)
		"switch":
			var a := t * 2.4
			ci.draw_arc(c, 36 * k, a, a + PI, 24, c1, 7.0 * k, true)
			ci.draw_arc(c, 24 * k, -a, -a + PI, 20, c2, 6.0 * k, true)
			ci.draw_circle(c, 9 * k, Color(1, 1, 1, al), true, -1.0, true)
		"win":
			for i in 14:
				var d := 12.0 + fmod(i * 13.0 + t * 26.0, 36.0)
				ci.draw_circle(c + Vector2.from_angle(i * 2.4 + seed_v % 11) * d * k, (3.0 + (i % 3)) * k, c1 if i % 2 == 0 else c2, true, -1.0, true)
			UIKit.draw_icon(ci, "star", Rect2(c - Vector2(18, 18) * k, Vector2(36, 36) * k), c1)


## Комплект: шар комплекта и его эффекты вокруг.
static func _set_art(ci, it: Dictionary, c: Vector2, t: float) -> void:
	var items: Array = it["items"]
	art(ci, Catalog.item(str(items[0])), c, 0.8, t)
	for i in range(1, items.size()):
		art(ci, Catalog.item(str(items[i])), c + Vector2.from_angle(t * 0.35 + i * TAU / (items.size() - 1)) * Vector2(112, 40), 0.42, t)
